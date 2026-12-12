import 'dart:convert';

import 'package:flutter/services.dart';
import '../language_manager.dart';

export '../language_manager.dart' show AppLang;

extension LanguageName on AppLang {
  String get label => switch (this) {
    AppLang.ko => '한국어',
    AppLang.en => 'English',
    AppLang.ja => '日本語',
    AppLang.zhHans => '简体中文',
    AppLang.zhHant => '繁體中文',
    AppLang.es => 'Español',
    AppLang.pt => 'Português',
    AppLang.id => 'Bahasa Indonesia',
    AppLang.th => 'ไทย',
    AppLang.vi => 'Tiếng Việt',
  };
}

/// UI, canvas labels and the five instructions share one bundled language pack.
class CircusStrings {
  const CircusStrings._(this.language, this._data);
  final AppLang language;
  final Map<String, dynamic> _data;

  static Future<CircusStrings> load(AppLang language) async {
    final data = await rootBundle.loadString(
      'assets/intro/strings_${language.name}.json',
    );
    return CircusStrings._(language, jsonDecode(data) as Map<String, dynamic>);
  }

  String operator [](String key) => _data[key] as String;
  List<dynamic> get steps => _data['steps'] as List<dynamic>;

  String forPole(String key, int index) =>
      this[key].replaceAll('{pole}', (index + 1).toString());

  String result(int score, int seconds) => this['result']
      .replaceAll('{score}', score.toString())
      .replaceAll('{seconds}', seconds.toString());
}
