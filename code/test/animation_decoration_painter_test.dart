import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/animation_decoration.dart';
import 'package:gitbat/core/models/frame_settings.dart';
import 'package:gitbat/core/painting/animation_decoration_painter.dart';
import 'package:gitbat/core/painting/frame_painter.dart' show FrameGeometry;
import 'package:gitbat/core/ui/frame/frame_style_picker.dart';

// Cada quadro do GIF/WebP decorado é pintado aqui antes de ir para o FFmpeg:
// confere pixel a pixel o fundo, a margem, a transparência e a borda.

const _blue = Color(0xFF0000FF);
const _green = Color(0xFF00FF00);
const _size = 300;

/// 20x20: metade esquerda vermelha, metade direita transparente.
Future<ui.Image> _halfRed() {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 10, 20),
    Paint()..color = const Color(0xFFFF0000),
  );
  return recorder.endRecording().toImage(20, 20);
}

/// RGBA do pixel (x, y) de um quadro [_size]×[_size].
List<int> _pixel(Uint8List rgba, int x, int y) {
  final i = (y * _size + x) * 4;
  return rgba.sublist(i, i + 4);
}

Future<Uint8List> _compose(AnimationDecoration decoration) async {
  final frame = await _halfRed();
  try {
    return await composeDecoratedFrameRgba(
      frame,
      decoration,
      width: _size,
      height: _size,
    );
  } finally {
    frame.dispose();
  }
}

void main() {
  // Margem de 25%: num quadro de 300, a animação fica em 50..250.
  const margin = AnimationDecoration(marginRatio: 0.25);

  test('fundo colorido: margem e transparência da animação na cor', () async {
    final rgba = await _compose(
      margin.copyWith(transparentBackground: false, backgroundColor: _blue),
    );
    expect(rgba.length, _size * _size * 4);
    expect(_pixel(rgba, 10, 10), [0, 0, 255, 255]); // margem
    expect(_pixel(rgba, 100, 150), [255, 0, 0, 255]); // metade vermelha
    expect(_pixel(rgba, 200, 150), [0, 0, 255, 255]); // era transparente
  });

  test('fundo transparente: o que era transparente continua', () async {
    final rgba = await _compose(margin);
    expect(_pixel(rgba, 10, 10)[3], 0);
    expect(_pixel(rgba, 200, 150)[3], 0);
    expect(_pixel(rgba, 100, 150), [255, 0, 0, 255]);
  });

  test('borda: anel na cor escolhida, por cima da margem', () async {
    final border = frameWithStyle(
      const FrameSettings(color: _green),
      FrameStyle.medium,
    );
    final decoration = margin.copyWith(border: border);
    final thickness = FrameGeometry.of(const Size(300, 300), border).thickness;
    expect(thickness, greaterThan(2));

    final rgba = await _compose(decoration);
    final edge = (thickness / 2).floor();
    expect(_pixel(rgba, edge, 150), [0, 255, 0, 255]);
    expect(_pixel(rgba, _size - 1 - edge, 150), [0, 255, 0, 255]);
    // Dentro da borda, a margem segue transparente e a animação intacta.
    expect(_pixel(rgba, thickness.ceil() + 3, 150)[3], 0);
    expect(_pixel(rgba, 100, 150), [255, 0, 0, 255]);
  });

  test('cantos arredondados: fora da curva fica o fundo', () async {
    final border = frameWithStyle(
      const FrameSettings(color: _green),
      FrameStyle.thick,
    ).copyWith(cornerRatio: 0.3);
    final transparent = await _compose(margin.copyWith(border: border));
    expect(_pixel(transparent, 0, 0)[3], 0);

    final colored = await _compose(
      margin.copyWith(
        border: border,
        transparentBackground: false,
        backgroundColor: _blue,
      ),
    );
    expect(_pixel(colored, 0, 0), [0, 0, 255, 255]);
  });

  test('DecorationLayout: sem borda, o recorte é o quadro inteiro', () {
    final layout = DecorationLayout.of(const Size(300, 300), margin, 1);
    expect(layout.ring, isNull);
    expect(layout.clip.outerRect, const Rect.fromLTWH(0, 0, 300, 300));
    expect(layout.content, const Rect.fromLTWH(50, 50, 200, 200));
  });
}
