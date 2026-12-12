import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'circus_model.dart';
import 'circus_monkey.dart';
import 'circus_strings.dart';

const circusInk = Color(0xFF774126);
const circusCream = Color(0xFFFFF0CD);
const circusCoral = Color(0xFFE86F52);

class StageGeometry {
  StageGeometry(this.size);
  final Size size;
  double get scale => size.height / 450;
  double get baseY => size.height * .81;
  double get radius => math.min(size.width * .073, size.height * .215);
  double x(int id) => size.width * (.15 + .175 * id);
  double topY(int id) => size.height * ([.405, .335, .40, .345, .405][id]);
  Rect grip(int id) {
    return Rect.fromCenter(
      center: Offset(x(id), (baseY - 7 * scale + topY(id)) / 2),
      width: math.min(56, size.width * .16),
      height: 64,
    );
  }

  Offset polePoint(int id, double t, double bend) {
    final u = t.clamp(0.0, 1.0);
    final envelope = 16 * u * u * (1 - u) * (1 - u);
    return Offset(
      x(id) + bend * envelope,
      (baseY - 7 * scale) * (1 - u) + topY(id) * u,
    );
  }

  Path polePath(int id, double bend) {
    final p = Path();
    for (var i = 0; i <= 32; i++) {
      final point = polePoint(id, i / 32, bend);
      if (i == 0) {
        p.moveTo(point.dx, point.dy);
      } else {
        p.lineTo(point.dx, point.dy);
      }
    }
    return p;
  }

  bool nearPole(Offset p, int id) => grip(id).contains(p);
  int? hitTest(Offset p) {
    for (var id = 0; id < 5; id++) {
      if (nearPole(p, id)) return id;
    }
    return null;
  }
}

class MonkeyRoam {
  static const jumpSeconds = .75;
  static const crossingSeconds = 2.0;
  static double clock(double time, bool running) {
    if (!running) return time;
    final local = time % 9;
    return (time / 9).floor() * 6 + math.min(local, 6);
  }

  static double jump(double time, bool running) {
    if (!running) return math.sin(time * 8).abs() * 5;
    if (time % 9 >= 6) return 0;
    return math.sin(math.pi * (time % jumpSeconds) / jumpSeconds) * 32.4;
  }

  static double depth(CircusModel m) {
    final stage =
        1 +
        .25 * Curves.easeInOut.transform(((m.elapsed - 30) / .32).clamp(0, 1));
    if (m.monkey == MonkeyPhase.shaking) return 1.55;
    if (m.monkey == MonkeyPhase.entering) {
      return stage +
          (1.55 - stage) *
              Curves.easeInOut.transform((m.monkeyTime / 1.2).clamp(0, 1));
    }
    if (m.monkey == MonkeyPhase.leaving) {
      return stage +
          (1.55 - stage) *
              (1 -
                  Curves.easeInOut.transform((m.monkeyTime / 1.2).clamp(0, 1)));
    }
    return stage;
  }
}

class BowlStripe {
  const BowlStripe(this.x, this.front, this.accent);
  final double x, front;
  final bool accent;
  static Iterable<BowlStripe> project(double angle) sync* {
    // At 30 fps and normal bowl speeds, travel stays below half a stripe gap.
    const count = 10;
    const spacing = 2 * math.pi / count;
    for (var i = 0; i < count; i++) {
      final phase = angle + i * spacing;
      final front = math.cos(phase);
      if (front > 0) yield BowlStripe(math.sin(phase), front, i == 0);
    }
  }
}

