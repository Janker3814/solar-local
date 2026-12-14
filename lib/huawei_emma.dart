import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'modbus_tcp.dart';

/// Site-wide values from a SmartHEMS gateway. The inverter's own values
/// remain in the reading details, since a site may contain several inverters.
class EmmaReading {
  const EmmaReading({
    this.solar,
    this.home,
    this.grid,
    this.battery,
    this.charge,
    this.details = const {},
  });

  final double? solar;
  final double? home;
  final double? grid;
  final double? battery;
  final double? charge;
  final Map<String, num> details;
}

Future<EmmaReading?> readEmma(
  ModbusTcpReader reader, {
  bool identified = false,
}) async {
  if (!identified) {
    final identity = await _optional(reader, 30000, 15, 0);
    if (identity == null ||
        !ascii
            .decode(Uint8List.sublistView(identity), allowInvalid: true)
            .startsWith('SmartHEMS')) {
      return null;
    }
  }

  final power = await _optional(reader, 30354, 8, 0);
  final soc = _u16(await _optional(reader, 30368, 1, 0));
  final details = <String, num>{};
  for (final (key, address, count) in const [
    ('batteryChargedTodayWh', 30306, 2),
    ('batteryChargedWh', 30308, 4),
    ('batteryDischargedTodayWh', 30312, 2),
    ('batteryDischargedWh', 30314, 4),
    ('homeTodayWh', 30324, 2),
    ('homeTotalWh', 30326, 4),
    ('gridExportTodayWh', 30330, 2),
    ('gridExportTotalWh', 30332, 4),
    ('gridImportTodayWh', 30336, 2),
    ('gridImportTotalWh', 30338, 4),
    ('siteInverterTodayWh', 30342, 2),
    ('siteInverterTotalWh', 30344, 2),
    ('solarTodayWh', 30346, 2),
    ('solarTotalWh', 30348, 4),
  ]) {
    final data = await _optional(reader, address, count, 0);
    final raw = count == 2 ? _u32(data) : data?.getInt64(0);
    if (raw != null && raw >= 0 && raw <= 0x7fffffffffffffff ~/ 10) {
      details[key] = raw * 10; // hundredths of kWh into Wh
    }
  }

  final homeTotal = details['homeTotalWh'];
  final homeToday = details['homeTodayWh'];
  if (homeTotal != null && homeToday != null && homeTotal < homeToday) {
    details.remove('homeTotalWh');
    details['emmaReportedHomeTotalWh'] = homeTotal;
  }
  final meter = await _optional(reader, 31639, 20, 0);
  for (var index = 0; index < 3; index++) {
    final voltage = _u32(meter, index * 4);
    final current = _i32(meter, 24 + index * 4);
    if (voltage != null) details['gridVolts${index + 1}'] = voltage / 100;
    if (current != null) details['gridAmps${index + 1}'] = current / 10;
  }
  final installedCapacity = _u32(await _optional(reader, 30322, 2, 0));
  if (installedCapacity != null && installedCapacity > 0) {
    details['storageCapacityWh'] = installedCapacity;
  }
  final ac = _i32(await _optional(reader, 30364, 2, 0));
  if (ac != null) details['siteInverterWatts'] = ac;

  try {
    final chargerCount = _u16(await _optional(reader, 30804, 1, 0));
    if (identified || (chargerCount ?? 0) > 0) {
      final devices = await _devices(reader);
      if (identified) await _readInverters(reader, devices, details);
      await _readWallbox(reader, devices, details);
    }
  } on Exception {
    // Downstream devices must not hide a valid site sample.
  }

  // The built-in meter is import-positive. SPC142 reports the same sign
  // in the aggregate register (confirmed against inverter AC and load).
  final grid = _i32(meter, 36) ?? _i32(power, 8);
  final chargePower = _i32(power, 12);
  return EmmaReading(
    solar: _u32(power)?.toDouble(),
    home: _u32(power, 4)?.toDouble(),
    grid: grid?.toDouble(),
    battery: chargePower == null ? null : -chargePower.toDouble(),
    charge: soc != null && soc <= 10000 ? soc / 10000 : null,
    details: details,
  );
}

// Firmware can reply 0x03 for a documented optional value on a device that
// doesn't expose it. Gateway errors other than 0x02/0x03 still fail the read.
Future<ByteData?> _optional(
  ModbusTcpReader reader,
  int address,
  int count,
  int unit,
) async {
  try {
    return await reader.optional(address, count, targetUnit: unit);
  } on ModbusReadException catch (error) {
    if (error.code == 3) return null;
    rethrow;
  } on TimeoutException {
    return null;
  } on SocketException {
    return null;
  } on FormatException {
    return null;
  }
}

