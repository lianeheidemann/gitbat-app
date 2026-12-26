import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/collage_text.dart';
import 'package:gitbat/core/services/imported_font_store.dart';
import 'package:gitbat/core/ui/font_picker_sheet.dart';

void main() {
  testWidgets('num celular pequeno a lista rola até a última fonte', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final before = bundledCollageFonts;
    addTearDown(() => bundledCollageFonts = before);
    bundledCollageFonts = [
      (null, 'Padrão'),
      for (var i = 1; i <= 12; i++) ('F$i', 'F$i'),
    ];

    String? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFontPickerSheet(
              context,
              selectedFamily: null,
              importedFonts: const [
                ImportedFont(
                  id: 'i',
                  label: 'Minha',
                  family: 'I',
                  filePath: '',
                ),
              ],
              onSelected: (family) => chosen = family,
              onImport: () {},
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'nada pode estourar');

    await tester.ensureVisible(find.text('Minha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minha'));
    await tester.pumpAndSettle();
    expect(chosen, 'I');
  });
}
