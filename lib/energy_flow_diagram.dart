import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'ui_text.dart';

import 'energy_reading.dart';
import 'energy_palette.dart';
import 'energy_series.dart';

const _muted = Color(0xffb7cbc4);

class EnergyFlowDiagram extends StatefulWidget {
  const EnergyFlowDiagram({
    super.key,
    required this.reading,
    required this.live,
    this.onSeries,
    this.siteStyle = false,
    this.wallbox,
  });

  final EnergyReading? reading;
  final bool live;
  final bool siteStyle;
  final ValueChanged<EnergySeries>? onSeries;
  final Widget? wallbox;

  @override
  State<EnergyFlowDiagram> createState() => _EnergyFlowDiagramState();
}

class _EnergyFlowDiagramState extends State<EnergyFlowDiagram>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  bool? _towardCenter(double? watts, {required bool positiveTowardCenter}) {
    if (watts == null || watts.round() == 0) return null;
    return (watts > 0) == positiveTowardCenter;
  }

  void _updateMotion() {
    final reading = widget.reading;
    final hasFlow = [
      reading?.solarWatts,
      reading?.gridWatts,
      reading?.homeWatts,
      reading?.batteryWatts,
    ].any((watts) => watts != null && watts.round() != 0);
    final animate =
        widget.live && hasFlow && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_motion.isAnimating) _motion.repeat();
    if (!animate && _motion.isAnimating) _motion.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateMotion();
  }

  @override
  void didUpdateWidget(EnergyFlowDiagram oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateMotion();
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reading = widget.reading;
    final colors = Theme.of(context).colorScheme;
    final lightSite =
        widget.siteStyle && Theme.of(context).brightness == Brightness.light;
    final solarColor = lightSite
        ? EnergyAccent.solar.light
        : EnergyAccent.solar.dark;
    final gridColor = lightSite
        ? EnergyAccent.grid.light
        : EnergyAccent.grid.dark;
    final homeColor = lightSite
        ? EnergyAccent.home.light
        : EnergyAccent.home.dark;
    final batteryColor = lightSite
        ? EnergyAccent.battery.light
        : EnergyAccent.battery.dark;
    final solar = reading?.solarWatts;
    final grid = reading?.gridWatts;
    final home = reading?.homeWatts;
    final battery = reading?.batteryWatts;
    final charge = reading?.batteryCharge;
    final noBattery = reading?.batteryCount == 0;
    final gridStatus = switch (grid?.round()) {
      null => null,
      0 => 'Kein Austausch',
      > 0 => 'Bezug',
      _ => 'Einspeisung',
    };
    final batteryStatus = switch (battery?.round()) {
      null => noBattery ? 'Kein Speicher' : null,
      0 => charge != null && (charge * 100).round() == 100 ? 'Voll' : 'Ruht',
      > 0 => 'Entlädt · ${_power(context, battery)}',
      _ => 'Lädt · ${_power(context, battery)}',
    };

    final nodes = [
      _NodeData(
        EnergySeries.solar,
        _power(context, solar),
        Icons.wb_sunny_outlined,
        solarColor,
      ),
      _NodeData(
        EnergySeries.grid,
        _power(context, grid),
        Icons.electrical_services_outlined,
        gridColor,
        detail: gridStatus,
      ),
      _NodeData(
        EnergySeries.home,
        _power(context, home),
        Icons.home_outlined,
        homeColor,
        detail: home == null
            ? null
            : (home.round() < 0
                  ? 'Nettoüberschuss'
                  : (reading?.details.containsKey('siteInverterWatts') ?? false)
                  ? 'Verbrauch'
                  : 'Nettoverbrauch'),
      ),
      _NodeData(
        EnergySeries.charge,
        charge == null ? '—' : '${context.number(charge * 100)} %',
        battery != null && battery.round() < 0
            ? Icons.battery_charging_full
            : Icons.battery_std_outlined,
        batteryColor,
        detail: batteryStatus,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        color: lightSite ? colors.surfaceContainerLow : null,
        border: lightSite ? Border.all(color: colors.outlineVariant) : null,
        gradient: lightSite
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff19382f), Color(0xff0d221f)],
              ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final useDetailRows = width < 270 || scale > 1.3;
              final tileWidth = width * .31;
              final tileHeight = useDetailRows ? 46.0 : 114 * scale;
              final radius = math.min(
                useDetailRows ? 25.0 : 32.0,
                width * .105,
              );
              final gap = widget.siteStyle ? 23.0 : 26.0;
              final height = tileHeight * 3 + gap * 2;
              final center = Offset(width / 2, height / 2);
              final nodeCenters = [
                Offset(center.dx, tileHeight / 2),
                Offset(tileWidth / 2, center.dy),
                Offset(width - tileWidth / 2, center.dy),
                Offset(center.dx, height - tileHeight / 2),
              ];
              final links = [
                _FlowLink(
                  Offset(center.dx, tileHeight),
                  center - Offset(0, radius),
                  _towardCenter(solar, positiveTowardCenter: true),
                  solarColor,
                  solar?.abs() ?? 0,
                ),
                _FlowLink(
                  Offset(tileWidth, center.dy),
                  center - Offset(radius, 0),
                  _towardCenter(grid, positiveTowardCenter: true),
                  gridColor,
                  grid?.abs() ?? 0,
                ),
                _FlowLink(
                  Offset(width - tileWidth, center.dy),
                  center + Offset(radius, 0),
                  _towardCenter(home, positiveTowardCenter: false),
                  homeColor,
                  home?.abs() ?? 0,
                ),
                _FlowLink(
                  Offset(center.dx, height - tileHeight),
                  center + Offset(0, radius),
                  _towardCenter(battery, positiveTowardCenter: true),
                  batteryColor,
                  battery?.abs() ?? 0,
                ),
              ];

              final diagram = SizedBox(
                height: height,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          key: const ValueKey('energy-flow-painter'),
                          painter: _FlowPainter(
                            links,
                            _motion,
                            _motion.isAnimating,
                            live: widget.live,
                            lightSite: lightSite,
                          ),
                        ),
                      ),
                    ),
                    for (var index = 0; index < nodes.length; index++)
                      Positioned(
                        left: nodeCenters[index].dx - tileWidth / 2,
                        top: nodeCenters[index].dy - tileHeight / 2,
                        width: tileWidth,
                        height: tileHeight,
                        child: _EnergyNode(
                          key: index == 0 && !useDetailRows
                              ? const ValueKey('solar-energy')
                              : null,
                          data: nodes[index],
                          lightSite: lightSite,
                          iconsOnly: useDetailRows,
                          onTap: _nodeAction(nodes[index]),
                        ),
                      ),
                    Positioned(
                      left: center.dx - radius,
                      top: center.dy - radius,
                      width: radius * 2,
                      height: radius * 2,
                      child: widget.siteStyle
                          ? DecoratedBox(
                              decoration: BoxDecoration(
                                color: lightSite
                                    ? colors.primaryContainer
                                    : const Color(0xff254c40),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.hub_outlined,
                                color: lightSite
                                    ? colors.onPrimaryContainer
                                    : Colors.white,
                              ),
                            )
                          : const DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color(0xff254c40),
                                shape: BoxShape.circle,
                                border: Border.fromBorderSide(
                                  BorderSide(color: Color(0xff4b816b)),
                                ),
                              ),
                              child: Center(
                                child: Padding(
                                  padding: EdgeInsets.all(9),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: AppText(
                                      'PV',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              );
              if (!useDetailRows) return diagram;
              return Column(
                children: [
                  diagram,
                  const SizedBox(height: 8),
                  for (final node in nodes)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: _EnergyNode(
                        key: node.series == EnergySeries.solar
                            ? const ValueKey('solar-energy')
                            : null,
                        data: node,
                        lightSite: lightSite,
                        asRow: true,
                        onTap: _nodeAction(node),
                      ),
                    ),
                ],
              );
            },
          ),
          if (widget.wallbox case final wallbox?) ...[
            const SizedBox(height: 12),
            wallbox,
          ],
        ],
      ),
    );
  }

  VoidCallback? _nodeAction(_NodeData node) {
    final select = widget.onSeries;
    return select == null ? null : () => select(node.series);
  }
}

