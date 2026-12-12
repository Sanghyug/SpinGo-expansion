import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_intro.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_strings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('spingo/rewarded');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final packs = <AppLang, CircusStrings>{};
  CircusStrings ko() => packs[AppLang.ko]!;
  final offer = find.byKey(const Key('reward-continue'));
  final primary = find.byKey(const Key('primary-action'));
  final calls = <String>[];

  void mock(Future<Object?> Function(MethodCall call) action) {
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call.method);
      return action(call);
    });
  }

  setUpAll(() async {
    for (final lang in AppLang.values) {
      packs[lang] = await CircusStrings.load(lang);
    }
  });
  setUp(() {
    calls.clear();
    mock(
      (call) async => switch (call.method) {
        'load' => true,
        'show' => 'earned',
        _ => null,
      },
    );
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  void finish(CircusModel game) {
    for (var i = 0; i < 1200 && game.state != ShowState.gameOver; i++) {
      game.advance(.1);
    }
    expect(game.state, ShowState.gameOver);
    expect(game.lives, 0);
  }

  CircusModel over() {
    final game = CircusModel()..start();
    finish(game);
    return game;
  }

  Future<void> open(
    WidgetTester t,
    CircusModel game, {
    AppLang lang = AppLang.ko,
    VoidCallback? onExit,
  }) async {
    t.view.physicalSize = const Size(640, 320);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(left: 32, right: 12, bottom: 20);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPadding);
    await t.pumpWidget(
      MaterialApp(
        home: CircusGamePage(
          model: game,
          words: packs[lang]!,
          enableAudio: false,
          onExit: onExit,
        ),
      ),
    );
    await t.pump();
  }

  test('only one reward after the last loss preserves the entire run', () {
    final g = CircusModel()..start();
    expect(g.grantContinue(), isFalse);
    g.pause();
    expect(g.grantContinue(), isFalse);
    g.resume();
    g.pointerDown(3, 1);
    g.pointerMove(3, 150);
    finish(g);
    final kinds = g.dishes.map((d) => d.kind).toList();
    final stats = (
      g.score,
      g.elapsed,
      g.bonus,
      g.transformations,
      g.nextMonkeyAt,
    );
    expect(kinds, contains(DishKind.bowl));
    expect(g.grantContinue(), isTrue);
    expect(g.rewardPause, isTrue);
    expect(g.lives, 1);
    expect(g.hasContact, isFalse);
    expect(g.failedDish, isNull);
    expect(g.notice, isNull);
    expect(g.grantContinue(), isFalse);
    for (final d in g.dishes) {
      expect(d.falling || d.flying, isFalse);
      expect(d.omega, d.physics.initialOmega);
    }
    g.advance(60);
    expect((
      g.score,
      g.elapsed,
      g.bonus,
      g.transformations,
      g.nextMonkeyAt,
    ), stats);
    expect(g.dishes.map((d) => d.kind), kinds);
    g.resume();
    expect(g.rewardPause, isFalse);
    finish(g);
    expect(g.canContinue, isFalse);
    expect(g.grantContinue(), isFalse);
    g.reset();
    expect(g.lives, 3);
    expect(g.score, 0);
    g.start();
    finish(g);
    expect(g.canContinue, isTrue);
  });

  testWidgets('no ad request at start, during play or on automatic game over', (
    t,
  ) async {
    final g = CircusModel();
    await open(t, g);
    expect(offer, findsNothing);
    await t.tap(primary);
    await t.pump();
    g.lives = 1;
    g.dishes.first.omega = 3;
    await t.pump(const Duration(milliseconds: 50));
    expect(g.state, ShowState.recovering);
    expect(offer, findsNothing);
    for (int i = 0; i < 16; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(offer, findsOneWidget);
    await t.tap(primary);
    await t.pump();
    expect(g.state, ShowState.playing);
    expect(g.lives, 3);
    expect(g.score, 0);
    expect(calls, isEmpty);
  });

  testWidgets(
    'only earned and dismissed rewards unlock a paused continuation',
    (t) async {
      final done = Completer<String>();
      mock((call) async => call.method == 'load' ? true : await done.future);
      final g = over();
      final score = g.score;
      await open(t, g);
      await t.tap(offer);
      await t.pump();
      expect(g.lives, 0);
      expect(g.state, ShowState.gameOver);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      done.complete('earned');
      await t.pump();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(seconds: 5));
      expect(g.lives, 1);
      expect(g.score, score);
      expect(g.state, ShowState.paused);
      expect(find.text(ko()['ad_earned']), findsOneWidget);
      await t.tap(primary);
      await t.pump();
      expect(g.state, ShowState.playing);
      finish(g);
      await t.pump();
      expect(offer, findsNothing);
      expect(find.text(ko()['retry_free']), findsOneWidget);
      await t.tap(primary);
      await t.pump();
      finish(g);
      await t.pump();
      expect(offer, findsOneWidget);
      expect(calls, ['load', 'show']);
    },
  );

  for (final result in ['skipped', 'failed', 'no-fill', 'error', 'missing']) {
    testWidgets('$result gives no heart and leaves a free retry', (t) async {
      mock((call) async {
        if (call.method == 'load') {
          if (result == 'error') throw PlatformException(code: 'offline');
          if (result == 'missing') throw MissingPluginException();
          return result != 'no-fill';
        }
        return call.method == 'show' ? result : null;
      });
      final g = over();
      await open(t, g);
      await t.tap(offer);
      await t.pump();
      expect(g.canContinue, isTrue);
      expect(
        find.text(ko()[result == 'skipped' ? 'ad_skipped' : 'ad_unavailable']),
        findsOneWidget,
      );
      if (!['skipped', 'failed'].contains(result)) {
        expect(calls, isNot(contains('show')));
      }
      await t.tap(primary);
      await t.pump();
      expect(g.lives, 3);
      expect(g.state, ShowState.playing);
    });
  }

  for (final failedStep in ['load', 'show']) {
    testWidgets('demo $failedStep code is safe and a second tap can earn', (
      t,
    ) async {
      var fail = true;
      final code = failedStep == 'load' ? 'AD_LOAD_2' : 'AD_SHOW_3';
      mock((call) async {
        if (fail && call.method == failedStep) {
          fail = false;
          throw PlatformException(code: code, message: 'private error detail');
        }
        if (call.method == 'load') return true;
        if (call.method == 'show') return 'earned';
        return null;
      });
      final game = over();
      final score = game.score;
      await open(t, game);
      await t.tap(offer);
      await t.pump();
      expect(find.textContaining('($code)'), findsOneWidget);
      expect(find.textContaining('private error detail'), findsNothing);
      expect(game.canContinue, isTrue);
      expect(game.lives, 0);
      await t.tap(offer);
      await t.pump();
      expect(find.textContaining('($code)'), findsNothing);
      expect(game.lives, 1);
      expect(game.rewardPause, isTrue);
      expect(game.score, score);
    });
  }

  testWidgets('a free restart cancels the old load even after a double tap', (
    t,
  ) async {
    final wait = Completer<bool>();
    mock((call) async => call.method == 'load' ? await wait.future : null);
    final g = over();
    await open(t, g);
    await t.tap(offer);
    await t.tap(offer);
    await t.pump();
    expect(calls, ['load']);
    expect(find.text(ko()['ad_loading']), findsOneWidget);
    await t.tap(primary);
    await t.pump();
    finish(g);
    await t.pump();
    wait.complete(true);
    await t.pump();
    expect(calls, ['load', 'cancel']);
    expect(g.canContinue, isTrue);
    expect(offer, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('no late ad after exiting or closing the page', (t) async {
    final wait = Completer<bool>();
    mock((call) async => call.method == 'load' ? await wait.future : null);
    final g = over();
    var exited = false;
    await open(t, g, onExit: () => exited = true);
    await t.tap(offer);
    await t.pump();
    await t.tap(find.text(ko()['exit_show']));
    await t.pump();
    expect(exited, isTrue);
    await t.pumpWidget(const SizedBox());
    wait.complete(true);
    await t.pump();
    expect(calls, ['load', 'cancel']);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'privacy options appear on the intro only when requested by UMP',
    (t) async {
      mock((c) async => true);
      await t.pumpWidget(
        MaterialApp(
          home: CircusIntro(
            enableAudio: false,
            words: ko(),
            onStart: () async {},
            onLanguage: (_) {},
          ),
        ),
      );
      await t.pump();
      await t.tap(find.byKey(const Key('intro-privacy')));
      await t.pump();
      expect(calls, ['privacyRequired', 'privacy', 'privacyRequired']);
    },
  );

  testWidgets('no unsupported placement on other platforms', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await open(t, over());
      expect(offer, findsNothing);
      expect(primary, findsOneWidget);
      expect(calls, isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('a pending load cannot display over another app', (t) async {
    final result = Completer<bool>();
    mock((call) async => call.method == 'load' ? await result.future : null);
    final g = over();
    await open(t, g);
    await t.tap(offer);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    result.complete(true);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(calls, ['load', 'cancel']);
    expect(g.canContinue, isTrue);
  });

  testWidgets(
    'retry after skipping still allows just one successful continue',
    (t) async {
      var skipped = false;
      mock((call) async {
        if (call.method == 'load') return true;
        if (skipped) return 'earned';
        skipped = true;
        return 'skipped';
      });
      final game = over();
      await open(t, game);
      await t.tap(offer);
      await t.pump();
      expect(game.lives, 0);
      await t.tap(offer);
      await t.pump();
      expect(game.lives, 1);
      expect(game.rewardPause, isTrue);
      expect(calls, ['load', 'show', 'load', 'show']);
    },
  );

  testWidgets('intro controls avoid a right notch and bottom navigation', (
    t,
  ) async {
    t.view.physicalSize = const Size(740, 360);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(
      left: 12,
      top: 15,
      right: 48,
      bottom: 24,
    );
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPadding);
    await t.pumpWidget(
      MaterialApp(
        home: CircusIntro(
          enableAudio: false,
          words: ko(),
          onStart: () async {},
          onLanguage: (_) {},
        ),
      ),
    );
    await t.pump();
    for (final f in [
      find.byKey(const Key('intro-language')),
      find.byKey(const Key('intro-start')),
      find.byKey(const Key('intro-help')),
      find.byType(IconButton),
    ]) {
      final r = t.getRect(f);
      expect(r.left, greaterThanOrEqualTo(12));
      expect(r.right, lessThanOrEqualTo(692));
      expect(r.bottom, lessThanOrEqualTo(336));
      expect(r.top, greaterThanOrEqualTo(15));
    }
    expect(find.byKey(const Key('intro-privacy')), findsNothing);
  });

  for (final lang in AppLang.values) {
    testWidgets(
      'actions fit a phone with insets and are explicit in ${lang.name}',
      (t) async {
        final g = over();
        await open(t, g, lang: lang);
        for (final key in ['ad_reward', 'ad_watch', 'retry_free']) {
          expect(find.text(packs[lang]![key]), findsOneWidget);
        }
        expect(offer.hitTestable(), findsOneWidget);
        expect(primary.hitTestable(), findsOneWidget);
        expect(t.getRect(offer).left, greaterThanOrEqualTo(32));
        expect(t.getRect(primary).bottom, lessThanOrEqualTo(300));
        await t.tap(offer);
        await t.pump();
        expect(g.rewardPause, isTrue);
        expect(primary.hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
