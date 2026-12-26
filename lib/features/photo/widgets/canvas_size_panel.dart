import 'package:flutter/material.dart';

import '../../../app/language_controller.dart';
import '../../../core/models/aspect_preset.dart';
import '../../../core/models/canvas_window.dart';
import '../../../core/models/crop_rect.dart';
import '../../../core/ui/app_message.dart';
import '../../../core/ui/crop/crop_size_fields.dart';
import '../../../core/ui/labeled_section.dart';
import '../../../core/ui/option_pill_button.dart';
import '../../../core/ui/panel_rows.dart';

/// Aba "Tamanho" de "Editar imagem": alarga ou alonga a janela em volta da
/// imagem, por proporção, pela barra ou em pixels — sem cortar nem
/// redimensionar a imagem (ver [CanvasWindow]).
class CanvasSizePanel extends StatefulWidget {
  const CanvasSizePanel({
    super.key,
    required this.window,
    required this.imageWidth,
    required this.imageHeight,
    required this.onChanged,
    required this.onChangeStart,
    required this.onChangedContinuous,
    this.enabled = true,
  });

  /// `null` é "Original": o resultado do tamanho da imagem.
  final CanvasWindow? window;

  /// A imagem já recortada e girada, como aparece na tela.
  final int imageWidth;
  final int imageHeight;

  /// Mudança de um toque só: um passo de desfazer.
  final ValueChanged<CanvasWindow?> onChanged;

  /// Começo do arrasto da barra, e cada passo dele.
  final VoidCallback onChangeStart;
  final ValueChanged<CanvasWindow> onChangedContinuous;

  /// Desligado com uma moldura de imagem, que tem tamanho próprio.
  final bool enabled;

  @override
  State<CanvasSizePanel> createState() => _CanvasSizePanelState();
}

class _CanvasSizePanelState extends State<CanvasSizePanel> {
  final _widthController = TextEditingController();
  final _heightController = TextEditingController();
  final _widthFocus = FocusNode();
  final _heightFocus = FocusNode();
  CanvasAxis _axis = CanvasAxis.both;

  static final _presets = [...AspectPreset.presets, AspectPreset.custom];

  int get _w => widget.imageWidth;
  int get _h => widget.imageHeight;
  CanvasWindow get _window => widget.window ?? const CanvasWindow.free();

  @override
  void initState() {
    super.initState();
    // O valor digitado entra quando o campo perde o foco, seja qual for o
    // motivo: tecla de confirmar, toque fora ou toque no outro campo.
    _widthFocus.addListener(() => _onFocus(_widthFocus, CanvasAxis.width));
    _heightFocus.addListener(() => _onFocus(_heightFocus, CanvasAxis.height));
  }

  @override
  void dispose() {
    _widthController.dispose();
    _heightController.dispose();
    _widthFocus.dispose();
    _heightFocus.dispose();
    super.dispose();
  }

  void _onFocus(FocusNode node, CanvasAxis axis) {
    if (!mounted || node.hasFocus) return;
    _submitPixels(axis);
    // Mesmo sem mudança, o campo volta a mostrar o tamanho real.
    setState(() {});
  }

  void _submitPixels(CanvasAxis axis) {
    final isWidth = axis == CanvasAxis.width;
    final text = (isWidth ? _widthController : _heightController).text;
    final typed = int.tryParse(text.trim());
    final (outWidth, outHeight) = _window.outputSize(_w, _h);
    if (typed == null || typed == (isWidth ? outWidth : outHeight)) return;

    final (min, max) = _window.pixelRange(axis, _w, _h);
    if (typed < min) {
      showAppMessage(
        context,
        isWidth
            ? tr(
                'A largura mínima é $min, para a imagem caber inteira.',
                'Minimum width is $min, so the whole image fits.',
              )
            : tr(
                'A altura mínima é $min, para a imagem caber inteira.',
                'Minimum height is $min, so the whole image fits.',
              ),
      );
    } else if (typed > max) {
      showAppMessage(
        context,
        isWidth
            ? tr('A largura máxima é $max.', 'Maximum width is $max.')
            : tr('A altura máxima é $max.', 'Maximum height is $max.'),
      );
    }
    final next = _window.withPixels(axis, typed.clamp(min, max), _w, _h);
    if (next != _window) widget.onChanged(next);
  }

