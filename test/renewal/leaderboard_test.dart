import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_strings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const board = MethodChannel('spingo/leaderboard');
  const ad = MethodChannel('spingo/rewarded');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final boardButton = find.byKey(const Key('global-leaderboard'));
  final retryButton = find.byKey(const Key('primary-action'));
  final offer = find.byKey(const Key('reward-continue'));
  final calls = <MethodCall>[];
  late CircusStrings words;
  late CircusModel game;
  late Future<Object?> Function(bool interactive) response;

  setUpAll(() async {
    words = await CircusStrings.load(AppLang.ko);
  });

  setUp(() {
    game = CircusModel()..start();
    calls.clear();
    response = (_) async => true;
    messenger.setMockMethodCallHandler(board, (call) async {
      calls.add(call);
      if (call.method == 'cancel') return null;
      return response((call.arguments as Map)['interactive'] as bool);
    });
    messenger.setMockMethodCallHandler(ad, (call) async {
      if (call.method == 'load') return true;
      if (call.method == 'show') return 'earned';
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(board, null);
    messenger.setMockMethodCallHandler(ad, null);
  });

  void finish() {
    for (var i = 0; i < 1200 && game.state != ShowState.gameOver; i++) {
      game.advance(.1);
    }
    expect(game.state, ShowState.gameOver);
  }

  Future<void> open(WidgetTester t, {bool enabled = true}) async {
    t.view.physicalSize = const Size(740, 360);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    finish();
    await t.pumpWidget(
      MaterialApp(
        home: CircusGamePage(
          words: words,
          model: game,
          enableAudio: false,
          allowScoreSubmission: enabled,
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('background submission cannot swallow the first tap', (t) async {
    final background = Completer<bool>();
    response = (tap) async => tap ? true : await background.future;
    await open(t);
    expect(calls.single.arguments, {'score': game.score, 'interactive': false});
    await t.tap(boardButton);
    await t.pump();
    expect(calls.last.arguments, {'score': game.score, 'interactive': true});
    expect(offer, findsOneWidget);
    background.complete(false);
    await t.pump();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('no IDs reports missing configuration only after a tap', (
    t,
  ) async {
    response = (_) async => throw PlatformException(code: 'not_configured');
    await open(t);
    expect(find.byType(SnackBar), findsNothing);
    await t.tap(boardButton);
    await t.pump();
    expect(find.text(words['leaderboard_setup']), findsOneWidget);
    expect(find.text(words['leaderboard_error']), findsNothing);
  });

  testWidgets('silent and manual score submission stay off in test runs', (
    t,
  ) async {
    await open(t, enabled: false);
    expect(calls, isEmpty);
    expect(boardButton, findsNothing);
  });

  testWidgets('login failure leaves the score and a second attempt intact', (
    t,
  ) async {
    response = (_) async => false;
    await open(t);
    final original = game.score;
    await t.tap(boardButton);
    await t.pump();
    expect(find.text(words['leaderboard_error']), findsOneWidget);
    expect(game.score, original);
    expect(t.widget<TextButton>(boardButton).onPressed, isNotNull);
  });

  testWidgets(
    'cancel a pending board before reward, then submit the final score',
    (t) async {
      final pending = Completer<bool>();
      response = (tap) async => !tap || await pending.future;
      await open(t);
      final firstScore = game.score;
      await t.tap(boardButton);
      await t.pump();
      expect(t.widget<TextButton>(boardButton).onPressed, isNull);
      await t.tap(offer);
      await t.pump();
      expect(calls.last.method, 'cancel');
      expect(game.lives, 1);
      expect(game.score, firstScore);
      expect(game.rewardPause, isTrue);
      await t.tap(retryButton);
      await t.pump();
      finish();
      await t.pump();
      expect(game.score, greaterThan(firstScore));
      expect(calls.last.arguments, {'score': game.score, 'interactive': false});
      expect(calls.length, 4);
      expect(offer, findsNothing);
      pending.complete(false);
      await t.pump();
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets('free restart invalidates a delayed board result', (t) async {
    final pending = Completer<bool>();
    response = (tap) async => !tap || await pending.future;
    await open(t);
    await t.tap(boardButton);
    await t.pump();
    await t.tap(retryButton);
    await t.pump();
    expect(calls.last.method, 'cancel');
    expect(game.lives, 3);
    finish();
    await t.pump();
    pending.complete(false);
    await t.pump();
    expect(find.byType(SnackBar), findsNothing);
    expect(t.widget<TextButton>(boardButton).onPressed, isNotNull);
  });

  testWidgets('timeout cancels native UI and unlocks the button', (t) async {
    final pending = Completer<bool>();
    response = (tap) async => !tap || await pending.future;
    await open(t);
    await t.tap(boardButton);
    await t.pump();
    await t.pump(const Duration(seconds: 31));
    await t.pump();
    expect(calls.last.method, 'cancel');
    expect(t.widget<TextButton>(boardButton).onPressed, isNotNull);
    expect(find.text(words['leaderboard_error']), findsOneWidget);
    pending.complete(true);
    await t.pump();
  });

  testWidgets(
    'disposing a game cancels the timeout even if native never replies',
    (t) async {
      final pending = Completer<bool>();
      response = (tap) async => !tap || await pending.future;
      await open(t);
      await t.tap(boardButton);
      await t.pump();
      await t.pumpWidget(const SizedBox());
      expect(calls.last.method, 'cancel');
      // The test binding also verifies that no timers survive disposal.
    },
  );
}
