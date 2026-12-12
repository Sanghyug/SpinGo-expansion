import 'package:flutter/material.dart';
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
  });

  for (final size in [const Size(640, 360), const Size(915, 412)]) {
    testWidgets(
      'outside entry from all edges, reentry and cancellation at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final game = CircusModel()..start();
        await tester.pumpWidget(
          MaterialApp(
            home: CircusGamePage(model: game, words: ko, enableAudio: false),
          ),
        );
        final stage = find.byKey(const Key('stage'));
        final origin = tester.getTopLeft(stage),
            geometry = StageGeometry(tester.getSize(stage));
        for (final id in [0, 2, 4]) {
          final grip = geometry.grip(id);
          expect(grip.height, closeTo(64, 1e-9));
          for (final offset in [
            const Offset(-65, 0),
            const Offset(65, 0),
            const Offset(0, -65),
            const Offset(0, 65),
          ]) {
            game.dishes[id].omega = 15;
            final finger = await tester.startGesture(
              origin + grip.center + offset,
              pointer: 71,
            );
            expect(game.dishForPointer(71), isNull);
            await finger.moveTo(origin + grip.center);
            expect(game.dishForPointer(71), id);
            expect(game.gestureFor(71), InputGesture.swipe);
            expect(
              game.dishes[id].omega,
              15,
            ); // No boost from the outside approach.
            await finger.moveBy(const Offset(12, 0));
            expect(
              game.dishes[id].omega,
              closeTo(15 + 12 / geometry.scale * .02, 1e-8),
            );
            expect(game.dishes[id].rodOffset, greaterThan(0));
            final before = game.dishes[id].omega;
            await finger.moveBy(const Offset(0, 10));
            expect(game.dishes[id].omega, before);
            await finger.moveTo(origin + grip.center + const Offset(0, 65));
            expect(game.dishForPointer(71), isNull);
            await finger.moveBy(const Offset(10, 0));
            expect(game.dishes[id].omega, before);
            await finger.moveTo(origin + grip.center);
            await finger.moveBy(const Offset(-10, 0));
            expect(game.dishes[id].omega, greaterThan(before));
            await finger.cancel();
            expect(game.hasContact, isFalse);
          }
        }
        // One outside-start finger can visit another guide without lifting.
        final finger = await tester.startGesture(
          origin + const Offset(10, 200),
          pointer: 71,
        );
        await finger.moveTo(origin + geometry.grip(1).center);
        await finger.moveBy(const Offset(10, 0));
        await finger.moveTo(origin + geometry.grip(3).center);
        expect(game.dishForPointer(71), 3);
        final before = game.dishes[3].omega;
        await finger.moveBy(const Offset(10, 0));
        expect(game.dishes[3].omega, greaterThan(before));
        await finger.up();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'outside entry never starts monkey hold; fresh touch still defends',
    (tester) async {
      tester.view.physicalSize = const Size(915, 412);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final game = CircusModel()..start();
      await tester.pumpWidget(
        MaterialApp(
          home: CircusGamePage(model: game, words: ko, enableAudio: false),
        ),
      );
      final stage = find.byKey(const Key('stage'));
      final origin = tester.getTopLeft(stage),
          geometry = StageGeometry(tester.getSize(stage));
      game.monkey = MonkeyPhase.shaking;
      game.target = 2;
      final center = origin + geometry.grip(2).center;
      final finger = await tester.startGesture(
        center + const Offset(0, -65),
        pointer: 72,
      );
      await finger.moveTo(center);
      final before = game.dishes[2].omega;
      await finger.moveBy(const Offset(10, 0));
      expect(game.dishes[2].omega, before);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(game.holdProgress, 0);
      await finger.up();
      final hold = await tester.startGesture(center);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(game.holdProgress, greaterThan(0));
      await hold.cancel();
      expect(game.holdProgress, 0);
      // A pointer waiting outside before pause cannot activate after resume.
      final pending = await tester.startGesture(
        center + const Offset(0, -65),
        pointer: 72,
      );
      await tester.tap(find.byKey(const Key('pause')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('primary-action')));
      await tester.pump();
      await pending.moveTo(center);
      expect(game.dishForPointer(72), isNull);
      await pending.cancel();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
