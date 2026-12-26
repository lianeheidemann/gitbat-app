import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/ui/file_name_dialog.dart';

// Pop-up "Nome do arquivo", que todas as telas mostram antes de salvar.

Future<Future<String?>> _open(WidgetTester tester, String extension) async {
  late BuildContext context;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    ),
  );
  final result = askFileName(
    context,
    extension: extension,
    now: DateTime(2026, 12, 13, 10, 15, 30),
  );
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('vem preenchido com o nome automático e a extensão ao lado', (
    tester,
  ) async {
    final result = await _open(tester, 'png');

    expect(find.byKey(const ValueKey('fileNameDialog')), findsOneWidget);
    expect(find.text('GitBat_20261213_101530'), findsOneWidget);
    expect(find.text('.png'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('fileNameSaveButton')));
    await tester.pumpAndSettle();
    expect(await result, 'GitBat_20261213_101530.png');
  });

  testWidgets('salva com o nome digitado, já limpo', (tester) async {
    final result = await _open(tester, 'gif');

    await tester.enterText(
      find.byKey(const ValueKey('fileNameField')),
      ' meu/gif ',
    );
    await tester.tap(find.byKey(const ValueKey('fileNameSaveButton')));
    await tester.pumpAndSettle();
    expect(await result, 'meu_gif.gif');
  });

  testWidgets('a tecla de confirmar do teclado também salva', (tester) async {
    final result = await _open(tester, 'mp4');

    await tester.enterText(find.byKey(const ValueKey('fileNameField')), 'v');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(await result, 'v.mp4');
  });

  testWidgets('campo vazio volta para o nome automático', (tester) async {
    final result = await _open(tester, 'webp');

    await tester.enterText(find.byKey(const ValueKey('fileNameField')), '');
    await tester.tap(find.byKey(const ValueKey('fileNameSaveButton')));
    await tester.pumpAndSettle();
    expect(await result, 'GitBat_20261213_101530.webp');
  });

  testWidgets('fechar pelo X cancela (null) — a tela não salva', (
    tester,
  ) async {
    final result = await _open(tester, 'png');

    await tester.tap(find.byKey(const ValueKey('dialogCloseButton')));
    await tester.pumpAndSettle();
    expect(await result, isNull);
  });
}
