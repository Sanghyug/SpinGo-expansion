import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../sound_manager.dart';
import 'circus_painter.dart';
import 'circus_strings.dart';
import 'rewarded_continue.dart';

class CircusIntro extends StatefulWidget {
  const CircusIntro({
    super.key,
    required this.words,
    required this.onLanguage,
    required this.onStart,
    this.enableAudio = true,
  });
  final CircusStrings words;
  final ValueChanged<AppLang> onLanguage;
  final Future<void> Function() onStart;
  final bool enableAudio;
  @override
  State<CircusIntro> createState() => _CircusIntroState();
}

class _CircusIntroState extends State<CircusIntro> {
  bool starting = false, muted = SoundManager.isMuted;

  bool _privacyRequired = false;
  bool _privacyBusy = false;

  @override
  void initState() {
    super.initState();
    _refreshPrivacy();
  }

  Future<void> _refreshPrivacy() async {
    final required = await RewardedContinue.privacyRequired();
    if (mounted && _privacyRequired != required) {
      setState(() => _privacyRequired = required);
    }
  }

  Future<void> _privacy() async {
    if (_privacyBusy || starting) return;
    setState(() => _privacyBusy = true);
    final ok = await RewardedContinue.privacy();
    if (!mounted) return;
    setState(() => _privacyBusy = false);
    if (!ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(widget.words['privacy_error'])));
    }
    await _refreshPrivacy();
  }

  Future<void> _chooseLanguage() async {
    final selected = await showDialog<AppLang>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: circusCream,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 488),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 12),
                    Expanded(
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          widget.words['language_title'],
                          style: const TextStyle(
                            fontSize: 20,
                            color: circusInk,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: widget.words['help_close'],
                      color: circusInk,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final columns = box.maxWidth >= 420 ? 2 : 1;
                      return SingleChildScrollView(
                        child: Wrap(
                          children: [
                            for (final language in AppLang.values)
                              SizedBox(
                                width: box.maxWidth / columns,
                                height: 48,
                                child: _languageOption(context, language),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted && selected != null) widget.onLanguage(selected);
  }

  Widget _languageOption(BuildContext context, AppLang language) {
    final selected = widget.words.language == language;
    return Semantics(
      selected: selected,
      child: TextButton(
        key: Key('language-${language.name}'),
        onPressed: () => Navigator.pop(context, language),
        style: TextButton.styleFrom(
          foregroundColor: circusInk,
          backgroundColor: selected ? circusCoral.withValues(alpha: .16) : null,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text(
                  language.label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ),
            if (selected) const Icon(Icons.check_rounded, color: circusInk),
          ],
        ),
      ),
    );
  }

  Future<void> start() async {
    if (starting || _privacyBusy) return;
    setState(() => starting = true);
    try {
      await widget.onStart();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(widget.words['start_error'])));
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
        // Korean lettering is part of the approved art. Other languages use
        // the text-free curtain with live labels on the same coordinate grid.
        final w = widget.words;
        final printed = w.language == AppLang.ko;
        final safe = MediaQuery.paddingOf(context);
        const artwork = Size(1848, 851);
        // Keep the baked-in Korean buttons and the touch layer on the same
        // safe canvas, including landscape cutouts and three-button navigation.
        final width = math.max(0.0, box.maxWidth - safe.horizontal);
        final height = math.max(0.0, box.maxHeight - safe.vertical);
        final scale = math.min(width / artwork.width, height / artwork.height);
        final origin = Offset(
          safe.left + (width - artwork.width * scale) / 2,
          safe.top + (height - artwork.height * scale) / 2,
        );
        Rect fitted(Rect source, {bool touch = false}) {
          final center = origin + source.center * scale;
          if (!touch) {
            return Rect.fromCenter(
              center: center,
              width: source.width * scale,
              height: source.height * scale,
            );
          }
          final w = math.min(width, math.max(48.0, source.width * scale));
          final h = math.min(height, math.max(48.0, source.height * scale));
          return Rect.fromLTWH(
            safe.left + (center.dx - safe.left - w / 2).clamp(0.0, width - w),
            safe.top + (center.dy - safe.top - h / 2).clamp(0.0, height - h),
            w,
            h,
          );
        }

        Widget caption(String text, double size, {bool bold = false}) => Text(
          text,
          maxLines: 1,
          style: TextStyle(
            fontSize: size,
            color: const Color(0xFFFFF5DE),
            fontWeight: bold ? FontWeight.w900 : FontWeight.w500,
            height: 1.2,
          ),
        );

        Widget action(
          String key,
          Rect source,
          String label,
          VoidCallback? onPressed, {
          bool primary = false,
        }) => Positioned.fromRect(
          rect: fitted(source, touch: true),
          child: TextButton(
            key: Key(key),
            onPressed: onPressed,
            style: TextButton.styleFrom(
              backgroundColor: !printed && primary ? circusCoral : null,
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              shape: const StadiumBorder(),
              overlayColor: Colors.white.withValues(alpha: .12),
            ),
            child: printed
                ? Text(label, style: const TextStyle(color: Colors.transparent))
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: caption(
                      label,
                      math.max(14, (primary ? 43 : 34) * scale),
                      bold: primary,
                    ),
                  ),
          ),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fromRect(
              rect: fitted(Offset.zero & artwork),
              child: Image(
                image: AssetImage(
                  printed
                      ? 'assets/intro/intro_approved.png'
                      : 'assets/intro/intro_backstage.png',
                ),
                fit: printed ? BoxFit.fill : BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
            Positioned.fromRect(
              rect: fitted(const Rect.fromLTWH(105, 120, 980, 150)),
              child: Semantics(
                key: const Key('intro-title'),
                label: w['title_full'],
                header: true,
                excludeSemantics: true,
                child: printed
                    ? const SizedBox.expand()
                    : FittedBox(
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            caption(w['brand'], 124, bold: true),
                            caption(' : ${w['subtitle']}', 54, bold: true),
                          ],
                        ),
                      ),
              ),
            ),
            if (!printed)
              Positioned.fromRect(
                rect: fitted(const Rect.fromLTWH(120, 342, 482, 50)),
                child: FittedBox(child: caption(w['intro_prompt'], 38)),
              ),
            action(
              'intro-start',
              const Rect.fromLTWH(153, 436, 416, 98),
              starting ? w['starting'] : w['start_button'],
              starting ? null : start,
              primary: true,
            ),
            action(
              'intro-help',
              printed
                  ? const Rect.fromLTWH(205, 565, 250, 65)
                  : const Rect.fromLTWH(185, 601, 352, 74),
              w['help_button'],
              starting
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
                excludeSemantics: true,
                child: printed
                    ? const SizedBox.expand()
                    : FittedBox(
                        alignment: Alignment.centerLeft,
                        child: caption(
                          '© 2026 BamnamuLab. All rights reserved.',
                          22,
                        ),
                      ),
              ),
            ),
            Positioned(
              top: math.max(safe.top + 6, origin.dy + 22 * scale),
              right:
                  safe.right +
                  math.max(
                    10,
                    (width - artwork.width * scale) / 2 + 24 * scale,
                  ),
              width: math.max(128, 272 * scale),
              height: math.max(48, 84 * scale),
              child: FilledButton(
                key: const Key('intro-language'),
                onPressed: starting ? null : _chooseLanguage,
                style: FilledButton.styleFrom(
                  backgroundColor: circusCream,
                  foregroundColor: circusInk,
                  side: BorderSide(
                    color: circusInk,
                    width: math.max(1, 3 * scale),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.language, size: math.max(20, 42 * scale)),
                      SizedBox(width: math.max(6, 12 * scale)),
                      Text(
                        w['language'],
                        style: TextStyle(
                          fontSize: math.max(14, 32 * scale),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_privacyRequired)
              Positioned(
                top:
                    math.max(safe.top + 6, origin.dy + 22 * scale) +
                    math.max(48, 84 * scale) +
                    5,
                right:
                    safe.right +
                    math.max(
                      10,
                      (width - artwork.width * scale) / 2 + 24 * scale,
                    ),
                width: math.max(128, 272 * scale),
                height: 44,
                child: FilledButton(
                  key: const Key('intro-privacy'),
                  onPressed: starting || _privacyBusy ? null : _privacy,
                  style: FilledButton.styleFrom(
                    backgroundColor: circusCream,
                    foregroundColor: circusInk,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: FittedBox(child: Text(w['privacy_options'])),
                ),
              ),
            Positioned.fromRect(
              rect: fitted(
                const Rect.fromLTWH(1718, 718, 108, 108),
                touch: true,
              ),
              child: IconButton(
                tooltip: w[muted ? 'sound_on' : 'sound_off'],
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
  final CircusStrings words;
  @override
  State<CircusTutorial> createState() => _CircusTutorialState();
}

class _CircusTutorialState extends State<CircusTutorial> {
  int page = 0;
  double swipeDistance = 0;
  void move(int delta) {
    final count = widget.words.steps.length;
    final next = (page + delta).clamp(0, count - 1);
    if (next != page) setState(() => page = next);
  }

  Widget _diagram(Map<String, dynamic> step) {
    final picture = Image.asset(
      'assets/tutorial/${step['art'] ?? step['id']}.png',
      fit: BoxFit.contain,
      semanticLabel: step['imageLabel'],
    );
    final label = step['pressLabel'] as String?;
    if (label == null) return picture;

    // Keep the cue beside the finger on the original 640 × 420 artboard.
    return FittedBox(
      child: SizedBox(
        width: 640,
        height: 420,
        child: Stack(
          children: [
            Positioned.fill(child: picture),
            Positioned(
              left: 395,
              top: 210,
              width: 225,
              height: 74,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    color: Color(0xFF247967),
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.words;
    final steps = w.steps;
    final step = steps[page] as Map<String, dynamic>;
    return Scaffold(
      backgroundColor: circusCream,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    w['help_button'],
                    style: const TextStyle(fontWeight: FontWeight.bold),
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
                            child: _diagram(step),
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
