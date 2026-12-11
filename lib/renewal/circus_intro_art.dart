import 'package:flutter/material.dart';
import 'circus_painter.dart';

/// Backlit performer; normalized coordinates keep props within its own bounds.
class BackstagePerformer extends CustomPainter {
  const BackstagePerformer();
  @override
  void paint(Canvas canvas, Size size) {
    final c = canvas;
    c.save();
    c.scale(size.width / 300, size.height / 440);
    final ink = Paint()..color = const Color(0xFF291711);
    final edge = Paint()
      ..color = const Color(0xFFD39A57)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    void shape(Path p) {
      c.drawPath(p, ink);
      c.drawPath(p, edge);
    }

    // Feet and trousers.
    shape(
      Path()
        ..moveTo(98, 280)
        ..lineTo(163, 280)
        ..lineTo(170, 418)
        ..lineTo(193, 428)
        ..lineTo(193, 436)
        ..lineTo(143, 436)
        ..lineTo(131, 326)
        ..lineTo(118, 436)
        ..lineTo(68, 436)
        ..lineTo(69, 428)
        ..lineTo(92, 417)
        ..close(),
    );
    // Tailcoat shoulders, sleeves and lowered plate-holding hand.
    shape(
      Path()
        ..moveTo(110, 134)
        ..lineTo(147, 134)
        ..lineTo(179, 153)
        ..lineTo(196, 222)
        ..lineTo(176, 237)
        ..lineTo(155, 187)
        ..lineTo(167, 303)
        ..lineTo(132, 286)
        ..lineTo(94, 306)
        ..lineTo(100, 196)
        ..lineTo(76, 232)
        ..lineTo(31, 221)
        ..lineTo(36, 206)
        ..lineTo(64, 207)
        ..lineTo(86, 153)
        ..close(),
    );
    c.drawOval(const Rect.fromLTWH(24, 202, 25, 20), ink);
    // Raised arm grips an upright spinning rod.
    shape(
      Path()
        ..moveTo(167, 169)
        ..lineTo(184, 183)
        ..lineTo(212, 149)
        ..lineTo(209, 121)
        ..quadraticBezierTo(216, 111, 225, 121)
        ..lineTo(229, 158)
        ..lineTo(192, 213)
        ..lineTo(176, 213)
        ..close(),
    );
    c.drawOval(const Rect.fromLTWH(208, 113, 23, 25), ink);
    // Head and top hat silhouette.
    c.drawOval(const Rect.fromLTWH(102, 73, 55, 65), ink);
    c.drawOval(const Rect.fromLTWH(148, 97, 14, 18), ink);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(99, 25, 58, 59),
        const Radius.circular(7),
      ),
      ink,
    );
    c.drawOval(const Rect.fromLTWH(87, 73, 80, 14), ink);
    c.drawLine(
      const Offset(105, 66),
      const Offset(154, 66),
      Paint()
        ..color = const Color(0xFF70432C)
        ..strokeWidth = 5,
    );
    // Separate, readable plate and rod props in both hands.
    final rod = Paint()
      ..color = const Color(0xFF291711)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    c.drawLine(const Offset(219, 122), const Offset(219, 61), rod);
    c.drawOval(const Rect.fromLTWH(176, 48, 87, 17), ink);
    c.drawArc(const Rect.fromLTWH(178, 47, 83, 17), 0, 3.14, false, edge);
    c.drawLine(const Offset(35, 211), const Offset(5, 184), rod);
    c.drawOval(const Rect.fromLTWH(1, 176, 62, 13), ink);
    c.drawArc(const Rect.fromLTWH(2, 175, 60, 13), 0, 3.14, false, edge);
    c.restore();
  }

  @override
  bool shouldRepaint(covariant BackstagePerformer oldDelegate) => false;
}

