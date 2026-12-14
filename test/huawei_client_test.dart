import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:rct_monitor/huawei_client.dart';
import 'package:rct_monitor/wallbox_client.dart';

import 'support/modbus_server.dart';

void main() {
  // Risks: signed directions/scaling, unavailable hardware and invalid TCP frames
  // must not turn into plausible measurements or contaminate stored samples.
  Map<int, List<int>> inverter({
    int ac = 3200,
    int meter = 500,
    int soc = 735,
    int battery = 400,
  }) => {
    30000: textRegisters('SUN2000-TEST', 15),
    30015: textRegisters('SYNTHETIC-001', 10),
    32080: u32(ac),
    32064: u32(3700),
    32114: u32(1234),
    32106: u32(100001),
    32087: u16(315),
    32085: u16(5000),
    37100: u16(1),
    37113: u32(meter),
    37762: u16(2),
    37765: u32(battery),
    37760: u16(soc),
  };

  test(
    'SUN2000 decodes fragmented read-only replies and normalizes units',
    () async {
      final registers = inverter();
      final server = await ModbusServer.start(
        (address, _) => registers[address] ?? [],
        fragment: true,
      );
      addTearDown(server.close);
      final value = await readHuaweiEnergyFlow(
        '127.0.0.1',
        port: server.port,
        unitId: 7,
      );
      expect(value.serial, 'SYNTHETIC-001');
      expect(value.deviceName, 'SUN2000-TEST');
      expect(value.inverterAcWatts, 3200);
      expect(value.solarWatts, 3700);
      expect(value.gridWatts, -500);
      expect(value.homeWatts, 2700); // Battery is already part of AC power.
      expect(value.batteryWatts, -400);
      expect(value.batteryCharge, .735);
      expect(value.batteryCapacityAh, isNull);
      expect(value.batteryCount, isNull);
      expect(value.details['inverterTodayWh'], 12340);
      expect(value.details['inverterTotalWh'], 1000010);
      expect(value.details['gridFrequency'], 50);
      expect(value.details['inverterTemperature'], 31.5);
      expect(server.requests.every((r) => r[6] == 7 && r[7] == 3), isTrue);
    },
  );

  test(
    'SUN2000 import, battery discharge and measured zeros stay valid',
    () async {
      final registers = inverter(ac: 0, meter: -600, battery: -800, soc: 0);
      registers[32064] = u32(0);
      final server = await ModbusServer.start((a, _) => registers[a] ?? []);
      addTearDown(server.close);
      final value = await readHuaweiEnergyFlow('127.0.0.1', port: server.port);
      expect(value.inverterAcWatts, 0);
      expect(value.solarWatts, 0);
      expect(value.gridWatts, 600);
      expect(value.homeWatts, 600);
      expect(value.batteryWatts, 800);
      expect(value.batteryCharge, 0);
    },
  );

  test(
    'offline meter and missing storage never become measured zero',
    () async {
      final registers = inverter()
        ..[37100] = u16(0)
        ..remove(37762)
        ..[32064] = u32(0x7fffffff);
      final server = await ModbusServer.start((a, _) => registers[a] ?? []);
      addTearDown(server.close);
      final value = await readHuaweiEnergyFlow('127.0.0.1', port: server.port);
      expect(value.gridWatts, isNull);
      expect(value.homeWatts, isNull);
      expect(value.solarWatts, isNull);
      expect(value.batteryWatts, isNull);
      expect(value.batteryCharge, isNull);
      expect(server.requests.any((r) => r[8] == 0x90 && r[9] == 0xf9), isFalse);
    },
  );

  // An EMMA gateway can reject only the downstream meter register.
  // This must not discard the otherwise valid inverter and battery sample.
  test(
    'EMMA meter rejection preserves inverter and battery readings',
    () async {
      final registers = inverter()..remove(37100);
      final server = await ModbusServer.start(
        (address, count) => registers[address] ?? [],
        corrupt: (frame) => frame[7] == 0x83 ? [...frame.take(8), 3] : frame,
      );
      addTearDown(server.close);
      final value = await readHuaweiEnergyFlow('127.0.0.1', port: server.port);
      expect(value.inverterAcWatts, 3200);
      expect(value.batteryCharge, .735);
      expect(value.gridWatts, isNull);
      expect(value.homeWatts, isNull);
    },
  );

  test('out-of-range SOC is unknown', () async {
    final registers = inverter(soc: 1001);
    final server = await ModbusServer.start((a, _) => registers[a] ?? []);
    addTearDown(server.close);
    expect(
      (await readHuaweiEnergyFlow(
        '127.0.0.1',
        port: server.port,
      )).batteryCharge,
      isNull,
    );
  });

  for (final invalid in [0x7fffffff, 0x80000000]) {
    test('rejects invalid required AC value $invalid', () async {
      final registers = inverter(ac: invalid);
      final server = await ModbusServer.start((a, _) => registers[a] ?? []);
      addTearDown(server.close);
      await expectLater(
        readHuaweiEnergyFlow('127.0.0.1', port: server.port),
        throwsFormatException,
      );
    });
  }

  for (final field in [0, 2, 6, 7, 8]) {
    test('rejects incorrect Modbus response field $field', () async {
      final registers = inverter();
      final server = await ModbusServer.start(
        (a, _) => registers[a] ?? [],
        corrupt: (frame) {
          frame[field] ^= 1;
          return frame;
        },
      );
      addTearDown(server.close);
      await expectLater(
        readHuaweiEnergyFlow('127.0.0.1', port: server.port),
        throwsFormatException,
      );
    });
  }

  test(
    'missing optional register is tolerated, optional silence is a failure',
    () async {
      final registers = inverter()..remove(32064);
      final server = await ModbusServer.start(
        (a, _) => a == 32087 ? null : registers[a] ?? [],
      );
      addTearDown(server.close);
      await expectLater(
        readHuaweiEnergyFlow(
          '127.0.0.1',
          port: server.port,
          timeout: const Duration(milliseconds: 100),
        ),
        throwsA(isA<TimeoutException>()),
      );
    },
  );

  test('rejects a different device before querying power', () async {
    final server = await ModbusServer.start(
      (a, n) => textRegisters('OTHER', n),
    );
    addTearDown(server.close);
    await expectLater(
      readHuaweiEnergyFlow('127.0.0.1', port: server.port),
      throwsFormatException,
    );
    expect(server.requests, hasLength(1));
  });

  test(
    'wallbox direct map decodes 0.1 kW, phase voltage and current',
    () async {
      final server = await ModbusServer.start((a, n) {
        expect(a, 0x1000);
        expect(n, 14);
        return [
          for (final v in [2301, 2310, 2299, 160, 160, 160, 110]) ...u32(v),
        ];
      }, fragment: true);
      addTearDown(server.close);
      final value = await readHuaweiWallbox(
        '127.0.0.1',
        port: server.port,
        unitId: 255,
      );
      expect(value.watts, 11000);
      expect(value.volts, [
        closeTo(230.1, .0001),
        closeTo(231, .0001),
        closeTo(229.9, .0001),
      ]);
      expect(value.amps, [16, 16, 16]);
      expect(server.requests.single[6], 255);
      expect(server.requests.single[7], 3);
    },
  );

  test('wallbox zero power remains distinct from an unknown reading', () async {
    var watts = 0;
    final server = await ModbusServer.start(
      (a, n) => [
        for (final v in [2300, 0, 0, 0, 0, 0, watts]) ...u32(v),
      ],
    );
    addTearDown(server.close);
    expect((await readHuaweiWallbox('127.0.0.1', port: server.port)).watts, 0);
    watts = 0xffffffff;
    final unknown = await readHuaweiWallbox('127.0.0.1', port: server.port);
    expect(unknown.watts, isNull);
    expect(unknown.volts.first, 230);
  });
}
