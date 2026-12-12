import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLang { ko, en, ja, zhHans, zhHant, es, pt, id, th, vi }

class LanguageManager {
  static const _key = 'app_language';
  static final current = ValueNotifier<AppLang>(AppLang.ko);

  static AppLang forLocale(Locale locale) {
    final code = locale.languageCode.toLowerCase();
    if (code == 'zh') {
      // Explicit script wins even if the phone's region uses the other one.
      switch (locale.scriptCode?.toLowerCase()) {
        case 'hant':
          return AppLang.zhHant;
        case 'hans':
          return AppLang.zhHans;
      }
      const traditional = {'TW', 'HK', 'MO'};
      return traditional.contains(locale.countryCode?.toUpperCase())
          ? AppLang.zhHant
          : AppLang.zhHans;
    }
    if (code == 'in') return AppLang.id;
    return AppLang.values.asNameMap()[code] ?? AppLang.en;
  }

  static Future<void> init({Locale? deviceLocale}) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = AppLang.values.asNameMap()[prefs.getString(_key)];
    // Leave automatic choices unsaved so a new device locale wins next launch.
    current.value = saved ??
        (deviceLocale == null ? AppLang.ko : forLocale(deviceLocale));
  }

  static Future<void> set(AppLang lang) async {
    current.value = lang;
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_key, lang.name)) {
      throw StateError('Could not save the app language.');
    }
  }
}
