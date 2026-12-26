import '../../../app/language_controller.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Área tracejada que convida a anexar o arquivo, no lugar do cartão de
/// informações enquanto não há nenhum escolhido. A área inteira é o alvo do
/// toque, não só o "+".
class PickDropzone extends StatelessWidget {
  const PickDropzone({super.key, required this.loading, required this.onTap});

  final bool loading;
  final VoidCallback? onTap;

  static const _radius = 22.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      // Mesmo raio dos Card do tema, para a área vazia e o cartão que a
      // substitui terem a mesma silhueta.
      color: scheme.primary.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(_radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_radius),
        child: CustomPaint(
          painter: _DashedBorderPainter(
            color: scheme.primary.withValues(alpha: 0.55),
            radius: _radius,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: loading
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: scheme.onPrimary,
                          ),
                        )
                      : Icon(
                          Icons.add_rounded,
                          size: 22,
                          color: scheme.onPrimary,
                        ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        loading
                            ? tr('Abrindo…', 'Opening…')
                            : tr('Escolher arquivo', 'Choose file'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr('Vídeo, GIF ou WebP', 'Video, GIF or WebP'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Contorno tracejado de canto arredondado. O `_DashedLine` da tela inicial
/// não serve aqui: ele é uma fileira de quadradinhos, que não acompanha
/// curva. Este percorre o contorno com `computeMetrics` e desenha pedaços.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const _stroke = 1.6;
  static const _dash = 7.0;
  static const _gap = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;

    // Encolhe meio traço para dentro: o traço é centrado no caminho, então
    // sem isso metade dele cairia fora da área do widget.
    final rect = (Offset.zero & size).deflate(_stroke / 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + _dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
