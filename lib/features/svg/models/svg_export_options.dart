import 'dart:math' as math;

import '../../../app/translations.dart';

/// Formato em que "Editar SVG" salva: o SVG de verdade (vetor, como sempre)
/// ou uma imagem rasterizada (PNG/WebP), que vai para a galeria.
enum SvgExportFormat {
  svg('SVG', 'Vetor, edita em qualquer tamanho', 'svg', 'image/svg+xml'),
  png('PNG', 'Imagem, com transparência', 'png', 'image/png'),
  webp('WebP', 'Imagem, arquivo menor', 'webp', 'image/webp');

  const SvgExportFormat(
    this.labelPt,
    this.subtitlePt,
    this.extension,
    this.mimeType,
  );

  final String labelPt;
  String get label => trKey(labelPt);
  final String subtitlePt;
  String get subtitle => trKey(subtitlePt);

  /// Extensão do arquivo, sem o ponto.
  final String extension;
  final String mimeType;

  /// PNG e WebP são rasterizados; o SVG continua vetor.
  bool get isRaster => this != SvgExportFormat.svg;
}

/// Tamanho da imagem rasterizada, como múltiplo do tamanho do resultado do
/// SVG (já recortado e girado). Muitos SVGs são ícones pequenos (24×24), por
/// isso há opções bem maiores que o original — sempre dentro de
/// [maxRasterSide].
enum SvgRasterScale {
  x1(1),
  x2(2),
  x4(4),
  x8(8);

  const SvgRasterScale(this.factor);

  final int factor;

  String get label => '${factor}x';

  /// Maior lado permitido na imagem salva — acima disso a memória de um
  /// celular comum começa a ser um problema, e nenhum uso de PNG de ícone
  /// precisa de mais.
  static const maxRasterSide = 4096;

  /// Tamanho em pixels para um resultado de [width]×[height]: multiplicado
  /// por [factor] e, se passar de [maxRasterSide], reduzido mantendo a
  /// proporção. Nunca menor que 1×1.
  (int, int) sizeFor(double width, double height) {
    var w = width * factor;
    var h = height * factor;
    final longest = math.max(w, h);
    if (longest > maxRasterSide) {
      final shrink = maxRasterSide / longest;
      w *= shrink;
      h *= shrink;
    }
    return (math.max(1, w.round()), math.max(1, h.round()));
  }
}

/// O que a folha "Salvar como" de "Editar SVG" devolve.
class SvgExportOptions {
  const SvgExportOptions({
    required this.format,
    this.scale = SvgRasterScale.x1,
  });

  final SvgExportFormat format;

  /// Só vale para PNG/WebP ([SvgExportFormat.isRaster]).
  final SvgRasterScale scale;
}