String _power(BuildContext context, double? watts) {
  if (watts == null) return '—';
  final magnitude = watts.abs();
  return magnitude.round() >= 1000
      ? '${context.number(magnitude / 1000, decimals: 2)} kW'
      : '${context.number(magnitude)} W';
}

class _NodeData {
  const _NodeData(
    this.series,
    this.value,
    this.icon,
    this.accent, {
    this.detail,
  });

  final EnergySeries series;
  String get title => series == EnergySeries.charge ? 'Batterie' : series.label;
  final String value;
  final IconData icon;
  final Color accent;
  final String? detail;
}

class _EnergyNode extends StatelessWidget {
  const _EnergyNode({
    super.key,
    required this.data,
    this.iconsOnly = false,
    this.asRow = false,
    this.lightSite = false,
    this.onTap,
  });

  final _NodeData data;
  final bool iconsOnly;
  final bool asRow;
  final bool lightSite;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final icon = Icon(data.icon, size: 19, color: data.accent);
    final labels = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: asRow
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        AppText(
          data.title,
          textAlign: asRow ? TextAlign.start : TextAlign.center,
          style: TextStyle(
            color: lightSite ? colors.onSurfaceVariant : _muted,
            fontSize: 11,
            height: 1.15,
          ),
        ),
        AppText(
          data.value,
          textAlign: asRow ? TextAlign.start : TextAlign.center,
          semanticsLabel: data.value == '—' ? 'Nicht verfügbar' : null,
          style: TextStyle(
            color: data.accent,
            fontWeight: FontWeight.w700,
            fontSize: 15,
            height: 1.15,
          ),
        ),
        if (data.detail != null)
          AppText(
            data.detail!,
            textAlign: asRow ? TextAlign.start : TextAlign.center,
            style: TextStyle(color: data.accent, fontSize: 10, height: 1.15),
          ),
      ],
    );
    final tile = Container(
      decoration: BoxDecoration(
        color: lightSite
            ? Color.alphaBlend(
                data.accent.withValues(alpha: .06),
                colors.surface,
              )
            : const Color(0xff1d3a33),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: data.accent.withValues(alpha: .32)),
      ),
      padding: EdgeInsets.symmetric(horizontal: asRow ? 12 : 5, vertical: 6),
      child: iconsOnly
          ? Center(child: icon)
          : asRow
          ? Row(
              children: [
                icon,
                const SizedBox(width: 14),
                Expanded(child: labels),
              ],
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [icon, const SizedBox(height: 4), labels],
            ),
    );
    return onTap == null
        ? tile
        : Semantics(
            button: true,
            label: iconsOnly ? context.tr(data.title) : null,
            child: GestureDetector(onTap: onTap, child: tile),
          );
  }
}

