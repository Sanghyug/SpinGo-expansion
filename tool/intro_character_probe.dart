// Injected-state visual fixture, separate from the normal launcher entrypoint.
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
  SoundManager.traceSink = (e) => debugPrint('PoseAudio ${jsonEncode(e)}');
  runApp(PoseApp(words: await CircusStrings.load(AppLang.ko)));
}

class PoseApp extends StatefulWidget {
  const PoseApp({super.key, required this.words});
  final CircusStrings words;
  @override
  State<PoseApp> createState() => _PoseState();
}

class _PoseState extends State<PoseApp> {
  final game = CircusModel()
    ..elapsed = 5
    ..transformations = 4
    ..nextMonkeyAt = 9999;
  final clock = Stopwatch()..start();
  final fired = <int>{};
  Timer? timer;
  String label = '1 / seated corner: 1.00x';
  @override
  void initState() {
    super.initState();
    game.start();
    timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final t = clock.elapsedMilliseconds / 1000;
      void once(int at, void Function() fn) {
        if (t >= at && fired.add(at)) fn();
      }

      if (t < 22 && game.state == ShowState.playing) {
        for (final d in game.dishes) {
          d.omega = 15;
        }
      }
      once(3, () {
        game.elapsed = 35;
        label = '2 / walking: 1.25x, profile + alternating limbs';
      });
      once(6, () {
        game.elapsed = 60;
        game.events.add(ShowEvent.monkeyExcited);
        label = '3 / jumping: 1.25x, 0.75s hop / 2s crossing';
      });
      once(12, () {
        game.elapsed = 66.1;
        label = 'Silent look-around + raised hands';
      });
      once(18, () {
        game.elapsed = 97;
        game.monkey = MonkeyPhase.entering;
        game.monkeyTime = 0;
        game.target = 2;
        game.events.add(ShowEvent.monkeyWarning);
        label = '4 / approach -> grasp -> brace: 1.55x';
      });
      once(20, () {
        game.pointerDown(998, 2);
        label = 'Hold defense: hands stay on the actual curved rod';
      });
      once(21, () {
        game.pointerUp(998);
        label = 'Defended -> sheepish reaction -> release and retreat';
      });
      once(22, () {
        game.monkey = MonkeyPhase.backstage;
        game.target = -1;
        for (final d in game.dishes) {
          d.kind = DishKind.values[d.id % 3];
          d.omega = 3 + game.naturalDeceleration(d) * 2.4;
        }
        label = 'WARNING FIXTURE / real deceleration, all materials';
      });
      once(28, () {
        game.pause();
        SoundManager.stopAllSfx();
        SoundManager.stopBgm(reason: 'fixture complete');
        label = 'Fixture complete';
        timer?.cancel();
      });
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(fontFamily: 'NotoSansKR'),
    home: Stack(
      children: [
        CircusGamePage(
          model: game,
          words: widget.words,
          allowScoreSubmission: false,
        ),
        Positioned(
          left: 140,
          right: 140,
          bottom: 42,
          child: IgnorePointer(
            child: Material(
              color: Colors.black.withValues(alpha: .7),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Text(
                  'INJECTED STATE FIXTURE  ${clock.elapsedMilliseconds / 1000}s\n$label',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
