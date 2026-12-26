import '../../../app/language_controller.dart';
import 'package:flutter/material.dart';

import '../../../core/models/quick_convert_format.dart';

/// Régua "Repetições" de "Converter formato": quantas vezes a animação de um
/// GIF/WebP toca no MP4 (de [minQuickConvertRepeat] a
/// [maxQuickConvertRepeat]). Mostra ao lado a duração final do vídeo, para
/// não precisar converter para saber quanto vai durar.
class LoopRepeatSlider extends StatelessWidget {
  const LoopRepeatSlider({
    super.key,
    required this.repeat,
    required this.loopSeconds,
    required this.onChanged,
  });

  /// Quantas vezes a animação toca (1 = uma vez, como o arquivo original).
  final int repeat;

  /// Duração de uma volta da animação, em segundos.
  final double loopSeconds;

  final ValueChanged<int> onChanged;

  /// Duração em texto curto: `8,4 s` até um minuto, `1 min 05 s` acima.
  static String formatDuration(double seconds) {
    if (seconds < 60) {
      final text = seconds.toStringAsFixed(1);
      return '${tr(text.replaceAll('.', ','), text)} s';
    }
    final total = seconds.round();
    final minutes = total ~/ 60;
    final rest = (total % 60).toString().padLeft(2, '0');
    return '$minutes min $rest s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration = formatDuration(loopSeconds * repeat);
    final summary = '$repeat× · $duration';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              tr('Repetições', 'Repeats'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              summary,
              key: const ValueKey('loopRepeatSummary'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        Slider(
          key: const ValueKey('loopRepeatSlider'),
          min: minQuickConvertRepeat.toDouble(),
          max: maxQuickConvertRepeat.toDouble(),
          divisions: maxQuickConvertRepeat - minQuickConvertRepeat,
          value: clampQuickConvertRepeat(repeat).toDouble(),
          label: summary,
          onChanged: (value) => onChanged(value.round()),
        ),
        Text(
          tr(
            'Quantas vezes a animação toca no MP4.',
            'How many times the animation plays in the MP4.',
          ),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