class _FlowLink {
  const _FlowLink(
    this.outside,
    this.inside,
    this.towardCenter,
    this.color,
    this.watts,
  );

  final Offset outside;
  final Offset inside;
  final bool? towardCenter;
  final Color color;
  final double watts;
}

class _FlowPainter extends CustomPainter {
  _FlowPainter(
    this.links,
    this.motion,
    this.animate, {
    required this.live,
    required this.lightSite,
  }) : super(repaint: motion);

  final List<_FlowLink> links;
  final AnimationController motion;
  final bool animate;
  final bool live;
  final bool lightSite;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = lightSite ? const Color(0xffe1e9e4) : const Color(0xff29473f);
    for (double y = 12; y < size.height; y += 14) {
      for (double x = 7; x < size.width; x += 14) {
        canvas.drawCircle(Offset(x, y), .65, grid);
      }
    }

    for (final link in links) {
      final towardCenter = link.towardCenter;
      final start = towardCenter == false ? link.inside : link.outside;
      final end = towardCenter == false ? link.outside : link.inside;
      final vector = end - start;
      if (vector.distance < 1) continue;
      final unit = vector / vector.distance;
      final line = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2
        ..color = towardCenter == null
            ? (lightSite ? const Color(0xff9caea6) : const Color(0xff55736a))
            : link.color.withValues(alpha: live ? .60 : .35);
      for (double offset = 2; offset < vector.distance - 2; offset += 9) {
        canvas.drawLine(
          start + unit * offset,
          start + unit * math.min(offset + 4, vector.distance - 2),
          line,
        );
      }
      if (towardCenter == null) continue;

      final midpoint = start + vector * .5;
      final normal = Offset(-unit.dy, unit.dx);
      final arrowSize = math.min(6.0, vector.distance / 3);
      final tip = midpoint + unit * arrowSize;
      final tail = midpoint - unit * (arrowSize * .65);
      final arrow = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.4
        ..color = link.color.withValues(alpha: live ? 1 : .65);
      canvas.drawLine(tail + normal * (arrowSize * .7), tip, arrow);
      canvas.drawLine(tail - normal * (arrowSize * .7), tip, arrow);
      if (animate) {
        // Spacing keeps two or three pulses on each link. Elapsed time keeps
        // their speed independent of link length and spacing.
        final length = vector.distance;
        final spacing = math.min(length / 2, math.max(22.0, length / 2.8));
        final elapsed = motion.lastElapsedDuration ?? Duration.zero;
        final travel =
            elapsed.inMicroseconds * 34.1 / Duration.microsecondsPerSecond;
        final phase = travel % spacing;
        final intensity = (link.watts / 4000).clamp(0, 1);
        for (var distance = phase; distance < length; distance += spacing) {
          final edge = math.min(distance, length - distance);
          final fade = (edge / 5).clamp(0.0, 1.0);
          final dot = start + unit * distance;
          canvas.drawCircle(
            dot,
            4.5,
            Paint()..color = link.color.withValues(alpha: .24 * fade),
          );
          canvas.drawCircle(
            dot,
            2.2 + intensity * .7,
            Paint()
              ..color = link.color.withValues(
                alpha: (.75 + intensity * .25) * fade,
              ),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_FlowPainter oldDelegate) => true;
}
