import '../../../app/language_controller.dart';
import 'package:flutter/material.dart';

import '../models/svg_export_options.dart';

/// Folha "Salvar como" de "Editar SVG": o formato (SVG, PNG ou WebP) e, nos
/// dois de imagem, o tamanho — 1x, 2x, 4x ou 8x o resultado, com os pixels
/// de cada opção. Mesmo visual da folha "Exportar" da montagem.
///
/// [baseWidth]/[baseHeight] são o tamanho do resultado (já recortado e
/// girado). [initial] abre a folha marcada na última escolha. Devolve
/// `null` quando a pessoa fecha a folha sem confirmar.
Future<SvgExportOptions?> showSvgExportSheet(
  BuildContext context, {
  required double baseWidth,
  required double baseHeight,
  SvgExportOptions initial = const SvgExportOptions(
    format: SvgExportFormat.svg,
  ),
}) {
  var format = initial.format;
  var scale = initial.scale;

  return showModalBottomSheet<SvgExportOptions>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, sheetSetState) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Salvar como', 'Save as'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  RadioGroup<SvgExportFormat>(
                    groupValue: format,
                    onChanged: (value) {
                      if (value == null) return;
                      sheetSetState(() => format = value);
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final option in SvgExportFormat.values)
                          RadioListTile<SvgExportFormat>(
                            key: ValueKey('svgExportFormat_${option.name}'),
                            contentPadding: EdgeInsets.zero,
                            value: option,
                            title: Text(option.label),
                            subtitle: Text(option.subtitle),
                          ),
                      ],
                    ),
                  ),
                  if (format.isRaster) ...[
                    const Divider(height: 24),
                    Text(
                      tr('Tamanho', 'Size'),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final option in SvgRasterScale.values)
                          ChoiceChip(
                            key: ValueKey('svgRasterScale_${option.name}'),
                            label: Text(
                              _scaleLabel(option, baseWidth, baseHeight),
                            ),
                            selected: scale == option,
                            onSelected: (_) =>
                                sheetSetState(() => scale = option),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        'Limite de ${SvgRasterScale.maxRasterSide} px no maior lado.',
                        'Up to ${SvgRasterScale.maxRasterSide} px on the longest side.',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('svgExportConfirm'),
                      onPressed: () => Navigator.of(
                        sheetContext,
                      ).pop(SvgExportOptions(format: format, scale: scale)),
                      icon: const Icon(Icons.save_alt_rounded),
                      label: Text(tr('Continuar', 'Continue')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// `2x · 48×48 px`.
String _scaleLabel(SvgRasterScale scale, double width, double height) {
  final (w, h) = scale.sizeFor(width, height);
  return '${scale.label} · $w×$h px';
}
