import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../models/animation_decoration.dart';
import 'frame_painter.dart' show FrameGeometry;

/// Geometria de um quadro decorado ([AnimationDecoration]) num tamanho
/// qualquer — a prévia (`decoration_preview.dart`) e a exportação
/// ([paintDecoratedFrame]) usam esta mesma conta, para nunca divergirem.
class DecorationLayout {
  const DecorationLayout._({
    required this.canvas,
    required this.content,
    required this.clip,
    required this.ring,
  });

  /// [size] é o quadro inteiro; [contentAspect], largura/altura da animação.
  factory DecorationLayout.of(
    Size size,
    AnimationDecoration decoration,
    double contentAspect,
  ) {
    final canvas = Offset.zero & size;
    final content = decoration.contentRect(size, contentAspect);
    if (!decoration.hasBorder) {
      return DecorationLayout._(
        canvas: canvas,
        content: content,
        clip: RRect.fromRectAndRadius(canvas, Radius.zero),
        ring: null,
      );
    }
    // Mesma espessura e mesmos cantos da borda das outras telas
    // (`FrameGeometry`): proporcionais ao tamanho, nítidos em qualquer
    // resolução.
    final geometry = FrameGeometry.of(size, decoration.border);
    final outer = RRect.fromRectAndRadius(
      canvas,
      Radius.circular(geometry.outerRadius),
    );
    return DecorationLayout._(
      canvas: canvas,
      content: content,
      clip: geometry.contentClip,
      ring: (outer: outer, inner: geometry.contentClip),
    );
  }

  /// O quadro inteiro.
  final Rect canvas;

  /// Onde a animação é desenhada (dentro da margem).
  final Rect content;

  /// Recorte do miolo: dentro da borda, com os cantos de dentro
  /// arredondados (o quadro inteiro, sem borda).
  final RRect clip;

  /// O anel da borda (o de fora menos o de dentro); `null` sem borda.
  final ({RRect outer, RRect inner})? ring;
}

/// Desenha um quadro [frame] da animação, decorado, ocupando [size]:
///  1. o fundo, quando não é transparente — o quadro todo, inclusive os
///     cantos de fora do arredondamento (a mesma regra de `paintFrame`);
///  2. o quadro da animação na área da margem, recortado pelo miolo;
///  3. o anel da borda por cima.
/// Com fundo transparente, o que era transparente continua transparente.
void paintDecoratedFrame(
  Canvas canvas,
  Size size,
  ui.Image frame,
  AnimationDecoration decoration,
) {
  final layout = DecorationLayout.of(
    size,
    decoration,
    frame.width / frame.height,
  );
  if (!decoration.transparentBackground) {
    canvas.drawRect(layout.canvas, Paint()..color = decoration.backgroundColor);
  }
  canvas
    ..save()
    ..clipRRect(layout.clip);
  canvas.drawImageRect(
    frame,
    Rect.fromLTWH(0, 0, frame.width.toDouble(), frame.height.toDouble()),
    layout.content,
    Paint()..filterQuality = FilterQuality.high,
  );
  canvas.restore();
  final ring = layout.ring;
  if (ring != null) {
    canvas.drawDRRect(
      ring.outer,
      ring.inner,
      Paint()..color = decoration.border.color,
    );
  }
}

/// [frame] decorado num quadro de [width]×[height], em RGBA cru com alfa
/// "reto" — o formato que o `.mov` intermediário recebe
/// (`FfmpegService.rawRgbaToMov`).
Future<Uint8List> composeDecoratedFrameRgba(
  ui.Image frame,
  AnimationDecoration decoration, {
  required int width,
  required int height,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  paintDecoratedFrame(
    canvas,
    Size(width.toDouble(), height.toDouble()),
    frame,
    decoration,
  );
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width, height);
    try {
      final data = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}
