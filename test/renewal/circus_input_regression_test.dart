import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_painter.dart';
import 'package:spingo/renewal/circus_strings.dart';

void save(String name, Object data) {
  Directory('build/input-verification').createSync(recursive: true);
  File(
    'build/input-verification/$name.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
}

void advance(CircusModel g, double seconds) {
  for (var i = 0; i < (seconds * 120).round(); i++) {
    g.advance(1 / 120);
  }
}

CircusModel attacked(int target) => CircusModel()
  ..start()
  ..traceInput = true
  ..monkey = MonkeyPhase.shaking
  ..target = target;

void main() {
  late CircusStrings ko;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    ko = await CircusStrings.load(AppLang.ko);
  });

  test('hold must end immediately once intentional swipe begins', () {
    final g = attacked(4)..pointerDown(11, 4);
    advance(g, .3);
    final before = g.holdProgress;
    g.pointerMove(11, 10);
    save('after-hold-probe', {
      'beforeHold': before,
      'afterHold': g.holdProgress,
      'trace': g.inputTrace,
    });
    expect(g.holdProgress, 0);
    expect(g.gestureFor(11), InputGesture.swipe);
    expect(g.inputTrace.last['reason'], 'monkey target requires hold');
    // Existing attack prohibition ends when defense succeeds / monkey leaves.
    g.monkey = MonkeyPhase.leaving;
    final omega = g.dishes[4].omega;
    g.pointerMove(11, -10);
    expect(g.dishes[4].omega, closeTo(omega + .2, 1e-9));
    expect(g.gestureFor(11), InputGesture.swipe);
  });

  test(
    '3-second jitter does not accumulate; completed hold can become swipe',
    () {
      final g = attacked(4)..pointerDown(1, 4, x: 200, y: 200);
      for (var i = 0; i < 360; i++) {
        final t = i * math.pi / 6;
        g.pointerMoveTo(
          1,
          x: 200 + 7 * math.cos(t),
          y: 200 + 7 * math.sin(t),
          gameScale: 1,
        );
        g.advance(1 / 120);
      }
      expect(g.events.where((e) => e == ShowEvent.defended), hasLength(1));
      expect(g.gestureFor(1), InputGesture.hold);
      expect(g.inputTrace.where((e) => e['event'] == 'applied'), isEmpty);
      expect(g.dishes[4].rodOffset, 0);
      final before = g.dishes[4].omega;
      g.pointerMoveTo(1, x: 210, y: 200, gameScale: 1);
      expect(g.dishes[4].omega, closeTo(before + .2, 1e-9));
      expect(g.gestureFor(1), InputGesture.swipe);
      g.pointerMoveTo(1, x: 200, y: 200, gameScale: 1);
      expect(g.dishes[4].omega, closeTo(before + .4, 1e-9));
      expect(g.gestureFor(1), InputGesture.swipe);
    },
  );

  test(
    '8dp inclusive jitter boundary and slow transition count intent once',
    () {
      final g = CircusModel()
        ..start()
        ..traceInput = true
        ..pointerDown(1, 0);
      g.pointerMoveTo(1, x: 7.999, y: 0, gameScale: 2);
      expect(g.gestureFor(1), InputGesture.candidate);
      g.pointerMoveTo(1, x: 8, y: 0, gameScale: 2);
      expect(g.gestureFor(1), InputGesture.candidate);
      expect(g.dishes[0].omega, 15);
      g.pointerMoveTo(1, x: 8.001, y: 0, gameScale: 2);
      expect(g.gestureFor(1), InputGesture.swipe);
      expect(g.dishes[0].omega, closeTo(15 + 8.001 / 2 * .02, 1e-9));
      expect(
        g.inputTrace.where((e) => e['event'] == 'transition'),
        hasLength(1),
      );
      for (var i = 0; i < 80; i++) {
        g.pointerMove(1, -.1);
      }
      expect(g.gestureFor(1), InputGesture.swipe);
      expect(
        g.inputTrace.where((e) => e['event'] == 'transition'),
        hasLength(1),
      );
    },
  );

  test('large vertical motion exits hold without horizontal acceleration', () {
    final g = attacked(4)..pointerDown(1, 4);
    advance(g, .2);
    final omega = g.dishes[4].omega;
    g.pointerMoveTo(1, x: 0, y: 9, gameScale: 1);
    expect(g.holdProgress, 0);
    expect(g.gestureFor(1), InputGesture.swipe);
    expect(g.dishes[4].omega, omega);
    expect(g.dishes[4].rodOffset, 0);
    advance(g, .1);
    expect(g.holdProgress, 0);
  });

  test(
    'cancel pause fail reset clear holds and bending; transforms retain identity',
    () {
      final g = CircusModel()
        ..start()
        ..pointerDown(1, 4)
        ..pointerMove(1, 30);
      g.dishes[4].transform(DishKind.bowl);
      g.pointerMove(1, -30);
      expect(g.dishes[4].rodOffset, lessThan(0));
      g.pause();
      expect(g.hasContact, false);
      expect(g.dishes[4].rodOffset, 0);
      g.resume();
      g.pointerMove(1, 30);
      expect(g.hasContact, false);
      g.pointerDown(2, 4);
      g.pointerMove(2, 30);
      g.pointerUp(2, cancelled: true);
      expect(g.hasContact, false);
      g.pointerDown(3, 4);
      g.pointerMove(3, 30);
      g.dishes[0].omega = 2;
      g.advance(.01);
      expect(g.hasContact, false);
      expect(g.dishes[4].rodOffset, 0);
      advance(g, 1.5);
      expect(g.state, ShowState.playing);
      g.pointerDown(4, 4);
      g.reset();
      expect(g.hasContact, false);
    },
  );

  test(
    'rod endpoints and endpoint slopes stay fixed for all dishes and bends',
    () {
      for (final size in [
        const Size(640, 360),
        const Size(844, 390),
        const Size(915, 412),
      ]) {
        final g = StageGeometry(size);
        for (var id = 0; id < 5; id++) {
          for (final bend in [-6.0, 0.0, 6.0]) {
            expect(g.polePoint(id, 0, bend), g.polePoint(id, 0, 0));
            expect(g.polePoint(id, 1, bend), g.polePoint(id, 1, 0));
            expect(g.polePoint(id, .5, bend).dx - g.x(id), closeTo(bend, 1e-9));
            expect(
              (g.polePoint(id, .0001, bend).dx - g.x(id)).abs(),
              lessThan(.00001),
            );
          }
          expect(g.grip(id).left, greaterThanOrEqualTo(0));
          expect(g.grip(id).right, lessThanOrEqualTo(size.width));
        }
      }
    },
  );

  test('bowl meridians use monotonic real speed phase, clipped front only', () {
    final g = CircusModel()..start();
    g.dishes[0].transform(DishKind.bowl);
    g.dishes[0].omega = 12;
    g.advance(.1);
    expect(g.dishes[0].surfaceAngle, closeTo(g.dishes[0].angle * .25, 1e-9));
    final previous = g.dishes[0].surfaceAngle;
    g.pause();
    advance(g, 1);
    expect(g.dishes[0].surfaceAngle, previous);
    final a = BowlStripe.project(.2).toList(),
        b = BowlStripe.project(.4).toList();
    expect(a.first.x, isNot(b.first.x));
    expect(a.every((s) => s.front > 0 && s.front <= 1 && s.x.abs() <= 1), true);
    g.resume();
    g.dishes[0].omega = 0;
    g.advance(.01);
    expect(g.dishes[0].surfaceAngle, previous);
    for (final hz in [30, 60]) {
      final h = CircusModel()..start();
      h.dishes[0].omega = 30;
      for (var i = 0; i < hz ~/ 2; i++) {
        h.advance(1 / hz);
      }
      expect(h.dishes[0].surfaceAngle, greaterThan(previous));
    }
  });

  for (final config in [
    (size: const Size(844, 390), dpr: 1.0, left: 0.0, right: 0.0),
    (size: const Size(891.4286, 411.4286), dpr: 2.625, left: 39.6, right: 0.0),
    (size: const Size(891.4286, 411.4286), dpr: 2.625, left: 0.0, right: 39.6),
  ]) {
    testWidgets('rightmost vs center: hold slow fast boundary UI at $config', (
      tester,
    ) async {
      tester.view.physicalSize = config.size * config.dpr;
      tester.view.devicePixelRatio = config.dpr;
      tester.view.padding = FakeViewPadding(
        left: config.left * config.dpr,
        right: config.right * config.dpr,
      );
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      final g = CircusModel()
        ..start()
        ..traceInput = true;
      await tester.pumpWidget(
        MaterialApp(
          home: CircusGamePage(model: g, words: ko, enableAudio: false),
        ),
      );
      final finder = find.byKey(const Key('stage'));
      final origin = tester.getTopLeft(finder);
      final geometry = StageGeometry(tester.getSize(finder));
      final records = <Object>[];
      for (final id in [2, 4]) {
        final grip = geometry.grip(id);
        for (final sign in [-1.0, 1.0]) {
          for (final mode in ['fast', 'slow', 'hold', 'inside-edge']) {
            for (final d in g.dishes) {
              d.omega = 15;
            }
            g.inputTrace.clear();
            final start = mode == 'inside-edge'
                ? Offset(grip.left + .1, grip.center.dy)
                : grip.center;
            final f = await tester.startGesture(origin + start);
            if (mode == 'hold') {
              for (var n = 0; n < 4; n++) {
                await tester.pump(const Duration(milliseconds: 80));
              }
            }
            final before = g.dishes[id].omega;
            if (mode == 'slow') {
              for (var n = 0; n < 30; n++) {
                await f.moveBy(Offset(sign, 0));
              }
            } else {
              await f.moveBy(Offset(sign * 30, 0));
            }
            expect(
              g.dishes[id].omega,
              closeTo(before + 30 / geometry.scale * .02, 1e-8),
            );
            expect(
              g.inputTrace.where((e) => e['event'] == 'transition'),
              hasLength(1),
            );
            expect(
              g.inputTrace
                  .where((e) => e['event'] == 'applied')
                  .every((e) => e['dish'] == id),
              true,
            );
            expect(
              g.gestureFor(
                g.inputTrace.firstWhere(
                      (e) => e['event'] == 'selected',
                    )['pointer']
                    as int,
              ),
              InputGesture.swipe,
            );
            await f.moveBy(Offset(-sign * 30, 0));
            expect(
              g.dishes[id].omega,
              closeTo(before + 60 / geometry.scale * .02, 1e-8),
            );
            await f.up();
            expect(g.hasContact, false);
            records.add({
              'dish': id,
              'mode': mode,
              'direction': sign,
              'origin': origin.toString(),
              'trace': List.of(g.inputTrace),
            });
          }
        }
      }
      // Outside starts and overlay/button touches must never adopt a rod.
      final before = g.dishes[4].omega;
      var f = await tester.startGesture(
        origin + geometry.grip(4).center + const Offset(30, 0),
      );
      await f.moveBy(const Offset(-30, 0));
      await f.up();
      expect(g.dishes[4].omega, before);
      g.inputTrace.clear();
      await tester.tap(find.byKey(const Key('pause')));
      await tester.pump();
      expect(g.state, ShowState.paused);
      expect(g.inputTrace.where((e) => e['event'] == 'selected'), isEmpty);
      await tester.tap(find.byKey(const Key('primary-action')));
      await tester.pump();
      expect(g.state, ShowState.playing);
      // Grab beginning at rectangle edge stays held during p0 jitter even outside rectangle.
      g.monkey = MonkeyPhase.shaking;
      g.target = 4;
      f = await tester.startGesture(
        origin +
            Offset(geometry.grip(4).right - .1, geometry.grip(4).center.dy),
      );
      await f.moveBy(const Offset(4, 0));
      await tester.pump(const Duration(milliseconds: 80));
      expect(g.holdProgress, greaterThan(0));
      await f.cancel();
      expect(g.holdProgress, 0);
      save('right-center-dpr${config.dpr}-left${config.left}', records);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
