import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/crop_rect.dart';
import 'package:gitbat/features/svg/models/svg_edit_settings.dart';
import 'package:gitbat/features/svg/models/svg_export_options.dart';
import 'package:gitbat/features/svg/models/svg_info.dart';
import 'package:gitbat/features/svg/services/svg_raster_export.dart';
import 'package:gitbat/features/svg/services/svg_xml_editor.dart';
import 'package:xml/xml.dart';

// Exportação de "Editar SVG" em PNG/WebP: o conteúdo é rasterizado com
// filtro/cor/opacidade em Dart (o leitor de SVG ignora `<filter>`) e entra
// como `<image>` no lugar da arte.

/// 40x20: metade esquerda vermelha, metade direita transparente.
const _svg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 20" '
    'width="40" height="20"><rect x="0" y="0" width="20" height="20" '
    'fill="#ff0000"/></svg>';
const _info = SvgInfo(path: '', width: 40, height: 20);

/// PNG 1x1 qualquer — o conteúdo do `<image>` não importa nos testes de XML.
final _pngStub = Uint8List.fromList([137, 80, 78, 71]);

Future<(int, int, ByteData)> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final result = (image.width, image.height, data);
  image.dispose();
  return result;
}

/// RGBA do pixel (x, y).
List<int> _pixel((int, int, ByteData) decoded, int x, int y) {
  final (width, _, data) = decoded;
  final i = (y * width + x) * 4;
  return [
    data.getUint8(i),
    data.getUint8(i + 1),
    data.getUint8(i + 2),
    data.getUint8(i + 3),
  ];
}

void main() {
  group('XML', () {
    test('renderContentOnlySvg: só a arte, no tamanho do viewBox', () {
      final content = renderContentOnlySvg(
        _svg,
        _info,
        const SvgEditSettings().drawing,
      );
      expect(content.width, 40);
      expect(content.height, 20);
      final root = XmlDocument.parse(content.xml).rootElement;
      expect(root.getAttribute('width'), '40');
      expect(root.getAttribute('height'), '20');
      expect(root.findAllElements('rect'), hasLength(1));
    });

    test('bakedContentPng troca o conteúdo por <image> e omite filtro e '
        'opacidade; recorte e fundo continuam', () {
      final settings = const SvgEditSettings(
        crop: CropRect(x: 0, y: 0, width: 20, height: 20),
        transparentBackground: false,
        backgroundColor: Color(0xFF00FF00),
        filterType: SvgFilterType.grayscale,
        opacity: 0.5,
      );
      final xml = renderEditedSvg(
        _svg,
        _info,
        settings,
        bakedContentPng: _pngStub,
      );
      final root = XmlDocument.parse(xml).rootElement;

      expect(root.findAllElements('filter'), isEmpty);
      expect(
        root.descendantElements.where((e) => e.getAttribute('opacity') != null),
        isEmpty,
      );
      final images = root.findAllElements('image').toList();
      expect(images, hasLength(1));
      expect(images.single.getAttribute('width'), '40');
      expect(images.single.getAttribute('height'), '20');
      expect(
        images.single.getAttribute('href'),
        startsWith('data:image/png;base64,'),
      );
      // A arte original saiu; o fundo (rect) e o recorte (viewBox) ficaram.
      expect(
        root
            .findAllElements('rect')
            .where((r) => r.getAttribute('fill') == '#ff0000'),
        isEmpty,
      );
      expect(root.getAttribute('viewBox'), '0 0 20 20');
    });

    test('sem bakedContentPng o SVG continua com <filter> (nada muda)', () {
      final xml = renderEditedSvg(
        _svg,
        _info,
        const SvgEditSettings(filterType: SvgFilterType.invert),
      );
      expect(XmlDocument.parse(xml).findAllElements('filter'), hasLength(1));
      expect(XmlDocument.parse(xml).findAllElements('image'), isEmpty);
    });
  });

  group('PNG', () {
    testWidgets('sai no tamanho escolhido, com a transparência', (
      tester,
    ) async {
      final png = await tester.runAsync(
        () => rasterizeEditedSvg(
          source: _svg,
          info: _info,
          settings: const SvgEditSettings(),
          baseWidth: 40,
          baseHeight: 20,
          scale: SvgRasterScale.x2,
        ),
      );
      final decoded = (await tester.runAsync(() => _decode(png!)))!;
      expect(decoded.$1, 80);
      expect(decoded.$2, 40);
      expect(_pixel(decoded, 10, 20), [255, 0, 0, 255]);
      expect(_pixel(decoded, 70, 20)[3], 0);
    });

    testWidgets('o filtro (que o leitor de SVG ignoraria) vale no PNG', (
      tester,
    ) async {
      final png = await tester.runAsync(
        () => rasterizeEditedSvg(
          source: _svg,
          info: _info,
          settings: const SvgEditSettings(filterType: SvgFilterType.invert),
          baseWidth: 40,
          baseHeight: 20,
          scale: SvgRasterScale.x1,
        ),
      );
      final decoded = (await tester.runAsync(() => _decode(png!)))!;
      // Vermelho invertido = ciano.
      final p = _pixel(decoded, 5, 10);
      expect(p[0], lessThan(10));
      expect(p[1], greaterThan(245));
      expect(p[2], greaterThan(245));
      expect(p[3], 255);
    });

    testWidgets('opacidade e fundo: o fundo fica opaco, a arte por cima '
        'meio transparente', (tester) async {
      final png = await tester.runAsync(
        () => rasterizeEditedSvg(
          source: _svg,
          info: _info,
          settings: const SvgEditSettings(
            opacity: 0.5,
            transparentBackground: false,
            backgroundColor: Color(0xFF0000FF),
          ),
          baseWidth: 40,
          baseHeight: 20,
          scale: SvgRasterScale.x1,
        ),
      );
      final decoded = (await tester.runAsync(() => _decode(png!)))!;
      final art = _pixel(decoded, 5, 10);
      expect(art[0], closeTo(128, 3));
      expect(art[2], closeTo(127, 3));
      expect(art[3], 255);
      expect(_pixel(decoded, 35, 10), [0, 0, 255, 255]);
    });
  });
}