Future<void> _readInverters(
  ModbusTcpReader reader,
  List<_Device> devices,
  Map<String, num> details,
) async {
  for (final device
      in devices.where((d) => d.model.startsWith('SUN2000')).take(8)) {
    try {
      final ac = _i32(await _optional(reader, 32080, 2, device.unit));
      final pv = _i32(await _optional(reader, 32064, 2, device.unit));
      final today = _u32(await _optional(reader, 32114, 2, device.unit));
      if (ac != null) details['emmaInverter${device.unit}AcWatts'] = ac;
      if (pv != null && pv >= 0) {
        details['emmaInverter${device.unit}SolarWatts'] = pv;
      }
      if (today != null) {
        details['emmaInverter${device.unit}TodayWh'] = today * 10;
      }
    } on ModbusReadException {
      // One unavailable inverter must not hide the rest of the site.
    }
  }
}

Future<void> _readWallbox(
  ModbusTcpReader reader,
  List<_Device> devices,
  Map<String, num> details,
) async {
  final charger = devices
      .where((device) => device.model.startsWith('SCharger'))
      .firstOrNull;
  if (charger == null) return;
  details['wallboxPresent'] = 1;

  final enclosure = await _optional(reader, 30500, 10, charger.unit);
  final connector = devices
      .where(
        (device) =>
            device.model == 'SmartAcGun' && device.parent == charger.unit,
      )
      .firstOrNull;
  final output = connector == null
      ? null
      : await _optional(reader, 31006, 22, connector.unit);
  for (var index = 0; index < 3; index++) {
    final voltage = _u32(output, 12 + index * 4);
    final supply = _u32(enclosure, index * 4);
    final current = _u32(output, 24 + index * 4);
    if (voltage != null && voltage <= 8000) {
      details['wallboxVolts${index + 1}'] = voltage / 10;
    }
    if (supply != null && supply <= 8000) {
      details['wallboxSupplyVolts${index + 1}'] = supply / 10;
    }
    if (current != null && current <= 1000) {
      details['wallboxAmps${index + 1}'] = current / 10;
    }
  }
  final status = _u32(output);
  if (status != null) details['wallboxStatus'] = status;
  final power = _u32(output, 36);
  if (power != null && power <= 220) details['wallboxWatts'] = power * 100;
  final energy = _u32(enclosure, 12) ?? _u32(output, 40);
  if (energy != null) details['wallboxTotalWh'] = energy;
  final temperature = _i32(enclosure, 16);
  if (temperature != null && temperature >= -1000 && temperature <= 2000) {
    details['wallboxTemperature'] = temperature / 10;
  }
}

typedef _Device = ({String model, int unit, int? parent});

Future<List<_Device>> _devices(ModbusTcpReader reader) async {
  final devices = <_Device>[];
  var object = 0x87;
  final seen = <int>{};
  while (seen.length < 24 && seen.add(object)) {
    final page = await reader.readDeviceListPage(object);
    if (page.lengthInBytes < 7 ||
        page.getUint8(1) != 0x0e ||
        page.getUint8(2) != 3) {
      throw const FormatException('Invalid Huawei device list');
    }
    var offset = 7;
    // Some EMMA firmwares put the inventory total in the count field of
    // every page, even when only one complete object is present in the PDU.
    while (offset < page.lengthInBytes) {
      if (offset + 2 > page.lengthInBytes) {
        throw const FormatException('Truncated Huawei device object');
      }
      final id = page.getUint8(offset);
      final length = page.getUint8(offset + 1);
      offset += 2;
      if (offset + length > page.lengthInBytes) {
        throw const FormatException('Truncated Huawei device description');
      }
      if (id >= 0x88 && length > 0) {
        final bytes = Uint8List.sublistView(page, offset, offset + length);
        final data = ascii.decode(bytes, allowInvalid: true);
        final fields = <String, String>{};
        for (final field in data.split(';')) {
          final separator = field.indexOf('=');
          if (separator > 0) {
            fields[field.substring(0, separator)] = field.substring(
              separator + 1,
            );
          }
        }
        final model = fields['1']?.trim();
        final unit = int.tryParse(fields['5'] ?? '');
        if (model != null && unit != null && unit > 0 && unit <= 247) {
          devices.add((
            model: model,
            unit: unit,
            parent: int.tryParse(fields['9'] ?? ''),
          ));
        }
      }
      offset += length;
    }
    if (page.getUint8(4) == 0) break;
    object = page.getUint8(5);
  }
  return devices;
}

int? _u16(ByteData? value) {
  final raw = value?.getUint16(0);
  return raw == 0xffff ? null : raw;
}

int? _u32(ByteData? value, [int offset = 0]) {
  final raw = value?.getUint32(offset);
  return raw == 0xffffffff ? null : raw;
}

int? _i32(ByteData? value, [int offset = 0]) {
  final raw = value?.getInt32(offset);
  return raw == 0x7fffffff || raw == -0x80000000 ? null : raw;
}
