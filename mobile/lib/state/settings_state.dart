import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';

/// Holds the UI language ('en' or 'te') and persists it on the device.
class SettingsState extends ChangeNotifier {
  String _lang = 'en';
  String get lang => _lang;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('lang');
      if (saved == 'en' || saved == 'te') _lang = saved!;
    } catch (_) {
      // Fall back to English if storage is unavailable.
    }
  }

  Future<void> setLanguage(String lang) async {
    if (lang != 'en' && lang != 'te') return;
    _lang = lang;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('lang', lang);
    } catch (_) {}
  }

  String t(String key) => translate(_lang, key);
}
