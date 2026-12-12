import 'package:flutter/material.dart';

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
