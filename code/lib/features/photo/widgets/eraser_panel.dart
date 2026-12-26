import '../../../app/language_controller.dart';
import 'package:flutter/material.dart';

import '../../../core/ui/option_pill_button.dart';
import '../models/eraser_mask.dart';

/// O painel da Borracha mágica, abaixo da linha de ferramentas do Pincel.
/// A ordem segue o uso: escolher como marcar, ajustar o tamanho e a
/// qualidade, apagar — e só depois os botões de arrependimento. Divisórias
/// separam os três blocos. O estado da seleção vai no resumo da aba.
///
/// Tudo é compacto de propósito (rótulos de 13sp, botões de escolha de
/// 34dp) para caber numa tela de 360dp, e nenhum texto usa reticências:
/// o que não cabe encolhe um pouco em vez de virar "Nor…".
///
/// Só mostra e avisa: a seleção, a execução e o desfazer são da tela.
class EraserPanel extends StatelessWidget {
  const EraserPanel({
    super.key,
    required this.mask,
    required this.onMaskChanged,
    required this.tool,
    required this.onToolChanged,
    required this.brushPercent,
    required this.brushRadius,
    required this.onBrushPercentChanged,
    required this.quality,
    required this.onQualityChanged,
    required this.erasing,
    required this.onErase,
    this.onRetry,
    this.onFitView,
  });

  final EraserMask mask;
  final ValueChanged<EraserMask> onMaskChanged;

  final EraserTool tool;
  final ValueChanged<EraserTool> onToolChanged;

  /// Tamanho do pincel como porcentagem do menor lado da foto, e o raio em
  /// pixels da foto que ela dá — ver [brushRadiusFor].
  final double brushPercent;
  final double brushRadius;
  final ValueChanged<double> onBrushPercentChanged;

  final EraserQuality quality;
  final ValueChanged<EraserQuality> onQualityChanged;

  /// Reconstrução em andamento: nada pode ser tocado até o fim.
  final bool erasing;
  final VoidCallback onErase;

  /// Repetir a última apagada — `null` quando não há o que repetir.
  final VoidCallback? onRetry;

  /// Voltar o zoom à foto inteira — `null` quando ela já está inteira.
  final VoidCallback? onFitView;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final diameter = '${brushRadius.round() * 2}px';
    final divider = Divider(
      height: 20,
      color: scheme.outlineVariant.withValues(alpha: 0.5),
    );
    final rowLabel = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    final actionText = theme.textTheme.titleSmall?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );
    final linkText = theme.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );
    final linkStyle = TextButton.styleFrom(
      textStyle: linkText,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            // Marcar, Retângulo e Laço na primeira linha, como no mockup;
            // "Desmarcar" (que não está nele) vem por último e cai na linha
            // de baixo nas telas estreitas.
            for (final tool in const [
              EraserTool.brush,
              EraserTool.rectangle,
              EraserTool.lasso,
              EraserTool.unbrush,
            ])
              OptionPillButton(
                label: tool.label,
                icon: _iconOf(tool),
                selected: this.tool == tool,
                onPressed: erasing ? null : () => onToolChanged(tool),
              ),
          ],
        ),
        divider,
        // O slider só faz sentido para as ferramentas que têm espessura; o
        // laço e o retângulo desenham área fechada.
        if (!tool.isArea) ...[
          SizedBox(
            height: 36,
            child: Row(
              children: [
                Text(tr('Tamanho do pincel', 'Brush size'), style: rowLabel),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 14,
                      ),
                    ),
                    child: Slider(
                      min: 0.5,
                      max: 20,
                      divisions: 39,
                      value: brushPercent,
                      label: diameter,
                      onChanged: erasing ? null : onBrushPercentChanged,
                    ),
                  ),
                ),
                Text(
                  diameter,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Text(tr('Qualidade', 'Quality'), style: rowLabel),
            const SizedBox(width: 12),
            for (final (i, quality) in EraserQuality.values.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: OptionPillButton(
                  label: quality.label,
                  selected: this.quality == quality,
                  showCheck: true,
                  expand: true,
                  onPressed: erasing ? null : () => onQualityChanged(quality),
                ),
              ),
            ],
          ],
        ),
        divider,
        Row(
          children: [
            Expanded(
              flex: 72,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(40),
                  shape: const StadiumBorder(),
                  textStyle: actionText,
                ),
                onPressed: (mask.isEmpty || erasing) ? null : onErase,
                icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                label: Text(tr('Apagar', 'Erase')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 28,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: const StadiumBorder(),
                  side: BorderSide(color: scheme.outline),
                  textStyle: actionText,
                ),
                onPressed: (mask.isEmpty || erasing)
                    ? null
                    : () => onMaskChanged(EraserMask.empty),
                child: Text(tr('Limpar', 'Clear')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 4,
          children: [
            if (mask.strokes.isNotEmpty && !erasing)
              TextButton.icon(
                style: linkStyle,
                onPressed: () => onMaskChanged(mask.removeLast()),
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: Text(tr('Desfazer traço', 'Undo stroke')),
              ),
            // Só aparece depois de uma apagada: outra semente dá outro
            // resultado para a mesma seleção, que é a saída quando o
            // primeiro preenchimento não convence.
            if (onRetry != null && !erasing)
              TextButton.icon(
                style: linkStyle,
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(tr('Tentar de novo', 'Try again')),
              ),
            if (onFitView != null)
              TextButton.icon(
                style: linkStyle,
                onPressed: onFitView,
                icon: const Icon(Icons.zoom_out_map_rounded, size: 18),
                label: Text(tr('Enquadrar', 'Fit to view')),
              ),
          ],
        ),
      ],
    );
  }

  static IconData _iconOf(EraserTool tool) => switch (tool) {
    // Marcador, e não pincel: o Pincel de verdade é a ferramenta de cima.
    EraserTool.brush => Icons.border_color_rounded,
    EraserTool.unbrush => Icons.remove_circle_outline_rounded,
    EraserTool.rectangle => Icons.crop_square_rounded,
    EraserTool.lasso => Icons.highlight_alt_rounded,
  };
}
