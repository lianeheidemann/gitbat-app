import 'dart:io';
import 'dart:typed_data';

/// Transparência e tempo de um GIF ou WebP animado, lidos só da estrutura
/// do arquivo (cabeçalhos e blocos), sem decodificar nenhuma imagem — é o
/// que decide se "Converter formato" mostra a seção "Fundo e borda".
///
/// GIF: andamos pelos blocos de verdade (não procuramos bytes soltos, que
/// podem aparecer por acaso dentro dos dados comprimidos) e olhamos o flag
/// de "cor transparente" de cada *Graphic Control Extension*, junto com o
/// atraso de cada quadro. WebP: o flag de alfa do chunk `VP8X`.
class AnimationStructure {
  const AnimationStructure({
    required this.hasTransparency,
    this.shortestFrameMs,
  });

  final bool hasTransparency;

  /// Quadro mais curto, em ms (só no GIF; `null` quando não dá para saber).
  /// Atrasos de 0 ou 1 centésimo contam como 100 ms, como nos navegadores.
  final int? shortestFrameMs;
}

/// Lê [path] e devolve a [AnimationStructure], ou `null` quando não é um
/// GIF/WebP que dê para entender.
Future<AnimationStructure?> readAnimationStructure(String path) async {
  final Uint8List bytes;
  try {
    bytes = await File(path).readAsBytes();
  } on FileSystemException {
    return null;
  }
  return parseAnimationStructure(bytes);
}

/// Versão pura de [readAnimationStructure], para os testes.
AnimationStructure? parseAnimationStructure(Uint8List bytes) =>
    _parseWebp(bytes) ?? _parseGif(bytes);

AnimationStructure? _parseWebp(Uint8List bytes) {
  if (bytes.length < 21) return null;
  String tag(int at) => String.fromCharCodes(bytes.sublist(at, at + 4));
  if (tag(0) != 'RIFF' || tag(8) != 'WEBP') return null;
  // O `VP8X` (formato estendido) é sempre o primeiro chunk quando existe;
  // o byte de flags vem logo depois do cabeçalho do chunk.
  if (tag(12) != 'VP8X') {
    // WebP simples (`VP8 ` com perda sem alfa, ou `VP8L` sem perda): o
    // `VP8L` guarda um bit de "tem alfa" no cabeçalho dele.
    if (tag(12) == 'VP8L' && bytes.length >= 25) {
      return AnimationStructure(hasTransparency: (bytes[24] & 0x10) != 0);
    }
    return const AnimationStructure(hasTransparency: false);
  }
  const alphaFlag = 0x10;
  return AnimationStructure(hasTransparency: (bytes[20] & alphaFlag) != 0);
}

AnimationStructure? _parseGif(Uint8List bytes) {
  if (bytes.length < 13) return null;
  final signature = String.fromCharCodes(bytes.sublist(0, 6));
  if (signature != 'GIF87a' && signature != 'GIF89a') return null;

  var at = 13;
  final packed = bytes[10];
  if (packed & 0x80 != 0) at += 3 * (1 << ((packed & 0x07) + 1));

  var transparent = false;
  int? shortest;

  /// Pula uma sequência de sub-blocos (tamanho + dados, até o tamanho 0).
  /// Devolve -1 se o arquivo acabar no meio.
  int skipSubBlocks(int pos) {
    while (pos < bytes.length) {
      final size = bytes[pos];
      pos += 1;
      if (size == 0) return pos;
      pos += size;
    }
    return -1;
  }

  while (at < bytes.length) {
    final introducer = bytes[at];
    if (introducer == 0x3B) break; // fim do arquivo
    if (introducer == 0x21) {
      if (at + 1 >= bytes.length) break;
      final label = bytes[at + 1];
      if (label == 0xF9 && at + 7 < bytes.length && bytes[at + 2] >= 4) {
        final flags = bytes[at + 3];
        if (flags & 0x01 != 0) transparent = true;
        final delayCs = bytes[at + 4] | (bytes[at + 5] << 8);
        final ms = delayCs <= 1 ? 100 : delayCs * 10;
        if (shortest == null || ms < shortest) shortest = ms;
      }
      at = skipSubBlocks(at + 2);
      if (at < 0) break;
    } else if (introducer == 0x2C) {
      if (at + 10 > bytes.length) break;
      final imagePacked = bytes[at + 9];
      at += 10;
      if (imagePacked & 0x80 != 0) {
        at += 3 * (1 << ((imagePacked & 0x07) + 1));
      }
      at += 1; // tamanho mínimo do código LZW
      at = skipSubBlocks(at);
      if (at < 0) break;
    } else {
      break; // bloco desconhecido: para com o que já leu
    }
  }
  return AnimationStructure(
    hasTransparency: transparent,
    shortestFrameMs: shortest,
  );
}
