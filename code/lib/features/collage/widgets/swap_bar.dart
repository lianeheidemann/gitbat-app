import '../../../app/language_controller.dart';
import 'dart:io';

import 'package:flutter/material.dart';

import '../models/collage_cell.dart';

/// Faixa de baixo do modo "Trocar com…" da Montagem — no lugar das abas
/// enquanto a pessoa escolhe para onde a foto vai.
///
/// O destino pode ser tocado direto na prévia (os alvos de
/// `collage_page.dart`) ou aqui, nas miniaturas de todos os outros espaços —
/// inclusive os vazios, para a foto poder mudar de lado numa montagem com
/// espaço sobrando. Não é uma folha modal de propósito: o véu dela
/// bloquearia os toques na prévia.
class CollageSwapBar extends StatelessWidget {
  const CollageSwapBar({
    super.key,
    required this.cells,
    required this.source,
    required this.onPick,
    required this.onCancel,
  });

  final List<CollageCellSettings> cells;

  /// O espaço cuja foto vai ser trocada — fica fora da fileira.
  final int source;
  final ValueChanged<int> onPick;
  final VoidCallback onCancel;

  static const _thumb = 62.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      key: const ValueKey('collageSwapBar'),
      color: scheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tr(
                      'Toque no espaço para onde a foto vai',
                      'Tap the area the photo should go to',
                    ),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  key: const ValueKey('collageSwapCancel'),
                  onPressed: onCancel,
                  child: Text(tr('Cancelar', 'Cancel')),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: _thumb,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (var i = 0; i < cells.length; i++)
                    if (i != source)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: GestureDetector(
                          key: ValueKey('collageSwapThumb_$i'),
                          onTap: () => onPick(i),
                          child: _thumbFor(cells[i], scheme),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumbFor(CollageCellSettings cell, ColorScheme scheme) {
    final path = cell.photoPath;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: _thumb,
        height: _thumb,
        child: path != null
            ? Image.file(
                File(path),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    ColoredBox(color: scheme.surfaceContainerHighest),
              )
            // Espaço vazio: o mesmo ícone que ele mostra na prévia.
            : DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.08),
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.5),
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.add_photo_alternate_outlined,
                  color: scheme.primary,
                ),
              ),
      ),
    );
  }
}
