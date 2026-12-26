import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/collage_text.dart';
import 'package:gitbat/core/services/imported_font_store.dart';
import 'package:gitbat/core/ui/sticker_library.dart';
import 'package:gitbat/core/ui/text_overlay_editor.dart';

// O painel da aba "Texto" de Editar imagem, Editar vídeo e Editar SVG.

const _styled = CollageTextItem(
  id: 'original',
  text: 'Oi',
  color: Color(0xFF112233),
  backgroundColor: Color(0xFF445566),
  backgroundCornerRatio: 0.5,
  fontFamily: 'Pacifico',
  fontSizeRatio: 0.2,
  bold: false,
  centerX: 0.98,
  centerY: 0.5,
  scale: 2,
  rotation: 0.3,
  zIndex: 4,
);

class _Host extends StatefulWidget {
  const _Host({required this.controller, required this.texts});

  final TextOverlayController controller;
  final List<CollageTextItem> texts;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late List<CollageTextItem> texts = widget.texts;

  void setTexts(List<CollageTextItem> next) => setState(() => texts = next);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SingleChildScrollView(
      child: TextOverlayPanel(
        controller: widget.controller,
        texts: texts,
        onChanged: setTexts,
        previewImageBuilder: () => Completer<Never>().future,
      ),
    ),
  );
}

void main() {
  test('duplicar mantém todo o estilo e só desloca', () {
    final copy = _styled.duplicated(id: 'copia', zIndex: 9);
    expect(copy.id, 'copia');
    expect(copy.zIndex, 9);
    expect(copy.text, _styled.text);
    expect(copy.color, _styled.color);
    expect(copy.backgroundColor, _styled.backgroundColor);
    expect(copy.backgroundCornerRatio, _styled.backgroundCornerRatio);
    expect(copy.fontFamily, _styled.fontFamily);
    expect(copy.fontSizeRatio, _styled.fontSizeRatio);
    expect(copy.bold, _styled.bold);
    expect(copy.scale, _styled.scale);
    expect(copy.rotation, _styled.rotation);
    expect(copy.centerX, 1.0, reason: 'não sai da área');
    expect(copy.centerY, closeTo(0.55, 1e-9));
  });

  test('fontes e stickers que carregam depois de fechar não dão erro', () {
    TextOverlayController()
      ..dispose()
      ..addImportedFont(
        const ImportedFont(id: 'f', label: 'F', family: 'F', filePath: 'f'),
      );
    StickerLibrary()
      ..dispose()
      ..openFolder('x');
  });

  group('editando um texto', () {
    late TextOverlayController controller;

    Future<_HostState> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      controller = TextOverlayController()..select('original');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: _Host(controller: controller, texts: const [_styled]),
        ),
      );
      await tester.tap(find.byTooltip('Editar'));
      await tester.pump();
      expect(controller.editingId, 'original');
      return tester.state<_HostState>(find.byType(_Host));
    }

    testWidgets('removê-lo encerra a edição', (tester) async {
      final host = await pump(tester);
      await tester.tap(find.byTooltip('Remover'));
      await tester.pump();
      expect(host.texts, isEmpty);
      expect(controller.editingId, isNull);
      expect(controller.textController.text, isEmpty);
    });

    testWidgets('se ele some, o que foi digitado vira um texto novo', (
      tester,
    ) async {
      final host = await pump(tester);
      host.setTexts(const []); // Desfazer a criação dele.
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, 'Olá');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(host.texts.map((t) => t.text), ['Olá']);
    });
  });
}
