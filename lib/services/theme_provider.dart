import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds the active [ThemeMode] (light or dark) and persists it locally.
class ThemeProvider extends ChangeNotifier {
  static const _prefKey = 'pinjemin_dark_mode';

  ThemeMode _mode = ThemeMode.light;

  ThemeMode get mode => _mode;

  bool get isDark => _mode == ThemeMode.dark;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedDark = prefs.getBool(_prefKey);
      if (savedDark != null) {
        final next = savedDark ? ThemeMode.dark : ThemeMode.light;
        if (next != _mode) {
          _mode = next;
          notifyListeners();
        }
      }
    } catch (_) {
      // Keep default light theme when preferences are unavailable.
    }
  }

  Future<void> setDark(bool dark) async {
    final next = dark ? ThemeMode.dark : ThemeMode.light;
    if (next == _mode) return;
    _mode = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, dark);
    } catch (_) {
      // Preference persistence is best-effort.
    }
  }

  Future<void> toggle() => setDark(!isDark);
}
