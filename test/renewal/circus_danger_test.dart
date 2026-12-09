import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_painter.dart';

void main() {
  final measurements = <Map<String, Object?>>[];
  for (final kind in DishKind.values) {
    test('$kind warns before natural fall without changing failure time', () {
      final g = CircusModel()..start();
      final d = g.dishes[0]..kind = kind;
      d.omega = 3 + d.physics.friction * 4;
      double? visible;
      var t = 0.0;
      while (g.state == ShowState.playing && t < 5) {
        g.advance(1 / 120);
        t += 1 / 120;
        if (d.fallWarning >= .10) visible ??= t;
        expect(g.dishes.skip(1).every((d) => d.fallWarning == 0), true);
      }
      expect(g.state, ShowState.recovering);
      expect(visible, isNotNull);
      expect(t - visible!, inInclusiveRange(2.7, 3.0));
      expect(t, closeTo(4, .02));
      expect(d.fallWarning, 0);
      expect(g.lives, 2);
      measurements.add({
        'kind': kind.name,
        'warningAt': visible,
        'fallAt': t,
        'leadSeconds': t - visible,
      });
    });
  }
  test(
    'swipe recovery clears actual danger gradually; pause freezes and reset clears',
    () {
      final g = CircusModel()..start();
      final d = g.dishes[0]..omega = 5;
      for (var i = 0; i < 30; i++) {
        g.advance(1 / 120);
      }
      final warning = d.fallWarning;
      expect(warning, greaterThan(.3));
      g.pause();
      g.advance(.1);
      expect(d.fallWarning, warning);
      g.resume();
      g.pointerDown(1, 0);
      g.pointerMove(1, 200);
      expect(g.secondsToFall(d), greaterThan(3));
      expect(d.fallWarning, warning);
      for (var i = 0; i < 60; i++) {
        g.advance(1 / 120);
      }
      expect(d.fallWarning, lessThan(warning * .1));
      expect(g.lives, 3);
      g.reset();
      expect(d.fallWarning, 0);
    },
  );
  test(
    'same urgency across materials; hot spin and protected monkey never imply low-speed fall',
    () {
      final g = CircusModel()..start();
      final risks = <double>[];
      for (final kind in DishKind.values) {
        final d = g.dishes[0]..kind = kind;
        d.omega = 3 + d.physics.friction * 1.5;
        risks.add(g.fallWarningTarget(d));
      }
      expect(risks.toSet(), hasLength(1));
      for (final d in g.dishes) {
        d.omega = d.physics.maxOmega - 1;
        expect(g.fallWarningTarget(d), 0);
      }
      g.monkey = MonkeyPhase.shaking;
      g.target = 0;
      g.dishes[0].omega = 4;
      expect(g.secondsToFall(g.dishes[0]), double.infinity);
      g.pointerDown(1, 0);
      g.advance(.01);
      expect(g.secondsToFall(g.dishes[0]), double.infinity);
    },
  );
  test(
    'second roam is 1.25x longer and 1.35x higher; first roam unchanged',
    () {
      final period = math.pi * MonkeyRoam.runDurationMultiplier / 13;
      expect(period / (math.pi / 13), closeTo(1.25, 1e-9));
      expect(MonkeyRoam.jump(period / 2, true), closeTo(24 * 1.35, 1e-9));
      expect(MonkeyRoam.jump(period, true), closeTo(0, 1e-9));
      expect(MonkeyRoam.jump(math.pi / 16, false), closeTo(5, 1e-9));
      expect(MonkeyRoam.clock(2.5, true) * 2.9, closeTo(5.8, 1e-9));
    },
  );
  tearDownAll(() {
    Directory('build/audio-verification').createSync(recursive: true);
    File('build/audio-verification/danger-timing.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(measurements),
    );
  });
}
