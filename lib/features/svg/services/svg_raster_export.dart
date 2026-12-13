import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/painting/frame_painter.dart' show rasterizeCanvas;
import '../models/svg_edit_settings.dart';
import '../models/svg_export_options.dart';
import '../models/svg_info.dart';
import 'svg_xml_editor.dart';

/// Exportação de "Editar SVG" em imagem (PNG; o WebP parte deste PNG, ver
/// `FfmpegService.encodeStillWebp`).
///
/// O leitor de SVG do app (`flutter_svg`) ignora `<filter>`, então
/// rasterizar direto o XML de [renderEditedSvg] perderia o filtro, a aba
/// "Cor" e a opacidade. Por isso são duas passadas:
///  1. só o conteúdo (arte + Pincel, [renderContentOnlySvg]) é rasterizado
///     com os mesmos `ColorFilter` e a mesma opacidade da prévia
///     ([SvgEditSettings.contentColorFilters]);
///  2. essa imagem entra no lugar do conteúdo ([renderEditedSvg] com
///     `bakedContentPng`) e o resto — recorte, giro, espelho, fundo,
///     posição, borda, stickers e textos — sai do mesmo XML do SVG salvo,
///     rasterizado no tamanho escolhido.
///
/// [baseWidth]/[baseHeight] são o tamanho do resultado (já recortado e
/// girado), em unidades de exibição; o PNG sai com [SvgRasterScale.sizeFor]
/// disso. Áreas transparentes continuam transparentes.
Future<Uint8List> rasterizeEditedSvg({
  required String source,
  required SvgInfo info,
  required SvgEditSettings settings,
  required double baseWidth,
  required double baseHeight,
  required SvgRasterScale scale,
  Map<String, StickerSvgArt> stickerArt = const {},
}) async {
  final (outWidth, outHeight) = scale.sizeFor(baseWidth, baseHeight);

  // A arte precisa de pelo menos a mesma densidade de pixels da saída — e
  // mais, se o desenho foi ampliado com os dedos (posição livre).
  final density =
      (outWidth / baseWidth) * math.max(1.0, settings.placement.scale);
  final (contentWidth, contentHeight) = _capped(
    info.width * density,
    info.height * density,
  );
  final contentPng = await _rasterizeContent(
    source: source,
    info: info,
    settings: settings,
    width: contentWidth,
    height: contentHeight,
  );

  final xml = renderEditedSvg(
    source,
    info,
    settings,
    stickerArt: stickerArt,
    bakedContentPng: contentPng,
  );
  return _rasterizeSvgString(xml, outWidth, outHeight);
}

/// Passada 1: o conteúdo em [width]×[height] com ajuste fino, preset e
/// opacidade — na ordem da prévia (`SvgEditPage._withColorAndOpacity`): o
/// filtro mais interno é aplicado primeiro, a opacidade por último.
Future<Uint8List> _rasterizeContent({
  required String source,
  required SvgInfo info,
  required SvgEditSettings settings,
  required int width,
  required int height,
}) async {
  final content = renderContentOnlySvg(source, info, settings.drawing);
  final pictureInfo = await vg.loadPicture(SvgStringLoader(content.xml), null);
  try {
    return await rasterizeCanvas(width, height, (canvas, size) {
      final bounds = Offset.zero & size;
      var layers = 0;
      if (settings.opacity < 1) {
        canvas.saveLayer(
          bounds,
          Paint()..color = Color.fromRGBO(0, 0, 0, settings.opacity),
        );
        layers++;
      }
      // Do mais externo para o mais interno: o último da lista (o preset)
      // fica por fora, o primeiro (ajuste fino) é aplicado antes.
      for (final filter in settings.contentColorFilters.reversed) {
        canvas.saveLayer(bounds, Paint()..colorFilter = filter);
        layers++;
      }
      canvas.scale(
        size.width / pictureInfo.size.width,
        size.height / pictureInfo.size.height,
      );
      canvas.drawPicture(pictureInfo.picture);
      for (var i = 0; i < layers; i++) {
        canvas.restore();
      }
    });
  } finally {
    pictureInfo.picture.dispose();
  }
}

/// Passada 2: o SVG editado (com o conteúdo já em imagem) em
/// [width]×[height] pixels.
Future<Uint8List> _rasterizeSvgString(String xml, int width, int height) async {
  final pictureInfo = await vg.loadPicture(SvgStringLoader(xml), null);
  try {
    return await rasterizeCanvas(width, height, (canvas, size) {
      canvas.scale(
        size.width / pictureInfo.size.width,
        size.height / pictureInfo.size.height,
      );
      canvas.drawPicture(pictureInfo.picture);
    });
  } finally {
    pictureInfo.picture.dispose();
  }
}

/// [width]×[height] arredondados, com o maior lado limitado a
/// [SvgRasterScale.maxRasterSide] e nunca menores que 1.
(int, int) _capped(double width, double height) {
  final longest = math.max(width, height);
  final shrink = longest > SvgRasterScale.maxRasterSide
      ? SvgRasterScale.maxRasterSide / longest
      : 1.0;
  return (
    math.max(1, (width * shrink).round()),
    math.max(1, (height * shrink).round()),
  );
}
