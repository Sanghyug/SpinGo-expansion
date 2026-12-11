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
    backgroundColor: circusInk,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const Image(
          image: AssetImage('assets/intro/intro_backstage.png'),
          fit: BoxFit.cover,
          alignment: Alignment.centerRight,
        ),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final w = words;
              if (w == null) {
                return const Center(child: CircularProgressIndicator());
              }
              final scale = math.min(box.maxHeight / 450, 1.4);
              return Stack(
                children: [
                  Positioned(
                    left: box.maxWidth * .57,
                    bottom: 24,
                    width: box.maxWidth * .30,
                    height: box.maxHeight * .87,
                    child: IgnorePointer(
                      child: Semantics(
                        label: '접시와 막대를 든 공연자 실루엣',
                        child: CustomPaint(painter: BackstagePerformer()),
                      ),
                    ),
                  ),
                  Positioned(
                    left: box.maxWidth * .055,
                    top: 12,
                    bottom: 45,
                    width: box.maxWidth * .48,
                    child: SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(0, box.maxHeight - 70),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w['brand'],
                              style: TextStyle(
                                fontSize: 74 * scale,
                                height: 1.05,
                                fontWeight: FontWeight.w900,
                                color: circusCream,
                              ),
                            ),
                            Text(
                              w['subtitle'],
                              style: TextStyle(
                                fontSize: math.max(20, 27 * scale),
                                fontWeight: FontWeight.bold,
                                color: circusCream,
                              ),
                            ),
                            SizedBox(height: 42 * scale),
                            Text(
                              w['intro_prompt'],
                              style: TextStyle(
                                fontSize: math.max(16, 19 * scale),
                                color: circusCream,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              key: const Key('intro-start'),
                              onPressed: starting ? null : start,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(200, 48),
                                backgroundColor: circusCoral,
                                foregroundColor: Colors.white,
                              ),
                              child: Text(
                                starting ? '준비 중…' : w['start_button'],
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            TextButton(
                              key: const Key('intro-help'),
                              onPressed: starting
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            CircusTutorial(words: w),
                                      ),
                                    ),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(160, 48),
                                foregroundColor: circusCream,
                              ),
                              child: Text(w['help_button']),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Positioned(
                    left: 16,
                    bottom: 12,
                    child: Text(
                      '© 2026 BamnamuLab. All rights reserved.',
                      key: Key('copyright'),
                      style: TextStyle(color: circusCream, fontSize: 10),
                    ),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 4,
                    child: IconButton(
                      tooltip: muted ? '소리 켜기' : '소리 끄기',
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        backgroundColor: circusCream,
                        foregroundColor: circusInk,
                      ),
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
                        muted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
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
