import 'package:flutter/widgets.dart';

class AppLocalizations {
  final Locale locale;
  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations)!;

  static const Map<String, Map<String, String>> _localizedValues = {
    'en': {
      'settingsTitle': 'Settings',
      'themeLabel': 'Theme',
      'languageLabel': 'Language',
      'system': 'System',
      'light': 'Light',
      'dark': 'Dark',
      'english': 'English',
      'hindi': 'Hindi',
      'homeTitle': 'Ai Scribe Copilot',
      'openSettings': 'Open Settings',
      'micGain': 'Mic Gain',
    },
    'hi': {
      'settingsTitle': 'सेटिंग्स',
      'themeLabel': 'थीम',
      'languageLabel': 'भाषा',
      'system': 'सिस्टम',
      'light': 'हल्का',
      'dark': 'गहरा',
      'english': 'अंग्रेज़ी',
      'hindi': 'हिंदी',
      'homeTitle': 'एआई स्क्राइब कोपायलट',
      'openSettings': 'सेटिंग्स खोलें',
      'micGain': 'माइक गेन',
      'Patients': 'पациंट्स',
      'patientDetails': 'पाциंट विवरण',
      'Delete Patient': 'पाциंट हटाएं',
      'confirm Delete': 'क्या आप निश्चय हैं कि इस पाциंट को हटाना चाहते हैं?',
      'yes': 'हाँ',
      'no': 'नहीं',
      'patientDeleted': 'पाциंट हटा दिया गया',
      'deleteSuccess': 'पाциंट हटा दिया गया',
      'new Patient': 'नया पाциंट',
      'start Recording': 'प्रसार शुरू करें',
    },
  };

  String t(String key) {
    final values =
        _localizedValues[locale.languageCode] ?? _localizedValues['en']!;
    return values[key] ?? key;
  }
}

class AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const AppLocalizationsDelegate();
  @override
  bool isSupported(Locale locale) => ['en', 'hi'].contains(locale.languageCode);
  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);
  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) =>
      false;
}
