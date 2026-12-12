import 'dart:math' as math;

enum DishKind { plate, bowl, tray }

enum ShowState { ready, playing, paused, recovering, gameOver }

enum InputGesture { candidate, hold, swipe }

enum MonkeyPhase { backstage, warning, entering, shaking, leaving }

enum ShowNotice { bowl, tray, defended, flew, fell }

enum ShowEvent {
  started,
  transformed,
  respawned,
  monkeyExcited,
  monkeyDecoration,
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
  double rodOffset = 0, surfaceAngle = 0;
  double fallWarning = 0;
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
    fallWarning = 0;
  }
}

class _Contact {
  final int dish;
  final double startX, startY;
  double x, y, holdTime = 0;
  InputGesture gesture = InputGesture.candidate;
  _Contact(this.dish, this.startX, this.startY) : x = startX, y = startY;
  double get displacement =>
      math.sqrt((x - startX) * (x - startX) + (y - startY) * (y - startY));
}

/// Pure Dart simulation. Rendering and audio never determine game outcomes.
class CircusModel {
  CircusModel({int seed = 73, this.naturalFrictionScale = defaultFrictionScale})
    : assert(naturalFrictionScale > 0),
      _random = math.Random(seed);
  static const legacyFrictionScale = 1.0;
  static const defaultFrictionScale = .8;
  final double naturalFrictionScale;
  double naturalDeceleration(CircusDish dish) =>
      dish.physics.friction * frictionMultiplier * naturalFrictionScale;
  bool monkeyDefended = false;
  int _lastDecorationCycle = -1;
  final math.Random _random;
  final List<CircusDish> dishes = List.generate(5, CircusDish.new);
  final Map<int, _Contact> _contacts = {};
  final List<ShowEvent> events = [];
  // Opt-in, bounded diagnostics; no logging or debug graphics by default.
  bool traceInput = const bool.fromEnvironment('SPINGO_INPUT_TRACE');
  void Function(Map<String, Object?>)? traceSink;
  final List<Map<String, Object?>> inputTrace = [];
  void recordInput(Map<String, Object?> entry) {
    if (!traceInput) return;
    if (inputTrace.length >= 256) inputTrace.removeAt(0);
    final record = <String, Object?>{
      'time': animationTime,
      'wallMicros': DateTime.now().microsecondsSinceEpoch,
      ...entry,
    };
    inputTrace.add(record);
    traceSink?.call(record);
  }

  static const surfaceRotationScale = .25;
  static const holdSlop =
      8.0; // Flutter logical pixels, independent of stage scale.
  int? dishForPointer(int pointer) => _contacts[pointer]?.dish;
  InputGesture? gestureFor(int pointer) => _contacts[pointer]?.gesture;
  bool isDefending(int dish) =>
      attacking &&
      target == dish &&
      _contacts.values.any(
        (c) => c.dish == dish && c.gesture == InputGesture.hold,
      );
  Iterable<Map<String, Object?>> get activeInputs => _contacts.entries.map(
    (e) => {
      'pointer': e.key,
      'dish': e.value.dish,
      'startX': e.value.startX,
      'startY': e.value.startY,
      'x': e.value.x,
      'y': e.value.y,
      'gesture': e.value.gesture.name,
      'holdTime': e.value.holdTime,
    },
  );
  Map<String, Object?> _contactTrace(int pointer, _Contact c) => {
    'pointer': pointer,
    'dish': c.dish,
    'startX': c.startX,
    'startY': c.startY,
    'x': c.x,
    'y': c.y,
    'displacement': c.displacement,
    'threshold': holdSlop,
    'gesture': c.gesture.name,
    'defending':
        attacking && target == c.dish && c.gesture == InputGesture.hold,
  };

  bool isGrabbed(int dish) => _contacts.values.any((c) => c.dish == dish);

  ShowState state = ShowState.ready;
  ShowState _beforePause = ShowState.playing;
  MonkeyPhase monkey = MonkeyPhase.backstage;
  int target = -1, lives = 3, bonus = 0, transformations = 0;
  int? failedDish;
  bool _continued = false;
  bool get canContinue =>
      state == ShowState.gameOver && lives == 0 && !_continued;
  bool _rewardPause = false;
  bool get rewardPause => _rewardPause;

  /// The player must be back at the controls before the simulation resumes.
  /// Preserve the score, time, schedule, dish kinds and accumulated swipe bonus.
  bool grantContinue() {
    if (!canContinue) return false;
    _continued = true;
    lives = 1;
    cancelTouches();
    for (final dish in dishes) {
      dish.reseat();
    }
    failedDish = null;
    recoveryTime = 0;
    notice = null;
    noticeSlot = -1;
    noticeTime = 0;
    _beforePause = ShowState.playing;
    state = ShowState.paused;
    _rewardPause = true;
    return true;
  }

