// USB-only verification fixture. Never used by lib/main.dart.
// Sustains unrelated dishes so audio and warning transitions can be isolated.
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_strings.dart';
import 'package:spingo/sound_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  SoundManager.traceAudio = true;
  SoundManager.traceSink = (row) => debugPrint('AudioTrace ${jsonEncode(row)}');
  runApp(ProbeApp(words: await CircusStrings.load(AppLang.ko)));
}

class ProbeApp extends StatefulWidget {
  const ProbeApp({super.key, required this.words});
  final CircusStrings words;
  @override
  State<ProbeApp> createState() => _ProbeState();
}

class _ProbeState extends State<ProbeApp> {
  final game = CircusModel()
    ..elapsed = 61
    ..transformations = 4
    ..nextMonkeyAt = 9999;
  final clock = Stopwatch();
  final done = <int>{};
  Timer? tick, poll;
  String chapter = 'Device fixture: waiting for audio start';
  @override
  void initState() {
    super.initState();
    game.dishes[1].kind = DishKind.bowl;
    game.dishes[2].kind = DishKind.tray;
    clock.start();
    void once(int second, FutureOr<void> Function() action) {
      if (clock.elapsedMilliseconds >= second * 1000 && done.add(second)) {
        action();
      }
    }

    tick = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final t = clock.elapsedMilliseconds / 1000;
      if (game.state == ShowState.playing) {
        for (final d in game.dishes) {
          final isolated =
              (d.id == 0 && t >= 35 && t < 39) ||
              (d.id == 1 && t >= 39 && t < 44) ||
              (d.id == 2 && t >= 39 && t < 44);
          if (!isolated) d.omega = 15;
        }
      }
      once(2, () {
        game.start();
        chapter = 'BGM continuous; second monkey roam (slower/higher)';
      });
      for (final sec in [3, 15, 27]) {
        once(sec, () {
          game.events.add(ShowEvent.monkeyWarning);
          chapter =
              'Monkey SFX ${[3, 15, 27].indexOf(sec) + 1}/3 over continuing BGM';
        });
      }
      once(35, () {
        game.dishes[0].omega = 6;
        chapter = 'Plate: natural low-speed warning before fall';
      });
      once(36, () {
        game.pointerDown(900, 0);
        game.pointerMove(900, 200);
        game.pointerUp(900);
        chapter = 'Plate: real boost recovery, red warning fades';
      });
      once(39, () {
        game.dishes[1].omega = 9;
        game.dishes[2].omega = 11.4;
        chapter = 'Bowl + tray: matching urgency from different friction';
      });
      once(40, () {
        game.events.add(ShowEvent.monkeyWarning);
        chapter =
            'SFX overlaps impending failure; lifecycle must own music stop';
      });
      once(41, () {
        game.pointerDown(901, 2);
        game.pointerMove(901, 240);
        game.pointerUp(901);
        chapter = 'Tray recovers; bowl continues to actual fall and respawn';
      });
      once(45, () {
        game.events.add(ShowEvent.monkeyWarning);
        chapter = 'Pause / lifecycle race during SFX';
      });
      once(46, () {
        WidgetsBinding.instance.handleAppLifecycleStateChanged(
          AppLifecycleState.paused,
        );
      });
      once(48, () async {
        WidgetsBinding.instance.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        game.resume();
        await SoundManager.requestMainLoop();
        chapter = 'Fixture resume: one music player, no stale effect';
      });
      once(50, () {
        game.events.add(ShowEvent.monkeyWarning);
        chapter = 'Mute during SFX, then unmute without restarting track';
      });
      once(51, () async {
        await SoundManager.toggleMute();
      });
      once(53, () async {
        await SoundManager.toggleMute();
      });
      once(56, () async {
        await SoundManager.stopAllSfx();
        game.pause();
        await SoundManager.stopBgm(reason: 'probe complete');
        chapter = 'USB audio verification complete';
        tick?.cancel();
        poll?.cancel();
      });
      if (mounted) setState(() {});
    });
    poll = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      final audio = await SoundManager.snapshot();
      debugPrint(
        'AudioProbe ${jsonEncode({
          't': clock.elapsedMilliseconds / 1000,
          'state': game.state.name,
          'lives': game.lives,
          'chapter': chapter,
          ...audio,
          'dishes': game.dishes.map((d) => {'id': d.id, 'kind': d.kind.name, 'omega': d.omega, 'warning': d.fallWarning, 'ttf': game.secondsToFall(d).isFinite ? game.secondsToFall(d) : null}).toList(),
        })}',
      );
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(fontFamily: 'NotoSansKR'),
    home: Stack(
      children: [
        CircusGamePage(model: game, words: widget.words),
        Positioned(
          left: 180,
          right: 180,
          bottom: 40,
          child: IgnorePointer(
            child: Material(
              color: Colors.black.withValues(alpha: .72),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Text(
                  'USB DEVICE TEST FIXTURE  ${clock.elapsedMilliseconds / 1000} s\n$chapter',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
