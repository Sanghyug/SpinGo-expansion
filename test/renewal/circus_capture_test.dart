// Opt-in visual evidence, never alters the shipping app or its rules.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_painter.dart';
import 'package:spingo/renewal/circus_strings.dart';

void main() {
  late CircusStrings ko;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    ko = await CircusStrings.load(AppLang.ko);
    final font = FontLoader('NotoSansKR')
      ..addFont(rootBundle.load('assets/fonts/NotoSansKR-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/NotoSansKR-Bold.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  for (final hz in [30, 60]) {
    testWidgets(
      'capture scripted input and surface rotation at $hz fps',
      (tester) async {
        const size = Size(915, 412);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final game = CircusModel()
          ..start()
          ..traceInput = true;
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'NotoSansKR'),
              home: CircusGamePage(model: game, words: ko, enableAudio: false),
            ),
          ),
        );
        await tester.pump();
        final geometry = StageGeometry(size);
        final origin = tester.getTopLeft(find.byKey(const Key('stage')));
        final directory = Directory('build/input-verification/frames-$hz')
          ..createSync(recursive: true);
        final metadata = <Map<String, Object?>>[];
        var frame = 0;
        Future<void> capture(String chapter, {int dish = 4}) async {
          await tester.pump(Duration(microseconds: (1000000 / hz).round()));
          final d = game.dishes[dish];
          metadata.add({
            'frame': frame,
            'chapter': chapter,
            'dish': dish,
            'omega': d.omega,
            'state': game.state.name,
            'phase': d.surfaceAngle,
            'bend': d.rodOffset,
            'contacts': game.activeInputs.toList(),
          });
          await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await render.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File(
              '${directory.path}/${frame.toString().padLeft(5, '0')}.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
          frame++;
        }

        if (hz == 30) {
          game.monkey = MonkeyPhase.shaking;
          game.target = 4;
          var finger = await tester.startGesture(
            origin + geometry.grip(4).center,
          );
          for (var i = 0; i < hz * 3; i++) {
            final t = i * .5;
            await finger.moveTo(
              origin +
                  geometry.grip(4).center +
                  Offset(5 * math.cos(t), 5 * math.sin(t)),
            );
            await capture('3s jitter inside p0 radius; no boost / no bend');
          }
          for (var i = 0; i < hz; i++) {
            await finger.moveTo(
              origin + geometry.grip(4).center + Offset(i.toDouble(), 0),
            );
            await capture('Hold -> slow swipe: same pointer; 8dp boundary');
          }
          for (var i = 0; i < hz; i++) {
            await finger.moveTo(
              origin + geometry.grip(4).center + Offset(30 - i * 2, 0),
            );
            await capture('Rightmost reversal remains swipe; tips stay fixed');
          }
          await finger.up();
          for (var i = 0; i < hz ~/ 2; i++) {
            await capture('Release: midpoint returns; dish does not translate');
          }
          game.reset();
          game.start();
          finger = await tester.startGesture(origin + geometry.grip(4).center);
          for (var i = 0; i < hz; i++) {
            await finger.moveTo(
              origin +
                  geometry.grip(4).center +
                  Offset(30 * math.sin(i * .4), 0),
            );
            await capture('Rightmost repeated left / right; no retarget');
          }
          await finger.up();
        }
        game.reset();
        game.start();
        game.dishes[2].transform(DishKind.bowl);
        game.dishes[2].morphTime = 0;
        game.dishes[2].omega = 12;
        var bowlFinger = await tester.startGesture(
          origin + geometry.grip(2).center,
        );
        for (var i = 0; i < hz * 6; i++) {
          // Fixture sustains the unrelated four dishes; target uses real friction / boost.
          for (final d in game.dishes.where((d) => d.id != 2)) {
            d.omega = 15;
          }
          final chapter = i < hz * 2
              ? 'Bowl: real deceleration'
              : i < hz * 4
              ? 'Bowl: swipe re-acceleration'
              : 'Bowl: high speed then deceleration';
          if (i >= hz * 2 && i < hz * 4 && game.dishes[2].omega < 26) {
            await bowlFinger.moveTo(
              origin +
                  geometry.grip(2).center +
                  Offset((i % 2 == 0 ? 1 : -1) * 27, 0),
            );
          }
          if (i == hz * 4) {
            await bowlFinger.up();
          }
          expect(game.state, ShowState.playing);
          await capture(chapter, dish: 2);
        }
        game.pause();
        final phase = game.dishes[2].surfaceAngle;
        for (var i = 0; i < hz ~/ 2; i++) {
          await capture('Pause: surface phase frozen', dish: 2);
        }
        expect(game.dishes[2].surfaceAngle, phase);
        File(
          'build/input-verification/capture-$hz.json',
        ).writeAsStringSync(jsonEncode(metadata));
        await tester.pumpWidget(const SizedBox());
      },
      skip: !const bool.fromEnvironment('SPINGO_CAPTURE'),
    );
  }
}
