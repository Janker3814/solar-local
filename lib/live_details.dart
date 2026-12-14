import 'package:material_ui/material_ui.dart';

import 'energy_reading.dart';
import 'energy_palette.dart';
import 'energy_series.dart';
import 'ui_text.dart';

class LiveDetails extends StatelessWidget {
  const LiveDetails({super.key, required this.reading, this.measuredAt});

  final EnergyReading reading;
  final DateTime? measuredAt;

  @override
  Widget build(BuildContext context) {
    final m = reading.details;
    final rows = <(String, String, EnergyAccent?)>[];
    final technical = <(String, String, EnergyAccent?)>[];
    rows.add((
      reading.deviceName == 'Huawei EMMA'
          ? 'AC-Leistung der Anlage'
          : 'Leistung am Wechselrichter',
      '${context.number(reading.inverterAcWatts)} W',
      EnergyAccent.solar,
    ));
    void add(
      String label,
      String key,
      String unit, {
      double divisor = 1,
      bool detail = false,
    }) {
      final value = m[key];
      if (value != null) {
        (detail ? technical : rows).add((
          label,
          '${context.number(value / divisor, decimals: divisor == 1 ? 1 : 2)} $unit',
          switch (key) {
            _ when key.startsWith('solar') || key.startsWith('inverter') =>
              EnergyAccent.solar,
            _ when key.startsWith('battery') || key == 'storageCapacityWh' =>
              EnergyAccent.battery,
            _ when key.startsWith('grid') => EnergyAccent.grid,
            _ when key.startsWith('home') || key == 'emmaReportedHomeTotalWh' =>
              EnergyAccent.home,
            _ => null,
          },
        ));
      }
    }

    add('PV-Erzeugung heute', 'solarTodayWh', 'kWh', divisor: 1000);
    add('Stromverbrauch heute', 'homeTodayWh', 'kWh', divisor: 1000);
    add('Netzbezug heute', 'gridImportTodayWh', 'kWh', divisor: 1000);
    add('Einspeisung heute', 'gridExportTodayWh', 'kWh', divisor: 1000);
    for (final series in [
      EnergySeries.selfSufficiency,
      EnergySeries.selfConsumption,
    ]) {
      if (series.value(reading) case final value?) {
        rows.add((series.label, '${context.number(value)} %', null));
      }
    }
    add('Netzbezug gesamt', 'gridImportTotalWh', 'kWh', divisor: 1000);
    add('Einspeisung gesamt', 'gridExportTotalWh', 'kWh', divisor: 1000);
    add('Haus gesamt', 'homeTotalWh', 'kWh', divisor: 1000);

    add('PV-Erzeugung gesamt', 'solarTotalWh', 'kWh', divisor: 1000);
    add(
      'Batterie geladen heute',
      'batteryChargedTodayWh',
      'kWh',
      divisor: 1000,
    );
    add(
      'Batterie entladen heute',
      'batteryDischargedTodayWh',
      'kWh',
      divisor: 1000,
    );
    add(
      'Installierte Speicherkapazität',
      'storageCapacityWh',
      'kWh',
      divisor: 1000,
    );
    add(
      'AC-Ertrag der Anlage gesamt',
      'siteInverterTotalWh',
      'kWh',
      divisor: 1000,
    );
    if (reading.deviceName != 'Huawei EMMA') {
      add('AC-Leistung der Anlage', 'siteInverterWatts', 'W', detail: true);
    }
    add(
      'PV-Leistung des Wechselrichters',
      'inverterSolarWatts',
      'W',
      detail: true,
    );
    add(
      'Batterieleistung des Wechselrichters',
      'inverterBatteryWatts',
      'W',
      detail: true,
    );
    add(
      'Ladezustand am Wechselrichter',
      'inverterBatteryCharge',
      '%',
      detail: true,
    );
    add(
      'EMMA-Zählerstand Haus (kleiner als Tageswert)',
      'emmaReportedHomeTotalWh',
      'kWh',
      divisor: 1000,
      detail: true,
    );
    for (var phase = 1; phase <= 3; phase++) {
      add(
        '${context.tr('Netzspannung')} L$phase',
        'gridVolts$phase',
        'V',
        detail: true,
      );
      add(
        '${context.tr('Netzstrom')} L$phase',
        'gridAmps$phase',
        'A',
        detail: true,
      );
    }
    final units =
        m.keys
            .map(
              (key) => RegExp(r'^emmaInverter(\d+)').firstMatch(key)?.group(1),
            )
            .whereType<String>()
            .map(int.parse)
            .toSet()
            .toList()
          ..sort();
    for (final unit in units) {
      final values = <String>[
        if (m['emmaInverter${unit}AcWatts'] case final value?)
          'AC ${context.number(value)} W',
        if (m['emmaInverter${unit}SolarWatts'] case final value?)
          'PV ${context.number(value)} W',
        if (m['emmaInverter${unit}TodayWh'] case final value?)
          '${context.tr('Heute')} ${context.number(value / 1000, decimals: 2)} kWh',
      ];
      technical.add((
        '${context.tr('Wechselrichter')} · ID $unit',
        values.join(' · '),
        EnergyAccent.solar,
      ));
    }
    add('Wechselrichtertemperatur', 'inverterTemperature', '°C');
    add('Batteriespannung', 'batteryVoltage', 'V');
    add('Batteriestrom', 'batteryCurrent', 'A');
    add('Batterietemperatur', 'batteryTemperature', '°C');
    add('Batterie geladen gesamt', 'batteryChargedWh', 'kWh', divisor: 1000);
    add(
      'Batterie entladen gesamt',
      'batteryDischargedWh',
      'kWh',
      divisor: 1000,
    );
    add(
      'Wechselrichter-Abgabe heute',
      'inverterTodayWh',
      'kWh',
      divisor: 1000,
      detail: true,
    );
    add(
      'Wechselrichter-Abgabe gesamt',
      'inverterTotalWh',
      'kWh',
      divisor: 1000,
      detail: true,
    );
    add('Netzfrequenz', 'gridFrequency', 'Hz', detail: true);
    for (final input in ['A', 'B']) {
      add(
        'PV-Eingang $input: Leistung',
        'solarInput${input}Watts',
        'W',
        detail: true,
      );
      add(
        'PV-Eingang $input: Spannung',
        'solarInput${input}Voltage',
        'V',
        detail: true,
      );
      add(
        'PV-Eingang $input: Energie heute',
        'solarInput${input}TodayWh',
        'kWh',
        divisor: 1000,
        detail: true,
      );
      add(
        'PV-Eingang $input: Energie gesamt',
        'solarInput${input}TotalWh',
        'kWh',
        divisor: 1000,
        detail: true,
      );
    }
    if (m['inverterState'] case final state?) {
      rows.add(('Betriebszustand (Gerätecode)', '$state', null));
    }
    technical.add(('Gerätekennung', reading.serial, null));
    return ExpansionTile(
      title: const AppText('Weitere Messwerte'),
      subtitle: measuredAt == null
          ? null
          : Text(context.readingTime(measuredAt!)),
      children: [
        for (final (label, value, accent) in rows)
          ListTile(
            dense: true,
            title: AppText(label),
            subtitle: Text(value, style: TextStyle(color: accent?.of(context))),
          ),
        if (technical.isNotEmpty)
          ExpansionTile(
            title: const AppText('Technische Messwerte'),
            children: [
              for (final (label, value, accent) in technical)
                ListTile(
                  dense: true,
                  title: AppText(label),
                  subtitle: Text(
                    value,
                    style: TextStyle(color: accent?.of(context)),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
