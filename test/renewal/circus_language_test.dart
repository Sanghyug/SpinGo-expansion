import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spingo/language_manager.dart' show LanguageManager;
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_strings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final packs = <AppLang, CircusStrings>{};
  late CircusStrings en;

  setUpAll(() async {
    for (final language in AppLang.values) {
      packs[language] = await CircusStrings.load(language);
    }
    en = packs[AppLang.en]!;
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('all ten packs have matching keys, tokens and artwork', () async {
    Future<Map<String, dynamic>> read(String code) async => jsonDecode(
      await rootBundle.loadString('assets/intro/strings_$code.json'),
    ) as Map<String, dynamic>;

    final korean = await read('ko');
    List<String> tokens(String value) => RegExp(r'\{\w+\}')
        .allMatches(value)
        .map((match) => match.group(0)!)
        .toList();

    expect(AppLang.values, hasLength(10));
    expect(AppLang.values.map((lang) => lang.label).toSet(), hasLength(10));
    for (final language in AppLang.values) {
      final data = await read(language.name);
      expect(data.keys, unorderedEquals(korean.keys));
      if (language != AppLang.ko) {
        expect(jsonEncode(data), isNot(matches(RegExp('[가-힣]'))));
      }
      for (final key in korean.keys.where((key) => key != 'steps')) {
        expect(data[key], isNotEmpty);
        expect(tokens(data[key]), unorderedEquals(tokens(korean[key])));
      }
      final pack = await CircusStrings.load(language);
      expect(pack.steps, hasLength(5));
      for (final (index, step) in pack.steps.indexed) {
        expect(step['id'], korean['steps'][index]['id']);
        for (final key in ['title', 'imageLabel', 'body', 'tip']) {
          expect(step[key], isNotEmpty);
        }
        final name = step['art'] ?? step['id'];
        if (name == '05_monkey_plain') expect(step['pressLabel'], isNotEmpty);
        final image = await rootBundle.load('assets/tutorial/$name.png');
        expect(image.lengthInBytes, greaterThan(0));
      }
    }
  });

  test('match the device language, preferring Chinese script over region', () {
    final cases = <Locale, AppLang>{
      const Locale('ko', 'KR'): AppLang.ko,
      const Locale('en', 'GB'): AppLang.en,
      const Locale('ja', 'JP'): AppLang.ja,
      const Locale('zh'): AppLang.zhHans,
      const Locale('zh', 'CN'): AppLang.zhHans,
      const Locale('zh', 'SG'): AppLang.zhHans,
      const Locale('zh', 'TW'): AppLang.zhHant,
      const Locale('zh', 'HK'): AppLang.zhHant,
      const Locale('zh', 'MO'): AppLang.zhHant,
      const Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: 'Hant',
        countryCode: 'CN',
      ): AppLang.zhHant,
      const Locale.fromSubtags(
        languageCode: 'zh',
        scriptCode: 'Hans',
        countryCode: 'HK',
      ): AppLang.zhHans,
      const Locale('es', 'MX'): AppLang.es,
      const Locale('pt', 'BR'): AppLang.pt,
      const Locale('pt', 'PT'): AppLang.pt,
      const Locale('id', 'ID'): AppLang.id,
      const Locale('th', 'TH'): AppLang.th,
      const Locale('vi', 'VN'): AppLang.vi,
      const Locale('fr', 'FR'): AppLang.en,
    };
    for (final entry in cases.entries) {
      expect(LanguageManager.forLocale(entry.key), entry.value);
    }
  });

  test('follow the device until a language is chosen explicitly', () async {
    await LanguageManager.init(deviceLocale: const Locale('ja'));
    expect(LanguageManager.current.value, AppLang.ja);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('app_language'), isFalse);
    await LanguageManager.init(deviceLocale: const Locale('zh', 'TW'));
    expect(LanguageManager.current.value, AppLang.zhHant);
    for (final language in AppLang.values) {
      await LanguageManager.set(language);
      expect(prefs.getString('app_language'), language.name);
      await LanguageManager.init(deviceLocale: const Locale('fr'));
      expect(LanguageManager.current.value, language);
    }
    await prefs.setString('app_language', 'xx');
    await LanguageManager.init(deviceLocale: const Locale('es'));
    expect(LanguageManager.current.value, AppLang.es);
    await LanguageManager.init(deviceLocale: const Locale('de'));
    expect(LanguageManager.current.value, AppLang.en);
  });

  Future<void> openApp(WidgetTester tester) async {
    await tester.pumpWidget(const CircusApp(enableAudio: false));
    for (var i = 0; i < 50; i++) {
      if (find.byKey(const Key('intro')).evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(find.byKey(const Key('intro')), findsOneWidget);
  }

  testWidgets('use device locale and select all languages on a small phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localeTestValue = const Locale('ja');
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);

    Future<void> tap(String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await openApp(tester);
    expect(LanguageManager.current.value, AppLang.ja);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('app_language'), isFalse);
    await tap('intro-language');
    await tap('language-ja');
    expect(prefs.getString('app_language'), 'ja');
    for (final language in AppLang.values) {
      final pack = packs[language]!;
      await tap('intro-language');
      expect(find.text(language.label), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tap('language-${language.name}');
      expect(find.text(pack['start_button']), findsOneWidget);
      expect(prefs.getString('app_language'), language.name);
      await tap('intro-help');
      for (final step in pack.steps) {
        expect(find.text(step['title']), findsOneWidget);
        expect(find.text(step['body']), findsOneWidget);
        if (step['pressLabel'] != null) {
          expect(find.text(step['pressLabel']), findsOneWidget);
        }
        await tap('help-next');
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('start in Korean, switch, reopen and return to Korean', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    tester.platformDispatcher.localeTestValue = const Locale('ko');
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);

    Future<void> tapKey(String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await openApp(tester);
    expect(find.text('좋아, 가자!'), findsOneWidget);
    final button = tester.getRect(find.byKey(const Key('intro-language')));
    expect(button.right, lessThanOrEqualTo(640));
    expect(button.center.dx, greaterThan(480));
    expect(button.center.dy, lessThan(100));
    expect(button.height, greaterThanOrEqualTo(48));
    await tapKey('intro-language');
    expect(find.text('한국어'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    await tapKey('language-en');
    expect(find.text("Let's go!"), findsOneWidget);
    expect(find.text('좋아, 가자!'), findsNothing);
    expect(
      find.image(const AssetImage('assets/intro/intro_approved.png')),
      findsNothing,
    );
    await tapKey('intro-help');
    for (final step in en.steps) {
      expect(find.text(step['title']), findsOneWidget);
      expect(find.text(step['body']), findsOneWidget);
      if (step['id'] == '05_monkey') {
        expect(
          find.image(const AssetImage('assets/tutorial/05_monkey_en.png')),
          findsOneWidget,
        );
      }
      await tapKey('help-next');
    }
    await tester.pumpWidget(const SizedBox());
    LanguageManager.current.value = AppLang.ko;
    await openApp(tester);
    expect(find.text("Let's go!"), findsOneWidget);
    await tapKey('intro-language');
    await tapKey('language-ko');
    expect(find.text('좋아, 가자!'), findsOneWidget);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('app_language'), 'ko');
    expect(tester.takeException(), isNull);
  });

  testWidgets('English game hints and pause controls follow the pack', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final game = CircusModel()
      ..start()
      ..elapsed = 29.99;
    await tester.pumpWidget(
      MaterialApp(
        home: CircusGamePage(model: game, words: en, enableAudio: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(en.forPole('new_bowl', 2)), findsOneWidget);
    game.monkey = MonkeyPhase.shaking;
    game.target = 2;
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Hold the glowing spot on pole 3!'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pause')));
    await tester.pump();
    expect(find.text('Show paused'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('계속하기'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
