import '../../app/language_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

/// Mostra o log bruto do FFmpeg num diálogo rolável, com opção de copiar —
/// para o usuário poder relatar o problema com detalhes técnicos em vez de
/// só "não deu certo".
Future<void> showTechnicalDetailsDialog(BuildContext context, String logs) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(tr('Detalhes técnicos', 'Technical details')),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: SelectableText(
            logs,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: logs));
            if (dialogContext.mounted) {
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                SnackBar(content: Text(tr('Log copiado.', 'Log copied.'))),
              );
            }
          },
          child: Text(tr('Copiar', 'Copy')),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(tr('Fechar', 'Close')),
        ),
      ],
    ),
  );
}
