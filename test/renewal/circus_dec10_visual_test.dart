import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_monkey.dart';
import 'package:spingo/renewal/circus_painter.dart';
import 'package:spingo/renewal/circus_strings.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'app_language': 'ko'}));

  late CircusStrings ko;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    ko = await CircusStrings.load(AppLang.ko);
    for (final item in [
      ('NotoSansKR', 'assets/fonts/NotoSansKR-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(item.$1)..addFont(rootBundle.load(item.$2))).load();
    }
  });
  testWidgets(
    'capture intro and articulated poses',
    (tester) async {
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      final dir = Directory('build/intro-verification')
        ..createSync(recursive: true);
      Future<void> save(String name) async {
        await tester.pump();
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '${dir.path}/$name.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: const CircusApp(enableAudio: false),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      await save('intro');
      await tester.pumpWidget(const SizedBox());
      ui.Image? portrait;
      await tester.runAsync(() async {
        final d = await rootBundle.load('assets/renewal/monkey.png');
        final codec = await ui.instantiateImageCodec(d.buffer.asUint8List());
        portrait = (await codec.getNextFrame()).image;
        codec.dispose();
      });
      for (var n = 0; n < 4; n++) {
        final g = CircusModel()
          ..start()
          ..elapsed = [0.0, 35.0, 64.0, 97.0][n]
          ..animationTime = .4
          ..transformations = 4;
        if (n == 3) {
          g.monkey = MonkeyPhase.shaking;
          g.target = 2;
        }
        for (final d in g.dishes) {
          d.kind = DishKind.values[d.id % 3];
          d.omega = 5;
          d.fallWarning = d.id.isEven ? .7 : 0;
          d.tilt = d.id == 2 ? .8 : 0;
        }
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              theme: ThemeData(fontFamily: 'NotoSansKR'),
              home: SizedBox.expand(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const Image(
                      image: AssetImage('assets/renewal/circus_stage.png'),
                      fit: BoxFit.cover,
                    ),
                    CustomPaint(
                      painter: CircusPainter(
                        g,
                        words: ko,
                        monkeyImage: portrait,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await save('state-${n + 1}');
      }
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: ColoredBox(
            color: circusCream,
            child: CustomPaint(painter: PoseSheet(portrait)),
          ),
        ),
      );
      await save('poses');
      await tester.pumpWidget(const SizedBox());
      portrait?.dispose();
    },
    skip: !const bool.fromEnvironment('SPINGO_CAPTURE'),
  );
}

class PoseSheet extends CustomPainter {
  PoseSheet(this.portrait);
  final ui.Image? portrait;
  @override
  void paint(Canvas c, Size size) {
    for (var i = 0; i < MonkeyPose.values.length; i++) {
      final pose = MonkeyPose.values[i];
      final foot = Offset(60 + i * 99, size.height * .72);
      CircusMonkey.draw(
        c,
        MonkeyFrame(
          foot: foot,
          height: 140,
          pose: pose,
          phase: pose == MonkeyPose.jump ? .45 : 1.5,
        ),
        portrait: portrait,
      );
      final t = TextPainter(
        text: TextSpan(
          text: pose.name,
          style: const TextStyle(
            color: circusInk,
            fontSize: 13,
            fontFamily: 'NotoSansKR',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(c, foot + const Offset(-25, 18));
    }
  }

  @override
  bool shouldRepaint(covariant PoseSheet oldDelegate) => false;
}
