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

  test('slow segments, round trips and noise retain intended distance', () {
    final g = CircusModel()
      ..start()
      ..traceInput = true;
    g.pointerDown(1, 0);
    for (var i = 0; i < 40; i++) {
      g.pointerMove(1, i.isEven ? .5 : -.5);
    }
    expect(g.dishes[0].omega, 15);
    for (var i = 0; i < 12; i++) {
      g.pointerMove(1, 1);
    }
    for (var i = 0; i < 12; i++) {
      g.pointerMove(1, -1);
    }
    expect(g.dishes[0].omega, closeTo(15.48, 1e-9));
    expect(g.dishes[0].rodOffset, lessThan(0));
    g.pointerUp(1);
    g.advance(.1);
    g.advance(.1);
    expect(g.dishes[0].rodOffset.abs(), lessThan(1));
  });

  for (final size in [
    const Size(844, 390),
    const Size(915, 412),
    const Size(640, 360),
  ]) {
    testWidgets('100 captured swipes and boundaries at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final g = CircusModel()
        ..start()
        ..traceInput = true;
      await tester.pumpWidget(
        MaterialApp(
          home: CircusGamePage(model: g, words: ko, enableAudio: false),
        ),
      );
      final geometry = StageGeometry(size);
      final origin = tester.getTopLeft(find.byKey(const Key('stage')));
      for (var id = 0; id < 5; id++) {
        final grip = geometry.grip(id);
        expect(
          grip.center.dy,
          closeTo(
            (geometry.baseY - 7 * geometry.scale + geometry.topY(id)) / 2,
            1e-9,
          ),
        );
        expect(geometry.hitTest(grip.topLeft), id);
        expect(
          geometry.hitTest(Offset(grip.right + .1, grip.center.dy)),
          isNull,
        );
        for (var j = 0; j < 20; j++) {
          for (final dish in g.dishes) {
            dish.omega = 15;
          }
          g.inputTrace.clear();
          final finger = await tester.startGesture(origin + grip.center);
          expect(g.isGrabbed(id), isTrue);
          await finger.moveBy(Offset(j.isEven ? 90 : -90, 0));
          final applied = g.inputTrace
              .where((e) => e['event'] == 'applied')
              .toList();
          expect(applied, hasLength(1));
          expect(applied.single['dish'], id);
          expect(
            g.dishes[id].omega,
            closeTo(15 + 90 / geometry.scale * .02, 1e-8),
          );
          expect(g.dishes[id].rodOffset.sign, j.isEven ? 1 : -1);
          for (final other in g.dishes.where((d) => d.id != id)) {
            expect(other.omega, 15);
          }
          await finger.up();
          expect(g.hasContact, isFalse);
        }
      }
      final hold = await tester.startGesture(
        origin + geometry.grip(2).center,
        pointer: 201,
      );
      g.monkey = MonkeyPhase.shaking;
      g.target = 2;
      final swipe = await tester.startGesture(
        origin + geometry.grip(4).center,
        pointer: 202,
      );
      await swipe.moveBy(const Offset(90, 0));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(g.holdProgress, greaterThan(.3));
      await swipe.cancel();
      expect(g.isGrabbed(2), isTrue);
      await hold.cancel();
      expect(g.hasContact, isFalse);
      expect(g.holdProgress, 0);
      await tester.tap(find.byKey(const Key('pause')));
      await tester.pump();
      expect(g.hasContact, isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
