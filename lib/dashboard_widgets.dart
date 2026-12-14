import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import 'energy_reading.dart';
import 'energy_palette.dart';
import 'energy_series.dart';
import 'ui_text.dart';
import 'wallbox_monitor.dart';

class DashboardHeader extends StatelessWidget {
  const DashboardHeader({
    super.key,
    required this.sample,
    required this.live,
    required this.label,
    required this.error,
    required this.countdown,
  });

  final EnergySample? sample;
  final bool live;
  final String label;
  final String? error;
  final ValueListenable<int?> countdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final failed = error != null;
    final statusColor = failed
        ? colors.error
        : live
        ? EnergyAccent.battery.of(context)
        : colors.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppText(
          'Deine Energie',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        AppText(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppText(
              failed
                  ? 'Offline'
                  : live
                  ? 'Live'
                  : sample != null
                  ? 'Letzter Stand'
                  : 'Noch kein Messwert',
              style: theme.textTheme.labelLarge?.copyWith(color: statusColor),
            ),
            ValueListenableBuilder<int?>(
              valueListenable: countdown,
              builder: (context, seconds, _) {
                if (seconds == null) return const SizedBox.shrink();
                return Tooltip(
                  message: context.tr('Bis zum nächsten Abruf'),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.schedule, size: 15, color: statusColor),
                      const SizedBox(width: 4),
                      Text(
                        '$seconds s',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
        if (sample case final reading?) ...[
          const SizedBox(height: 3),
          Text(
            '${context.tr('Letzter erfolgreicher Abruf')} · '
            '${context.readingTime(reading.time)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: failed ? colors.error : colors.onSurfaceVariant,
            ),
          ),
        ],
        if (error case final problem?) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Container(
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: colors.onErrorContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: TextStyle(color: colors.onErrorContainer),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppText(problem),
                          if (!problem.contains('Heim-WLAN'))
                            const AppText(
                              'Prüfe, ob du mit deinem WLAN zu Hause verbunden bist.',
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class DashboardSummary extends StatelessWidget {
  const DashboardSummary({
    super.key,
    required this.reading,
    required this.showSiteTotals,
    this.onSeries,
  });
  final EnergyReading? reading;
  final bool showSiteTotals;
  final ValueChanged<EnergySeries>? onSeries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = reading?.details;
    final siteAc = data?['siteInverterTodayWh'];
    String value(num? number, String unit, {int decimals = 2, num scale = 1}) =>
        number == null
        ? '—'
        : '${context.number(number * scale, decimals: decimals)} $unit';
    final items = [
      (
        'Solarleistung',
        value(reading?.solarWatts, 'kW', scale: .001),
        Icons.wb_sunny_outlined,
        EnergySeries.solar,
        EnergyAccent.solar,
      ),
      (
        'Batterie',
        value(reading?.batteryCharge, '%', decimals: 0, scale: 100),
        Icons.battery_std_outlined,
        EnergySeries.charge,
        EnergyAccent.battery,
      ),
      (
        siteAc == null ? 'AC-Ertrag heute' : 'AC-Ertrag der Anlage heute',
        value(
          siteAc ?? data?['inverterTodayWh'],
          'kWh',
          decimals: showSiteTotals ? 2 : 1,
          scale: .001,
        ),
        Icons.bolt_outlined,
        null,
        EnergyAccent.solar,
      ),
      if (showSiteTotals)
        for (final (label, key, icon, series, accent) in const [
          (
            'PV-Erzeugung heute',
            'solarTodayWh',
            Icons.wb_sunny_outlined,
            EnergySeries.solarToday,
            EnergyAccent.solar,
          ),
          (
            'Stromverbrauch heute',
            'homeTodayWh',
            Icons.home_outlined,
            EnergySeries.homeToday,
            EnergyAccent.home,
          ),
          (
            'Netzbezug heute',
            'gridImportTodayWh',
            Icons.south_west,
            EnergySeries.gridImportToday,
            EnergyAccent.grid,
          ),
          (
            'Einspeisung heute',
            'gridExportTodayWh',
            Icons.north_east,
            EnergySeries.gridExportToday,
            EnergyAccent.grid,
          ),
        ])
          (label, value(data?[key], 'kWh', scale: .001), icon, series, accent),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final columns = (constraints.maxWidth / (146 * scale))
                .floor()
                .clamp(1, 3);
            const gap = 8.0;
            final width =
                (constraints.maxWidth - (columns - 1) * gap) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (label, display, icon, series, accent) in items)
                  SizedBox(
                    width: width,
                    child: Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: series != null && onSeries != null
                            ? () => onSeries!(series)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(icon, color: accent.of(context), size: 20),
                              const SizedBox(height: 6),
                              AppText(label, style: theme.textTheme.bodySmall),
                              const SizedBox(height: 3),
                              Text(
                                display,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: accent.of(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class WallboxOverview extends StatelessWidget {
  const WallboxOverview({
    super.key,
    required this.monitor,
    required this.sample,
    required this.live,
    required this.onTap,
  });

  final WallboxMonitor monitor;
  final EnergySample? sample;
  final bool live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: monitor,
    builder: (context, _) {
      final details = sample?.energy.details ?? const <String, num>{};
      final direct = monitor.connection != null;
      final viaEmma = !direct && details['wallboxPresent'] == 1;
      final watts = viaEmma ? details['wallboxWatts'] : monitor.reading?.watts;
      final stale = viaEmma ? !live : monitor.error != null;
      final accent = EnergyAccent.wallbox.of(context);
      return Material(
        borderRadius: BorderRadius.circular(15),
        color: Theme.of(context).colorScheme.surface,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(Icons.ev_station_outlined, color: accent),
          title: AppText('Wallbox', style: TextStyle(color: accent)),
          subtitle: AppText(
            stale
                ? 'Letzter bekannter Messwert'
                : viaEmma
                ? _chargerStatus(details['wallboxStatus']) ??
                      'Über Huawei EMMA verbunden'
                : direct
                ? 'Direkt verbunden'
                : 'Wallbox suchen',
          ),
          trailing: watts == null
              ? const Icon(Icons.chevron_right)
              : Text(
                  '${context.number(watts / 1000, decimals: 1)} kW',
                  style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                ),
          onTap: onTap,
        ),
      );
    },
  );
}

class WallboxCard extends StatelessWidget {
  const WallboxCard({
    super.key,
    required this.monitor,
    required this.onConfigure,
    this.siteSample,
    this.siteLive = false,
    this.refreshSite,
  });
  final WallboxMonitor monitor;
  final VoidCallback onConfigure;
  final EnergySample? siteSample;
  final bool siteLive;
  final Future<void> Function()? refreshSite;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: monitor,
    builder: (context, _) {
      final theme = Theme.of(context);
      final details = siteSample?.energy.details ?? const <String, num>{};
      final direct = monitor.connection != null;
      final viaEmma = !direct && details['wallboxPresent'] == 1;
      final watts = viaEmma ? details['wallboxWatts'] : monitor.reading?.watts;
      final configured = direct || viaEmma;
      final stale = viaEmma ? !siteLive : monitor.error != null;
      final lastSuccess = viaEmma ? siteSample?.time : monitor.lastSuccess;
      final status = viaEmma ? _chargerStatus(details['wallboxStatus']) : null;
      final total = viaEmma ? details['wallboxTotalWh'] : null;
      final temperature = viaEmma ? details['wallboxTemperature'] : null;
      final volts = viaEmma
          ? [
              for (var index = 1; index <= 3; index++)
                details['wallboxVolts$index'],
            ]
          : monitor.reading?.volts;
      final amps = viaEmma
          ? [
              for (var index = 1; index <= 3; index++)
                details['wallboxAmps$index'],
            ]
          : monitor.reading?.amps;
      final supplyVolts = [
        for (var index = 1; index <= 3; index++)
          viaEmma ? details['wallboxSupplyVolts$index'] : null,
      ];
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.ev_station_outlined,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppText('Wallbox', style: theme.textTheme.titleLarge),
                        AppText(
                          viaEmma
                              ? 'Huawei SCharger über EMMA'
                              : configured
                              ? 'Huawei SCharger'
                              : 'Nicht verbunden',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: monitor.busy ? null : onConfigure,
                    tooltip: context.tr('Wallbox verbinden'),
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (configured) ...[
                Text(
                  watts == null
                      ? '—'
                      : '${context.number(watts / 1000, decimals: 1)} kW',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                AppText(
                  stale
                      ? 'Letzter bekannter Messwert'
                      : status ??
                            (watts == null
                                ? 'Ladeleistung unbekannt'
                                : watts > 0
                                ? 'Ladevorgang aktiv'
                                : 'Keine Ladeleistung'),
                ),
                if (lastSuccess case final time?)
                  Text(
                    context.readingTime(time),
                    style: theme.textTheme.bodySmall,
                  ),
                if (total != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const AppText('Insgesamt geladen'),
                    trailing: Text(
                      '${context.number(total / 1000, decimals: 2)} kWh',
                    ),
                  ),
                if (temperature != null)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const AppText('Wallbox-Temperatur'),
                    trailing: Text(
                      '${context.number(temperature, decimals: 1)} °C',
                    ),
                  ),
                if (volts != null && amps != null)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const AppText('Phasenwerte'),
                    children: [
                      for (var index = 0; index < 3; index++)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('L${index + 1}'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (supplyVolts[index] case final supply?)
                                Text(
                                  '${context.tr('Eingang')} ${context.number(supply, decimals: 1)} V',
                                ),
                              Text(
                                '${viaEmma ? '${context.tr('Ausgang')} ' : ''}'
                                '${volts[index] == null ? '—' : context.number(volts[index]!, decimals: 1)} V · ${amps[index] == null ? '—' : context.number(amps[index]!, decimals: 1)} A',
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                if (direct && monitor.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AppText(monitor.error!),
                  ),
                TextButton.icon(
                  onPressed: monitor.busy
                      ? null
                      : (viaEmma ? refreshSite : monitor.refresh),
                  icon: const Icon(Icons.refresh),
                  label: const AppText('Wallbox aktualisieren'),
                ),
              ] else ...[
                const AppText(
                  'Ladeleistung und Phasenwerte direkt aus deiner Wallbox.',
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: onConfigure,
                  icon: const Icon(Icons.add_link),
                  label: const AppText('Wallbox verbinden'),
                ),
              ],
              if (monitor.busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      );
    },
  );
}

String? _chargerStatus(num? code) => switch (code) {
  0 => 'Bereit',
  1 => 'Fahrzeug verbunden',
  2 || 6 || 10 => 'Wartet auf Ladestart',
  3 || 11 => 'Ladevorgang aktiv',
  4 => 'Ladevorgang beendet',
  5 || 9 => 'Wallbox meldet eine Störung',
  7 => 'Wallbox wird aktualisiert',
  8 => 'Ladevorgang startet',
  _ => null,
};