  double elapsed = 0, animationTime = 0, monkeyTime = 0;
  double nextMonkeyAt = firstMonkeyAt, recoveryTime = 0, holdProgress = 0;
  double _swipeRemainder = 0;
  ShowNotice? notice;
  int noticeSlot = -1;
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
    _continued = false;
    _rewardPause = false;
    elapsed = 0;
    animationTime = 0;
    bonus = 0;
    transformations = 0;
    monkey = MonkeyPhase.backstage;
    target = -1;
    monkeyTime = 0;
    nextMonkeyAt = firstMonkeyAt;
    monkeyDefended = false;
    _lastDecorationCycle = -1;
    recoveryTime = 0;
    failedDish = null;
    notice = null;
    noticeSlot = -1;
    noticeTime = 0;
    holdProgress = 0;
    _swipeRemainder = 0;
    cancelTouches(reason: 'reset');
    events.clear();
  }

  void pause() {
    if (state != ShowState.playing && state != ShowState.recovering) return;
    _beforePause = state;
    state = ShowState.paused;
    cancelTouches();
  }

  void resume() {
    if (state != ShowState.paused) return;
    _rewardPause = false;
    state = _beforePause;
  }

  void pointerDown(
    int pointer,
    int dish, {
    double x = 0,
    double y = 0,
    bool swipeOnly = false,
  }) {
    if (state != ShowState.playing ||
        dish < 0 ||
        dish >= dishes.length ||
        !x.isFinite ||
        !y.isFinite) {
      recordInput({
        'event': 'rejected',
        'pointer': pointer,
        'dish': dish,
        'reason': 'inactive show or invalid down',
      });
      return;
    }
    final contact = _Contact(dish, x, y);
    if (swipeOnly) contact.gesture = InputGesture.swipe;
    _contacts[pointer] = contact;
    recordInput({'event': 'selected', ..._contactTrace(pointer, contact)});
  }

  // Delta adapter retained for pure-model callers; coordinates are logical px.
  void pointerMove(
    int pointer,
    double distance, {
    double verticalDistance = 0,
    double gameScale = 1,
  }) {
    final c = _contacts[pointer];
    if (c == null) return;
    pointerMoveTo(
      pointer,
      x: c.x + distance * gameScale,
      y: c.y + verticalDistance * gameScale,
      gameScale: gameScale,
    );
  }

  void pointerMoveTo(
    int pointer, {
    required double x,
    required double y,
    required double gameScale,
  }) {
    final c = _contacts[pointer];
    if (state != ShowState.playing ||
        c == null ||
        !x.isFinite ||
        !y.isFinite ||
        !gameScale.isFinite ||
        gameScale <= 0) {
      recordInput({
        'event': 'rejected',
        'pointer': pointer,
        'reason': 'inactive show, missing contact or invalid coordinates',
      });
      return;
    }
    var dx = x - c.x;
    c.x = x;
    c.y = y;
    if (c.gesture != InputGesture.swipe) {
      if (c.displacement <= holdSlop) {
        recordInput({
          'event': 'candidate',
          ..._contactTrace(pointer, c),
          'reason': 'within initial-point jitter radius',
        });
        return;
      }
      final previous = c.gesture.name;
      c.gesture = InputGesture.swipe;
      c.holdTime = 0;
      _updateHoldProgress();
      // Replay net horizontal intent once, never the accumulated jitter path.
      dx = x - c.startX;
      recordInput({
        'event': 'transition',
        ..._contactTrace(pointer, c),
        'from': previous,
        'reason': 'initial-point radius exceeded',
      });
    }
    final amount = dx.abs() / gameScale;
    if (amount == 0) {
      recordInput({
        'event': 'rejected',
        ..._contactTrace(pointer, c),
        'reason': 'vertical-only movement: swipe locked, no horizontal boost',
      });
      return;
    }
    // Preserve the existing monkey target rule; state transition still occurs.
    if (attacking && c.dish == target) {
      recordInput({
        'event': 'rejected',
        ..._contactTrace(pointer, c),
        'reason': 'monkey target requires hold',
      });
      return;
    }
    final dish = dishes[c.dish];
    final before = dish.omega;
    dish.omega = math.min(50, before + amount * .02 * dish.physics.boostFactor);
    final boost = dish.omega - before;
    if (boost > 0) {
      dish.impulse = math.min(1, dish.impulse + amount / 100);
      // Logical-pixel midpoint bend; the rod endpoints never inherit this.
      dish.rodOffset = dx.sign * math.min(6, math.max(2, dx.abs() * .15));
    }
    recordInput({
      'event': 'applied',
      ..._contactTrace(pointer, c),
      'gameDx': dx / gameScale,
      'distance': amount,
      'boost': boost,
      'before': before,
      'after': dish.omega,
      'angle': dish.angle,
      'surfaceAngle': dish.surfaceAngle,
      'rodOffset': dish.rodOffset,
    });
    _swipeRemainder += amount;
    if (_swipeRemainder >= 120) {
      bonus += (_swipeRemainder ~/ 120) * 10;
      _swipeRemainder %= 120;
    }
  }

  void pointerUp(int pointer, {bool cancelled = false}) {
    final c = _contacts.remove(pointer);
    recordInput({
      'event': cancelled ? 'cancel' : 'up',
      if (c != null) ..._contactTrace(pointer, c) else 'pointer': pointer,
      'reason': cancelled ? 'pointer cancelled' : 'released',
    });
    _updateHoldProgress();
  }

  void cancelTouches({String reason = 'show state changed'}) {
    for (final entry in _contacts.entries) {
      recordInput({
        'event': 'cancel',
        ..._contactTrace(entry.key, entry.value),
        'reason': reason,
      });
    }
    _contacts.clear();
    holdProgress = 0;
    for (final dish in dishes) {
      dish.rodOffset = 0;
    }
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

  // Presentation-only local estimate: the failure threshold remains omega <= 3.
  double secondsToFall(CircusDish dish) {
    var deceleration = naturalDeceleration(dish);
    if (attacking && target == dish.id) {
      if (holdProgress > 0) {
        return double.infinity; // existing defense floor: 10
      }
      deceleration -= 8; // existing monkey adds speed, not low-speed danger
    }
    if (deceleration <= 0) return double.infinity;
    return math.max(0, dish.omega - 3) / deceleration;
  }

  double fallWarningTarget(CircusDish dish) {
    final seconds = secondsToFall(dish);
    return seconds >= 3 ? 0 : .18 + .82 * (1 - seconds / 3);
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
    if (elapsed >= 60 && monkey == MonkeyPhase.backstage) {
      final cycle = ((elapsed - 60) / 9).floor();
      if ((elapsed - 60) % 9 >= 7.3 && cycle != _lastDecorationCycle) {
        _lastDecorationCycle = cycle;
        events.add(ShowEvent.monkeyDecoration);
      }
    }
    noticeTime = math.max(0, noticeTime - dt);
    if (transformations < transformAt.length &&
        elapsed >= transformAt[transformations]) {
      final slot = transformSlots[transformations];
      final kind = transformKinds[transformations];
      dishes[slot].transform(kind);
      transformations++;
      bonus += 100;
      notice = kind == DishKind.bowl ? ShowNotice.bowl : ShowNotice.tray;
      noticeSlot = slot;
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
      dish.omega -= naturalDeceleration(dish) * dt;
      dish.morphTime = math.max(0, dish.morphTime - dt);
      dish.impulse = math.max(0, dish.impulse - dt * 3);
      dish.rodOffset *= math.exp(-dt * 20);
      if (dish.omega <= 3) {
        _fail(dish, false);
        return;
      }
      final warning = fallWarningTarget(dish);
      final rate = warning > dish.fallWarning ? 12.0 : 5.0;
      dish.fallWarning +=
          (warning - dish.fallWarning) * (1 - math.exp(-rate * dt));
      dish.angle = (dish.angle + dish.omega * dt) % (2 * math.pi);
      dish.surfaceAngle =
          (dish.surfaceAngle + dish.omega * surfaceRotationScale * dt) %
          (2 * math.pi);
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
          monkeyDefended = false;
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
          if (contact.dish == target && contact.gesture != InputGesture.swipe) {
            if (contact.gesture != InputGesture.hold) {
              contact.gesture = InputGesture.hold;
              final pointer = _contacts.entries
                  .firstWhere((e) => identical(e.value, contact))
                  .key;
              recordInput({
                'event': 'hold',
                ..._contactTrace(pointer, contact),
                'reason': 'existing immediate defense; success after 0.7s',
              });
            }
            contact.holdTime += dt;
          } else {
            contact.holdTime = 0;
          }
        }
        _updateHoldProgress();
        if (holdProgress >= 1) {
          bonus += 150;
          notice = ShowNotice.defended;
          noticeTime = 2;
          monkeyDefended = true;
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
      if (contact.dish == target && contact.gesture != InputGesture.swipe) {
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
    for (final d in dishes) {
      d.fallWarning = 0;
    }
    recoveryTime = 0;
    state = ShowState.recovering;
    cancelTouches();
    notice = flew ? ShowNotice.flew : ShowNotice.fell;
    noticeTime = 3;
    monkey = MonkeyPhase.backstage;
    target = -1;
    monkeyTime = 0;
    nextMonkeyAt = math.max(nextMonkeyAt, elapsed + 8);
    events.add(flew ? ShowEvent.flew : ShowEvent.fell);
  }
}
