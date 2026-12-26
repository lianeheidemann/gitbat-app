import 'dart:ui' show Offset;

import '../../models/crop_rect.dart';
import '../../models/output_transform.dart';
import 'crop_overlay.dart' show CropHandle;

// Recorte sobre uma prévia já girada/espelhada (Editar SVG): a janela é
// guardada no espaço original da fonte, mas desenhada e arrastada no espaço
// que a pessoa vê. Aqui ficam as duas traduções — ida para desenhar, volta
// para o arraste. A ordem é a de [OutputTransform]: girar e depois espelhar;
// a volta desfaz ao contrário.

/// [crop], do espaço original de uma fonte de [sourceWidth]x[sourceHeight],
/// para o espaço da prévia com [transform] aplicado.
CropRect cropToDisplay(
  CropRect crop,
  OutputTransform transform, {
  required int sourceWidth,
  required int sourceHeight,
}) {
  var CropRect(:x, :y, :width, :height) = crop;
  var boundsWidth = sourceWidth;
  var boundsHeight = sourceHeight;

  for (var i = 0; i < transform.quarterTurns; i++) {
    (x, y) = (boundsHeight - (y + height), x);
    (width, height) = (height, width);
    (boundsWidth, boundsHeight) = (boundsHeight, boundsWidth);
  }
  if (transform.flipHorizontal) x = boundsWidth - (x + width);
  if (transform.flipVertical) y = boundsHeight - (y + height);

  return CropRect(x: x, y: y, width: width, height: height);
}

/// Um arraste medido na prévia com [transform], no espaço original.
Offset displayDeltaToSource(Offset delta, OutputTransform transform) {
  var dx = transform.flipHorizontal ? -delta.dx : delta.dx;
  var dy = transform.flipVertical ? -delta.dy : delta.dy;
  for (var i = 0; i < transform.quarterTurns; i++) {
    (dx, dy) = (dy, -dx);
  }
  return Offset(dx, dy);
}

/// Qual alça do recorte original corresponde à alça [handle] tocada na
/// prévia com [transform]. Sem isso, arrastar um canto com a arte girada ou
/// espelhada mexeria no lado errado do recorte.
CropHandle displayHandleToSource(CropHandle handle, OutputTransform transform) {
  var source = handle;
  if (transform.flipHorizontal) source = _mirrorHorizontally(source);
  if (transform.flipVertical) source = _mirrorVertically(source);
  for (var i = 0; i < transform.quarterTurns; i++) {
    source = _undoQuarterTurn(source);
  }
  return source;
}

CropHandle _mirrorHorizontally(CropHandle handle) => switch (handle) {
  CropHandle.topLeft => CropHandle.topRight,
  CropHandle.topRight => CropHandle.topLeft,
  CropHandle.bottomLeft => CropHandle.bottomRight,
  CropHandle.bottomRight => CropHandle.bottomLeft,
  CropHandle.left => CropHandle.right,
  CropHandle.right => CropHandle.left,
  CropHandle.top => CropHandle.top,
  CropHandle.bottom => CropHandle.bottom,
};

CropHandle _mirrorVertically(CropHandle handle) => switch (handle) {
  CropHandle.topLeft => CropHandle.bottomLeft,
  CropHandle.bottomLeft => CropHandle.topLeft,
  CropHandle.topRight => CropHandle.bottomRight,
  CropHandle.bottomRight => CropHandle.topRight,
  CropHandle.top => CropHandle.bottom,
  CropHandle.bottom => CropHandle.top,
  CropHandle.left => CropHandle.left,
  CropHandle.right => CropHandle.right,
};

/// Um passo pra trás no ciclo horário de cantos/lados — desfaz um quarto
/// de volta de rotação na identidade do handle (ex.: o que a pessoa vê
/// como canto superior-direito, com a arte girada 90°, é o canto
/// superior-esquerdo no espaço original).
CropHandle _undoQuarterTurn(CropHandle handle) => switch (handle) {
  CropHandle.topLeft => CropHandle.bottomLeft,
  CropHandle.topRight => CropHandle.topLeft,
  CropHandle.bottomRight => CropHandle.topRight,
  CropHandle.bottomLeft => CropHandle.bottomRight,
  CropHandle.top => CropHandle.left,
  CropHandle.right => CropHandle.top,
  CropHandle.bottom => CropHandle.right,
  CropHandle.left => CropHandle.bottom,
};
