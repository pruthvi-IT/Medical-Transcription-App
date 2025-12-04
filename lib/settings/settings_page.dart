import 'package:flutter/material.dart';
import '../controllers/settings_controller.dart';
import '../localization/app_localizations.dart';
import 'package:flutter/services.dart';

class SettingsPage extends StatelessWidget {
  final SettingsController controller;
  const SettingsPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('settingsTitle'))),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.t('themeLabel')),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l.t('system')),
                  selected: controller.themeMode == ThemeMode.system,
                  onSelected: (_) => controller.setThemeMode(ThemeMode.system),
                ),
                ChoiceChip(
                  label: Text(l.t('light')),
                  selected: controller.themeMode == ThemeMode.light,
                  onSelected: (_) => controller.setThemeMode(ThemeMode.light),
                ),
                ChoiceChip(
                  label: Text(l.t('dark')),
                  selected: controller.themeMode == ThemeMode.dark,
                  onSelected: (_) => controller.setThemeMode(ThemeMode.dark),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(l.t('languageLabel')),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l.t('english')),
                  selected: controller.locale.languageCode == 'en',
                  onSelected: (_) => controller.setLocale(const Locale('en')),
                ),
                ChoiceChip(
                  label: Text(l.t('hindi')),
                  selected: controller.locale.languageCode == 'hi',
                  onSelected: (_) => controller.setLocale(const Locale('hi')),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(l.t('micGain')),
            Slider(
              value: controller.micGain,
              min: 0.0,
              max: 1.0,
              divisions: 10,
              label: controller.micGain.toStringAsFixed(1),
              onChanged: (v) async {
                await controller.setMicGain(v);
                final MethodChannel ch = const MethodChannel('audio_gain');
                try {
                  await ch.invokeMethod('setInputGain', {
                    'gain': controller.micGain,
                  });
                } catch (_) {}
              },
            ),
          ],
        ),
      ),
    );
  }
}
