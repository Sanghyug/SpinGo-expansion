import 'package:flutter_test/flutter_test.dart';
import 'package:spingo/renewal/circus_model.dart';

void runFor(
  CircusModel game,
  double seconds, {
  bool sustain = false,
  double dt = 1 / 120,
}) {
  for (var i = 0; i < (seconds / dt).ceil(); i++) {
    if (sustain) {
      for (final dish in game.dishes) {
        dish.omega = 15;
      }
    }
    game.advance(dt);
  }
}

CircusModel attacked() => CircusModel(naturalFrictionScale: 1)
  ..start()
  ..monkey = MonkeyPhase.shaking
  ..target = 2
  ..monkeyTime = 0;

void main() {
  test('starts with five identical normal dishes and stable identities', () {
    final g = CircusModel(naturalFrictionScale: 1)..start();
    expect(g.dishes.length, 5);
    expect(g.dishes.map((d) => d.kind), everyElement(DishKind.plate));
    expect(g.dishes.map((d) => d.omega), everyElement(15));
    expect(g.dishes.map((d) => d.id).toSet().length, 5);
  });

  test('low speed loses exactly one life even if all five stall together', () {
    final g = CircusModel(naturalFrictionScale: 1)..start();
    for (final dish in g.dishes) {
      dish.omega = 3;
    }
    g.advance(.05);
    expect(g.lives, 2);
    expect(g.state, ShowState.recovering);
    expect(g.events.where((e) => e == ShowEvent.fell).length, 1);
    runFor(g, 1.5);
    expect(g.state, ShowState.playing);
    expect(g.lives, 2);
    expect(g.events.where((e) => e == ShowEvent.respawned), hasLength(1));
    expect(g.dishes.every((d) => !d.falling && d.omega > 14), isTrue);
  });

  test('over-speed must persist for one second before flying', () {
    final g = CircusModel(naturalFrictionScale: 1)..start();
    g.dishes[0].omega = 35;
    runFor(g, .8);
    expect(g.lives, 3);
    runFor(g, .25);
    expect(g.lives, 2);
    expect(g.dishes[0].flying, isTrue);
    expect(g.events, contains(ShowEvent.flew));
  });

  test('cooling down clears over-speed accumulation', () {
    final g = CircusModel(naturalFrictionScale: 1)..start();
    g.dishes[0].omega = 35;
    runFor(g, .7);
    g.dishes[0].omega = 20;
    g.advance(.02);
    expect(g.dishes[0].flatTime, 0);
    g.dishes[0].omega = 35;
    runFor(g, .7);
    expect(g.lives, 3);
  });

  for (final initialLives in [3, 1]) {
    test('fly failure waits for crash sound with $initialLives lives', () {
      final g = CircusModel(naturalFrictionScale: 1)
        ..start()
        ..lives = initialLives;
      g.dishes[0].omega = 35;
      runFor(g, 1.05);
      expect(g.state, ShowState.recovering);
      final elapsed = g.elapsed;
      expect(g.lives, initialLives - 1);
      runFor(g, 3.7);
      expect(g.state, ShowState.recovering);
      expect(g.elapsed, elapsed);
      expect(g.events.where((e) => e == ShowEvent.flew).length, 1);
      expect(g.events, isNot(contains(ShowEvent.gameOver)));
      runFor(g, .2);
      expect(
        g.state,
        initialLives == 1 ? ShowState.gameOver : ShowState.playing,
      );
    });
  }

  test('swipe distance rather than event count determines boost', () {
    final a = CircusModel(naturalFrictionScale: 1)
      ..start()
      ..pointerDown(1, 0);
    final b = CircusModel(naturalFrictionScale: 1)
      ..start()
      ..pointerDown(1, 0);
    a.pointerMove(1, 300);
    for (var i = 0; i < 30; i++) {
      b.pointerMove(1, 10);
    }
    expect(a.dishes[0].omega, closeTo(b.dishes[0].omega, .00001));
    expect(a.score, b.score);
  });

  test('three dish materials retain expansion physics', () {
    expect(DishPhysics.plate.friction, 1);
    expect(DishPhysics.bowl.friction, 2);
    expect(DishPhysics.tray.friction, 2.8);
    expect(DishPhysics.bowl.boostFactor, .8);
    expect(DishPhysics.tray.boostFactor, 1.2);
    expect(DishPhysics.tray.maxOmega, 28);
  });

  test(
    'time transforms the same five objects, without starting another round',
    () {
      final g = CircusModel(naturalFrictionScale: 1)..start();
      final original = List.of(g.dishes);
      runFor(g, 131, sustain: true);
      expect(g.transformations, 4);
      expect(g.dishes.length, 5);
      for (var i = 0; i < 5; i++) {
        expect(identical(g.dishes[i], original[i]), isTrue);
      }
      expect(g.dishes.where((d) => d.kind == DishKind.bowl).length, 2);
      expect(g.dishes.where((d) => d.kind == DishKind.tray).length, 2);
    },
  );

  test(
    'first interference starts after the second tray and before the last bowl',
    () {
      final g = CircusModel(naturalFrictionScale: 1)..start();
      runFor(g, 81, sustain: true);
      expect(g.dishes.map((d) => d.kind), [
        DishKind.tray,
        DishKind.plate,
        DishKind.bowl,
        DishKind.plate,
        DishKind.tray,
      ]);
      expect(g.events, contains(ShowEvent.monkeyExcited));
      expect(g.events, isNot(contains(ShowEvent.monkeyWarning)));
      runFor(g, 16, sustain: true);
      expect(g.monkey, MonkeyPhase.shaking);
      expect(g.transformations, 3);
      runFor(g, 19, sustain: true);
      expect(g.transformations, 4);
    },
  );

  test('the slowing bowl gives a stronger, earlier visual warning', () {
    final g = CircusModel(naturalFrictionScale: 1)..start();
    final bowl = g.dishes[0]
      ..transform(DishKind.bowl)
      ..omega = 12;
    final plate = g.dishes[1]..omega = 12;
    runFor(g, .6);
    expect(bowl.amplitude, greaterThan(.25));
    expect(plate.amplitude, lessThan(.1));
    expect(bowl.slow, isTrue);
    expect(g.lives, 3);
  });

  test('transformation preserves relative safe spin speed', () {
    final dish = CircusDish(0)..omega = 16.5;
    dish.transform(DishKind.tray);
    expect(dish.speedFraction, closeTo(.5, .00001));
    expect(dish.omega, greaterThan(3));
    expect(dish.omega, lessThan(27.5));
  });

  test('monkey warns and enters before shaking, without instant surprise', () {
    final g = CircusModel(naturalFrictionScale: 1)
      ..start()
      ..nextMonkeyAt = 0;
    g.advance(.01);
    expect(g.monkey, MonkeyPhase.warning);
    runFor(g, 1.5);
    expect(g.monkey, MonkeyPhase.warning);
    runFor(g, .6);
    expect(g.monkey, MonkeyPhase.entering);
    runFor(g, 1.3);
    expect(g.monkey, MonkeyPhase.shaking);
  });

  test('unblocked monkey accelerates the targeted dish only', () {
    final g = attacked();
    runFor(g, .5);
    expect(g.dishes[2].omega, closeTo(18.5, .03));
    expect(g.dishes[1].omega, closeTo(14.5, .03));
  });

  test('stationary hold immediately blocks shaking and defeats after 0.7s', () {
    final g = attacked()..pointerDown(1, 2);
    runFor(g, .4);
    expect(g.monkey, MonkeyPhase.shaking);
    expect(g.holdProgress, greaterThan(.5));
    expect(g.dishes[2].omega, lessThan(15));
    runFor(g, .35);
    expect(g.monkey, MonkeyPhase.leaving);
    expect(g.events.where((e) => e == ShowEvent.defended).length, 1);
    expect(g.bonus, 150);
  });

  test('wrong pole does not defend', () {
    final g = attacked()..pointerDown(1, 1);
    runFor(g, .8);
    expect(g.monkey, MonkeyPhase.shaking);
    expect(g.holdProgress, 0);
    expect(g.dishes[2].omega, greaterThan(20));
  });

  test('release cancels partial hold and a fresh hold must complete', () {
    final g = attacked()..pointerDown(1, 2);
    runFor(g, .4);
    g.pointerUp(1);
    expect(g.holdProgress, 0);
    g.pointerDown(2, 2);
    runFor(g, .4);
    expect(g.monkey, MonkeyPhase.shaking);
    runFor(g, .35);
    expect(g.monkey, MonkeyPhase.leaving);
  });

  test('intentional horizontal or vertical displacement cancels defense', () {
    final g = attacked()..pointerDown(1, 2);
    runFor(g, .4);
    g.pointerMove(1, 14);
    runFor(g, .4);
    expect(g.holdProgress, 0);
    expect(g.monkey, MonkeyPhase.shaking);
    g.pointerUp(1);
    g.pointerDown(2, 2);
    runFor(g, .3);
    g.pointerMove(2, 0, verticalDistance: 9);
    runFor(g, .4);
    expect(g.holdProgress, 0);
  });

  test('two fingers do not double hold speed; a second pole can be swiped', () {
    final g = attacked()
      ..pointerDown(1, 2)
      ..pointerDown(2, 2)
      ..pointerDown(3, 4);
    g.pointerMove(3, 120);
    runFor(g, .4);
    expect(g.monkey, MonkeyPhase.shaking);
    expect(g.dishes[4].omega, greaterThan(16));
    runFor(g, .35);
    expect(g.monkey, MonkeyPhase.leaving);
  });

  test('pause freezes all simulation and clears touches', () {
    final g = attacked()..pointerDown(1, 2);
    runFor(g, .3);
    g.pause();
    final elapsed = g.elapsed,
        omega = g.dishes[2].omega,
        monkeyTime = g.monkeyTime;
    runFor(g, 10);
    expect(g.elapsed, elapsed);
    expect(g.dishes[2].omega, omega);
    expect(g.monkeyTime, monkeyTime);
    expect(g.hasContact, isFalse);
    expect(g.holdProgress, 0);
    g.resume();
    expect(g.state, ShowState.playing);
  });

  test('pause during failure resumes recovery, not active physics', () {
    final g = CircusModel(naturalFrictionScale: 1)..start();
    g.dishes[0].omega = 2;
    g.advance(.01);
    g.pause();
    runFor(g, 5);
    g.resume();
    expect(g.state, ShowState.recovering);
    runFor(g, 1.5);
    expect(g.state, ShowState.playing);
    expect(g.lives, 2);
  });

  test('game over and reset clean up monkey, transformations and input', () {
    final g = attacked()
      ..pointerDown(1, 2)
      ..lives = 1;
    g.dishes[0].transform(DishKind.bowl);
    g.dishes[0].omega = 2;
    g.advance(.01);
    runFor(g, 1.5);
    expect(g.state, ShowState.gameOver);
    expect(g.hasContact, isFalse);
    g.reset();
    expect(g.state, ShowState.ready);
    expect(g.lives, 3);
    expect(g.elapsed, 0);
    expect(g.monkey, MonkeyPhase.backstage);
    expect(g.dishes.map((d) => d.kind), everyElement(DishKind.plate));
  });

  test('physics are consistent across 30 and 120 Hz', () {
    final a = CircusModel(naturalFrictionScale: 1)..start(),
        b = CircusModel(naturalFrictionScale: 1)..start();
    runFor(a, 8, dt: 1 / 30);
    runFor(b, 8);
    expect(a.dishes[0].omega, closeTo(b.dishes[0].omega, .0001));
    expect(a.elapsed, closeTo(b.elapsed, .0001));
  });
}
