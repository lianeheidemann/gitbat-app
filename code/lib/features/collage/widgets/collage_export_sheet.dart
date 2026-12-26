import '../../../app/language_controller.dart';
import 'package:flutter/material.dart';

import '../models/collage_export.dart';
import '../services/collage_animation.dart';

/// Folha "Exportar" da montagem: o formato e a duração (quando há foto
/// animada nela, segundo [info]) e o tamanho. [initial] abre a folha marcada
/// na última escolha. Devolve `null` quando a pessoa fecha sem escolher.
Future<CollageExportChoice?> showCollageExportSheet(
  BuildContext context, {
  required CollageAnimationInfo info,
  required CollageExportChoice initial,
}) {
  var selectedFormat = info.hasAnimation
      ? initial.format
      : CollageExportFormat.png;
  var selectedRule = initial.rule;
  var selectedSize = initial.size;

  return showModalBottomSheet<CollageExportChoice>(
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
                    tr('Exportar', 'Export'),
                    style: theme.textTheme.titleMedium,
                  ),
                  if (info.hasAnimation) ...[
                    const SizedBox(height: 4),
                    Text(
                      info.animatedCount == 1
                          ? tr(
                              'Uma das fotos é animada — a montagem pode sair animada também.',
                              'One of the photos is animated — the collage can be animated too.',
                            )
                          : tr(
                              '${info.animatedCount} fotos são animadas — a montagem pode sair animada também.',
                              '${info.animatedCount} photos are animated — the collage can be animated too.',
                            ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    RadioGroup<CollageExportFormat>(
                      groupValue: selectedFormat,
                      onChanged: (value) {
                        if (value == null) return;
                        sheetSetState(() => selectedFormat = value);
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final format in CollageExportFormat.values)
                            RadioListTile<CollageExportFormat>(
                              contentPadding: EdgeInsets.zero,
                              value: format,
                              title: Text(format.label),
                              subtitle: Text(format.subtitle),
                            ),
                        ],
                      ),
                    ),
                    // Com duas ou mais animações a escolha aparece
                    // sempre, mesmo quando elas têm a mesma duração.
                    if (selectedFormat.isAnimated &&
                        info.animatedCount > 1) ...[
                      const Divider(height: 24),
                      Text(
                        tr('Duração', 'Duration'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      RadioGroup<CollageDurationRule>(
                        groupValue: selectedRule,
                        onChanged: (value) {
                          if (value == null) return;
                          sheetSetState(() => selectedRule = value);
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final rule in CollageDurationRule.values)
                              RadioListTile<CollageDurationRule>(
                                contentPadding: EdgeInsets.zero,
                                value: rule,
                                title: Text(
                                  '${rule.label} '
                                  '(${_formatSeconds(info.durationFor(rule))})',
                                ),
                                subtitle: Text(rule.subtitle),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 24),
                  ] else
                    const SizedBox(height: 12),
                  Text(
                    tr('Tamanho', 'Size'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final size in CollageExportSize.values)
                        ChoiceChip(
                          label: Text(size.label),
                          selected: selectedSize == size,
                          onSelected: (_) =>
                              sheetSetState(() => selectedSize = size),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop((
                      format: selectedFormat,
                      rule: selectedRule,
                      size: selectedSize,
                    )),
                    child: Text(tr('Continuar', 'Continue')),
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

String _formatSeconds(Duration duration) =>
    '${(duration.inMilliseconds / 1000).toStringAsFixed(1)} s';
