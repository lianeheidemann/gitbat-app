import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/crop_rect.dart';
import 'package:gitbat/core/models/output_transform.dart';
import 'package:gitbat/core/ui/crop/crop_orientation.dart';
import 'package:gitbat/core/ui/crop/crop_overlay.dart';

// Recorte sobre a prévia girada/espelhada: o que se vê e o que se guarda têm
// que ser sempre a mesma região da arte.

const _width = 100;
const _height = 60;
const _crop = CropRect(x: 10, y: 5, width: 30, height: 20);

/// Um ponto da fonte levado para a prévia do jeito direto: girar 90° no
/// sentido horário `quarterTurns` vezes e depois espelhar.
Offset _toDisplay(Offset point, OutputTransform transform) {
  var p = point;
  var size = const Size(_width * 1.0, _height * 1.0);
  for (var i = 0; i < transform.quarterTurns; i++) {
    p = Offset(size.height - p.dy, p.dx);
    size = size.flipped;
  }
  return Offset(
    transform.flipHorizontal ? size.width - p.dx : p.dx,
    transform.flipVertical ? size.height - p.dy : p.dy,
  );
}

Rect _rect(CropRect crop) => Rect.fromLTWH(
  crop.x.toDouble(),
  crop.y.toDouble(),
  crop.width.toDouble(),
  crop.height.toDouble(),
);

Offset _handlePoint(Rect rect, CropHandle handle) => switch (handle) {
  CropHandle.topLeft => rect.topLeft,
  CropHandle.topRight => rect.topRight,
  CropHandle.bottomLeft => rect.bottomLeft,
  CropHandle.bottomRight => rect.bottomRight,
  CropHandle.top => rect.topCenter,
  CropHandle.bottom => rect.bottomCenter,
  CropHandle.left => rect.centerLeft,
  CropHandle.right => rect.centerRight,
};

void main() {
  for (var turns = 0; turns < 4; turns++) {
    for (final flipH in [false, true]) {
      for (final flipV in [false, true]) {
        final transform = OutputTransform(
          quarterTurns: turns,
          flipHorizontal: flipH,
          flipVertical: flipV,
        );
        final display = cropToDisplay(
          _crop,
          transform,
          sourceWidth: _width,
          sourceHeight: _height,
        );

        group('giro $turns, espelho H $flipH, V $flipV:', () {
          test('a janela cai sobre a mesma região da arte', () {
            final source = _rect(_crop);
            expect(
              _rect(display),
              Rect.fromPoints(
                _toDisplay(source.topLeft, transform),
                _toDisplay(source.bottomRight, transform),
              ),
            );
          });

          test('cada alça tocada é a do mesmo ponto da arte', () {
            for (final handle in CropHandle.values) {
              final source = displayHandleToSource(handle, transform);
              expect(
                _toDisplay(_handlePoint(_rect(_crop), source), transform),
                _handlePoint(_rect(display), handle),
                reason: handle.name,
              );
            }
          });

          test('o arraste volta na direção certa', () {
            const drag = Offset(3, 7);
            final source = displayDeltaToSource(drag, transform);
            const start = Offset(20, 20);
            expect(
              _toDisplay(start + source, transform) -
                  _toDisplay(start, transform),
              drag,
            );
          });
        });
      }
    }
  }
}