class CircusPainter extends CustomPainter {
  CircusPainter(
    this.model, {
    required this.words,
    this.monkeyImage,
    this.monkeyHeads = const {},
  });
  final CircusStrings words;
  final CircusModel model;
  final ui.Image? monkeyImage;
  final Map<String, ui.Image> monkeyHeads;
  static const dishColors = [
    Color(0xFFF7B09B),
    Color(0xFFF8D574),
    Color(0xFFC7DA92),
    Color(0xFFC8B0DC),
    Color(0xFF9ED7D6),
  ];
  final Paint _stroke = Paint()
    ..color = circusInk
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final g = StageGeometry(size);
    _drawMonkey(canvas, g);
    for (final dish in model.dishes) {
      _drawPole(canvas, g, dish);
    }
    _drawMonkey(canvas, g, handsOnly: true);
    for (final dish in model.dishes) {
      _drawDish(canvas, g, dish);
    }
    for (final dish in model.dishes) {
      _dangerTicks(canvas, g, dish);
    }
    if (model.traceInput) {
      final paths = <int, Offset>{};
      for (final event in model.inputTrace) {
        final pointer = event['pointer'];
        if (pointer is! int) continue;
        if ((event['event'] == 'raw' &&
                (event['phase'] == 'up' || event['phase'] == 'cancel')) ||
            event['event'] == 'cancel') {
          paths.remove(pointer);
        } else if (event['event'] == 'raw' &&
            event['x'] is double &&
            event['y'] is double) {
          final point = Offset(event['x'] as double, event['y'] as double);
          final previous = paths[pointer];
          if (previous != null) {
            canvas.drawLine(
              previous,
              point,
              Paint()
                ..color = Colors.cyanAccent
                ..strokeWidth = 2,
            );
          }
          canvas.drawCircle(point, 3, Paint()..color = Colors.cyanAccent);
          paths[pointer] = point;
        }
      }
      for (var id = 0; id < 5; id++) {
        canvas.drawRect(
          g.grip(id),
          Paint()
            ..color = Colors.cyanAccent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }
      for (final input in model.activeInputs) {
        final center = Offset(
          input['startX'] as double,
          input['startY'] as double,
        );
        canvas.drawCircle(
          center,
          CircusModel.holdSlop,
          Paint()
            ..color = Colors.yellowAccent
            ..style = PaintingStyle.stroke,
        );
        _text(
          canvas,
          '${input['pointer']} ${input['gesture']}',
          center + const Offset(0, -22),
          11,
          Colors.yellowAccent,
        );
      }
    }
  }

  double _poleShake(StageGeometry g, CircusDish dish) =>
      model.attacking && model.target == dish.id && model.holdProgress == 0
      ? math.sin(model.animationTime * 43) * 6
      : dish.rodOffset;

