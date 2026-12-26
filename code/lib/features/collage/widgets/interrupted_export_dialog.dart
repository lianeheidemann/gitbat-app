import '../../../app/language_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../../core/ui/app_message.dart';
import '../../../core/ui/dialog_title.dart';

/// Avisa que a exportação anterior ficou pela metade (o app foi fechado no
/// meio) e mostra onde ela parou ([text]) — para dar para mandar ao suporte.
Future<void> showInterruptedExportDialog(BuildContext context, String text) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey('interruptedExportDialog'),
      title: DialogTitle(
        tr(
          'A última exportação foi interrompida',
          'The last export was interrupted',
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'O app fechou enquanto salvava a montagem. Se acontecer de novo, toque em "Copiar" e mande este texto para o suporte.',
                'The app closed while saving the collage. If it happens again, tap "Copy" and send this text to support.',
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              text,
              style: Theme.of(
                dialogContext,
              ).textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            Navigator.of(dialogContext).pop();
            showAppMessage(context, tr('Relatório copiado.', 'Report copied.'));
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: Text(tr('Copiar', 'Copy')),
        ),
      ],
    ),
  );
}
