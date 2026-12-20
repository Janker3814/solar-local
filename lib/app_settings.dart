import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'background_sampling.dart';

class AppSettings extends ChangeNotifier {
  static const intervals = [15, 30, 60, 120];
  int _interval = 30;
  bool _backgroundSampling = true;
  ThemeMode _theme = ThemeMode.system;
  Locale _locale = const Locale('de');

  int get interval => _interval;
  bool get backgroundSampling => _backgroundSampling;
  ThemeMode get theme => _theme;
  Locale get locale => _locale;

  Map<String, Object?> toJson() => {
    'interval': _interval,
    'theme': _theme.name,
    'language': _locale.languageCode,
  };

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    _backgroundSampling = prefs.getBool(backgroundSamplingPreference) ?? true;
    _apply({
      'interval': prefs.getInt('interval'),
      'theme': prefs.getString('appearance'),
      'language': prefs.getString('language'),
    });
  }

  Future<void> setBackgroundSampling(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(backgroundSamplingPreference, enabled)) return;
    _backgroundSampling = enabled;
    notifyListeners();
    await scheduleBackgroundSampling(enabled);
  }

  void _apply(Map<String, Object?> values) {
    final interval = values['interval'];
    if (interval is int && intervals.contains(interval)) _interval = interval;
    final theme = ThemeMode.values
        .where((value) => value.name == values['theme'])
        .firstOrNull;
    if (theme != null) _theme = theme;
    final language = values['language'];
    if (language == 'de' || language == 'en') {
      _locale = Locale(language as String);
    }
    notifyListeners();
  }

  Future<void> update(Map<String, Object?> values) async {
    _apply(values);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('interval', _interval);
    await prefs.setString('appearance', _theme.name);
    await prefs.setString('language', _locale.languageCode);
  }
}