  void _drawPole(Canvas c, StageGeometry g, CircusDish dish) {
    final s = g.scale, x = g.x(dish.id), by = g.baseY;
    final attacked =
        model.target == dish.id &&
        model.monkey != MonkeyPhase.backstage &&
        model.monkey != MonkeyPhase.leaving;
    final shake = _poleShake(g, dish);
    final grip = RRect.fromRectAndRadius(
      g.grip(dish.id),
      Radius.circular(14 * s),
    );
    final grabbed = model.isGrabbed(dish.id);
    final glow = grabbed
        ? const Color(0xFFBDE9A2)
        : attacked
        ? const Color(0xFFFFDC70)
        : circusCream;
    c.drawRRect(
      grip,
      Paint()
        ..color = glow.withValues(
          alpha: grabbed
              ? .38
              : attacked
              ? .33
              : .10,
        ),
    );
    c.drawRRect(
      grip,
      Paint()
        ..color = glow.withValues(
          alpha: grabbed
              ? 1
              : attacked
              ? .95
              : .44,
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = (attacked ? 3 : 1.4) * s,
    );
    c.drawOval(
      Rect.fromCenter(
        center: Offset(x + 6 * s, by + 9 * s),
        width: 65 * s,
        height: 13 * s,
      ),
      Paint()..color = circusInk.withValues(alpha: .16),
    );
    if (attacked) {
      c.drawOval(
        Rect.fromCenter(
          center: Offset(x, by + 6 * s),
          width: 83 * s,
          height: 24 * s,
        ),
        Paint()
          ..color = const Color(0xFFFFDC70).withValues(alpha: .6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 * s,
      );
    }
    final base = RRect.fromRectAndRadius(
      Rect.fromLTWH(x - 25 * s, by - 5 * s, 50 * s, 15 * s),
      Radius.circular(5 * s),
    );
    c.drawRRect(base, Paint()..color = const Color(0xFFE9AC62));
    c.drawRRect(base, _stroke..strokeWidth = 2 * s);
    c.drawOval(
      Rect.fromCenter(
        center: Offset(x, by - 5 * s),
        width: 50 * s,
        height: 13 * s,
      ),
      Paint()..color = const Color(0xFFFFD58E),
    );
    c.drawOval(
      Rect.fromCenter(
        center: Offset(x, by - 5 * s),
        width: 50 * s,
        height: 13 * s,
      ),
      _stroke,
    );
    final pole = g.polePath(dish.id, shake);
    c.drawPath(
      pole,
      Paint()
        ..color = circusInk
        ..strokeWidth = 9 * s
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    c.drawPath(
      pole,
      Paint()
        ..color = const Color(0xFFF4C16D)
        ..strokeWidth = 5.5 * s
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    c.drawPath(
      pole.shift(Offset(1 * s, 0)),
      Paint()
        ..color = const Color(0xFFFFE4A3).withValues(alpha: .6)
        ..strokeWidth = 1.3 * s
        ..style = PaintingStyle.stroke,
    );
    for (var j = 0; j < 4; j++) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 4.5 * s, by - (18 + j * 6) * s, 9 * s, 4 * s),
        Radius.circular(2 * s),
      );
      c.drawRRect(rect, Paint()..color = j.isEven ? circusCream : circusCoral);
    }
    // A restrained speed cue below each base: slow / safe / too fast.
    final gauge = Rect.fromLTWH(x - 22 * s, by + 18 * s, 44 * s, 3.5 * s);
    c.drawRRect(
      RRect.fromRectAndRadius(gauge, Radius.circular(2 * s)),
      Paint()..color = circusInk.withValues(alpha: .15),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          gauge.left,
          gauge.top,
          gauge.width * dish.speedFraction,
          gauge.height,
        ),
        Radius.circular(2 * s),
      ),
      Paint()
        ..color = dish.hot
            ? const Color(0xFFE76E48)
            : dish.slow
            ? const Color(0xFFDC9A45)
            : const Color(0xFF81A878),
    );
    _text(
      c,
      words[dish.kind.name],
      Offset(x, by + 30 * s),
      9.5 * s,
      circusInk.withValues(alpha: .8),
    );
    if (model.attacking && attacked) {
      final center = g.grip(dish.id).center;
      c.drawCircle(
        center,
        21 * s,
        Paint()..color = circusCream.withValues(alpha: .94),
      );
      c.drawCircle(center, 21 * s, _stroke..strokeWidth = 2 * s);
      c.drawArc(
        Rect.fromCircle(center: center, radius: 25 * s),
        -math.pi / 2,
        2 * math.pi * model.holdProgress,
        false,
        Paint()
          ..color = const Color(0xFF72A66C)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 * s
          ..strokeCap = StrokeCap.round,
      );
      _text(
        c,
        words[model.holdProgress > 0 ? 'guard' : 'hold'],
        center,
        13 * s,
        circusInk,
        maxWidth: 36 * s,
      );
    } else if (model.state == ShowState.playing &&
        model.elapsed < 5 &&
        dish.id == 2) {
      final y = g.grip(dish.id).center.dy;
      final p = Paint()
        ..color = circusCream
        ..strokeWidth = 5 * s
        ..strokeCap = StrokeCap.round;
      c.drawLine(Offset(x - 23 * s, y), Offset(x + 23 * s, y), p);
      p.color = circusCoral;
      p.strokeWidth = 3 * s;
      c.drawLine(Offset(x - 23 * s, y), Offset(x + 23 * s, y), p);
      for (final direction in [-1, 1]) {
        c.drawLine(
          Offset(x + 23 * s * direction, y),
          Offset(x + 15 * s * direction, y - 6 * s),
          p,
        );
        c.drawLine(
          Offset(x + 23 * s * direction, y),
          Offset(x + 15 * s * direction, y + 6 * s),
          p,
        );
      }
    }
  }

  void _drawDish(Canvas c, StageGeometry g, CircusDish dish) {
    final s = g.scale, r = g.radius;
    var x = g.x(dish.id), y = g.topY(dish.id);
    var tilt = dish.tilt;
    if (model.failedDish == dish.id) {
      final t = model.recoveryTime;
      if (dish.flying) {
        x += 100 * s * t;
        y -= 300 * s * t;
        tilt += t * 7;
      }
      if (dish.falling) {
        y += 420 * s * t * t;
        tilt += t * 2;
      }
    }
    c.save();
    c.translate(x, y);
    c.rotate(tilt);
    if (dish.morphTime > 0) {
      final pulse = 1 + math.sin((1.2 - dish.morphTime) * math.pi / 1.2) * .09;
      c.scale(pulse);
    }
    final color = Color.lerp(
      dishColors[dish.id],
      const Color(0xFFFF7956),
      dish.hot ? .45 : 0,
    )!;
    final dark = Color.lerp(color, circusInk, .22)!;
    final light = Color.lerp(color, Colors.white, .32)!;
    _stroke.strokeWidth = 2.5 * s;
    final depth = dish.kind == DishKind.bowl ? r * .65 : r * .34;
    // Rotate around the point where the underside rests on the pole.
    final underside = dish.kind == DishKind.tray
        ? -r * .34 + r * .13 + 8 * s
        : (12 * s - depth) / 4;
    c.translate(0, -underside);
    if (dish.kind == DishKind.tray) {
      _tray(c, dish, r, s, color, dark, light);
    } else {
      final rr = dish.kind == DishKind.bowl ? r * .86 : r;
      final body = Path()
        ..moveTo(-rr, -depth)
        ..cubicTo(-rr * .78, 4 * s, rr * .78, 4 * s, rr, -depth)
        ..close();
      final top = Rect.fromCenter(
        center: Offset(0, -depth),
        width: rr * 2,
        height: rr * .47,
      );
      _dangerOutline(
        c,
        Path.combine(PathOperation.union, body, Path()..addOval(top)),
        dish,
        s,
      );
      c.drawPath(body, Paint()..color = dark);
      if (dish.kind == DishKind.bowl) {
        _bowlStripes(c, body, dish.surfaceAngle, top, underside, s);
      }
      c.drawPath(body, _stroke);
      c.drawOval(top, Paint()..color = light);
      c.drawOval(top, _stroke);
      c.drawOval(top.deflate(6 * s), Paint()..color = color);
      c.drawOval(
        top.deflate(5 * s),
        Paint()
          ..color = circusCream
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * s,
      );
      for (var i = 0; i < 10; i++) {
        final a = dish.angle + i * math.pi / 5;
        c.drawOval(
          Rect.fromCenter(
            center: Offset(
              math.cos(a) * rr * .83,
              -depth + math.sin(a) * rr * .16,
            ),
            width: 4 * s,
            height: 2.5 * s,
          ),
          Paint()..color = circusCream,
        );
      }
    }
    _face(c, Offset(0, -depth), r, s, dish);
    if (dish.slow || dish.hot) {
      _text(
        c,
        dish.hot ? '!!' : '!',
        Offset(r * .8, -depth - r * .42),
        21 * s,
        dish.hot ? const Color(0xFFD94F37) : const Color(0xFFCF8B25),
      );
    }
    // Rotating rim marks above provide speed; arcs give a gentle comic flourish.
    final motion = Paint()
      ..color = circusInk.withValues(alpha: .5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * s
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 2; i++) {
      c.drawArc(
        Rect.fromCenter(
          center: Offset(0, -depth),
          width: r * (2.12 + i * .13),
          height: r * (.65 + i * .13),
        ),
        dish.angle * .12 + i * math.pi,
        .45 + dish.speedFraction * .3,
        false,
        motion,
      );
    }
    if (dish.morphTime > 0) {
      for (var i = 0; i < 5; i++) {
        final a = i * math.pi * .4 + model.animationTime;
        _star(
          c,
          Offset(math.cos(a) * r * 1.05, -depth + math.sin(a) * r * .7),
          4.5 * s,
          const Color(0xFFFFE599),
        );
      }
    }
    c.restore();
  }

  void _dangerOutline(Canvas c, Path silhouette, CircusDish dish, double s) {
    final danger = dish.fallWarning.clamp(0.0, 1.0);
    if (danger < .01 || model.state != ShowState.playing) return;
    final red = const Color(0xFFEE332E);
    final strength = math.sqrt(danger);
    c.drawPath(
      silhouette,
      Paint()
        ..color = red.withValues(alpha: .65 * strength)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (10 + 4 * strength) * s
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * s),
    );
    c.drawPath(
      silhouette,
      Paint()
        ..color = red.withValues(alpha: .95 * strength)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (5 + 3 * strength) * s,
    );
  }

  void _bowlStripes(
    Canvas c,
    Path silhouette,
    double angle,
    Rect rim,
    double bottom,
    double s,
  ) {
    c.save();
    c.clipPath(silhouette);
    final paint = Paint()..style = PaintingStyle.stroke;
    final path = Path();
    for (final stripe in BowlStripe.project(angle)) {
      // Bend from the front rim toward a narrow foot, keeping x = 0 vertical.
      final x = rim.width * .5 * stripe.x;
      final y = rim.center.dy + rim.height * .5 * stripe.front;
      final h = bottom - y;
      path
        ..reset()
        ..moveTo(x, y)
        ..cubicTo(
          x * .9,
          y + h * .54,
          x * .48,
          bottom - h * .12,
          x * .15,
          bottom,
        );
      final fade = math.min(1.0, stripe.front * 4);
      final alpha = (stripe.accent ? .95 : .8) * fade;
      final width = (stripe.accent ? 4.2 : 3.5) * s * math.sqrt(stripe.front);
      paint
        ..color = circusCream.withValues(alpha: alpha)
        ..strokeWidth = width;
      c.drawPath(path, paint);
    }
    c.restore();
  }

  void _tray(
    Canvas c,
    CircusDish dish,
    double r,
    double s,
    Color color,
    Color dark,
    Color light,
  ) {
    Offset project(double x, double z, [double dy = 0]) => Offset(
      x * math.cos(dish.angle) - z * math.sin(dish.angle),
      (x * math.sin(dish.angle) + z * math.cos(dish.angle)) * .27 -
          r * .34 +
          dy,
    );
    final corners = [
      project(-r * .90, -r * .56),
      project(r * .90, -r * .56),
      project(r * .90, r * .56),
      project(-r * .90, r * .56),
    ];
    final body = Path()
      ..addPolygon(corners.map((p) => p + Offset(0, 8 * s)).toList(), true);
    final top = Path()..addPolygon(corners, true);
    _dangerOutline(c, Path.combine(PathOperation.union, body, top), dish, s);
    c.drawPath(body, Paint()..color = dark);
    c.drawPath(body, _stroke);
    c.drawPath(top, Paint()..color = light);
    c.drawPath(top, _stroke);
    final inset = Path()
      ..addPolygon([
        project(-r * .76, -r * .43),
        project(r * .76, -r * .43),
        project(r * .76, r * .43),
        project(-r * .76, r * .43),
      ], true);
    c.drawPath(inset, Paint()..color = color);
    c.drawPath(
      inset,
      Paint()
        ..color = circusCream
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s,
    );
    for (final sign in [-1, 1]) {
      final a = project(sign * r * .91, -r * .22);
      final b = project(sign * r * 1.06, -r * .22);
      final d = project(sign * r * 1.06, r * .22);
      final e = project(sign * r * .91, r * .22);
      c.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(d.dx, d.dy)
          ..lineTo(e.dx, e.dy),
        _stroke,
      );
    }
  }

  void _face(Canvas c, Offset center, double r, double s, CircusDish dish) {
    c.save();
    c.translate(center.dx, center.dy);
    final eye = Paint()
      ..color = circusInk
      ..strokeWidth = 2.2 * s
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final sign in [-1, 1]) {
      final x = sign * r * .22;
      c.drawOval(
        Rect.fromCenter(
          center: Offset(sign * r * .35, 5 * s),
          width: 10 * s,
          height: 5 * s,
        ),
        Paint()..color = const Color(0xFFEB927C).withValues(alpha: .75),
      );
      if (dish.slow) {
        c.drawOval(
          Rect.fromCenter(center: Offset(x, 0), width: 3.2 * s, height: 5 * s),
          Paint()..color = circusInk,
        );
        c.drawLine(
          Offset(x - sign * 4 * s, -6 * s),
          Offset(x + sign * 3 * s, -9 * s),
          eye,
        );
      } else if (dish.hot) {
        c.drawLine(Offset(x - 3 * s, -3 * s), Offset(x + 3 * s, 3 * s), eye);
        c.drawLine(Offset(x - 3 * s, 3 * s), Offset(x + 3 * s, -3 * s), eye);
      } else {
        c.drawArc(
          Rect.fromCenter(
            center: Offset(x, 2 * s),
            width: 7 * s,
            height: 8 * s,
          ),
          math.pi,
          math.pi,
          false,
          eye,
        );
      }
    }
    if (dish.hot) {
      c.drawOval(
        Rect.fromCenter(center: Offset(0, 6 * s), width: 6 * s, height: 7 * s),
        Paint()..color = circusInk,
      );
    } else {
      final mouth = Path()
        ..moveTo(-5 * s, 4 * s)
        ..quadraticBezierTo(0, dish.slow ? -1 * s : 14 * s, 5 * s, 4 * s);
      c.drawPath(mouth, eye);
    }
    c.restore();
  }

  MonkeyFrame monkeyFrame(StageGeometry g) {
    final s = g.scale, h = 64 * s * MonkeyRoam.depth(model);
    final home = Offset(g.size.width * .065, g.size.height * .66);
    final stageTime = math.max(0.0, model.elapsed - (model.act >= 3 ? 60 : 30));
    final running = model.act >= 3;
    final time = MonkeyRoam.clock(stageTime, running);
    final pace = running ? math.pi / MonkeyRoam.crossingSeconds : 1.0;
    final stagePos = Offset(
      home.dx +
          g.size.width *
              (running ? .83 : .28) *
              (1 - math.cos(time * pace)) /
              2,
      g.baseY - 10 * s - MonkeyRoam.jump(stageTime, running) * s,
    );
    var foot = model.act >= 2
        ? Offset.lerp(home, stagePos, ((model.elapsed - 30) / .32).clamp(0, 1))!
        : home;
    var pose = MonkeyPose.sit;
    double phase = 0;
    if (model.act >= 2) {
      pose = MonkeyPose.walk;
      phase = time * 8;
    }
    if (running) {
      final local = stageTime % 9;
      pose = local < 6
          ? MonkeyPose.jump
          : local < 7.3
          ? MonkeyPose.look
          : MonkeyPose.raise;
      phase = (stageTime % MonkeyRoam.jumpSeconds) / MonkeyRoam.jumpSeconds;
    }
    final toward = model.target >= 0
        ? Offset(g.x(model.target) - h * .32, g.baseY - 7 * s)
        : foot;
    double progress = 0;
    if (model.monkey == MonkeyPhase.entering) {
      progress = Curves.easeInOut.transform(
        (model.monkeyTime / 1.2).clamp(0, 1),
      );
    }
    if (model.monkey == MonkeyPhase.shaking) progress = 1;
    if (model.monkey == MonkeyPhase.leaving) {
      progress =
          1 - Curves.easeInOut.transform((model.monkeyTime / 1.2).clamp(0, 1));
    }
    if (model.monkey == MonkeyPhase.warning) {
      pose = MonkeyPose.raise;
      foot = Offset(foot.dx, g.baseY - 10 * s);
    }
    final approachFacing = toward.dx >= foot.dx ? 1.0 : -1.0;
    final exitFacing = foot.dx >= toward.dx ? 1.0 : -1.0;
    if (progress > 0) {
      foot = Offset.lerp(Offset(foot.dx, g.baseY - 7 * s), toward, progress)!;
      pose = model.monkey == MonkeyPhase.entering && progress < .7
          ? MonkeyPose.walk
          : MonkeyPose.reach;
      phase = model.monkeyTime * 8;
    }
    List<Offset>? hands;
    if (model.attacking && model.target >= 0) {
      pose = MonkeyPose.brace;
      phase = model.animationTime * 12;
      final id = model.target, length = g.baseY - 7 * s - g.topY(id);
      final bend = _poleShake(g, model.dishes[id]);
      hands = [
        g.polePoint(id, h * .43 / length, bend),
        g.polePoint(id, h * .54 / length, bend),
      ];
    }
    if (model.monkey == MonkeyPhase.entering &&
        progress > .85 &&
        model.target >= 0) {
      final id = model.target,
          length = g.baseY - 7 * s - g.topY(id),
          bend = _poleShake(g, model.dishes[id]);
      final p = ((progress - .85) / .15).clamp(0.0, 1.0);
      final targets = [
        g.polePoint(id, h * .43 / length, bend),
        g.polePoint(id, h * .54 / length, bend),
      ];
      hands = [
        Offset.lerp(foot + Offset(h * .24, -h * .48), targets[0], p)!,
        Offset.lerp(foot + Offset(h * .38, -h * .54), targets[1], p)!,
      ];
    }
    if (model.monkey == MonkeyPhase.leaving) {
      pose = model.monkeyDefended && model.monkeyTime < .4
          ? MonkeyPose.sheepish
          : MonkeyPose.walk;
      phase = model.monkeyTime * 8;
    }
    return MonkeyFrame(
      foot: foot,
      height: h,
      pose: pose,
      phase: phase,
      facing: model.monkey == MonkeyPhase.leaving
          ? exitFacing
          : model.monkey == MonkeyPhase.entering && progress < .7
          ? approachFacing
          : progress > 0
          ? 1
          : math.sin(time * pace) >= 0
          ? 1
          : -1,
      hands: hands,
    );
  }

  void _drawMonkey(Canvas c, StageGeometry g, {bool handsOnly = false}) {
    final frame = monkeyFrame(g);
    CircusMonkey.draw(
      c,
      frame,
      portrait: monkeyImage,
      heads: monkeyHeads,
      handsOnly: handsOnly,
    );
  }

  List<Offset> dangerTickCenters(StageGeometry g, CircusDish d) {
    final r = g.radius, s = g.scale;
    final depth = d.kind == DishKind.bowl ? r * .65 : r * .34;
    final underside = d.kind == DishKind.tray
        ? -r * .34 + r * .13 + 8 * s
        : (12 * s - depth) / 4;
    final points = <Offset>[];
    for (final x in [-r, r]) {
      for (final y in [-depth - r * .24, 0.0]) {
        points.add(
          Offset(
            g.x(d.id) +
                x * math.cos(d.tilt) -
                (y - underside) * math.sin(d.tilt),
            g.topY(d.id) +
                x * math.sin(d.tilt) +
                (y - underside) * math.cos(d.tilt),
          ),
        );
      }
    }
    final top = points.map((p) => p.dy).reduce(math.min);
    // Screen-upright marks with a reserved HUD band and per-dish horizontal lane.
    final x = g.x(d.id);
    final nearHud =
        x - 24 < 190 * s ||
        (x - g.size.width / 2).abs() < 85 * s + 24 ||
        x + 24 > g.size.width - 250 * s;
    final y = (top - 15).clamp(nearHud ? 70 * s + 12 : 18.0, g.baseY - 75 * s);
    return [
      Offset(g.x(d.id) - 19, y + 3),
      Offset(g.x(d.id), y - 3),
      Offset(g.x(d.id) + 19, y + 3),
    ];
  }

  void _dangerTicks(Canvas c, StageGeometry g, CircusDish d) {
    if (d.fallWarning < .01 || model.state != ShowState.playing) return;
    final strength = math.sqrt(d.fallWarning.clamp(0, 1));
    final centers = dangerTickCenters(g, d);
    for (var i = 0; i < 3; i++) {
      final length = 12 + 5 * strength;
      final a = centers[i] + Offset((i - 1) * 2, -length / 2),
          b = centers[i] + Offset(-(i - 1) * 2, length / 2);
      c.drawLine(
        a,
        b,
        Paint()
          ..color = circusInk
          ..strokeWidth = 8 + strength
          ..strokeCap = StrokeCap.round,
      );
      c.drawLine(
        a,
        b,
        Paint()
          ..color = circusCream
          ..strokeWidth = 6 + strength
          ..strokeCap = StrokeCap.round,
      );
      c.drawLine(
        a,
        b,
        Paint()
          ..color = const Color(0xFFEB332B)
          ..strokeWidth = 3 + strength
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _star(Canvas c, Offset center, double radius, Color color) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final r = i.isEven ? radius : radius * .45;
      final p = center + Offset(math.cos(a) * r, math.sin(a) * r);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    c.drawPath(path, Paint()..color = color);
  }

  void _text(
    Canvas c,
    String text,
    Offset center,
    double fontSize,
    Color color, {
    double? maxWidth,
  }) {
    final p = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'NotoSansKR',
          fontSize: fontSize,
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (maxWidth != null && p.width > maxWidth) {
      c.save();
      c.translate(center.dx, center.dy);
      c.scale(maxWidth / p.width);
      p.paint(c, Offset(-p.width / 2, -p.height / 2));
      c.restore();
    } else {
      p.paint(c, center - Offset(p.width / 2, p.height / 2));
    }
    p.dispose();
  }

  @override
  bool shouldRepaint(CircusPainter oldDelegate) => true;
}
