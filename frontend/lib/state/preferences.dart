import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Language of the assistant's answers (the query is the same in every language).
enum AnswerLanguage {
  english('en', 'English'),
  urdu('ur', 'اردو (Urdu)'),
  romanUrdu('roman_ur', 'Roman Urdu');

  final String value;
  final String label;

  const AnswerLanguage(this.value, this.label);

  static AnswerLanguage fromValue(String? value) =>
      values.firstWhere((l) => l.value == value, orElse: () => AnswerLanguage.english);
}

/// Device-level preferences: theme, language, and whether onboarding was seen.
class Preferences {
  Preferences._();
  static final Preferences instance = Preferences._();

  final themeMode = ValueNotifier(ThemeMode.light);

  /// Let the AI write insights from a statistical summary of results (never raw rows).
  /// On by default so answers start with a real summary; users can turn it off in Settings.
  final aiInsights = ValueNotifier(true);
  final language = ValueNotifier(AnswerLanguage.english);

  /// Show the generated SQL/MongoDB query under each answer (off by default).
  final showQuery = ValueNotifier(false);
  bool onboardingDone = false;

  final _storage = const FlutterSecureStorage();

  Future<void> load() async {
    try {
      final values = await _storage.readAll();
      themeMode.value = ThemeMode.values.firstWhere(
        (m) => m.name == values['theme_mode'],
        orElse: () => ThemeMode.light,
      );
      aiInsights.value = values['ai_insights'] != 'false'; // an explicit "off" is kept
      language.value = AnswerLanguage.fromValue(values['language']);
      showQuery.value = values['show_query'] == 'true';
      onboardingDone = values['onboarding_done'] == 'true';
    } catch (_) {
      // Preference storage is optional; defaults are used.
    }
  }

  Future<void> setThemeMode(ThemeMode mode) => _save('theme_mode', mode.name, () => themeMode.value = mode);

  Future<void> setAiInsights(bool value) => _save('ai_insights', '$value', () => aiInsights.value = value);

  Future<void> setLanguage(AnswerLanguage value) => _save('language', value.value, () => language.value = value);

  Future<void> setShowQuery(bool value) => _save('show_query', '$value', () => showQuery.value = value);

  Future<void> completeOnboarding() => _save('onboarding_done', 'true', () => onboardingDone = true);

  Future<void> _save(String key, String value, VoidCallback apply) async {
    apply();
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }
}