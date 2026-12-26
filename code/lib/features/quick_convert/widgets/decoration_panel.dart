import '../../../app/language_controller.dart';
import 'package:flutter/material.dart';

import '../../../core/models/animation_decoration.dart';
import '../../../core/models/frame_settings.dart';
import '../../../core/ui/frame/frame_border_panel.dart';
import '../../../core/ui/frame/frame_style_picker.dart';
import '../../../core/ui/panel_rows.dart';
import '../../../core/ui/transparent_background_panel.dart';

/// Seção "Fundo e borda" de "Converter formato", para GIF/WebP com
/// transparência: fundo (transparente ou uma cor), margem em volta e a
/// mesma borda das outras telas (`FrameBorderPanel`).
///
/// No MP4, que não guarda transparência, só existe a cor: o interruptor
/// "Fundo transparente" some ([outputSupportsAlpha]).
class DecorationPanel extends StatelessWidget {
  const DecorationPanel({
    super.key,
    required this.decoration,
    required this.outputSupportsAlpha,
    required this.onChanged,
    required this.onPickBackgroundColor,
    required this.onPickBorderColor,
  });

  final AnimationDecoration decoration;
  final bool outputSupportsAlpha;
  final ValueChanged<AnimationDecoration> onChanged;
  final VoidCallback onPickBackgroundColor;
  final VoidCallback onPickBorderColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = (decoration.marginRatio * 100).round();
    Widget divider() => Divider(
      height: 13,
      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Fundo e borda', 'Background and border'),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          outputSupportsAlpha
              ? tr(
                  'Este arquivo tem fundo transparente.',
                  'This file has a transparent background.',
                )
              : tr(
                  'O MP4 não guarda transparência: o fundo sai na cor escolhida.',
                  'MP4 cannot keep transparency: the background uses the chosen color.',
                ),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        if (outputSupportsAlpha)
          TransparentBackgroundPanel(
            transparent: decoration.transparentBackground,
            color: decoration.backgroundColor,
            onTransparentChanged: (value) =>
                onChanged(decoration.copyWith(transparentBackground: value)),
            onPickColor: onPickBackgroundColor,
          )
        else
          PanelColorRow(
            key: const ValueKey('backgroundColorRow'),
            label: tr('Cor do fundo', 'Background color'),
            color: decoration.backgroundColor,
            onTap: onPickBackgroundColor,
          ),
        divider(),
        PanelSliderRow(
          sliderKey: const ValueKey('decorationMarginSlider'),
          label: tr('Margem', 'Margin'),
          valueLabel: '$percent%',
          value: decoration.marginRatio,
          min: 0,
          max: AnimationDecoration.maxMarginRatio,
          divisions: (AnimationDecoration.maxMarginRatio * 100).round(),
          onChangeStart: () {},
          onChanged: (value) =>
              onChanged(decoration.copyWith(marginRatio: value)),
        ),
        divider(),
        FrameBorderPanel(
          frame: decoration.border,
          activeStyle: decoration.border.style,
          onSelectStyle: (FrameStyle style) => onChanged(
            decoration.copyWith(
              border: frameWithStyle(decoration.border, style),
            ),
          ),
          onPickColor: onPickBorderColor,
          onChangeStart: () {},
          onChanged: (FrameSettings border) =>
              onChanged(decoration.copyWith(border: border)),
        ),
      ],
    );
  }
}
