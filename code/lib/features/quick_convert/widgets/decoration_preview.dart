import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/models/animation_decoration.dart';
import '../../../core/painting/animation_decoration_painter.dart';
import '../../../core/ui/checkerboard_background.dart';

/// Prévia ao vivo do "Fundo e borda" de "Converter formato": a própria
/// animação (o `Image.file` anima GIF e WebP sozinho) com o fundo, a margem
/// e a borda escolhidos. A geometria é a mesma da exportação
/// ([DecorationLayout]), então o que aparece aqui é o que sai no arquivo.
///
/// O fundo transparente aparece como o xadrez das outras telas.
class DecorationPreview extends StatelessWidget {
  const DecorationPreview({
    super.key,
    required this.file,
    required this.contentWidth,
    required this.contentHeight,
    required this.decoration,
    this.maxHeight = 260,
  });

  /// O GIF/WebP de origem.
  final File file;

  /// Tamanho da animação (a Resolução escolhida), sem a margem.
  final int contentWidth;
  final int contentHeight;

  final AnimationDecoration decoration;

  /// Altura máxima na tela — uma animação em pé não empurra os controles
  /// para fora da tela.
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final (canvasWidth, canvasHeight) = decoration.canvasSize(
      contentWidth,
      contentHeight,
    );
    final contentAspect = contentWidth / contentHeight;
    final theme = Theme.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: AspectRatio(
          aspectRatio: canvasWidth / canvasHeight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                final layout = DecorationLayout.of(
                  size,
                  decoration,
                  contentAspect,
                );
                final ring = layout.ring;
                return Stack(
                  key: const ValueKey('decorationPreview'),
                  children: [
                    Positioned.fill(
                      child: decoration.transparentBackground
                          ? const MediaCheckerboard(child: SizedBox.expand())
                          : ColoredBox(color: decoration.backgroundColor),
                    ),
                    Positioned.fill(
                      child: ClipRRect(
                        clipper: _RRectClipper(layout.clip),
                        child: Stack(
                          children: [
                            Positioned.fromRect(
                              rect: layout.content,
                              child: Image.file(
                                file,
                                fit: BoxFit.fill,
                                gaplessPlayback: true,
                                filterQuality: FilterQuality.medium,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (ring != null)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _RingPainter(
                              outer: ring.outer,
                              inner: ring.inner,
                              color: decoration.border.color,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RRectClipper extends CustomClipper<RRect> {
  const _RRectClipper(this.rrect);

  final RRect rrect;

  @override
  RRect getClip(Size size) => rrect;

  @override
  bool shouldReclip(covariant _RRectClipper oldClipper) =>
      oldClipper.rrect != rrect;
}

/// O anel da borda — o mesmo `drawDRRect` de `paintDecoratedFrame`.
class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.outer,
    required this.inner,
    required this.color,
  });

  final RRect outer;
  final RRect inner;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawDRRect(outer, inner, Paint()..color = color);

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.outer != outer || old.inner != inner || old.color != color;
}
