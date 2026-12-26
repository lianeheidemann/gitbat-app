import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/services/image_decoding.dart';

import 'helpers/animated_gif.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Uint8List> png(int width, int height) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawPaint(ui.Paint());
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }

  test('foto parada: tamanho e um quadro', () async {
    final bytes = await png(30, 20);
    expect(await readImageInfo(bytes), (width: 30, height: 20, frames: 1));
    final image = await decodeFirstFrame(bytes);
    expect((image.width, image.height), (30, 20));
    image.dispose();
  });

  test('GIF animado: conta os quadros', () async {
    final info = await readImageInfo(
      animatedGifBytes(frames: 3, delayCentiseconds: 10),
    );
    expect(info, (width: 40, height: 40, frames: 3));
  });
}
