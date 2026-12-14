import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rct_monitor/energy_reading.dart';
import 'package:rct_monitor/inverter_discovery.dart';
import 'package:rct_monitor/monitor.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('restoring profiles waits for the ongoing live read', () async {
    // Returning from the Android file picker may trigger a live refresh.
    SharedPreferences.setMockInitialValues({
      'inverter': ['192.168.10.2', 'AKTIV'],
    });
    final read = Completer<EnergyReading>();
    final monitor = Monitor((_) => read.future);
    addTearDown(monitor.dispose);
    await monitor.restoreSetup();
    final refresh = monitor.refresh();
    final restoration = monitor.restoreProfiles([
      {'address': '192.168.10.3', 'serial': 'IMPORTIERT'},
    ]);
    expect(monitor.busy, isTrue);
    expect(monitor.profiles, hasLength(1));
    read.complete(const EnergyReading(serial: 'AKTIV', inverterAcWatts: 0));
    await refresh;
    await restoration;
    expect(monitor.serial, 'AKTIV');
    expect(monitor.profiles.map((profile) => profile.serial), [
      'AKTIV',
      'IMPORTIERT',
    ]);
    // Profile migration must preserve both devices across app restarts.
    final restored = Monitor((_) async => throw StateError('Unexpected read'));
    addTearDown(restored.dispose);
    await restored.restoreSetup();
    expect(restored.serial, 'AKTIV');
    expect(restored.profiles.map((profile) => profile.serial), [
      'AKTIV',
      'IMPORTIERT',
    ]);
  });

  test(
    'restores profiles without connecting until a profile is selected',
    () async {
      SharedPreferences.setMockInitialValues({});
      final visited = <String>[];
      Future<EnergyReading> read(String address) async {
        visited.add(address);
        return EnergyReading(
          serial: address.endsWith('.2') ? 'TEST-1' : 'TEST-2',
          inverterAcWatts: 0,
        );
      }

      final initial = Monitor(read);
      addTearDown(initial.dispose);
      await initial.restore();
      await initial.restoreProfiles([
        {'address': '192.168.10.2', 'serial': 'TEST-1'},
        {'address': '192.168.10.3', 'serial': 'TEST-2'},
        {'address': '203.0.113.15', 'serial': 'PUBLIC'},
      ]);

      final restored = Monitor(read);
      addTearDown(restored.dispose);
      await restored.restore();
      expect(visited, isEmpty);
      expect(restored.address, isNull);
      expect(restored.profiles.map((profile) => profile.serial), [
        'TEST-1',
        'TEST-2',
      ]);
      expect(
        await restored.connect('192.168.10.2', expectedSerial: 'TEST-2'),
        isFalse,
      );
      expect(restored.address, isNull);
      expect(await restored.connectCandidate(restored.profiles.last), isTrue);
      expect(restored.serial, 'TEST-2');
      expect(restored.profiles, hasLength(2));
    },
  );

  test('only reads other hosts in the selected private subnet', () async {
    final lookedUp = <String>[];
    final result = await discoverInverters(
      () => lookedUp.length >= 3,
      localAddress: () async => '192.168.10.2',
      identify: (address) async {
        lookedUp.add(address);
        if (address == '192.168.10.3') return 'TEST-1';
        throw const SocketException('No test inverter');
      },
    ).toList();
    expect(lookedUp, ['192.168.10.1', '192.168.10.3', '192.168.10.4']);
    expect(result, [(address: '192.168.10.3', serial: 'TEST-1')]);
  });

  test('rejects a public address before probing any host', () async {
    await expectLater(
      discoverInverters(
        () => false,
        localAddress: () async => '203.0.113.15',
        identify: (address) async => fail('Unexpected probe of $address'),
      ).toList(),
      throwsFormatException,
    );
  });

  test(
    'IP recovery uses the stored serial and persists the new address',
    () async {
      SharedPreferences.setMockInitialValues({
        'inverter': ['192.168.10.3', 'TEST-1'],
      });
      final readAddresses = <String>[];
      final monitor = Monitor(
        (address) async {
          readAddresses.add(address);
          if (address != '192.168.10.8') {
            throw const SocketException('Test inverter moved');
          }
          return const EnergyReading(serial: 'TEST-1', inverterAcWatts: 0);
        },
        discover: (_) async* {
          yield (address: '192.168.10.5', serial: 'TEST-2');
          yield (address: '192.168.10.8', serial: 'TEST-1');
        },
      );
      addTearDown(monitor.dispose);
      await monitor.restore();
      expect(monitor.error, isNotNull);
      monitor.search(recover: true);
      await Future<void>.delayed(Duration.zero);
      expect(readAddresses, ['192.168.10.3', '192.168.10.8']);
      expect(monitor.address, '192.168.10.8');
      expect(monitor.error, isNull);
      // Read through the public restore path, independent of storage format.
      final restarted = Monitor(
        (_) async => throw StateError('Unexpected read'),
      );
      addTearDown(restarted.dispose);
      await restarted.restoreSetup();
      expect(restarted.address, '192.168.10.8');
      expect(restarted.serial, 'TEST-1');
    },
  );
}
