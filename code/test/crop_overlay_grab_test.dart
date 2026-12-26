import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/crop_rect.dart';
import 'package:gitbat/core/ui/crop/crop_overlay.dart';

// O que a pessoa vê ao segurar uma alça do recorte ou o botão de mover.

void main() {
  late List<(CropHandle, Offset)> resizes;
  late List<Offset> moves;
  late int gestures;

  /// A prévia dentro de uma página que rola, como nas telas de edição com
  /// uma imagem mais alta que o espaço.
  Future<void> pump(WidgetTester tester) async {
    resizes = [];
    moves = [];
    gestures = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(
                  width: 400,
                  height: 400,
                  child: CropOverlay(
                    bounds: const Size(400, 400),
                    crop: const CropRect(
                      x: 100,
                      y: 100,
                      width: 200,
                      height: 200,
                    ),
                    freeform: true,
                    onResize: (handle, delta, _) =>
                        resizes.add((handle, delta)),
                    onMove: (delta, _) => moves.add(delta),
                    onGestureStart: () => gestures++,
                  ),
                ),
                const SizedBox(height: 2000),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color? colorOf(WidgetTester tester, Key key) =>
      (tester.widget<Container>(find.byKey(key)).decoration as BoxDecoration)
          .color;

  for (final handle in CropHandle.values) {
    testWidgets('a alça ${handle.name} muda de cor só enquanto é segurada', (
      tester,
    ) async {
      await pump(tester);
      final key = CropOverlay.handleKey(handle);
      expect(colorOf(tester, key), Colors.white);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(key)),
      );
      await tester.pump();
      expect(colorOf(tester, key), CropOverlay.activeColor);
      for (final other in CropHandle.values.where((h) => h != handle)) {
        expect(colorOf(tester, CropOverlay.handleKey(other)), Colors.white);
      }

      await gesture.up();
      await tester.pump();
      expect(colorOf(tester, key), Colors.white);
    });
  }

  testWidgets('o botão de mover muda de cor no toque e volta ao soltar', (
    tester,
  ) async {
    await pump(tester);
    const key = CropOverlay.moveButtonKey;
    final idle = colorOf(tester, key);
    expect(idle, isNot(CropOverlay.activeColor));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(key)),
    );
    await tester.pump();
    expect(colorOf(tester, key), CropOverlay.activeColor);
    expect(moves, isEmpty);

    await gesture.cancel();
    await tester.pump();
    expect(colorOf(tester, key), idle);
  });

  testWidgets('arrastar na vertical mexe no recorte, e não na rolagem', (
    tester,
  ) async {
    await pump(tester);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));

    await tester.dragFrom(
      tester.getCenter(find.byKey(CropOverlay.moveButtonKey)),
      const Offset(0, -60),
    );
    await tester.pump();
    expect(moves.fold(Offset.zero, (a, b) => a + b), const Offset(0, -60));

    await tester.dragFrom(
      tester.getCenter(
        find.byKey(CropOverlay.handleKey(CropHandle.bottomRight)),
      ),
      const Offset(0, -5),
    );
    await tester.pump();
    expect(resizes.map((r) => r.$1).toSet(), {CropHandle.bottomRight});
    expect(scroll.position.pixels, 0);
  });

  testWidgets('o gesto inteiro avisa o começo uma vez só', (tester) async {
    await pump(tester);
    final center = tester.getCenter(find.byKey(CropOverlay.moveButtonKey));

    final gesture = await tester.startGesture(center);
    await gesture.up();
    expect(gestures, 0, reason: 'segurar sem arrastar não muda nada');

    await tester.timedDragFrom(
      center,
      const Offset(0, 50),
      const Duration(milliseconds: 200),
    );
    expect(moves.length, greaterThan(3));
    expect(gestures, 1);

    await tester.dragFrom(center, const Offset(0, 20));
    expect(gestures, 2);
  });
}
