import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rct_monitor/background_sampling.dart';
import 'package:rct_monitor/energy_archive.dart';
import 'package:rct_monitor/energy_reading.dart';
import 'package:rct_monitor/monitor.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Database database;
  late EnergyArchive archive;

  setUp(() async {
    database = await EnergyArchive.openAt(
      inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    archive = EnergyArchive(open: () async => database);
  });
  tearDown(() => database.close());

  test('background sampling uses Wi-Fi and skips mobile data and VPN', () {
    // Leaving home must skip the scheduled read before it opens a socket.
    expect(canSampleOnNetwork([ConnectivityResult.wifi]), isTrue);
    for (final network in [
      [ConnectivityResult.none],
      [ConnectivityResult.mobile],
      [ConnectivityResult.ethernet],
      [ConnectivityResult.wifi, ConnectivityResult.vpn],
    ]) {
      expect(canSampleOnNetwork(network), isFalse);
    }
  });

  EnergySample sample(int minute, {String serial = 'TEST-1', double? solar}) =>
      (
        time: DateTime.utc(2026, 12, 12, 12, minute),
        energy: EnergyReading(
          serial: serial,
          inverterAcWatts: 10,
          solarWatts: solar,
        ),
      );

  test('keeps the newest sample per interval and device', () async {
    await archive.record(sample(4, solar: 0));
    await archive.record(sample(1, solar: 80));
    await archive.record(sample(5));
    await archive.record(sample(4, serial: 'TEST-2', solar: 42));
    expect(await archive.devices(), ['TEST-1', 'TEST-2']);
    expect(await archive.count(), 3);
    final samples = await archive.between(
      'TEST-1',
      from: sample(4).time,
      until: sample(5).time,
    );
    expect(samples.single.energy.solarWatts, 0);
    expect((await archive.latest('TEST-1'))!.energy.solarWatts, isNull);
  });

  test(
    'background reads use the saved profile and preserve archive coverage',
    () async {
      // An OS job must not duplicate a recent foreground read. A new measurement
      // is marked so the chart can use the appropriate sampling spacing.
      SharedPreferences.setMockInitialValues({
        'inverter': ['192.168.10.3', 'TEST-1'],
      });
      final calls = <String>[];
      final monitor = Monitor((address) async {
        calls.add(address);
        return const EnergyReading(serial: 'TEST-1', inverterAcWatts: 50);
      }, archive: archive);
      addTearDown(monitor.dispose);
      await monitor.restoreSetup();
      expect(sharesLocalSubnet(monitor.address!, ['192.168.11.3']), isFalse);
      expect(sharesLocalSubnet(monitor.address!, ['192.168.10.24']), isTrue);
      await monitor.refresh(background: true);
      expect(calls, ['192.168.10.3']);
      expect(
        (await archive.latest('TEST-1'))!.energy.details['backgroundSample'],
        1,
      );
      await monitor.refresh(background: true);
      expect(calls, ['192.168.10.3']);
    },
  );

  test('upgrades a version 1 database and retains existing samples', () async {
    final directory = await Directory.systemTemp.createTemp(
      'rct-archive-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final location = '${directory.path}/archive.sqlite';
    final legacy = await databaseFactoryFfi.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => db.execute('''
          CREATE TABLE samples (
            serial TEXT NOT NULL,
            bucket_ms INTEGER NOT NULL,
            observed_ms INTEGER NOT NULL,
            reading TEXT NOT NULL,
            PRIMARY KEY (serial, bucket_ms)
          )
        '''),
      ),
    );
    final saved = sample(0, solar: 0);
    final timestamp = saved.time.millisecondsSinceEpoch;
    await legacy.insert('samples', {
      'serial': saved.energy.serial,
      'bucket_ms': timestamp,
      'observed_ms': timestamp,
      'reading': jsonEncode(saved.energy.toJson()),
    });
    await legacy.close();

    final upgraded = await EnergyArchive.openAt(
      location,
      factory: databaseFactoryFfi,
    );
    addTearDown(upgraded.close);
    final migrated = EnergyArchive(open: () async => upgraded);
    expect(await upgraded.getVersion(), 2);
    final samples = await migrated.between('TEST-1', from: saved.time);
    expect(samples.single.energy.solarWatts, 0);
    expect(await migrated.sizeBytes(), greaterThan(0));
  });

  test(
    'backup restores other devices once and preserves existing data',
    () async {
      await archive.record(sample(4, solar: 42));
      final backup = await archive.createBackup(settings: {'language': 'en'});
      await archive.record(sample(4, solar: 0));
      final local = await archive.restoreBackup(backup);
      expect(local.added, 0);
      expect((await archive.latest('TEST-1'))!.energy.solarWatts, 0);
      await database.delete('samples');
      final fresh = await archive.restoreBackup(backup);
      expect(fresh.added, 1);
      expect(fresh.settings['language'], 'en');
      expect((await archive.latest('TEST-1'))!.energy.solarWatts, 42);
      expect((await archive.restoreBackup(backup)).added, 0);
    },
  );

  test('rejects a malformed document without committing valid rows', () async {
    final document = jsonEncode({
      'version': 1,
      'settings': {},
      'samples': [
        {
          'observed': sample(4).time.millisecondsSinceEpoch,
          'reading': sample(4).energy.toJson(),
        },
        {'observed': 9000000000000000, 'reading': sample(5).energy.toJson()},
      ],
    });
    await expectLater(archive.restoreBackup(document), throwsFormatException);
    expect(await archive.count(), 0);
  });

  test(
    'restores the latest archived reading when the device is offline',
    () async {
      SharedPreferences.setMockInitialValues({
        'inverter': ['192.168.10.3', 'TEST-1'],
      });
      final saved = sample(4, solar: 0);
      await archive.record(saved);
      final monitor = Monitor(
        (_) async => throw const SocketException('Test inverter is offline'),
        archive: archive,
      );
      addTearDown(monitor.dispose);

      await monitor.restore();

      expect(monitor.error, isNotNull);
      expect(monitor.reading?.time, saved.time);
      expect(monitor.reading?.energy.solarWatts, 0);
      expect(await archive.count(), 1);
    },
  );
}
