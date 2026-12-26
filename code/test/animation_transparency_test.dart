import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/services/animation_transparency.dart';

import 'helpers/animated_gif.dart';

// "Converter formato" só mostra "Fundo e borda" para GIF/WebP com
// transparência — lida da estrutura do arquivo, sem decodificar imagem.

/// Cabeçalho RIFF/WEBP com o primeiro chunk [chunk] e o byte [flags] logo
/// depois do cabeçalho do chunk (o byte 20 do arquivo). O `VP8L` guarda o
/// bit de alfa no byte 24, por isso [extra].
Uint8List _webp(String chunk, {int flags = 0, int extra = 0}) {
  final bytes = <int>[
    ...'RIFF'.codeUnits,
    0, 0, 0, 0, // tamanho (não importa aqui)
    ...'WEBP'.codeUnits,
    ...chunk.codeUnits,
    10, 0, 0, 0, // tamanho do chunk
    flags, 0, 0, 0,
    extra, 0, 0, 0, 0, 0,
  ];
  return Uint8List.fromList(bytes);
}

void main() {
  group('WebP', () {
    test('VP8X com o flag de alfa tem transparência', () {
      final result = parseAnimationStructure(_webp('VP8X', flags: 0x10 | 0x02));
      expect(result?.hasTransparency, isTrue);
    });

    test('VP8X animado sem o flag de alfa não tem', () {
      final result = parseAnimationStructure(_webp('VP8X', flags: 0x02));
      expect(result?.hasTransparency, isFalse);
    });

    test('VP8L lê o bit de alfa do próprio cabeçalho', () {
      expect(
        parseAnimationStructure(_webp('VP8L', extra: 0x10))?.hasTransparency,
        isTrue,
      );
      expect(parseAnimationStructure(_webp('VP8L'))?.hasTransparency, isFalse);
    });

    test('VP8 (com perda, simples) nunca tem alfa', () {
      expect(
        parseAnimationStructure(_webp('VP8 ', flags: 0xFF))?.hasTransparency,
        isFalse,
      );
    });

    test('WebP não informa o quadro mais curto (vem do codec)', () {
      expect(
        parseAnimationStructure(_webp('VP8X', flags: 0x10))?.shortestFrameMs,
        isNull,
      );
    });
  });

  group('GIF', () {
    test('sem cor transparente', () {
      final result = parseAnimationStructure(
        animatedGifBytes(frames: 3, delayCentiseconds: 4),
      );
      expect(result?.hasTransparency, isFalse);
      expect(result?.shortestFrameMs, 40);
    });

    test('com cor transparente no controle gráfico', () {
      final result = parseAnimationStructure(
        animatedGifBytes(frames: 3, delayCentiseconds: 4, transparentIndex: 3),
      );
      expect(result?.hasTransparency, isTrue);
    });

    test('atraso de 0 ou 1 centésimo conta como 100 ms', () {
      for (final delay in [0, 1]) {
        final result = parseAnimationStructure(
          animatedGifBytes(frames: 2, delayCentiseconds: delay),
        );
        expect(result?.shortestFrameMs, 100, reason: 'atraso $delay');
      }
    });

    test('arquivo cortado devolve o que já leu, sem lançar', () {
      final full = animatedGifBytes(
        frames: 2,
        delayCentiseconds: 5,
        transparentIndex: 0,
      );
      final cut = Uint8List.sublistView(full, 0, full.length ~/ 2);
      final result = parseAnimationStructure(cut);
      expect(result?.hasTransparency, isTrue);
      expect(result?.shortestFrameMs, 50);
    });
  });

  test('outros arquivos devolvem null', () {
    expect(parseAnimationStructure(Uint8List.fromList([1, 2, 3])), isNull);
    expect(
      parseAnimationStructure(
        Uint8List.fromList('not an image at all'.codeUnits),
      ),
      isNull,
    );
  });

  test('arquivo que não existe devolve null', () async {
    expect(await readAnimationStructure('/nao/existe.gif'), isNull);
  });
}
