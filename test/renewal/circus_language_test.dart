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
  late CircusStrings en;

  setUpAll(() async {
    en = await CircusStrings.load(AppLang.en);
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the packs have matching keys, placeholders and tutorial assets', () async {
    Future<Map<String, dynamic>> read(String code) async => jsonDecode(
      await rootBundle.loadString('assets/intro/strings_$code.json'),
    ) as Map<String, dynamic>;

    final korean = await read('ko');
    final english = await read('en');
    expect(english.keys, unorderedEquals(korean.keys));
    expect(jsonEncode(english), isNot(matches(RegExp('[가-힣]'))));
    List<String> tokens(String value) => RegExp(r'\{\w+\}')
        .allMatches(value)
        .map((match) => match.group(0)!)
        .toList();
    for (final key in korean.keys.where((key) => key != 'steps')) {
      expect(english[key], isNotEmpty);
      expect(tokens(english[key]), unorderedEquals(tokens(korean[key])));
    }
    for (final language in AppLang.values) {
      final pack = await CircusStrings.load(language);
      expect(pack.steps, hasLength(5));
      for (final (index, step) in pack.steps.indexed) {
        expect(step['id'], korean['steps'][index]['id']);
        for (final key in ['title', 'imageLabel', 'body', 'tip']) {
          expect(step[key], isNotEmpty);
        }
        final name = step['art'] ?? step['id'];
        final image = await rootBundle.load('assets/tutorial/$name.png');
        expect(image.lengthInBytes, greaterThan(0));
      }
    }
  });

  test('an unknown stored language falls back to Korean', () async {
    SharedPreferences.setMockInitialValues({'app_language': 'xx'});
    await LanguageManager.init();
    expect(LanguageManager.current.value, AppLang.ko);
  });

  testWidgets('start in Korean, switch, reopen and return to Korean', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<void> openApp() async {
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

    Future<void> tapKey(String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await openApp();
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
    await openApp();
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
