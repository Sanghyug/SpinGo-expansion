import 'dart:math' as math;

enum DishKind { plate, bowl, tray }

enum ShowState { ready, playing, paused, recovering, gameOver }

enum MonkeyPhase { backstage, warning, entering, shaking, leaving }

enum ShowEvent {
  started,
  transformed,
  respawned,
  monkeyExcited,
  monkeyWarning,
  monkeyAttack,
  defended,
  fell,
  flew,
  gameOver,
}

/// The original expansion's base friction, boost and failure thresholds.
class DishPhysics {
  final double friction, boostFactor, maxOmega, initialOmega, maxTilt;
  const DishPhysics(
    this.friction,
    this.boostFactor,
    this.maxOmega,
    this.initialOmega,
    this.maxTilt,
  );
  static const plate = DishPhysics(1, 1, 30, 15, .8);
  static const bowl = DishPhysics(2, .8, 35, 20, .8);
  static const tray = DishPhysics(2.8, 1.2, 28, 18, .7);
  static DishPhysics forKind(DishKind kind) => switch (kind) {
    DishKind.plate => plate,
    DishKind.bowl => bowl,
    DishKind.tray => tray,
  };
}

class CircusDish {
  final int id;
  DishKind kind = DishKind.plate;
  double omega = 15, angle = 0, phase = 0, tilt = 0, amplitude = 0;
  double flatTime = 0, morphTime = 0, impulse = 0;
  double rodOffset = 0;
  bool falling = false, flying = false;
  CircusDish(this.id) {
    phase = id * 1.37;
  }
  DishPhysics get physics => DishPhysics.forKind(kind);
  double get speedFraction =>
      ((omega - 3) / (physics.maxOmega - 3)).clamp(0, 1);
  bool get slow => omega < (kind == DishKind.bowl ? 15 : 9);
  bool get hot => omega > physics.maxOmega - 5;

  void transform(DishKind next) {
    // Retain progress and identity; never turn a safe plate into an instant fail.
    final fraction = speedFraction;
    kind = next;
    omega = 3 + fraction * (physics.maxOmega - 3);
    flatTime = 0;
    morphTime = 1.2;
  }

  void reseat() {
    omega = physics.initialOmega;
    flatTime = 0;
    tilt = 0;
    amplitude = 0;
    falling = false;
    flying = false;
    impulse = 0;
    rodOffset = 0;
  }
}

class _Contact {
  final int dish;
  double movement = 0, holdTime = 0, displacement = 0;
  bool swiping = false, inHoldRegion = true;
  _Contact(this.dish);
}

/// Pure Dart simulation. Rendering and audio never determine game outcomes.
class CircusModel {
  CircusModel({int seed = 73}) : _random = math.Random(seed);
  final math.Random _random;
  final List<CircusDish> dishes = List.generate(5, CircusDish.new);
  final Map<int, _Contact> _contacts = {};
  final List<ShowEvent> events = [];
  // Opt-in, bounded diagnostics; no logging or debug graphics by default.
  bool traceInput = const bool.fromEnvironment('SPINGO_INPUT_TRACE');
  final List<Map<String, Object?>> inputTrace = [];
  void recordInput(Map<String, Object?> entry) {
    if (!traceInput) return;
    if (inputTrace.length >= 256) inputTrace.removeAt(0);
    inputTrace.add({'time': animationTime, ...entry});
  }

  bool isGrabbed(int dish) => _contacts.values.any((c) => c.dish == dish);

  ShowState state = ShowState.ready;
  ShowState _beforePause = ShowState.playing;
  MonkeyPhase monkey = MonkeyPhase.backstage;
  int target = -1, lives = 3, bonus = 0, transformations = 0;
  int? failedDish;
  double elapsed = 0, animationTime = 0, monkeyTime = 0;
  double nextMonkeyAt = firstMonkeyAt, recoveryTime = 0, holdProgress = 0;
  double _swipeRemainder = 0;
  String notice = '';
  double noticeTime = 0;

  static const firstMonkeyAt = 93.0;
  static const holdSeconds = .7;
  // Presentation only: let the 3.622 s fly -> crash clip finish before
  // respawning or entering the result screen.
  static const flyFailureSeconds = 3.8;
  static const fallFailureSeconds = 1.4;
  static const transformAt = [30.0, 55.0, 80.0, 115.0];
  static const transformSlots = [2, 4, 0, 3];
  static const transformKinds = [
    DishKind.bowl,
    DishKind.tray,
    DishKind.tray,
    DishKind.bowl,
  ];
  int get score => (elapsed * 10).floor() + bonus;
  int get act => 1 + (elapsed / 30).floor();
  double get frictionMultiplier => 1 + ((elapsed - 150) / 600).clamp(0, .25);
  bool get attacking => monkey == MonkeyPhase.shaking;
  bool get hasContact => _contacts.isNotEmpty;
  double get failureSeconds => failedDish != null && dishes[failedDish!].flying
      ? flyFailureSeconds
      : fallFailureSeconds;

