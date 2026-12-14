import 'package:material_ui/material_ui.dart';

import 'ui_text.dart';

const _steps = [
  (
    icon: Icons.settings_ethernet,
    title: 'Modbus in FusionSolar aktivieren',
    detail:
        'Öffnen Sie als Installateur die Anlage und wählen Sie am SmartAssistant (EMMA) „Konfiguration → Modbus TCP“. Aktivieren Sie die Verbindung. Tragen Sie für den Zugriff von diesem Handy dessen WLAN-IP als Client-IP ein. Die App verwendet lokales Modbus TCP ohne TLS.',
    hint: 'FusionSolar → EMMA → Modbus TCP',
  ),
  (
    icon: Icons.router_outlined,
    title: 'Adresse des EMMA finden',
    detail:
        'Öffnen Sie die Geräteliste Ihres Routers und suchen Sie nach EMMA, SmartAssistant oder HEMS. Verwenden Sie die private IP-Adresse aus dieser Liste und verbinden Sie das Handy mit demselben Heimnetz.',
    hint: 'EMMA-IP und Port 502',
  ),
  (
    icon: Icons.solar_power_outlined,
    title: 'Geräteadresse des Wechselrichters prüfen',
    detail:
        'Wählen Sie in FusionSolar den gewünschten SUN2000 unter dem EMMA aus. Lesen Sie in seiner Konfiguration die Modbus-ID ab. Bei mehreren Wechselrichtern wählen Sie für Batteriewerte den Wechselrichter mit Speicher.',
    hint: 'SUN2000 → Konfiguration → Modbus-ID',
  ),
  (
    icon: Icons.sensors,
    title: 'Verbindung in der App testen',
    detail:
        'Wählen Sie in der App „Huawei SUN2000“. Geben Sie die IP des EMMA, Port 502 und die Modbus-ID des Wechselrichters ein. Tippen Sie auf „Verbinden und speichern“. Bei einem abgelehnten Port prüfen Sie die EMMA-Firmware und gegebenenfalls den kabelgebundenen Anschluss zum Router.',
    hint: 'Huawei SUN2000 → Verbinden und speichern',
  ),
];

class HuaweiSetupGuide extends StatefulWidget {
  const HuaweiSetupGuide({super.key});

  @override
  State<HuaweiSetupGuide> createState() => _HuaweiSetupGuideState();
}

class _HuaweiSetupGuideState extends State<HuaweiSetupGuide> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final step = _steps[_step];
    final last = _step == _steps.length - 1;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    return Scaffold(
      appBar: AppBar(title: const AppText('Huawei einrichten')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${context.tr('Schritt')} ${_step + 1} / ${_steps.length}',
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: (_step + 1) / _steps.length,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: duration,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: animation.drive(
                          Tween(begin: const Offset(.05, 0), end: Offset.zero),
                        ),
                        child: child,
                      ),
                    ),
                    child: SingleChildScrollView(
                      key: ValueKey(_step),
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  step.icon,
                                  size: 52,
                                  color: colors.onPrimaryContainer,
                                ),
                                const SizedBox(height: 12),
                                AppText(
                                  step.hint,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: colors.onPrimaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          AppText(
                            step.title,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          AppText(
                            step.detail,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (_step > 0)
                        TextButton(
                          onPressed: () => setState(() => _step--),
                          child: const AppText('Zurück'),
                        ),
                      const Spacer(),
                      Flexible(
                        flex: 3,
                        child: FilledButton(
                          onPressed: () {
                            if (last) {
                              Navigator.of(context).pop();
                            } else {
                              setState(() => _step++);
                            }
                          },
                          child: AppText(last ? 'Fertig' : 'Weiter'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
