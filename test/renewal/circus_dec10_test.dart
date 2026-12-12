import 'dart:math' as math;
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_intro.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_monkey.dart';
import 'package:spingo/renewal/circus_painter.dart';
import 'package:spingo/renewal/circus_strings.dart';
import 'package:spingo/renewal/monkey_voice_gate.dart';

Map<String, Object?> simulate(double scale, {bool input = false}) {
  final g = CircusModel(naturalFrictionScale: scale)..start();
  var wall = 0.0;
  double? first;
  final failures = <String>[];
  var swipes = 0;
  for (
    var frame = 0;
    frame < 180 * 60 && g.state != ShowState.gameOver;
    frame++
  ) {
    if (input && g.state == ShowState.playing && frame % 12 == 0) {
      final id = swipes++ % 5;
      g.pointerDown(1, id);
      g.pointerMove(1, 60);
      g.pointerUp(1);
    }
    g.advance(1 / 60);
    wall += 1 / 60;
    for (final e in g.events) {
      if (e == ShowEvent.fell || e == ShowEvent.flew) {
        first ??= wall;
        failures.add(e.name);
      }
    }
    g.events.clear();
  }
  return {
    'scale': scale,
    'input': input,
    'firstFailureWall': first,
    'totalWall': wall,
    'playingSeconds': g.elapsed,
    'failures': failures,
    'score': g.score,
    'state': g.state.name,
  };
}