  AspectPreset get _selectedPreset {
    final window = widget.window;
    if (window == null) return AspectPreset.presets.first;
    final ratio = window.ratio;
    if (ratio == null) return AspectPreset.custom;
    return AspectPreset.presets.firstWhere(
      (p) => p.ratio != null && (p.ratio! - ratio).abs() < 0.0001,
      orElse: () => AspectPreset.custom,
    );
  }

  void _selectPreset(AspectPreset preset) {
    final CanvasWindow? next;
    if (preset == AspectPreset.custom) {
      next = _window.unlocked(_w, _h);
    } else {
      final ratio = preset.ratio;
      next = ratio == null ? null : CanvasWindow.ratio(ratio);
    }
    if (next != widget.window) widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final controls = _controls();
    if (widget.enabled) return controls;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr(
            'Com uma moldura ativa, é ela que define o tamanho da imagem. '
                'Para usar esta aba, escolha "Sem moldura" em Moldura.',
            'With a frame on, the frame sets the image size. To use this '
                'tab, choose "No frame" in Frame.',
          ),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        ExcludeFocus(
          child: IgnorePointer(child: Opacity(opacity: 0.38, child: controls)),
        ),
      ],
    );
  }

  Widget _controls() {
    final window = _window;
    final (outWidth, outHeight) = window.outputSize(_w, _h);
    final percent = (window.scaleOf(_axis, _w, _h) * 100).round();
    final maxPercent = (window.maxScaleOf(_axis, _w, _h) * 100).floor();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Uma linha só, rolável: quebradas em quatro linhas, como no Recorte,
        // as proporções empurravam a barra para fora da vista.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: OptionChips<AspectPreset>(
            options: _presets,
            selected: _selectedPreset,
            labelBuilder: (preset) => preset.label,
            onSelected: _selectPreset,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (i, axis) in CanvasAxis.values.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: OptionPillButton(
                  key: ValueKey('canvasAxis_${axis.name}'),
                  label: switch (axis) {
                    CanvasAxis.width => tr('Largura', 'Width'),
                    CanvasAxis.height => tr('Altura', 'Height'),
                    CanvasAxis.both => tr('Os dois', 'Both'),
                  },
                  selected: _axis == axis,
                  showCheck: true,
                  expand: true,
                  onPressed: () => setState(() => _axis = axis),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        PanelSliderRow(
          sliderKey: const ValueKey('canvasSizeSlider'),
          label: tr('Tamanho da janela', 'Window size'),
          valueLabel: '$percent%',
          value: percent.toDouble(),
          min: 100,
          max: maxPercent.toDouble(),
          divisions: maxPercent > 100 ? maxPercent - 100 : null,
          onChangeStart: widget.onChangeStart,
          onChanged: (value) {
            final next = value.round();
            if (next == percent) return;
            widget.onChangedContinuous(
              window.withScale(_axis, next / 100, _w, _h),
            );
          },
        ),
        const SizedBox(height: 8),
        CropSizeInputs(
          crop: CropRect(x: 0, y: 0, width: outWidth, height: outHeight),
          widthController: _widthController,
          heightController: _heightController,
          widthFocus: _widthFocus,
          heightFocus: _heightFocus,
          // Tirar o foco é o que aplica o valor — ver [_onFocus].
          onSubmitWidth: (_) => _widthFocus.unfocus(),
          onSubmitHeight: (_) => _heightFocus.unfocus(),
          showPixelUnit: true,
        ),
      ],
    );
  }
}
