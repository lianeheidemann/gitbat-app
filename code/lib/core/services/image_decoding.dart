import 'dart:typed_data';
import 'dart:ui' as ui;

/// Primeiro quadro de [bytes] (foto, GIF ou WebP). Quem chama libera a
/// imagem; o decodificador, que segura a memória dos quadros, já sai
/// liberado daqui.
Future<ui.Image> decodeFirstFrame(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

/// Tamanho de [bytes] em pixels e quantos quadros tem (1 = imagem parada).
Future<({int width, int height, int frames})> readImageInfo(
  Uint8List bytes,
) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final image = (await codec.getNextFrame()).image;
    final info = (
      width: image.width,
      height: image.height,
      frames: codec.frameCount,
    );
    image.dispose();
    return info;
  } finally {
    codec.dispose();
  }
}