void main() {
  setUp(() {
    // A cached string Future can belong to the previous widget test's clock.
    for (final lang in AppLang.values) {
      rootBundle.evict('assets/intro/strings_${lang.name}.json');
    }
    SharedPreferences.setMockInitialValues({'app_language': 'ko'});
  });

  late CircusStrings ko;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    ko = await CircusStrings.load(AppLang.ko);
  });

  test(
    'single friction scale gives 25% more no-input time and warning uses same decay',
    () {
      final legacy = simulate(1), trial = simulate(.8);
      expect(
        (trial['firstFailureWall'] as double) /
            (legacy['firstFailureWall'] as double),
        closeTo(1.25, .003),
      );
      for (final kind in DishKind.values) {
        final g = CircusModel()..start();
        final d = g.dishes[0]
          ..kind = kind
          ..omega = 10;
        final t = g.secondsToFall(d);
        g.advance(.1);
        expect(d.omega, closeTo(10 - g.naturalDeceleration(d) * .1, 1e-8));
        expect(g.secondsToFall(d), closeTo(t - .1, 1e-8));
      }
      final results = [
        legacy,
        trial,
        simulate(1, input: true),
        simulate(.8, input: true),
      ];
      Directory('build/intro-verification').createSync(recursive: true);
      File(
        'build/intro-verification/balance.json',
      ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(results));
    },
  );
  test(
    'trial warning uses actual slower decay and remains visible before fall',
    () {
      final rows = <Map<String, Object?>>[];
      for (final kind in DishKind.values) {
        final g = CircusModel()..start();
        final d = g.dishes[0]..kind = kind;
        d.omega = 3 + g.naturalDeceleration(d) * 4;
        var elapsed = 0.0;
        double? visible;
        while (g.state == ShowState.playing && elapsed < 5) {
          g.advance(1 / 120);
          elapsed += 1 / 120;
          if (d.fallWarning >= .1) visible ??= elapsed;
        }
        expect(elapsed - visible!, inInclusiveRange(2.7, 3));
        expect(elapsed, closeTo(4, .02));
        rows.add({
          'kind': kind.name,
          'warningAt': visible,
          'fallAt': elapsed,
          'lead': elapsed - visible,
        });
      }
      Directory('build/intro-verification').createSync(recursive: true);
      File(
        'build/intro-verification/warning-timing.json',
      ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(rows));
    },
  );
  test(
    'record marginal overspeed side effect without changing threshold or boost',
    () {
      final old = CircusModel(naturalFrictionScale: 1)..start();
      final trial = CircusModel()..start();
      old.dishes[0].omega = 30.4;
      trial.dishes[0].omega = 30.4;
      for (var n = 0; n < 78; n++) {
        old.advance(1 / 60);
        trial.advance(1 / 60);
      }
      expect(old.lives, 3);
      expect(trial.lives, 2);
      expect(trial.dishes[0].flying, true);
      expect(DishPhysics.plate.maxOmega, 30);
      expect(CircusModel.holdSlop, 8);
    },
  );
  test(
    'voice gate keeps cooldown across actions and skips rather than queues',
    () {
      final gate = MonkeyVoiceGate();
      expect(gate.begin(0), true);
      expect(gate.begin(.2, warning: true), false);
      gate.finish(.55);
      expect(gate.begin(12), false);
      expect(gate.begin(12.55), true);
      gate.finish(13.1);
      expect(gate.begin(15), false);
      expect(gate.begin(15, warning: true), true);
      gate.finish(15.55);
      expect(gate.begin(20), false);
    },
  );
  test(
    'perspective, fixed feet and two hands follow the actual curved rod',
    () {
      final g = CircusModel()..start();
      final geometry = StageGeometry(const Size(915, 412));
      final painter = CircusPainter(g, words: ko);
      final scales = <double>[];
      for (final elapsed in [0.0, 35.0, 65.0]) {
        g.elapsed = elapsed;
        g.monkey = MonkeyPhase.backstage;
        scales.add(MonkeyRoam.depth(g));
      }
      expect(scales, [1, 1.25, 1.25]);
      g.monkey = MonkeyPhase.shaking;
      g.target = 4;
      g.animationTime = .3;
      expect(MonkeyRoam.depth(g), 1.55);
      final frame = painter.monkeyFrame(geometry);
      expect(frame.pose, MonkeyPose.brace);
      expect(frame.hands, hasLength(2));
      final length = geometry.baseY - 7 * geometry.scale - geometry.topY(4);
      for (var i = 0; i < 2; i++) {
        final expected = geometry.polePoint(
          4,
          frame.height * [.43, .54][i] / length,
          math.sin(g.animationTime * 43) * 6,
        );
        expect((frame.hands![i] - expected).distance, lessThan(1e-9));
      }
      final h = frame.height;
      g.monkey = MonkeyPhase.entering;
      g.monkeyTime = 0;
      expect(MonkeyRoam.depth(g), 1.25);
      g.monkeyTime = 1.2;
      expect(MonkeyRoam.depth(g), 1.55);
      g.monkey = MonkeyPhase.backstage;
      g.elapsed = 65.1;
      final f1 = painter.monkeyFrame(geometry);
      g.elapsed = 65.4;
      final f2 = painter.monkeyFrame(geometry);
      expect(f1.height, f2.height);
      expect(f1.height, lessThan(h));
    },
  );
  test(
    'three screen-upright warning marks remain within each dish lane and HUD bounds',
    () {
      for (final size in [
        const Size(640, 360),
        const Size(915, 412),
        const Size(1024, 600),
      ]) {
        final g = CircusModel()..start();
        final geometry = StageGeometry(size);
        final p = CircusPainter(g, words: ko);
        for (final d in g.dishes) {
          for (final kind in DishKind.values) {
            d.kind = kind;
            for (final tilt in [-1.05, 0.0, 1.05]) {
              d.tilt = tilt;
              final marks = p.dangerTickCenters(geometry, d);
              expect(marks, hasLength(3));
              for (final mark in marks) {
                expect(mark.dy, greaterThanOrEqualTo(18));
                expect(mark.dx, greaterThan(0));
                expect(mark.dx, lessThan(size.width));
              }
            }
          }
        }
      }
    },
  );
  for (final size in [const Size(640, 360), const Size(915, 412)]) {
    testWidgets(
      'intro is isolated; start once, pause resume, exit to intro at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(const CircusApp(enableAudio: false));
        await tester.pump(const Duration(seconds: 4));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        expect(find.byType(CircusIntro), findsOneWidget);
        expect(find.byType(CircusGamePage), findsNothing);
        expect(find.byKey(const Key('copyright')), findsOneWidget);
        expect(find.byKey(const Key('score')), findsNothing);
        final button = find.byKey(const Key('intro-start'));
        await tester.tap(button);
        await tester.tap(button);
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
          if (find.byKey(const Key('pause')).evaluate().isNotEmpty &&
              find.byKey(const Key('primary-action')).evaluate().isEmpty) {
            break;
          }
        }
        expect(find.byType(CircusGamePage), findsOneWidget);
        expect(find.byType(CircusIntro), findsNothing);
        expect(find.text('공연 시작'), findsNothing);
        await tester.tap(find.byKey(const Key('pause')));
        await tester.pump();
        expect(find.text('계속하기'), findsWidgets);
        await tester.tap(find.byKey(const Key('primary-action')));
        await tester.pump();
        await tester.tap(find.byTooltip('공연 나가기'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.widgetWithText(FilledButton, '나가기'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(CircusIntro), findsOneWidget);
        expect(find.byType(CircusGamePage), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
