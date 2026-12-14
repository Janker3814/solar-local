import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'huawei_client.dart';
import 'inverter_connection.dart';
import 'modbus_tcp.dart';
import 'rct_client.dart';
import 'wallbox_client.dart';

typedef InverterCandidate = ({String address, String serial});
typedef InverterDiscovery =
    Stream<InverterCandidate> Function(bool Function() cancelled);
typedef DiscoveredInverter = ({
  InverterCandidate device,
  InverterConnection connection,
  String model,
});
typedef EnergyInverterDiscovery =
    Stream<DiscoveredInverter> Function(bool Function() cancelled);
typedef DiscoveredWallbox = ({String address, int unitId});
typedef WallboxDiscovery =
    Stream<DiscoveredWallbox> Function(bool Function() cancelled);

const _probeTimeout = Duration(milliseconds: 220);

Future<String?> _lanAddress() async {
  if (Platform.isWindows || Platform.isLinux) {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    final networks = <String, String>{};
    final adapters = <String, String>{};
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (isLocalAddress(address.address)) {
          networks[address.rawAddress.take(3).join('.')] = address.address;
          adapters[interface.name] = address.address;
        }
      }
    }
    if (networks.length == 1) return networks.values.single;
    // On Linux a virtual bridge can add a private network without a default
    // route. Use the best default route associated with a private IPv4 address.
    if (Platform.isLinux && adapters.isNotEmpty) {
      try {
        final routes = <(String, int)>[];
        for (final line in await File('/proc/net/route').readAsLines()) {
          final fields = line.trim().split(RegExp(r'\s+'));
          if (fields.length < 8 ||
              fields[1] != '00000000' ||
              fields[7] != '00000000' ||
              !adapters.containsKey(fields.first)) {
            continue;
          }
          final metric = int.tryParse(fields[6]);
          final flags = int.tryParse(fields[3], radix: 16) ?? 0;
          if (metric != null && flags & 1 != 0) {
            routes.add((fields.first, metric));
          }
        }
        routes.sort((a, b) => a.$2.compareTo(b.$2));
        if (routes.isNotEmpty) return adapters[routes.first.$1];
      } on FileSystemException {
        return null;
      }
    }
    return null;
  }
  return const MethodChannel(
    'rct_monitor/lan',
  ).invokeMethod<String>('localAddress');
}

Stream<InverterCandidate> discoverInverters(
  bool Function() cancelled, {
  Future<String?> Function() localAddress = _lanAddress,
  Future<String> Function(String) identify = readInverterIdentity,
}) async* {
  for (final address in await _networkAddresses(localAddress)) {
    if (cancelled()) return;
    try {
      final serial = await identify(address);
      if (!cancelled()) yield (address: address, serial: serial);
    } on SocketException {
      continue;
    } on TimeoutException {
      continue;
    } on FormatException {
      continue;
    }
  }
}

Stream<DiscoveredInverter> discoverEnergyInverters(bool Function() cancelled) =>
    _scan(cancelled, (address) async {
      final devices = <DiscoveredInverter>[];
      final rct = await _probe(() => readInverterIdentity(address));
      if (rct != null) {
        devices.add((
          device: (address: address, serial: rct),
          connection: const InverterConnection(),
          model: 'RCT Power',
        ));
      }
      for (final (port, unit) in const [(502, 0), (502, 1), (6607, 1)]) {
        if (cancelled()) break;
        final huawei = await _probe(
          () => readHuaweiIdentity(
            address,
            port: port,
            unitId: unit,
            timeout: _probeTimeout,
          ),
        );
        if (huawei == null) continue;
        devices.add((
          device: (address: address, serial: huawei.serial),
          connection: InverterConnection.huawei(
            port: port,
            unitId: unit,
            huaweiMode: huawei.mode,
          ),
          model: huawei.mode == HuaweiConnectionMode.emma
              ? 'Huawei EMMA'
              : huawei.model,
        ));
        if (huawei.mode == HuaweiConnectionMode.emma) break;
      }
      return devices;
    });

Stream<DiscoveredWallbox> discoverWallboxes(bool Function() cancelled) =>
    _scan(cancelled, (address) async {
      for (final unit in const [0, 255]) {
        if (cancelled()) break;
        final reading = await _probe(
          () =>
              readHuaweiWallbox(address, unitId: unit, timeout: _probeTimeout),
        );
        // A plausible mains voltage is required for discovery since the direct
        // register map does not provide a charger model or serial number.
        if (reading != null &&
            reading.watts != null &&
            reading.volts.any((v) => v != null && v >= 100 && v <= 300)) {
          return [(address: address, unitId: unit)];
        }
      }
      return <DiscoveredWallbox>[];
    });

Future<T?> _probe<T>(Future<T> Function() read) async {
  try {
    return await read();
  } on SocketException {
    return null;
  } on TimeoutException {
    return null;
  } on FormatException {
    return null;
  } on ModbusReadException {
    return null;
  }
}

Stream<T> _scan<T>(
  bool Function() cancelled,
  Future<List<T>> Function(String address) identify,
) async* {
  final addresses = await _networkAddresses(_lanAddress);
  const simultaneousHosts = 16;
  for (
    var start = 0;
    start < addresses.length && !cancelled();
    start += simultaneousHosts
  ) {
    final batch = addresses.skip(start).take(simultaneousHosts);
    final results = await Future.wait(batch.map(identify));
    for (final result in results.expand((found) => found)) {
      if (cancelled()) return;
      yield result;
    }
  }
}

Future<List<String>> _networkAddresses(
  Future<String?> Function() localAddress,
) async {
  final local = await localAddress();
  if (local == null || !isLocalAddress(local)) {
    throw const FormatException('Kein privates /24-Heimnetz verfügbar.');
  }
  final octets = InternetAddress(local).rawAddress;
  final prefix = octets.take(3).join('.');
  return [
    for (var host = 1; host < 255; host++)
      if (host != octets.last) '$prefix.$host',
  ];
}

bool isLocalAddress(String address) {
  final bytes = InternetAddress.tryParse(address)?.rawAddress;
  if (bytes == null || bytes.length != 4) return false;
  return bytes[0] == 10 ||
      (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
      (bytes[0] == 192 && bytes[1] == 168);
}
