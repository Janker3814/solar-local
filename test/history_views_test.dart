import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rct_monitor/demo_page.dart';
import 'package:rct_monitor/demo_samples.dart';
import 'package:rct_monitor/energy_archive.dart';
import 'package:rct_monitor/energy_flow_diagram.dart';
import 'package:rct_monitor/energy_reading.dart';
import 'package:rct_monitor/energy_series.dart';
import 'package:rct_monitor/history_page.dart';
import 'package:rct_monitor/live_details.dart';

void main() {
  testWidgets(
    'the stored daily chart shows the full day and inverter details',
    (tester) async {
      // Data stored in the afternoon must not stretch to look like a whole day.
      // Its inverter measurement is still available in the history details.
      final now = DateTime.now();
      final sample = (
        time: DateTime(now.year, now.month, now.day, 15),
        energy: const EnergyReading(
          serial: 'TEST',
          inverterAcWatts: 687,
          solarWatts: 750,
          details: {'inverterTemperature': 28.5},
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          supportedLocales: const [Locale('de')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: HistoryPage(archive: _ExampleArchive(sample), serial: 'TEST'),
        ),
      );
      await tester.pumpAndSettle();
      final details = find.text('Weitere Messwerte');
      await tester.scrollUntilVisible(
        details,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('00:00'), findsOneWidget);
      expect(find.text('24:00'), findsOneWidget);
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(find.text('Leistung am Wechselrichter'), findsOneWidget);
      expect(find.text('687 W'), findsOneWidget);
      expect(find.text('28,5 °C'), findsOneWidget);
    },
  );

  for (final (series, values, positiveLabel) in [
    (EnergySeries.grid, [1500.0, -500.0], '500 W Einspeisung'),
    (EnergySeries.battery, [-1500.0, 500.0], '500 W Entladen'),
  ]) {
    testWidgets(
      '${series.name} changes from red to green at the dashed zero line',
      (tester) async {
        final now = DateTime.now();
        final start = DateTime(now.year, now.month, now.day, 10);
        final samples = [
          for (final (index, value) in values.indexed)
            (
              time: start.add(Duration(minutes: 5 * index)),
              energy: EnergyReading(
                serial: 'TEST',
                inverterAcWatts: 0,
                gridWatts: series == EnergySeries.grid ? value : null,
                batteryWatts: series == EnergySeries.battery ? value : null,
              ),
            ),
        ];
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('de'),
            supportedLocales: const [Locale('de'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: HistoryPage.demo(demoSamples: samples, initialSeries: series),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(positiveLabel), findsOneWidget);

        final curve = find.byKey(const ValueKey('history-curve'));
        final size = tester.getSize(curve);
        final canvas = TestRecordingCanvas();
        tester.widget<CustomPaint>(curve).painter!.paint(canvas, size);
        final lines = [
          for (final call in canvas.invocations)
            if (call.invocation.memberName == #drawLine)
              call.invocation.positionalArguments,
        ];
        final neutral = Theme.of(
          tester.element(curve),
        ).colorScheme.onSurfaceVariant;
        bool hasColor(List<dynamic> line, Color color) =>
            (line[2] as Paint).color.toARGB32() == color.toARGB32();
        final baseline = lines
            .where((line) => hasColor(line, neutral))
            .toList();
        expect(baseline.length, greaterThan(1));
        final zero = (baseline.first[0] as Offset).dy;
        expect(zero, closeTo(53.5, .001));
        expect((baseline.first[1] as Offset).dx, 6);
        expect((baseline[1][0] as Offset).dx, 11);

        final red = lines.singleWhere(
          (line) => hasColor(line, Colors.red.shade800),
        );
        final green = lines.singleWhere(
          (line) => hasColor(line, Colors.green.shade800),
        );
        expect((red[0] as Offset).dy, greaterThan(zero));
        expect((red[1] as Offset).dy, closeTo(zero, .001));
        expect(green[0], red[1]);
        expect((green[1] as Offset).dy, lessThan(zero));
      },
    );
  }

  testWidgets('demo presets show export, import, and evening battery power', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('de'),
        supportedLocales: [Locale('de'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: DemoPage(),
      ),
    );
    EnergyReading current() => tester
        .widget<EnergyFlowDiagram>(find.byType(EnergyFlowDiagram))
        .reading!;
    final menu = find.byType(DropdownButton<DemoScenario>);
    Future<void> choose(String label) async {
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    expect(current().serial, 'RCT-DEMO-mixed');
    await choose('Sonnig ohne Akku');
    expect(current().gridWatts, lessThan(0));
    expect(current().batteryCount, 0);
    await choose('Bewölkt mit Netzbezug');
    expect(current().gridWatts, greaterThan(0));
    expect(current().solarWatts, 510);
    await choose('Abends mit Akku');
    expect(current().solarWatts, 0);
    expect(current().gridWatts, 0);
    expect(current().batteryWatts, 1875);
  });

  testWidgets('details label the daily PV reading and keep measured zero', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('de'),
        supportedLocales: [Locale('de'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: LiveDetails(
            reading: EnergyReading(
              serial: 'TEST',
              inverterAcWatts: 0,
              details: {'solarTodayWh': 0, 'solarInputAWatts': 0},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Weitere Messwerte'));
    await tester.pumpAndSettle();
    expect(find.text('PV-Erzeugung heute'), findsOneWidget);
    expect(find.text('0,00 kWh'), findsOneWidget);

    await tester.tap(find.text('Technische Messwerte'));
    await tester.pumpAndSettle();
    expect(find.text('PV-Eingang A: Leistung'), findsOneWidget);
    expect(find.text('0,0 W'), findsOneWidget);
    expect(find.text('PV-Eingang B: Leistung'), findsNothing);
  });

  testWidgets('history highlights a measured point and follows a held drag', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 10);
    final samples = [
      for (final (minute, watts) in [(0, 100.0), (5, null), (10, 300.0)])
        (
          time: today.add(Duration(minutes: minute)),
          energy: EnergyReading(
            serial: 'TEST',
            inverterAcWatts: 0,
            solarWatts: watts,
          ),
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(home: HistoryPage.demo(demoSamples: samples)),
    );
    await tester.pumpAndSettle();

    final plot = find.byKey(const ValueKey('history-plot'));
    final cursor = find.byKey(const ValueKey('history-cursor'));
    final bounds = tester.getRect(plot);
    expect(find.text('300 W'), findsOneWidget);
    expect(cursor, findsNothing);

    await tester.tapAt(bounds.centerLeft + Offset(bounds.width * .4, 0));
    await tester.pump();
    expect(find.text('100 W'), findsOneWidget);
    expect(cursor, findsOneWidget);
    expect(
      cursor,
      paints
        ..line()
        ..circle(radius: 11)
        ..circle(radius: 7)
        ..circle(radius: 5),
    );

    final transform = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    transform.value = Matrix4.diagonal3Values(1.5, 1.5, 1)
      ..setTranslationRaw(15, -90, 0);
    await tester.pump();
    expect(
      cursor,
      paints
        ..line()
        ..circle(x: 33, radius: 11)
        ..circle(x: 33, radius: 7)
        ..circle(x: 33, radius: 5),
    );
    transform.value = Matrix4.identity();
    await tester.pump();

    final drag = await tester.startGesture(
      bounds.centerLeft + const Offset(20, 0),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveTo(bounds.centerRight - const Offset(20, 0));
    await tester.pump();
    expect(find.text('300 W'), findsOneWidget);
    expect(cursor, findsOneWidget);
    await drag.up();
    await tester.pumpAndSettle();
    expect(find.text('300 W'), findsOneWidget);

    await tester.dragFrom(
      bounds.centerRight - const Offset(20, 0),
      Offset(-bounds.width * .85, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('100 W'), findsOneWidget);
  });

  test('directional series preserve missing values and distinguish zero', () {
    const reading = EnergyReading(
      serial: 'TEST',
      inverterAcWatts: 0,
      gridWatts: -650,
      batteryWatts: 320,
      details: {
        'homeTodayWh': 4000,
        'gridImportTodayWh': 1000,
        'solarTodayWh': 2000,
        'gridExportTodayWh': 2100,
      },
    );
    expect(EnergySeries.gridImport.value(reading), 0);
    expect(EnergySeries.gridExport.value(reading), 650);
    expect(EnergySeries.batteryCharging.value(reading), 0);
    expect(EnergySeries.batteryDischarging.value(reading), 320);
    expect(EnergySeries.charge.value(reading), isNull);
    expect(EnergySeries.temperature.value(reading), isNull);
    expect(EnergySeries.selfSufficiency.value(reading), 75);
    expect(EnergySeries.selfConsumption.value(reading), isNull);
  });

  testWidgets('demo separates PV energy and power and opens battery history', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('de'),
        supportedLocales: [Locale('de'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: DemoPage(),
      ),
    );
    await tester.dragFrom(const Offset(160, 160), const Offset(0, 330));
    await tester.pumpAndSettle();
    expect(find.text('4,91 kW'), findsOneWidget);

    await tester.tap(find.text('Verlauf'));
    await tester.pumpAndSettle();
    expect(find.text('PV-Erzeugung heute'), findsOneWidget);
    expect(find.text('17,92 kWh'), findsOneWidget);
    expect(find.text('PV-Leistung zum Messzeitpunkt'), findsOneWidget);
    expect(find.text('4.910 W'), findsOneWidget);
    final demo = tester.widget<HistoryPage>(find.byType(HistoryPage));
    final samples = demo.demoSamples!;
    expect(samples.last.energy.solarWatts, demo.current!.energy.solarWatts);
    expect(
      samples.any(
        (sample) =>
            sample.energy.solarWatts == 2600 &&
            sample.energy.details['solarTodayWh']! > 0,
      ),
      isTrue,
    );
    expect(find.byType(ChoiceChip), findsNWidgets(4));
    expect(find.text('50,0 Ah'), findsNothing);
    final plot = find.byKey(const ValueKey('history-plot'));
    await tester.scrollUntilVisible(
      plot,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(tester.element(plot), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getRect(plot).centerLeft + const Offset(24, 0));
    await tester.pumpAndSettle();
    expect(find.text('0 W'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('17,92 kWh'),
      -120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('17,92 kWh'), findsOneWidget);
    await tester.tap(find.byTooltip('Startseite'));
    await tester.pumpAndSettle();

    final open = find.text('Batterie');
    await tester.scrollUntilVisible(open, 200);
    await Scrollable.ensureVisible(tester.element(open), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Verlauf'), findsOneWidget);
    expect(find.text('50,0 Ah'), findsOneWidget);
    final series = find.byTooltip('Mehr Werte');
    await tester.ensureVisible(series);
    await tester.tap(series);
    await tester.pumpAndSettle();
    final temperature = find.text('Batterietemperatur').hitTestable();
    await tester.dragUntilVisible(
      temperature,
      find.byType(Scrollable).last,
      const Offset(0, -100),
    );
    await tester.tap(temperature);
    await tester.pumpAndSettle();
    final value = find.text('24,0 °C');
    await tester.scrollUntilVisible(
      value,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(value, findsOneWidget);
    expect(find.text('Messwerte als CSV speichern'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('battery history formats decimal readings in English', (
    tester,
  ) async {
    final sample = (
      time: DateTime.now(),
      energy: const EnergyReading(
        serial: 'TEST',
        inverterAcWatts: 0,
        batteryCharge: .75,
        details: {'batteryTemperature': 23.8},
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: const [Locale('de'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: HistoryPage.demo(
          demoSamples: [sample],
          initialSeries: EnergySeries.charge,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More readings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Battery temperature').last);
    await tester.pumpAndSettle();
    expect(find.text('23.8 °C'), findsOneWidget);
  });
}

class _ExampleArchive extends EnergyArchive {
  _ExampleArchive(this.sample);

  final EnergySample sample;

  @override
  Future<List<String>> devices() async => [sample.energy.serial];

  @override
  Future<EnergySample?> latest(String serial) async => sample;

  @override
  Future<List<EnergySample>> between(
    String serial, {
    DateTime? from,
    DateTime? until,
  }) async => [sample];
}
