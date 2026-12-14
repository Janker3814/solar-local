import 'dart:io';

import 'modbus_tcp.dart';

/// Huawei Northbound Modbus-TCP V1.0, direct charger interface, not EMMA.
/// The charger must expose this interface; hardware compatibility is unverified.
class WallboxReading {
  const WallboxReading({
    required this.watts,
    required this.volts,
    required this.amps,
  });
  final double? watts;
  final List<double?> volts;
  final List<double?> amps;
}

Future<WallboxReading> readHuaweiWallbox(
  String host, {
  int port = 502,
  int unitId = 0,
  Duration timeout = const Duration(seconds: 3),
}) async {
  if (port < 1 ||
      port > 65535 ||
      unitId < 0 ||
      (unitId > 247 && unitId != 255)) {
    throw ArgumentError('Invalid wallbox connection');
  }
  final socket = await Socket.connect(host, port, timeout: timeout);
  final reader = ModbusTcpReader(socket, unitId, timeout);
  try {
    final data = await reader.read(0x1000, 14);
    double? value(int offset, double scale, double max) {
      final raw = data.getUint32(offset);
      if (raw == 0xffffffff) return null;
      final scaled = raw * scale;
      return scaled <= max ? scaled : null;
    }

    final result = WallboxReading(
      volts: List.unmodifiable([
        for (var offset = 0; offset < 12; offset += 4) value(offset, .1, 800),
      ]),
      amps: List.unmodifiable([
        for (var offset = 12; offset < 24; offset += 4) value(offset, .1, 100),
      ]),
      watts: value(24, 100, 22000), // 0.1 kW -> 100 W, not W or 0.1 W
    );
    if (result.watts == null &&
        result.volts.every((v) => v == null) &&
        result.amps.every((v) => v == null)) {
      throw const FormatException('No usable wallbox measurements');
    }
    return result;
  } finally {
    await reader.close();
  }
}
