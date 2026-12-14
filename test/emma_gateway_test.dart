import 'package:flutter_test/flutter_test.dart';
import 'package:rct_monitor/huawei_client.dart';
import 'package:rct_monitor/inverter_connection.dart';
import 'package:rct_monitor/energy_reading.dart';

import 'support/emma_gateway.dart';

void main() {
  test('discovery identifies EMMA and a directly addressed SUN2000', () async {
    final server = await startTestEmmaGateway();
    addTearDown(server.close);
    const timeout = Duration(seconds: 1);
    final gateway = await readHuaweiIdentity(
      '127.0.0.1',
      port: server.port,
      unitId: 0,
      timeout: timeout,
    );
    final inverter = await readHuaweiIdentity(
      '127.0.0.1',
      port: server.port,
      unitId: 3,
      timeout: timeout,
    );
    expect(gateway.mode, HuaweiConnectionMode.emma);
    expect(gateway.serial, 'SITE-TEST');
    expect(inverter.mode, HuaweiConnectionMode.direct);
    expect(inverter.serial, 'INVERTER-TEST');
    expect(server.requests, hasLength(4));
  });

  // This guards against mixing the selected inverter with total site output
  // and against reading the wallbox's output from the enclosure's unit.
  test(
    'EMMA-only reads the site, both inverters, and the charger connector',
    () async {
      final server = await startTestEmmaGateway();
      addTearDown(server.close);
      final reading = await readHuaweiEnergyFlow(
        '127.0.0.1',
        port: server.port,
        mode: HuaweiConnectionMode.emma,
      );
      expect(reading.serial, 'SITE-TEST');
      expect(reading.inverterAcWatts, 1400);
      expect(reading.solarWatts, 1200);
      expect(reading.homeWatts, 3400);
      expect(reading.gridWatts, 2000);
      expect(reading.batteryWatts, 200);
      expect(reading.batteryCharge, .7);
      expect(reading.details['emmaInverter2SolarWatts'], 500);
      expect(reading.details['emmaInverter3SolarWatts'], 700);
      expect(reading.details['solarTodayWh'], 2400);
      expect(reading.details['homeTotalWh'], isNull);
      expect(reading.details['emmaReportedHomeTotalWh'], 200);
      expect(reading.details['wallboxStatus'], 3);
      expect(reading.details['wallboxWatts'], 11000);
      expect(reading.details['wallboxVolts1'], 230);
      expect(reading.details['wallboxSupplyVolts1'], 228);
      expect(reading.details['wallboxAmps1'], 16);
      expect(reading.details['wallboxTotalWh'], 2000);
      expect(EnergyReading.fromJson(reading.toJson()).details, reading.details);
    },
  );

  test(
    'auto upgrades existing inverter profiles to site values while direct stays on its unit',
    () async {
      final automatic = await startTestEmmaGateway();
      addTearDown(automatic.close);
      final site = await readHuaweiEnergyFlow(
        '127.0.0.1',
        port: automatic.port,
        unitId: 3,
      );
      expect(site.serial, 'INVERTER-TEST');
      expect(site.inverterAcWatts, 800);
      expect(site.solarWatts, 1200);
      expect(site.details['inverterSolarWatts'], 700);
      expect(site.details['wallboxWatts'], 11000);

      final direct = await startTestEmmaGateway();
      addTearDown(direct.close);
      final inverter = await readHuaweiEnergyFlow(
        '127.0.0.1',
        port: direct.port,
        unitId: 3,
        mode: HuaweiConnectionMode.direct,
      );
      expect(inverter.solarWatts, 700);
      expect(inverter.gridWatts, isNull);
      expect(direct.requests.every((request) => request[6] == 3), isTrue);
    },
  );

  test(
    'Huawei profile mode round-trips and older settings default to auto',
    () {
      final stored = const InverterConnection.huawei(
        huaweiMode: HuaweiConnectionMode.emma,
        unitId: 0,
      ).toJson();
      expect(
        InverterConnection.fromJson(stored).huaweiMode,
        HuaweiConnectionMode.emma,
      );
      stored.remove('huaweiMode');
      expect(
        InverterConnection.fromJson(stored).huaweiMode,
        HuaweiConnectionMode.automatic,
      );
    },
  );
}
