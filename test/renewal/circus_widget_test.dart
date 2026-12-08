import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spingo/renewal/circus_game.dart';
import 'package:spingo/renewal/circus_model.dart';
import 'package:spingo/renewal/circus_painter.dart';

void main() {
  for (final size in [
    const Size(844, 390),
    const Size(915, 412),
    const Size(640, 360),
  ]) {
    testWidgets('five pole layout, start and pause at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final game = CircusModel();
      await tester.pumpWidget(
        MaterialApp(home: CircusGamePage(model: game, enableAudio: false)),
      );
      expect(find.text('공연 시작'), findsOneWidget);
      await tester.tap(find.byKey(const Key('primary-action')));
      await tester.pump();
      expect(game.state, ShowState.playing);
      expect(game.dishes.length, 5);
      final g = StageGeometry(size);
      final startOmega = game.dishes[2].omega;
      await tester.dragFrom(
        Offset(g.x(2), g.baseY - 70 * g.scale),
        const Offset(80, 0),
      );
      await tester.pump();
      expect(game.dishes[2].omega, greaterThan(startOmega));
      await tester.tap(find.byKey(const Key('pause')));
      await tester.pump();
      expect(game.state, ShowState.paused);
      final t = game.elapsed;
      await tester.pump(const Duration(seconds: 3));
      expect(game.elapsed, t);
      expect(find.text('계속하기'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('portrait prompts rotation without hidden running simulation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final game = CircusModel()..start();
    await tester.pumpWidget(
      MaterialApp(home: CircusGamePage(model: game, enableAudio: false)),
    );
    await tester.pump();
    expect(game.state, ShowState.paused);
    expect(find.text('가로로 돌리면 공연이 시작돼요'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('real pointer hold and cancel affect the attacked pole', (
    tester,
  ) async {
    const size = Size(844, 390);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final game = CircusModel()
      ..start()
      ..monkey = MonkeyPhase.shaking
      ..target = 2;
    await tester.pumpWidget(
      MaterialApp(home: CircusGamePage(model: game, enableAudio: false)),
    );
    final g = StageGeometry(size);
    final finger = await tester.startGesture(
      Offset(g.x(2), g.baseY - 70 * g.scale),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(game.holdProgress, greaterThan(.3));
    await finger.cancel();
    expect(game.holdProgress, 0);
    expect(game.hasContact, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
