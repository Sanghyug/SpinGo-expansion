import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:flutter/material.dart';

enum MonkeyPose { sit, walk, jump, look, raise, reach, brace, sheepish }

class MonkeyFrame {
  const MonkeyFrame({
    required this.foot,
    required this.height,
    required this.pose,
    this.phase = 0,
    this.facing = 1,
    this.hands,
  });
  final Offset foot;
  final double height, phase, facing;
  final MonkeyPose pose;
  final List<Offset>? hands;
}

/// Articulated body with the existing portrait; profile is separately drawn.
class CircusMonkey {
  static final headBounds = <String, Rect>{
    'front': Rect.fromLTRB(52, 96, 1195, 1148),
    'profile_right': Rect.fromLTRB(221, 92, 1060, 1142),
    'three_quarter_right': Rect.fromLTRB(114, 91, 1139, 1151),
  };

  static const ink = Color(0xFF582809),
      fur = Color(0xFFB86631),
      cream = Color(0xFFFFD3A0);
  static void draw(
    Canvas canvas,
    MonkeyFrame f, {
    ui.Image? portrait,
    Map<String, ui.Image> heads = const {},
    bool handsOnly = false,
  }) {
    final h = f.height;
    final held = f.hands?.map((p) {
      final local = (p - f.foot) / h;
      return Offset(local.dx * f.facing, local.dy);
    }).toList();
    canvas.save();
    canvas.translate(f.foot.dx, f.foot.dy);
    canvas.scale(h / 100 * f.facing, h / 100);
    final c = _CharacterCanvas(canvas);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void limb(Offset a, Offset b, Offset d, {bool back = false}) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(b.dx, b.dy, d.dx, d.dy);
      c.drawPath(path, stroke..strokeWidth = .10);
      c.drawPath(
        path,
        Paint()
          ..color = back ? const Color(0xFFAE602D) : fur
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = .067,
      );
    }

    void hand(Offset p) {
      c.drawOval(
        Rect.fromCenter(center: p, width: .145, height: .105),
        Paint()..color = cream,
      );
      c.drawOval(
        Rect.fromCenter(center: p, width: .145, height: .105),
        stroke..strokeWidth = .016,
      );
      for (var i = 0; i < 3; i++) {
        c.drawLine(
          p + Offset(-.035 + i * .03, -.035),
          p + Offset(-.025 + i * .03, -.004),
          stroke..strokeWidth = .009,
        );
      }
    }