  void start() {
    if (state != ShowState.ready) return;
    state = ShowState.playing;
    events.add(ShowEvent.started);
  }

  void reset() {
    for (final dish in dishes) {
      dish.kind = DishKind.plate;
      dish.reseat();
    }
    state = ShowState.ready;
    _beforePause = ShowState.playing;
    lives = 3;
    elapsed = 0;
    animationTime = 0;
    bonus = 0;
    transformations = 0;
    monkey = MonkeyPhase.backstage;
    target = -1;
    monkeyTime = 0;
    nextMonkeyAt = firstMonkeyAt;
    recoveryTime = 0;
    failedDish = null;
    notice = '';
    noticeTime = 0;
    holdProgress = 0;
    _swipeRemainder = 0;
    _contacts.clear();
    events.clear();
  }

  void pause() {
    if (state != ShowState.playing && state != ShowState.recovering) return;
    _beforePause = state;
    state = ShowState.paused;
    cancelTouches();
  }

  void resume() {
    if (state == ShowState.paused) state = _beforePause;
  }

  void pointerDown(int pointer, int dish) {
    if (state != ShowState.playing || dish < 0 || dish >= dishes.length) return;
    _contacts[pointer] = _Contact(dish);
    recordInput({'event': 'selected', 'pointer': pointer, 'dish': dish});
  }

  void pointerMove(int pointer, double distance, {bool inHoldRegion = true}) {
    final contact = _contacts[pointer];
    if (state != ShowState.playing || contact == null || !distance.isFinite) {
      return;
    }
    contact.inHoldRegion = inHoldRegion;
    contact.displacement += distance;
    // A 6-unit directional dead zone rejects stationary jitter. Once crossed,
    // preserve path length including reversals, independent of event frequency.
    double amount;
    if (!contact.swiping) {
      if (contact.displacement.abs() < 6) {
        recordInput({
          'event': 'candidate',
          'pointer': pointer,
          'dish': contact.dish,
          'reason': 'below directional slop',
        });
        _updateHoldProgress();
        return;
      }
      contact.swiping = true;
      amount = contact.displacement.abs();
    } else {
      amount = distance.abs();
    }
    contact.movement += amount;
    if (contact.movement > 12) {
      contact.holdTime = 0;
      _updateHoldProgress();
    }
    if (attacking && contact.dish == target) {
      recordInput({
        'event': 'rejected',
        'pointer': pointer,
        'dish': contact.dish,
        'reason': 'monkey target requires hold',
      });
      return;
    }
    final dish = dishes[contact.dish];
    final before = dish.omega;
    dish.omega = math.min(
      50,
      dish.omega + amount * .02 * dish.physics.boostFactor,
    );
    final boost = dish.omega - before;
    if (boost > 0) {
      dish.impulse = math.min(1, dish.impulse + amount / 100);
      dish.rodOffset =
          (distance.sign *
                  math.min(
                    24,
                    math.max(8, amount * .65 + dish.rodOffset.abs() * .5),
                  ))
              .clamp(-24.0, 24.0);
    }
    recordInput({
      'event': 'applied',
      'pointer': pointer,
      'dish': contact.dish,
      'distance': amount,
      'boost': boost,
      'before': before,
      'after': dish.omega,
      'rodOffset': dish.rodOffset,
    });
    _swipeRemainder += amount;
    if (_swipeRemainder >= 120) {
      bonus += (_swipeRemainder ~/ 120) * 10;
      _swipeRemainder %= 120;
    }
  }

  void pointerUp(int pointer) {
    _contacts.remove(pointer);
    _updateHoldProgress();
  }

  void cancelTouches() {
    _contacts.clear();
    holdProgress = 0;
  }

  void advance(double delta) {
    if (!delta.isFinite || delta <= 0 || state == ShowState.paused) return;
    // Limit delayed frames; lifecycle pauses prevent background catch-up.
    var remaining = math.min(delta, .1);
    while (remaining > .000001) {
      final dt = math.min(remaining, 1 / 120);
      _step(dt);
      remaining -= dt;
    }
  }

