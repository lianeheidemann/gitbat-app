import '../../app/language_controller.dart';
import 'package:flutter/material.dart';

import '../services/file_naming.dart';
import 'dialog_title.dart';

/// Pergunta o nome do arquivo antes de salvar — usado por todas as telas que
/// salvam (Editar imagem, Editar SVG, Montagem, "GIF pronto" e Converter
/// formato). O campo vem com o nome automático (`GitBat_AAAAMMDD_HHMMSS`)
/// já selecionado, então digitar substitui tudo de uma vez; a [extension]
/// fica fixa ao lado do campo.
///
/// Devolve o nome já limpo ([sanitizeFileName]) **com** a extensão, ou
/// `null` quando a pessoa fecha o pop-up — e aí a tela não salva nada.
Future<String?> askFileName(
  BuildContext context, {
  required String extension,
  DateTime? now,
}) {
  final suggested = defaultFileBaseName(now ?? DateTime.now());
  return showDialog<String>(
    context: context,
    builder: (_) => FileNameDialog(suggested: suggested, extension: extension),
  );
}

/// O pop-up de [askFileName]. Dono do próprio [TextEditingController], pelo
/// mesmo motivo de `TextInputDialog`: o controller vive e morre com o State.
class FileNameDialog extends StatefulWidget {
  const FileNameDialog({
    super.key,
    required this.suggested,
    required this.extension,
  });

  /// Nome sugerido, sem extensão — também é o que vale se o campo ficar
  /// vazio.
  final String suggested;

  /// Extensão do arquivo, sem o ponto (`png`, `gif`, `mp4`...).
  final String extension;

  @override
  State<FileNameDialog> createState() => _FileNameDialogState();
}

class _FileNameDialogState extends State<FileNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.suggested)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.suggested.length,
        );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final base = sanitizeFileName(
      _controller.text,
      fallback: widget.suggested,
      extension: widget.extension,
    );
    Navigator.of(context).pop(withExtension(base, widget.extension));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('fileNameDialog'),
      title: DialogTitle(tr('Nome do arquivo', 'File name')),
      content: TextField(
        key: const ValueKey('fileNameField'),
        controller: _controller,
        autofocus: true,
        maxLines: 1,
        maxLength: maxFileBaseNameLength,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          suffixText: widget.extension.isEmpty ? null : '.${widget.extension}',
          counterText: '',
        ),
      ),
      actions: [
        FilledButton(
          key: const ValueKey('fileNameSaveButton'),
          onPressed: _submit,
          child: Text(tr('Salvar', 'Save')),
        ),
      ],
    );
  }
}
