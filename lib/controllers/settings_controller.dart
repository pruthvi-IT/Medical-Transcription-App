import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

class SettingsController extends ChangeNotifier {
  static const String _boxName = 'app_settings';
  static const String _themeKey = 'theme_mode';
  static const String _localeKey = 'locale_code';
  static const String _micGainKey = 'mic_gain';
  static const String _apiTokenKey = 'api_token';

  ThemeMode _themeMode = ThemeMode.system;
  Locale _locale = const Locale('en');
  double _micGain = 0.5;
  String _apiToken = 'testtoken';

  ThemeMode get themeMode => _themeMode;
  Locale get locale => _locale;
  String get apiToken => _apiToken;

  Future<void> init() async {
    if (!Hive.isBoxOpen(_boxName)) {
      await Hive.openBox(_boxName);
    }
    final box = Hive.box(_boxName);
    final themeString = box.get(_themeKey) as String?;
    final localeString = box.get(_localeKey) as String?;
    final micGainValue = box.get(_micGainKey) as double?;
    final tokenString = box.get(_apiTokenKey) as String?;

    if (themeString != null) {
      _themeMode = _parseTheme(themeString);
    }
    if (localeString != null) {
      _locale = Locale(localeString);
    }
    _micGain = micGainValue ?? 0.5;
    _apiToken = tokenString ?? '';
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    final box = Hive.box(_boxName);
    await box.put(_themeKey, _themeToString(mode));
    notifyListeners();
  }

  Future<void> setLocale(Locale locale) async {
    _locale = locale;
    final box = Hive.box(_boxName);
    await box.put(_localeKey, locale.languageCode);
    notifyListeners();
  }

  double get micGain => _micGain;
  Future<void> setMicGain(double gain) async {
    _micGain = gain.clamp(0.0, 1.0);
    final box = Hive.box(_boxName);
    await box.put(_micGainKey, _micGain);
    notifyListeners();
  }

  Future<void> setApiToken(String token) async {
    _apiToken = token;
    final box = Hive.box(_boxName);
    await box.put(_apiTokenKey, _apiToken);
    notifyListeners();
  }

  String _themeToString(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }

  ThemeMode _parseTheme(String s) {
    switch (s) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.system;
    }
  }
}
