import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/canvas_window.dart';

void main() {
  test('proporção usa a menor janela em que a imagem cabe inteira', () {
    const wide = CanvasWindow.ratio(16 / 9);
    expect(wide.outputSize(700, 700), (1244, 700));
    expect(wide.contentRect(700, 700), const Rect.fromLTWH(272, 0, 700, 700));
    expect(const CanvasWindow.ratio(9 / 16).outputSize(700, 700), (700, 1244));
    // Outra imagem (recorte mudou depois): a proporção continua valendo.
    expect(wide.outputSize(160, 180), (320, 180));
  });

  test('largura e altura sozinhas não mexem no outro lado', () {
    const start = CanvasWindow.ratio(1);
    final wider = start.withScale(CanvasAxis.width, 1.5, 700, 700);
    expect(wider.outputSize(700, 700), (1050, 700));
    expect(wider.ratio, isNull);
    final taller = wider.withScale(CanvasAxis.height, 2, 700, 700);
    expect(taller.outputSize(700, 700), (1050, 1400));
    expect(taller.contentRect(700, 700).size.width, 700);
    expect(taller.contentRect(700, 700).size.height, 700);
  });

  test('os dois juntos mantêm o formato', () {
    final fixed = const CanvasWindow.ratio(
      2,
    ).withScale(CanvasAxis.both, 1.5, 100, 100);
    expect(fixed.ratio, 2);
    expect(fixed.outputSize(100, 100), (300, 150));

    const free = CanvasWindow.free(widthScale: 2);
    final bigger = free.withScale(CanvasAxis.both, 1.5, 100, 100);
    expect(bigger.outputSize(100, 100), (300, 150));
    expect(
      bigger.withScale(CanvasAxis.both, 1, 100, 100).outputSize(100, 100),
      (200, 100),
    );
  });

  test('nunca fica menor que a imagem', () {
    const free = CanvasWindow.free();
    expect(free.withScale(CanvasAxis.width, 0.5, 100, 80).outputSize(100, 80), (
      100,
      80,
    ));
    expect(free.pixelRange(CanvasAxis.height, 100, 80).$1, 80);
  });

  test('pixels: livre muda um lado, proporção leva o outro junto', () {
    const free = CanvasWindow.free();
    expect(
      free.withPixels(CanvasAxis.width, 1001, 700, 500).outputSize(700, 500),
      (1001, 500),
    );
    const fixed = CanvasWindow.ratio(2);
    expect(fixed.pixelRange(CanvasAxis.width, 100, 100).$1, 200);
    expect(
      fixed.withPixels(CanvasAxis.height, 300, 100, 100).outputSize(100, 100),
      (600, 300),
    );
  });

  test('limite de pixels', () {
    // 6000×8000 em 16:9 pediria 14222×8000: o resultado inteiro encolhe.
    const wide = CanvasWindow.ratio(16 / 9);
    expect(wide.outputSize(6000, 8000), (8192, 4608));
    final rect = wide.contentRect(6000, 8000);
    expect(rect.height, closeTo(4608, 1));
    expect(rect.width / rect.height, closeTo(0.75, 0.001));
    expect(wide.maxScaleOf(CanvasAxis.both, 6000, 8000), 1);
    final (min, max) = wide.pixelRange(CanvasAxis.width, 6000, 8000);
    expect(max, greaterThanOrEqualTo(min));

    const free = CanvasWindow.free();
    expect(free.maxScaleOf(CanvasAxis.width, 700, 700), 3);
    expect(free.maxScaleOf(CanvasAxis.width, 4096, 100), 2);
    // Uma imagem maior que o limite sai como sempre saiu.
    expect(free.outputSize(10000, 5000), (10000, 5000));
  });

  test('girada, troca os lados', () {
    const window = CanvasWindow.ratio(2, scale: 1.5);
    expect(window.transposed.outputSize(80, 100), (120, 240));
    expect(window.transposed.transposed.ratio, 2);
    expect(
      const CanvasWindow.free(widthScale: 2).transposed,
      const CanvasWindow.free(heightScale: 2),
    );
  });
}
