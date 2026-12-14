import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'energy_reading.dart';
import 'huawei_emma.dart';
import 'inverter_connection.dart';
import 'modbus_tcp.dart';

const _timeout = Duration(seconds: 3);

Future<({String serial, String model, HuaweiConnectionMode mode})>
readHuaweiIdentity(
  String host, {
  required int port,
  required int unitId,
  required Duration timeout,
}) async {
  final socket = await Socket.connect(host, port, timeout: timeout);
  final reader = ModbusTcpReader(socket, unitId, timeout);
  try {
    final model = _text(await reader.read(30000, 15));
    final mode = switch (model) {
      _ when unitId == 0 && model.startsWith('SmartHEMS') =>
        HuaweiConnectionMode.emma,
      _ when model.startsWith('SUN2000') => HuaweiConnectionMode.direct,
      _ => throw const FormatException('Unknown Huawei device'),
    };
    final serial = _text(await reader.read(30015, 10));
    return (serial: serial, model: model, mode: mode);
  } finally {
    await reader.close();
  }
}

/// SUN2000 register map, FC03 only. See docs/huawei-protocol.md.
Future<EnergyReading> readHuaweiEnergyFlow(
  String host, {
  int port = 502,
  int unitId = 1,
  Duration timeout = _timeout,
  HuaweiConnectionMode mode = HuaweiConnectionMode.automatic,
}) async {
  if (port < 1 ||
      port > 65535 ||
      unitId < 0 ||
      unitId > 247 ||
      timeout <= Duration.zero) {
    throw ArgumentError('Invalid Modbus connection');
  }
  final socket = await Socket.connect(host, port, timeout: timeout);
  final reader = ModbusTcpReader(socket, unitId, timeout);
  try {
    if (mode == HuaweiConnectionMode.emma) return await _readSite(reader);
    final model = _text(await reader.read(30000, 15));
    if (!model.startsWith('SUN2000')) {
      throw const FormatException('Not a SUN2000 inverter');
    }
    final serial = _text(await reader.read(30015, 10));
    final ac = _signed32(await reader.read(32080, 2));
    if (ac == null) throw const FormatException('Invalid SUN2000 AC power');
    final solar = _signed32(await reader.optional(32064, 2));
    final details = <String, num>{};
    for (final (name, address) in const [
      ('inverterTodayWh', 32114),
      ('inverterTotalWh', 32106),
    ]) {
      final value = _unsigned32(await reader.optional(address, 2));
      if (value != null) details[name] = value * 10; // 0.01 kWh -> Wh
    }
    final temperature = _signed16(await reader.optional(32087, 1));
    if (temperature != null) details['inverterTemperature'] = temperature / 10;
    final frequency = _unsigned16(await reader.optional(32085, 1));
    if (frequency != null) details['gridFrequency'] = frequency / 100;

    // An offline meter may still expose old register contents. Never use them.
    final meterStatus = await _meterStatus(reader);
    final meter = meterStatus.online
        ? _signed32(await reader.optional(37113, 2))
        : null;
    final grid = meter == null ? null : -meter; // Huawei positive = export
    final batteryStatus = _unsigned16(await reader.optional(37762, 1));
    final hasBattery =
        batteryStatus != null && batteryStatus >= 1 && batteryStatus <= 4;
    final battery = hasBattery
        ? _signed32(await reader.optional(37765, 2))
        : null;
    final soc = hasBattery
        ? _unsigned16(await reader.optional(37760, 1))
        : null;
    EmmaReading? emma;
    if (mode == HuaweiConnectionMode.automatic && meterStatus.gateway) {
      try {
        emma = await readEmma(reader);
      } on Exception {
        // A gateway probe is supplementary to the verified inverter sample.
      }
    }
    if (emma != null) {
      details.addAll(emma.details);
      if (solar != null && solar >= 0) details['inverterSolarWatts'] = solar;
      if (battery != null) details['inverterBatteryWatts'] = -battery;
      if (soc != null && soc <= 1000) {
        details['inverterBatteryCharge'] = soc / 10;
      }
    }
    // AC already includes battery exchange; adding battery power double-counts it.
    return EnergyReading(
      serial: serial,
      deviceName: model,
      inverterAcWatts: ac,
      solarWatts: emma?.solar ?? (solar != null && solar >= 0 ? solar : null),
      gridWatts: emma?.grid ?? grid,
      homeWatts: emma?.home ?? (grid == null ? null : ac + grid),
      batteryWatts: emma?.battery ?? (battery == null ? null : -battery),
      batteryCharge:
          emma?.charge ?? (soc != null && soc <= 1000 ? soc / 1000 : null),
      // System status doesn't establish the number of physical battery modules.
      details: Map.unmodifiable(details),
    );
  } finally {
    await reader.close();
  }
}

Future<EnergyReading> _readSite(ModbusTcpReader reader) async {
  final model = _text(await reader.read(30000, 15, targetUnit: 0));
  if (!model.startsWith('SmartHEMS')) {
    throw const FormatException('Not a Huawei EMMA gateway');
  }
  final serial = _text(await reader.read(30015, 10, targetUnit: 0));
  final ac = _signed32(await reader.read(30364, 2, targetUnit: 0));
  if (ac == null) throw const FormatException('Invalid EMMA AC power');
  final firmware = await reader.optional(30035, 15, targetUnit: 0);
  final site = await readEmma(reader, identified: true);
  return EnergyReading(
    serial: serial,
    deviceName: 'Huawei EMMA',
    firmwareVersion: firmware == null ? null : _text(firmware),
    inverterAcWatts: ac,
    solarWatts: site?.solar,
    gridWatts: site?.grid,
    homeWatts: site?.home,
    batteryWatts: site?.battery,
    batteryCharge: site?.charge,
    details: Map.unmodifiable({...?site?.details, 'siteInverterWatts': ac}),
  );
}

Future<({bool online, bool gateway})> _meterStatus(
  ModbusTcpReader reader,
) async {
  try {
    return (
      online: _unsigned16(await reader.optional(37100, 1)) == 1,
      gateway: false,
    );
  } on ModbusReadException catch (error) {
    // EMMA-A02 SPC142 returns 0x03 for the downstream SUN2000 meter
    // status register when metering is hosted on the gateway.
    if (error.code == 3) return (online: false, gateway: true);
    rethrow;
  }
}

String _text(ByteData data) {
  final value = ascii
      .decode(
        Uint8List.sublistView(data).takeWhile((byte) => byte != 0).toList(),
      )
      .trim();
  if (value.isEmpty || value.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
    throw const FormatException('Invalid SUN2000 identity');
  }
  return value;
}

double? _signed32(ByteData? data) {
  if (data == null) return null;
  final value = data.getInt32(0);
  return value == 0x7fffffff || value == -0x80000000 ? null : value.toDouble();
}

int? _unsigned32(ByteData? data) {
  final value = data?.getUint32(0);
  return value == 0xffffffff ? null : value;
}

int? _unsigned16(ByteData? data) {
  final value = data?.getUint16(0);
  return value == 0xffff ? null : value;
}

int? _signed16(ByteData? data) {
  final value = data?.getInt16(0);
  return value == 0x7fff || value == -0x8000 ? null : value;
}
