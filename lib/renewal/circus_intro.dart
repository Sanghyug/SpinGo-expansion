import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../sound_manager.dart';
import 'circus_monkey.dart';
import 'circus_painter.dart';

class CircusIntro extends StatefulWidget {
  const CircusIntro({
    super.key,
    required this.onStart,
    this.enableAudio = true,
  });
  final Future<void> Function() onStart;
  final bool enableAudio;
  @override
  State<CircusIntro> createState() => _CircusIntroState();
}

class _CircusIntroState extends State<CircusIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();
  ui.Image? portrait;
  bool starting = false, muted = SoundManager.isMuted;
  @override
  void initState() {
    super.initState();
    unawaited(loadPortrait());
  }

  Future<void> loadPortrait() async {
    final data = await rootBundle.load('assets/renewal/monkey.png');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    codec.dispose();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() => portrait = frame.image);
  }

  @override
  void dispose() {
    animation.dispose();
    portrait?.dispose();
    super.dispose();
  }

  Future<void> start() async {
    if (starting) return;
    setState(() => starting = true);
    try {
      await widget.onStart();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('무대를 준비하지 못했어요. 다시 눌러 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => starting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('intro'),
    backgroundColor: const Color(0xFFB85C49),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth < box.maxHeight) {
            return const Center(
              child: Text(
                '가로로 돌리면 서커스가 열려요',
                style: TextStyle(color: circusCream, fontSize: 21),
              ),
            );
          }
          final s = math.min(box.maxHeight / 450, box.maxWidth / 900);
          return Stack(
            fit: StackFit.expand,
            children: [
              const Image(
                image: AssetImage('assets/renewal/circus_stage.png'),
                fit: BoxFit.cover,
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x22894432),
                      Color(0x005E3429),
                      Color(0x995E3429),
                    ],
                  ),
                ),
              ),
              Column(
                children: [
                  SizedBox(height: 12 * s),
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        'SpinGo',
                        style: TextStyle(
                          fontSize: 76 * s,
                          height: 1.1,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          foreground: Paint()
                            ..color = circusInk
                            ..style = PaintingStyle.stroke
                            ..strokeWidth = 7 * s,
                        ),
                      ),
                      Text(
                        'SpinGo',
                        style: TextStyle(
                          fontSize: 76 * s,
                          height: 1.1,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          color: circusCream,
                          shadows: [
                            Shadow(
                              color: const Color(0xFFCE5B43),
                              offset: Offset(0, 5 * s),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '꼬마 서커스',
                    style: TextStyle(
                      fontSize: 15 * s,
                      letterSpacing: 4 * s,
                      fontWeight: FontWeight.w800,
                      color: circusCream,
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: SizedBox(
                        width: 600 * s,
                        child: AnimatedBuilder(
                          animation: animation,
                          builder: (context, _) => CustomPaint(
                            key: const Key('intro-hero'),
                            painter: IntroHero(animation.value, portrait),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 280 * s,
                    height: math.max(48, 54 * s),
                    child: FilledButton(
                      key: const Key('intro-start'),
                      onPressed: starting ? null : start,
                      style: FilledButton.styleFrom(
                        backgroundColor: circusCoral,
                        foregroundColor: Colors.white,
                        elevation: 5,
                        shadowColor: circusInk,
                        side: BorderSide(color: circusCream, width: 3 * s),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22 * s),
                        ),
                      ),
                      child: Text(
                        starting ? '준비 중…' : '게임 시작하기',
                        style: TextStyle(
                          fontSize: 20 * s,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 17 * s),
                  Text(
                    '© 2026 BamnamuLab. All rights reserved.',
                    key: const Key('copyright'),
                    style: TextStyle(
                      color: circusCream,
                      fontSize: math.max(10, 11 * s),
                    ),
                  ),
                  SizedBox(height: 11 * s),
                ],
              ),
              Positioned(
                left: 16 * s,
                bottom: 15 * s,
                child: IconButton(
                  tooltip: muted ? '소리 켜기' : '소리 끄기',
                  onPressed: () async {
                    if (widget.enableAudio) await SoundManager.toggleMute();
                    if (mounted) {
                      setState(
                        () => muted = widget.enableAudio
                            ? SoundManager.isMuted
                            : !muted,
                      );
                    }
                  },
                  style: IconButton.styleFrom(
                    backgroundColor: circusCream,
                    foregroundColor: circusInk,
                  ),
                  icon: Icon(
                    muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class IntroHero extends CustomPainter {
  const IntroHero(this.time, this.portrait);
  final double time;
  final ui.Image? portrait;
  @override
  void paint(Canvas c, Size size) {
    final s = math.min(size.height / 165, size.width / 480),
        cx = size.width / 2,
        base = size.height * .91;
    c.drawOval(
      Rect.fromCenter(center: Offset(cx, base), width: 350 * s, height: 26 * s),
      Paint()..color = circusInk.withValues(alpha: .24),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, base - 5 * s),
          width: 340 * s,
          height: 25 * s,
        ),
        Radius.circular(12 * s),
      ),
      Paint()..color = const Color(0xFFDF9B52),
    );
    c.drawOval(
      Rect.fromCenter(
        center: Offset(cx, base - 15 * s),
        width: 340 * s,
        height: 25 * s,
      ),
      Paint()..color = const Color(0xFFFFD58E),
    );
    for (final direction in [-1, 1]) {
      final x = cx + direction * 125 * s,
          y = base - (direction < 0 ? 108 : 91) * s;
      c.drawLine(
        Offset(x, base - 17 * s),
        Offset(x, y),
        Paint()
          ..color = circusInk
          ..strokeWidth = 7 * s
          ..strokeCap = StrokeCap.round,
      );
      c.drawLine(
        Offset(x, base - 17 * s),
        Offset(x, y),
        Paint()
          ..color = const Color(0xFFF4C16D)
          ..strokeWidth = 4 * s,
      );
      c.save();
      c.translate(x, y);
      c.rotate(math.sin(time * math.pi * 2 + direction) * .06);
      c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 105 * s, height: 28 * s),
        Paint()
          ..color = direction < 0
              ? const Color(0xFFF7B09B)
              : const Color(0xFF9ED7D6),
      );
      c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 105 * s, height: 28 * s),
        Paint()
          ..color = circusInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * s,
      );
      for (var i = 0; i < 8; i++) {
        final a = time * math.pi * 2 + i * math.pi / 4;
        c.drawCircle(
          Offset(math.cos(a) * 42 * s, math.sin(a) * 8 * s),
          2 * s,
          Paint()..color = circusCream,
        );
      }
      c.restore();
    }
    CircusMonkey.draw(
      c,
      MonkeyFrame(
        foot: Offset(cx, base - 14 * s),
        height: 125 * s,
        pose: time > .65 ? MonkeyPose.raise : MonkeyPose.sit,
        phase: time * math.pi * 2,
      ),
      portrait: portrait,
    );
  }

  @override
  bool shouldRepaint(covariant IntroHero oldDelegate) =>
      oldDelegate.time != time || oldDelegate.portrait != portrait;
}