    if (handsOnly) {
      if (held != null) {
        for (final p in held) {
          hand(p);
        }
      }
      c.restore();
      return;
    }
    final seated = f.pose == MonkeyPose.sit;
    final air = f.pose == MonkeyPose.jump;
    final moving = f.pose == MonkeyPose.walk;
    final sway = f.pose == MonkeyPose.brace ? math.sin(f.phase) * .035 : 0.0;
    final crouch = seated
        ? .10
        : air
        ? (f.phase < .15 || f.phase > .85 ? .055 : 0.0)
        : 0.0;
    final torso = Offset(sway, -.38 + crouch);
    // Curled tail stays part of the silhouette while limbs change pose.
    final tail = Path()
      ..moveTo(-.08, -.23)
      ..cubicTo(-.50, -.05, -.55, -.44, -.34, -.40)
      ..cubicTo(-.20, -.37, -.31, -.23, -.36, -.31);
    c.drawPath(tail, stroke..strokeWidth = .095);
    c.drawPath(
      tail,
      Paint()
        ..color = fur
        ..style = PaintingStyle.stroke
        ..strokeWidth = .061
        ..strokeCap = StrokeCap.round,
    );
    final stride = moving ? math.sin(f.phase) * .17 : 0.0;
    final feet = <Offset>[
      Offset(
        seated ? -.26 : -.13 + stride,
        air && f.phase > .15 && f.phase < .85 ? -.13 : 0,
      ),
      Offset(
        seated ? .25 : .15 - stride,
        air && f.phase > .15 && f.phase < .85 ? -.10 : 0,
      ),
    ];
    for (var i = 0; i < 2; i++) {
      final hip = torso + Offset(i == 0 ? -.075 : .075, .16);
      final knee = seated
          ? Offset(i == 0 ? -.25 : .24, -.12)
          : Offset(
              (hip.dx + feet[i].dx) / 2 + (i == 0 ? -.045 : .045),
              -.12 -
                  (moving ? math.max(0, (i == 0 ? stride : -stride)) * .35 : 0),
            );
      limb(hip, knee, feet[i], back: i == 0);
      c.drawOval(
        Rect.fromCenter(
          center: feet[i] + const Offset(.02, 0),
          width: .19,
          height: .073,
        ),
        Paint()..color = cream,
      );
      c.drawOval(
        Rect.fromCenter(
          center: feet[i] + const Offset(.02, 0),
          width: .19,
          height: .073,
        ),
        stroke..strokeWidth = .018,
      );
    }
    final coat = Path()
      ..moveTo(torso.dx - .13, torso.dy - .13)
      ..quadraticBezierTo(
        torso.dx,
        torso.dy - .20,
        torso.dx + .13,
        torso.dy - .13,
      )
      ..lineTo(torso.dx + .16, torso.dy + .17)
      ..quadraticBezierTo(
        torso.dx,
        torso.dy + .23,
        torso.dx - .16,
        torso.dy + .17,
      )
      ..close();
    c.drawPath(coat, Paint()..color = const Color(0xFFDF382C));
    c.drawPath(coat, stroke..strokeWidth = .022);
    c.drawLine(
      torso + const Offset(0, -.12),
      torso + const Offset(0, .18),
      Paint()
        ..color = const Color(0xFFFFD16D)
        ..strokeWidth = .025,
    );
    for (final y in [-.02, .08]) {
      c.drawLine(
        torso + Offset(-.065, y),
        torso + Offset(.065, y),
        Paint()
          ..color = const Color(0xFFFFD16D)
          ..strokeWidth = .025
          ..strokeCap = StrokeCap.round,
      );
    }
    final shoulderL = torso + const Offset(-.12, -.07),
        shoulderR = torso + const Offset(.12, -.07);
    Offset left, right;
    if (held != null) {
      left = held[0];
      right = held[1];
    } else if (f.pose == MonkeyPose.raise) {
      left = torso + const Offset(-.42, -.48);
      right = torso + const Offset(.42, -.48);
    } else if (air) {
      left = torso + Offset(-.40, -.28 * math.sin(math.pi * f.phase));
      right = torso + Offset(.40, -.28 * math.sin(math.pi * f.phase));
    } else if (f.pose == MonkeyPose.reach) {
      left = torso + const Offset(.24, -.10);
      right = torso + const Offset(.38, -.16);
    } else if (f.pose == MonkeyPose.sheepish) {
      left = torso + const Offset(-.24, -.27);
      right = torso + const Offset(.22, .12);
    } else if (moving) {
      left = torso + Offset(-.16 + stride * .8, .15);
      right = torso + Offset(.16 - stride * .8, .15);
    } else {
      left = torso + const Offset(-.20, .13);
      right = torso + const Offset(.20, .13);
    }
    limb(
      shoulderL,
      (shoulderL + left) / 2 + const Offset(-.09, .025),
      left,
      back: true,
    );
    limb(shoulderR, (shoulderR + right) / 2 + const Offset(.07, .025), right);
    c.save();
    c.translate(torso.dx, crouch);
    if (f.pose == MonkeyPose.sheepish) c.rotate(-.13);
    final view = moving
        ? 'profile_right'
        : air || f.pose == MonkeyPose.reach || f.pose == MonkeyPose.brace
        ? 'three_quarter_right'
        : f.pose == MonkeyPose.look
        ? (math.sin(f.phase) < -.3
              ? 'front'
              : math.sin(f.phase) > .3
              ? 'profile_right'
              : 'three_quarter_right')
        : 'front';
    final image = heads[view];
    if (image != null) {
      final bounds = headBounds[view]!;
      // Preserve each view's aspect ratio and align the neck, not PNG whitespace.
      const height = .60;
      final width = height * bounds.width / bounds.height;
      c.drawImageRect(
        image,
        bounds,
        Rect.fromLTWH(-width / 2, -1.02, width, height),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else if (portrait != null) {
      c.drawImageRect(
        portrait,
        Rect.fromLTWH(
          portrait.width * .19,
          portrait.height * .025,
          portrait.width * .56,
          portrait.height * .52,
        ),
        const Rect.fromLTWH(-.36, -1.01, .73, .58),
        Paint(),
      );
    }
    c.restore();
    if (held == null) {
      hand(left);
      hand(right);
    }
    c.restore();
  }
}

// Use a 100-unit mesh instead of subpixel unit shapes. This keeps Android
// Impeller's oval/path tessellation round at large device pixel ratios.
class _CharacterCanvas {
  _CharacterCanvas(this.canvas);
  final Canvas canvas;
  static final matrix = Float64List.fromList([
    100,
    0,
    0,
    0,
    0,
    100,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
  ]);
  Rect rect(Rect r) =>
      Rect.fromLTRB(r.left * 100, r.top * 100, r.right * 100, r.bottom * 100);
  Paint paint(Paint p) => Paint()
    ..color = p.color
    ..style = p.style
    ..strokeWidth = p.strokeWidth * 100
    ..strokeCap = p.strokeCap
    ..strokeJoin = p.strokeJoin
    ..filterQuality = p.filterQuality;
  void save() => canvas.save();
  void restore() => canvas.restore();
  void translate(double x, double y) => canvas.translate(x * 100, y * 100);
  void scale(double x, [double? y]) => canvas.scale(x, y);
  void rotate(double angle) => canvas.rotate(angle);
  void drawPath(Path p, Paint ink) =>
      canvas.drawPath(p.transform(matrix), paint(ink));
  void clipPath(Path p) => canvas.clipPath(p.transform(matrix));
  void drawLine(Offset a, Offset b, Paint ink) =>
      canvas.drawLine(a * 100, b * 100, paint(ink));
  void drawOval(Rect r, Paint ink) => canvas.drawOval(rect(r), paint(ink));
  void drawArc(Rect r, double start, double sweep, bool center, Paint ink) =>
      canvas.drawArc(rect(r), start, sweep, center, paint(ink));
  void drawRRect(RRect r, Paint ink) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      rect(r.outerRect),
      Radius.elliptical(r.tlRadiusX * 100, r.tlRadiusY * 100),
    ),
    paint(ink),
  );
  void drawImageRect(ui.Image image, Rect src, Rect dst, Paint ink) =>
      canvas.drawImageRect(image, src, rect(dst), paint(ink));
}