  void _step(double dt) {
    animationTime += dt;
    if (state == ShowState.ready || state == ShowState.gameOver) return;
    if (state == ShowState.recovering) {
      recoveryTime += dt;
      if (recoveryTime >= failureSeconds) {
        if (lives == 0) {
          state = ShowState.gameOver;
          events.add(ShowEvent.gameOver);
        } else {
          for (final dish in dishes) {
            dish.reseat();
          }
          failedDish = null;
          state = ShowState.playing;
          events.add(ShowEvent.respawned);
        }
      }
      return;
    }
    final previousAct = act;
    elapsed += dt;
    if (previousAct < 3 && act >= 3) events.add(ShowEvent.monkeyExcited);
    noticeTime = math.max(0, noticeTime - dt);
    if (transformations < transformAt.length &&
        elapsed >= transformAt[transformations]) {
      final slot = transformSlots[transformations];
      final kind = transformKinds[transformations];
      dishes[slot].transform(kind);
      transformations++;
      bonus += 100;
      notice =
          '${slot + 1}번이 ${kind == DishKind.bowl ? '사발' : '쟁반'}로! 무게와 속도가 달라요';
      noticeTime = 3.5;
      events.add(ShowEvent.transformed);
    }
    _updateMonkey(dt);
    for (final dish in dishes) {
      final physics = dish.physics;
      final holding = attacking && target == dish.id && holdProgress > 0;
      if (attacking && target == dish.id) {
        if (holding) {
          dish.omega = math.max(10, dish.omega - 5 * dt);
        } else {
          dish.omega = math.min(50, dish.omega + 8 * dt);
        }
      }
      dish.omega -= physics.friction * frictionMultiplier * dt;
      dish.morphTime = math.max(0, dish.morphTime - dt);
      dish.impulse = math.max(0, dish.impulse - dt * 3);
      dish.rodOffset *= math.exp(-dt * 20);
      if (dish.omega <= 3) {
        _fail(dish, false);
        return;
      }
      dish.angle = (dish.angle + dish.omega * dt) % (2 * math.pi);
      final bowl = dish.kind == DishKind.bowl;
      final targetAmp =
          (1 - (dish.omega - 3) / (bowl ? 14 : 9)).clamp(0, 1) *
          (bowl ? 1.05 : physics.maxTilt);
      dish.amplitude +=
          (targetAmp - dish.amplitude) * math.min(1, dt * (bowl ? 4 : 2));
      dish.phase += (.5 + dish.omega * .3) * dt;
      dish.tilt = math.sin(dish.phase) * dish.amplitude;
      if (dish.omega >= physics.maxOmega - .5 && dish.tilt.abs() < .1) {
        dish.flatTime += dt;
        if (dish.flatTime >= 1) {
          _fail(dish, true);
          return;
        }
      } else {
        dish.flatTime = 0;
      }
    }
  }

  void _updateMonkey(double dt) {
    monkeyTime += dt;
    switch (monkey) {
      case MonkeyPhase.backstage:
        if (elapsed >= nextMonkeyAt) {
          target = _random.nextInt(5);
          monkey = MonkeyPhase.warning;
          monkeyTime = 0;
          events.add(ShowEvent.monkeyWarning);
        }
      case MonkeyPhase.warning:
        if (monkeyTime >= 2) {
          monkey = MonkeyPhase.entering;
          monkeyTime = 0;
        }
      case MonkeyPhase.entering:
        if (monkeyTime >= 1.2) {
          monkey = MonkeyPhase.shaking;
          monkeyTime = 0;
          for (final contact in _contacts.values) {
            contact.holdTime = 0;
          }
          events.add(ShowEvent.monkeyAttack);
        }
      case MonkeyPhase.shaking:
        for (final contact in _contacts.values) {
          if (contact.dish == target &&
              contact.movement <= 12 &&
              contact.inHoldRegion) {
            contact.holdTime += dt;
          } else {
            contact.holdTime = 0;
          }
        }
        _updateHoldProgress();
        if (holdProgress >= 1) {
          bonus += 150;
          notice = '잘 막았어요! +150';
          noticeTime = 2;
          events.add(ShowEvent.defended);
          _leaveMonkey();
        } else if (monkeyTime >= 4) {
          _leaveMonkey();
        }
      case MonkeyPhase.leaving:
        if (monkeyTime >= 1.2) {
          monkey = MonkeyPhase.backstage;
          monkeyTime = 0;
          target = -1;
          nextMonkeyAt =
              elapsed + math.max(10, 29 - (elapsed / 30).floor() * 2);
        }
    }
  }

  void _updateHoldProgress() {
    holdProgress = 0;
    if (!attacking) return;
    for (final contact in _contacts.values) {
      if (contact.dish == target &&
          contact.movement <= 12 &&
          contact.inHoldRegion) {
        holdProgress = math.max(
          holdProgress,
          (contact.holdTime / holdSeconds).clamp(0, 1),
        );
      }
    }
  }

  void _leaveMonkey() {
    monkey = MonkeyPhase.leaving;
    monkeyTime = 0;
    holdProgress = 0;
    for (final contact in _contacts.values) {
      contact.holdTime = 0;
    }
  }

  void _fail(CircusDish dish, bool flew) {
    if (state != ShowState.playing) return;
    dish.flying = flew;
    dish.falling = !flew;
    failedDish = dish.id;
    lives--;
    recoveryTime = 0;
    state = ShowState.recovering;
    cancelTouches();
    notice = flew ? '앗, 너무 빨라서 날아갔어요!' : '앗, 느려져서 떨어졌어요!';
    noticeTime = 3;
    monkey = MonkeyPhase.backstage;
    target = -1;
    monkeyTime = 0;
    nextMonkeyAt = math.max(nextMonkeyAt, elapsed + 8);
    events.add(flew ? ShowEvent.flew : ShowEvent.fell);
  }
}
