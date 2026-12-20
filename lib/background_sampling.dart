import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'energy_archive.dart';
import 'inverter_discovery.dart';
import 'monitor.dart';
import 'rct_client.dart';

const backgroundSamplingPreference = 'backgroundSampling';
const _jobName = 'local-energy-sampling';
const _interval = Duration(minutes: 15);
Future<void> _schedule = Future.value();

Future<void> scheduleBackgroundSampling(bool enabled) async {
  if (!Platform.isAndroid) return;
  final pending = _schedule.then((_) => _updateSchedule(enabled));
  _schedule = pending;
  await pending;
}

Future<void> _updateSchedule(bool enabled) async {
  final workmanager = Workmanager();
  try {
    if (enabled) {
      await workmanager.initialize(backgroundSamplingDispatcher);
      await workmanager.registerPeriodicTask(
        _jobName,
        _jobName,
        frequency: _interval,
        // Android's connected constraint can require validated internet.
        // Check for home Wi-Fi inside the task instead.
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      );
    } else {
      await workmanager.cancelByUniqueName(_jobName);
    }
  } on Exception catch (error) {
    debugPrint('Could not update background sampling: $error');
  }
}

@pragma('vm:entry-point')
void backgroundSamplingDispatcher() {
  Monitor? activeMonitor;
  Future<void>? activeRead;
  var stopped = false;
  Workmanager().executeTask(
    (name, _) async {
      if (name != _jobName) return true;
      final preferences = await SharedPreferences.getInstance();
      await preferences.reload();
      if (preferences.getBool(backgroundSamplingPreference) == false) {
        return true;
      }
      final network = await Connectivity().checkConnectivity();
      if (!canSampleOnNetwork(network)) return true;
      if (stopped) return true;
      final monitor = Monitor(readEnergyFlow, archive: EnergyArchive.shared);
      activeMonitor = monitor;
      try {
        await monitor.restoreSetup();
        final address = monitor.address;
        if (address == null) return true;
        final interfaces = await NetworkInterface.list(
          type: InternetAddressType.IPv4,
        );
        final addresses = interfaces
            .expand((interface) => interface.addresses)
            .map((address) => address.address);
        if (!stopped && sharesLocalSubnet(address, addresses)) {
          await (activeRead = monitor.refresh(background: true));
        }
      } finally {
        if (activeMonitor != null) {
          activeMonitor = null;
          monitor.dispose();
        }
      }
      // Let the next periodic run handle a temporarily unreachable device.
      return true;
    },
    onTaskStopped: (_, _) async {
      stopped = true;
      activeMonitor?.dispose();
      activeMonitor = null;
      await activeRead;
    },
  );
}

bool canSampleOnNetwork(List<ConnectivityResult> network) =>
    network.contains(ConnectivityResult.wifi) &&
    !network.contains(ConnectivityResult.vpn);

bool sharesLocalSubnet(String device, Iterable<String> localAddresses) {
  if (!isLocalAddress(device)) return false;
  final prefix = device.substring(0, device.lastIndexOf('.') + 1);
  return localAddresses.any(
    (address) =>
        address != device &&
        isLocalAddress(address) &&
        address.startsWith(prefix),
  );
}
