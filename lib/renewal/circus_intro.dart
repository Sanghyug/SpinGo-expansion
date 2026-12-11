import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../sound_manager.dart';
import 'circus_painter.dart';
import 'circus_intro_art.dart';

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

class _CircusIntroState extends State<CircusIntro> {
  bool starting = false, muted = SoundManager.isMuted;
  Map<String, dynamic>? words;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final data =
        jsonDecode(
              await rootBundle.loadString(
                'assets/intro/strings_ko.json',
                cache: false,
              ),
            )
            as Map<String, dynamic>;
    if (mounted) setState(() => words = data);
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
    backgroundColor: const Color(0xFF2D170F),
    body: LayoutBuilder(
      builder: (context, box) {
        // Preserve the approved composition on every aspect ratio. Controls use
        // the exact same fitted rectangle as the artwork, with 48px touch targets.
        const artwork = Size(1848, 851);
        final scale = math.min(
          box.maxWidth / artwork.width,
          box.maxHeight / artwork.height,
        );
        final origin = Offset(
          (box.maxWidth - artwork.width * scale) / 2,
          (box.maxHeight - artwork.height * scale) / 2,
        );
        Rect fitted(Rect source, {bool touch = false}) {
          final center = origin + source.center * scale;
          return Rect.fromCenter(
            center: center,
            width: touch
                ? math.max(48, source.width * scale)
                : source.width * scale,
            height: touch
                ? math.max(48, source.height * scale)
                : source.height * scale,
          );
        }

        Widget action(
          String key,
          Rect source,
          String label,
          VoidCallback? onPressed,
        ) => Positioned.fromRect(
          rect: fitted(source, touch: true),
          child: TextButton(
            key: Key(key),
            onPressed: onPressed,
            style: TextButton.styleFrom(
              foregroundColor: Colors.transparent,
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              overlayColor: Colors.white.withValues(alpha: .12),
            ),
            child: Text(
              label,
              style: const TextStyle(color: Colors.transparent),
            ),
          ),
        );
        final w = words;
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fromRect(
              rect: Rect.fromLTWH(
                origin.dx,
                origin.dy,
                artwork.width * scale,
                artwork.height * scale,
              ),
              child: const Image(
                image: AssetImage('assets/intro/intro_approved.png'),
                fit: BoxFit.fill,
                excludeFromSemantics: true,
              ),
            ),
            Positioned.fromRect(
              rect: fitted(const Rect.fromLTWH(105, 120, 880, 150)),
              child: Semantics(
                key: const Key('intro-title'),
                label: 'SpinGo : 접시를 돌려라',
                header: true,
                child: const SizedBox.expand(),
              ),
            ),
            action(
              'intro-start',
              const Rect.fromLTWH(153, 436, 416, 98),
              starting ? '준비 중…' : '좋아, 가자!',
              starting ? null : start,
            ),
            action(
              'intro-help',
              const Rect.fromLTWH(205, 565, 250, 65),
              'How to play',
              starting || w == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CircusTutorial(words: w),
                      ),
                    ),
            ),
            Positioned.fromRect(
              rect: fitted(const Rect.fromLTWH(80, 780, 560, 44)),
              child: Semantics(
                key: const Key('copyright'),
                label: '© 2026 BamnamuLab. All rights reserved.',
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fromRect(
              rect: fitted(
                const Rect.fromLTWH(1718, 718, 108, 108),
                touch: true,
              ),
              child: IconButton(
                tooltip: muted ? '소리 켜기' : '소리 끄기',
                style: IconButton.styleFrom(
                  backgroundColor: circusCream,
                  foregroundColor: circusInk,
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                ),
                iconSize: math.max(24, 46 * scale),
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
                icon: Icon(
                  muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class CircusTutorial extends StatefulWidget {
  const CircusTutorial({super.key, required this.words});
  final Map<String, dynamic> words;
  @override
  State<CircusTutorial> createState() => _CircusTutorialState();
}

class _CircusTutorialState extends State<CircusTutorial> {
  int page = 0;
  double swipeDistance = 0;
  void move(int delta) {
    final count = (widget.words['steps'] as List).length;
    final next = (page + delta).clamp(0, count - 1);
    if (next != page) setState(() => page = next);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.words;
    final steps = w['steps'] as List<dynamic>;
    final step = steps[page] as Map<String, dynamic>;
    return Scaffold(
      backgroundColor: circusCream,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 16),
                const Expanded(
                  child: Text(
                    'How to play',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
                  child: Text(w['help_close']),
                ),
              ],
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => GestureDetector(
                  key: const Key('help-content'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => swipeDistance = 0,
                  onHorizontalDragUpdate: (details) =>
                      swipeDistance += details.delta.dx,
                  onHorizontalDragEnd: (details) {
                    final velocity = details.primaryVelocity ?? 0;
                    if (swipeDistance.abs() >= 40 || velocity.abs() >= 350) {
                      move(
                        (swipeDistance.abs() >= 40 ? swipeDistance : velocity) <
                                0
                            ? 1
                            : -1,
                      );
                    }
                  },
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          Text(
                            step['title'],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: circusInk,
                            ),
                          ),
                          SizedBox(
                            height: math.max(85, box.maxHeight * .48),
                            child: switch (step['id']) {
                              'broken_plate' => Semantics(
                                label: '경고 후 떨어져 깨진 접시',
                                child: const CustomPaint(
                                  painter: TutorialDishArt(broken: true),
                                  child: SizedBox.expand(),
                                ),
                              ),
                              'bowl_tray' => Semantics(
                                label: '막대 위의 둥근 사발과 네모난 쟁반',
                                child: const CustomPaint(
                                  painter: TutorialDishArt(broken: false),
                                  child: SizedBox.expand(),
                                ),
                              ),
                              _ => Image.asset(
                                'assets/tutorial/${step['id']}.png',
                                fit: BoxFit.contain,
                                semanticLabel: step['title'],
                              ),
                            },
                          ),
                          Text(
                            step['body'],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              color: circusInk,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            step['tip'],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              color: circusInk,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  TextButton(
                    key: const Key('help-prev'),
                    onPressed: page == 0 ? null : () => move(-1),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(72, 48),
                    ),
                    child: Text(w['help_prev']),
                  ),
                  Expanded(
                    child: Semantics(
                      label: '${page + 1} / ${steps.length}',
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          steps.length,
                          (i) => Padding(
                            padding: const EdgeInsets.all(5),
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i == page
                                    ? circusInk
                                    : Colors.transparent,
                                border: Border.all(color: circusInk),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  FilledButton(
                    key: const Key('help-next'),
                    onPressed: () {
                      if (page == steps.length - 1) {
                        Navigator.pop(context);
                      } else {
                        move(1);
                      }
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(100, 48),
                    ),
                    child: Text(
                      w[page == steps.length - 1 ? 'help_done' : 'help_next'],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
