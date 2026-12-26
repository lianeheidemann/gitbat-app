import 'package:flutter/painting.dart' show Color;

/// Peças pequenas que toda montagem de linha de comando do FFmpeg usa.

int evenRound(num value) {
  final rounded = value.round();
  return rounded - (rounded % 2);
}

int evenAtLeast2(num value) {
  final even = evenRound(value);
  return even < 2 ? 2 : even;
}

String ffmpegColor(Color color) {
  final rgb = (color.toARGB32() & 0x00FFFFFF).toRadixString(16);
  return '0x${rgb.padLeft(6, '0')}';
}

String ffmpegSeconds(double value) => value.toStringAsFixed(3);

/// Número no formato que o FFmpeg entende: ponto decimal, sem notação
/// científica (que a linha de comando não aceita) e sem casas demais.
String filterNumber(double value) => value.toStringAsFixed(4);
