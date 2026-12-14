import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'home_button.dart';
import 'inverter_discovery.dart';
import 'ui_text.dart';
import 'wallbox_monitor.dart';

class WallboxPage extends StatefulWidget {
  const WallboxPage({
    super.key,
    required this.monitor,
    this.discover = discoverWallboxes,
    this.viaEmma = false,
  });
  final WallboxMonitor monitor;
  final WallboxDiscovery discover;
  final bool viaEmma;
  @override
  State<WallboxPage> createState() => _WallboxPageState();
}

class _WallboxPageState extends State<WallboxPage> {
  final _form = GlobalKey<FormState>();
  StreamSubscription<DiscoveredWallbox>? _search;
  final _found = <DiscoveredWallbox>{};
  String? _searchMessage;
  late final _address = TextEditingController(
    text: widget.monitor.connection?.address ?? '',
  );
  late final _port = TextEditingController(
    text: '${widget.monitor.connection?.port ?? 502}',
  );
  late final _unit = TextEditingController(
    text: '${widget.monitor.connection?.unitId ?? 0}',
  );
  Future<void> _connect() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await _select(
      WallboxConnection(
        address: _address.text.trim(),
        port: int.parse(_port.text),
        unitId: int.parse(_unit.text),
      ),
    );
  }

  Future<void> _select(WallboxConnection connection) async {
    await _cancelSearch();
    if (!mounted) return;
    final connected = await widget.monitor.connect(connection);
    if (connected && mounted) Navigator.of(context).pop();
  }

  Future<void> _cancelSearch() async {
    final search = _search;
    if (search == null) return;
    setState(() => _search = null);
    await search.cancel();
  }

  void _startSearch() {
    setState(() {
      _found.clear();
      _searchMessage = null;
      _search = widget
          .discover(() => !mounted || _search == null)
          .listen(
            (charger) {
              if (mounted) setState(() => _found.add(charger));
            },
            onError: (Object error) {
              if (!mounted) return;
              setState(() {
                _search = null;
                _searchMessage = error is FormatException
                    ? error.message
                    : 'Die Suche im Heimnetz war nicht möglich.';
              });
            },
            onDone: () {
              if (!mounted) return;
              setState(() {
                _search = null;
                if (_found.isEmpty) _searchMessage = 'Keine Wallbox gefunden.';
              });
            },
            cancelOnError: true,
          );
    });
  }

  @override
  void dispose() {
    unawaited(_search?.cancel());
    _address.dispose();
    _port.dispose();
    _unit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const HomeButton(),
      title: const AppText('Wallbox verbinden'),
    ),
    body: ListenableBuilder(
      listenable: widget.monitor,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.ev_station_outlined,
                size: 52,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 20),
              AppText(
                'Huawei SCharger',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              AppText(
                widget.viaEmma
                    ? 'Über Huawei EMMA verbunden'
                    : 'Für eine direkte Verbindung muss Modbus TCP an der Wallbox freigegeben sein.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: widget.monitor.busy
                    ? null
                    : (_search == null ? _startSearch : _cancelSearch),
                icon: Icon(_search == null ? Icons.search : Icons.close),
                label: AppText(
                  _search == null ? 'Wallbox suchen' : 'Suche abbrechen',
                ),
              ),
              if (_search != null) const LinearProgressIndicator(),
              for (final charger in _found)
                ListTile(
                  leading: const Icon(Icons.ev_station_outlined),
                  title: const AppText('Mögliche Modbus-Wallbox'),
                  subtitle: Text(charger.address),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: widget.monitor.busy
                      ? null
                      : () => _select(
                          WallboxConnection(
                            address: charger.address,
                            unitId: charger.unitId,
                          ),
                        ),
                ),
              if (_searchMessage case final message?) AppText(message),
              const SizedBox(height: 24),
              TextFormField(
                controller: _address,
                enabled: !widget.monitor.busy,
                decoration: InputDecoration(
                  labelText: context.tr('IP-Adresse'),
                  hintText: '192.168.1.25',
                ),
                keyboardType: TextInputType.url,
                autocorrect: false,
                validator: (v) => isLocalAddress(v?.trim() ?? '')
                    ? null
                    : context.tr('Bitte eine IP-Adresse im Heimnetz eingeben.'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _port,
                enabled: !widget.monitor.busy,
                decoration: InputDecoration(labelText: context.tr('Port')),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n != null && n > 0 && n <= 65535
                      ? null
                      : context.tr('Port: 1–65535');
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _unit,
                enabled: !widget.monitor.busy,
                decoration: InputDecoration(
                  labelText: context.tr('Modbus-Geräteadresse'),
                ),
                keyboardType: TextInputType.number,
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  return n != null && n >= 0 && (n <= 247 || n == 255)
                      ? null
                      : context.tr('Geräteadresse: 0–247 oder 255');
                },
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: widget.monitor.busy ? null : _connect,
                icon: const Icon(Icons.link),
                label: const AppText('Verbinden und speichern'),
              ),
              if (widget.monitor.busy) const LinearProgressIndicator(),
              if (widget.monitor.error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: AppText(error),
                ),
              if (widget.monitor.connection != null)
                TextButton(
                  onPressed: widget.monitor.busy
                      ? null
                      : () async {
                          try {
                            await widget.monitor.disconnect();
                            if (context.mounted) Navigator.of(context).pop();
                          } on Exception {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: AppText(
                                    'Wallbox konnte nicht entfernt werden.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  child: const AppText('Wallbox trennen'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