class TutorialDishArt extends CustomPainter {
  const TutorialDishArt({required this.broken});
  final bool broken;
  @override
  void paint(Canvas c, Size size) {
    final scale = (size.width / 640 < size.height / 420)
        ? size.width / 640
        : size.height / 420;
    c.save();
    c.translate(
      (size.width - 640 * scale) / 2,
      (size.height - 420 * scale) / 2,
    );
    c.scale(scale);
    final line = Paint()
      ..color = circusInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    void path(Path p, Color color) {
      c.drawPath(p, Paint()..color = color);
      c.drawPath(p, line);
    }

    void pole(double x, double top) {
      c.drawLine(Offset(x, top), Offset(x, 350), line..strokeWidth = 10);
      c.drawLine(
        Offset(x, top),
        Offset(x, 350),
        Paint()
          ..color = const Color(0xFFEFC473)
          ..strokeWidth = 4,
      );
      line.strokeWidth = 5;
      c.drawOval(
        Rect.fromCenter(center: Offset(x, 358), width: 64, height: 18),
        Paint()..color = const Color(0xFFE9BF81),
      );
    }

    if (broken) {
      pole(180, 110);
      c.save();
      c.translate(180, 100);
      c.rotate(-.3);
      c.drawOval(
        const Rect.fromLTWH(-78, -22, 156, 44),
        Paint()..color = const Color(0xFFF2AAA1),
      );
      c.drawOval(const Rect.fromLTWH(-78, -22, 156, 44), line);
      c.restore();
      final arrow = Path()
        ..moveTo(300, 112)
        ..quadraticBezierTo(408, 145, 402, 255)
        ..moveTo(380, 234)
        ..lineTo(402, 262)
        ..lineTo(425, 237);
      c.drawPath(
        arrow,
        Paint()
          ..color = circusCoral
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round,
      );
      path(
        Path()
          ..moveTo(310, 315)
          ..lineTo(368, 286)
          ..lineTo(391, 320)
          ..lineTo(355, 346)
          ..close(),
        const Color(0xFFF2AAA1),
      );
      path(
        Path()
          ..moveTo(407, 292)
          ..lineTo(459, 313)
          ..lineTo(431, 355)
          ..lineTo(399, 330)
          ..close(),
        const Color(0xFFF2AAA1),
      );
      path(
        Path()
          ..moveTo(380, 356)
          ..lineTo(410, 367)
          ..lineTo(395, 392)
          ..lineTo(361, 381)
          ..close(),
        const Color(0xFFF2AAA1),
      );
      for (final x in [140.0, 180.0, 220.0]) {
        c.drawLine(
          Offset(x, 48),
          Offset(x + (x - 180) * .16, 25),
          Paint()
            ..color = circusCoral
            ..strokeWidth = 7
            ..strokeCap = StrokeCap.round,
        );
      }
    } else {
      pole(200, 195);
      pole(455, 155);
      path(
        Path()
          ..moveTo(100, 136)
          ..quadraticBezierTo(115, 238, 200, 238)
          ..quadraticBezierTo(285, 238, 300, 136)
          ..close(),
        const Color(0xFF8CCECB),
      );
      c.drawOval(
        const Rect.fromLTWH(100, 110, 200, 53),
        Paint()..color = const Color(0xFFD8F0D9),
      );
      c.drawOval(const Rect.fromLTWH(100, 110, 200, 53), line);
      path(
        Path()
          ..moveTo(350, 126)
          ..lineTo(516, 99)
          ..lineTo(563, 145)
          ..lineTo(397, 176)
          ..close(),
        const Color(0xFFE8AE68),
      );
      path(
        Path()
          ..moveTo(350, 112)
          ..lineTo(516, 85)
          ..lineTo(563, 131)
          ..lineTo(397, 162)
          ..close(),
        const Color(0xFFFFD995),
      );
      c.drawLine(
        const Offset(374, 116),
        const Offset(505, 96),
        line..strokeWidth = 3,
      );
      for (final x in [175.0, 225.0, 435.0, 475.0]) {
        c.drawArc(
          Rect.fromLTWH(x - 25, 55, 50, 22),
          3.3,
          2.6,
          false,
          Paint()
            ..color = circusCoral
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4,
        );
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant TutorialDishArt oldDelegate) =>
      broken != oldDelegate.broken;
}
