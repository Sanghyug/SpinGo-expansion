import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_intro.dart';
import 'package:spingo/renewal/circus_monkey.dart';
import 'package:spingo/renewal/circus_painter.dart';
import 'package:spingo/renewal/circus_strings.dart' show AppLang;

Future<void> ready(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 30));
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
  }
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pump();
}

void main() {
  setUp(() {
    // A cached string Future can belong to the previous widget test's clock.
    for (final lang in AppLang.values) {
      rootBundle.evict('assets/intro/strings_${lang.name}.json');
    }
    SharedPreferences.setMockInitialValues({'app_language': 'ko'});
  });

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader(
      'NotoSansKR',
    )..addFont(rootBundle.load('assets/fonts/NotoSansKR-Regular.ttf'))).load();
  });
  for (final size in [
    const Size(640, 360),
    const Size(915, 412),
    const Size(2340, 1080),
  ]) {
    testWidgets('manual tutorial, back and reentry at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: const CircusApp(enableAudio: false),
        ),
      );
      await ready(tester);
      expect(find.byKey(const Key('intro-title')), findsOneWidget);
      expect(find.byType(CircusGamePage), findsNothing);
      Future<void> save(String name) async {
        if (!const bool.fromEnvironment('SPINGO_CAPTURE')) return;
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('build/handoff-verification')
            ..createSync(recursive: true);
          File(
            '${dir.path}/$name-${size.width.toInt()}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await save('intro');
      await tester.tap(find.byKey(const Key('intro-help')));
      await ready(tester);
      expect(
        tester.widget<TextButton>(find.byKey(const Key('help-prev'))).onPressed,
        isNull,
      );
      for (var page = 0; page < 5; page++) {
        await save('help-${page + 1}');
        expect(find.byType(CircusGamePage), findsNothing);
        expect(tester.takeException(), isNull);
        if (page == 1) {
          await tester.tap(find.byKey(const Key('help-prev')));
          await tester.pumpAndSettle();
          expect(find.text('막대 가이드를 좌우로 스와이프'), findsOneWidget);
          await tester.tap(find.byKey(const Key('help-next')));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const Key('help-next')));
        await ready(tester);
      }
      expect(find.byType(CircusTutorial), findsNothing);
      await tester.tap(find.byKey(const Key('intro-help')));
      await ready(tester);
      expect(find.text('막대 가이드를 좌우로 스와이프'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(CircusTutorial), findsNothing);
      await tester.tap(find.byKey(const Key('intro-help')));
      await ready(tester);
      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(CircusTutorial), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('tutorial swipe order, boundary clamp and buttons stay in sync', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(915, 412);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const CircusApp(enableAudio: false));
    await ready(tester);
    await tester.tap(find.byKey(const Key('intro-help')));
    await ready(tester);
    const titles = [
      '막대 가이드를 좌우로 스와이프',
      '느려지면 떨어져요',
      '너무 돌리면 날아가요',
      '사발과 쟁반도 돌려요',
      '원숭이가 흔들면 꾹 눌러요',
    ];
    const illustrations = [
      '01_swipe',
      'broken_plate',
      '04_too_fast',
      'bowl_tray',
      '05_monkey',
    ];
    void expectPage(int index) {
      expect(find.text(titles[index]), findsOneWidget);
      final asset = AssetImage('assets/tutorial/${illustrations[index]}.png');
      expect(find.image(asset), findsOneWidget);
    }

    Future<void> drag(double dx) async {
      await tester.drag(find.byKey(const Key('help-content')), Offset(dx, 0));
      await tester.pumpAndSettle();
    }

    await drag(180);
    expectPage(0);
    expect(
      find.text('손가락으로 가이드 부분을 좌우로 비비면 막대가 흔들리면서 접시가 돌아요.'),
      findsOneWidget,
    );
    for (var i = 1; i < titles.length; i++) {
      await drag(-180);
      expectPage(i);
      expect(find.byType(CircusGamePage), findsNothing);
    }
    await drag(-180);
    expectPage(4);
    expect(
      find.text('원숭이가 막대를 흔들면 접시가 날아가요. 막대를 손가락으로 눌러 흔들리지 않게 하세요.'),
      findsOneWidget,
    );
    expect(find.text('원숭이가 떠날 때까지 움직이지 말고 유지해요.'), findsOneWidget);
    await drag(180);
    expectPage(3);
    expect(find.text('실력이 늘어나면 모양이 다른 사발과 쟁반이 추가돼요.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('help-prev')));
    await tester.pumpAndSettle();
    expect(find.text(titles[2]), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('help-content')),
      const Offset(0, -70),
    );
    await tester.pumpAndSettle();
    expect(find.text(titles[2]), findsOneWidget);
    expect(find.text('다섯 개를 계속 돌려요'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('large text tutorial keeps controls reachable', (tester) async {
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final words = await tester.runAsync(
      () async => await rootBundle.loadString('assets/intro/strings_ko.json'),
    );
    // The production route inherits the platform text scale.
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    expect(words, isNotNull);
    await tester.pumpWidget(const CircusApp(enableAudio: false));
    await ready(tester);
    await tester.ensureVisible(find.byKey(const Key('intro-help')));
    await tester.tap(find.byKey(const Key('intro-help')));
    await ready(tester);
    for (var i = 0; i < 5; i++) {
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byKey(const Key('help-next'))).height,
        greaterThanOrEqualTo(48),
      );
      await tester.tap(find.byKey(const Key('help-next')));
      await tester.pumpAndSettle();
    }
  });
  testWidgets('capture new articulated heads in both directions', (
    tester,
  ) async {
    if (!const bool.fromEnvironment('SPINGO_CAPTURE')) return;
    tester.view.physicalSize = const Size(1200, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final heads = <String, ui.Image>{};
    await tester.runAsync(() async {
      for (final view in ['front', 'three_quarter_right', 'profile_right']) {
        final data = await rootBundle.load(
          'assets/monkey/heads/monkey_head_$view.png',
        );
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        heads[view] = (await codec.getNextFrame()).image;
        codec.dispose();
      }
    });
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: CustomPaint(painter: HeadsSheet(heads)),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      final image =
          await (key.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary)
              .toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('build/handoff-verification')
        ..createSync(recursive: true);
      File(
        '${dir.path}/monkey-both-directions.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox());
    for (final image in heads.values) {
      image.dispose();
    }
  });
}

class HeadsSheet extends CustomPainter {
  HeadsSheet(this.heads);
  final Map<String, ui.Image> heads;
  @override
  void paint(Canvas c, Size size) {
    c.drawColor(circusCream, BlendMode.src);
    for (var row = 0; row < 2; row++) {
      for (var i = 0; i < 8; i++) {
        final foot = Offset(80 + i * 148, 225 + row * 245);
        final held = i == 6
            ? [
                foot + Offset(row == 0 ? 55 : -55, -90),
                foot + Offset(row == 0 ? 55 : -55, -113),
              ]
            : null;
        final f = MonkeyFrame(
          foot: foot,
          height: 190,
          pose: MonkeyPose.values[i],
          phase: 1.5,
          facing: row == 0 ? 1 : -1,
          hands: held,
        );
        CircusMonkey.draw(c, f, heads: heads);
        if (held != null) {
          c.drawLine(
            held[0] + const Offset(0, 30),
            held[1] - const Offset(0, 40),
            Paint()
              ..color = circusInk
              ..strokeWidth = 5,
          );
          CircusMonkey.draw(c, f, heads: heads, handsOnly: true);
        }
        final text = TextPainter(
          text: TextSpan(
            text: MonkeyPose.values[i].name,
            style: const TextStyle(
              color: circusInk,
              fontSize: 14,
              fontFamily: 'NotoSansKR',
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(c, foot + const Offset(-22, 8));
      }
    }
  }

  @override
  bool shouldRepaint(covariant HeadsSheet oldDelegate) => false;
}
