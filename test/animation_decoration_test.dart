import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/animation_decoration.dart';
import 'package:gitbat/core/models/frame_settings.dart';

// Fundo, margem e borda de "Converter formato": a geometria que a prévia e a
// exportação dividem.

const _pink = Color(0xFFFF66AA);

void main() {
  group('quando decorar', () {
    test('o padrão é neutro: a conversão fica igual à de antes', () {
      const d = AnimationDecoration();
      expect(d.isNeutral, isTrue);
      expect(d.needsComposition(outputSupportsAlpha: true), isFalse);
      expect(d.needsComposition(outputSupportsAlpha: false), isFalse);
    });

    test('só a cor: decora GIF/WebP; no MP4 basta o fundo do FFmpeg', () {
      const d = AnimationDecoration(
        transparentBackground: false,
        backgroundColor: _pink,
      );
      expect(d.isNeutral, isFalse);
      expect(d.needsComposition(outputSupportsAlpha: true), isTrue);
      expect(d.needsComposition(outputSupportsAlpha: false), isFalse);
    });

    test('margem ou borda sempre decoram', () {
      const margin = AnimationDecoration(marginRatio: 0.1);
      const border = AnimationDecoration(
        border: FrameSettings(style: FrameStyle.medium),
      );
      for (final d in [margin, border]) {
        expect(d.needsComposition(outputSupportsAlpha: true), isTrue);
        expect(d.needsComposition(outputSupportsAlpha: false), isTrue);
      }
    });
  });

  test('forOutput: sem alfa (MP4), "Transparente" vira a cor', () {
    const d = AnimationDecoration(backgroundColor: _pink);
    expect(d.forOutput(supportsAlpha: true).transparentBackground, isTrue);
    final mp4 = d.forOutput(supportsAlpha: false);
    expect(mp4.transparentBackground, isFalse);
    expect(mp4.backgroundColor, _pink);
  });

  test('copyWith limita a margem ao máximo', () {
    expect(
      const AnimationDecoration().copyWith(marginRatio: 0.9).marginRatio,
      AnimationDecoration.maxMarginRatio,
    );
    expect(
      const AnimationDecoration().copyWith(marginRatio: -1).marginRatio,
      0,
    );
  });

  group('tamanho', () {
    test('a margem é uma fração do menor lado, dos dois lados', () {
      const d = AnimationDecoration(marginRatio: 0.1);
      expect(d.marginPixels(100, 50), 5);
      expect(d.canvasSize(100, 50), (110, 60));
    });

    test('o quadro final sempre tem lados pares', () {
      expect(const AnimationDecoration().canvasSize(101, 51), (102, 52));
      const d = AnimationDecoration(marginRatio: 0.3);
      final (w, h) = d.canvasSize(99, 33);
      expect(w.isEven, isTrue);
      expect(h.isEven, isTrue);
    });

    test('contentRect centraliza a animação dentro da margem', () {
      const d = AnimationDecoration(marginRatio: 0.1);
      final rect = d.contentRect(const Size(110, 60), 2);
      expect(rect.left, closeTo(5, 1e-9));
      expect(rect.top, closeTo(5, 1e-9));
      expect(rect.width, closeTo(100, 1e-9));
      expect(rect.height, closeTo(50, 1e-9));
    });

    test('contentRect vale em qualquer escala (prévia na tela)', () {
      const d = AnimationDecoration(marginRatio: 0.1);
      final rect = d.contentRect(const Size(55, 30), 2);
      expect(rect.left, closeTo(2.5, 1e-9));
      expect(rect.width, closeTo(50, 1e-9));
    });

    test('animação em pé', () {
      const d = AnimationDecoration(marginRatio: 0.25);
      final (w, h) = d.canvasSize(40, 80);
      expect((w, h), (60, 100));
      final rect = d.contentRect(Size(w.toDouble(), h.toDouble()), 0.5);
      expect(rect.left, closeTo(10, 1e-9));
      expect(rect.top, closeTo(10, 1e-9));
      expect(rect.height, closeTo(80, 1e-9));
    });
  });

  test('borderForPainting leva o fundo para os cantos de fora', () {
    const d = AnimationDecoration(
      transparentBackground: false,
      backgroundColor: _pink,
      border: FrameSettings(style: FrameStyle.thin),
    );
    expect(d.borderForPainting.transparentBackground, isFalse);
    expect(d.borderForPainting.backgroundColor, _pink);
    expect(d.borderForPainting.style, FrameStyle.thin);
  });
}
