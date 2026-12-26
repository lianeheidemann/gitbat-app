import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/features/svg/models/svg_export_options.dart';

void main() {
  test('cada formato traz a própria extensão; só PNG/WebP rasterizam', () {
    expect(SvgExportFormat.svg.extension, 'svg');
    expect(SvgExportFormat.png.extension, 'png');
    expect(SvgExportFormat.webp.extension, 'webp');
    expect(SvgExportFormat.svg.isRaster, isFalse);
    expect(SvgExportFormat.png.isRaster, isTrue);
    expect(SvgExportFormat.webp.isRaster, isTrue);
  });

  test('o tamanho multiplica o resultado', () {
    expect(SvgRasterScale.x1.sizeFor(24, 24), (24, 24));
    expect(SvgRasterScale.x2.sizeFor(24, 24), (48, 48));
    expect(SvgRasterScale.x8.sizeFor(120, 80), (960, 640));
  });

  test('nunca passa de 4096 px no maior lado, mantendo a proporção', () {
    expect(SvgRasterScale.x8.sizeFor(1000, 500), (4096, 2048));
    expect(SvgRasterScale.x4.sizeFor(300, 1200), (1024, 4096));
  });

  test('nunca menor que 1x1', () {
    expect(SvgRasterScale.x1.sizeFor(0.2, 0.2), (1, 1));
  });
}
