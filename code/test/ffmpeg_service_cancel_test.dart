import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/ffmpeg/ffmpeg_service.dart';

// Cancelar entre dois comandos do FFmpeg, quando não há sessão para parar.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Object?> encode(FfmpegService ffmpeg) async {
    try {
      await ffmpeg.encodeCollageSequence(
        framePattern: '/tmp/quadro_%05d.png',
        fps: 10,
        outputPath: '/tmp/nao_existe.webp',
        webp: true,
      );
      return null;
    } catch (error) {
      return error;
    }
  }

  test('o próximo comando nem começa', () async {
    final ffmpeg = FfmpegService();
    await ffmpeg.cancel();
    final error = await encode(ffmpeg);
    expect(error, isA<FfmpegException>());
    expect((error! as FfmpegException).message, 'Conversão cancelada.');
  });

  test('um trabalho novo não herda o cancelamento do anterior', () async {
    final ffmpeg = FfmpegService();
    await ffmpeg.cancel();
    ffmpeg.clearCancel();
    expect(ffmpeg.isCancelled, isFalse);
    // Sem o plugin no teste, chegar até ele já falha — mas de outro jeito.
    expect(await encode(ffmpeg), isNot(isA<FfmpegException>()));
  });
}
