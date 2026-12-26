import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/services/output_service.dart';

// Tudo o que o app salva ou compartilha sai com o nome da marca.

void main() {
  test('nome do arquivo começa com GitBat_ e leva a data/hora', () {
    final when = DateTime(2026, 9, 7, 8, 5, 3);
    expect(
      OutputService.brandedFileName('gif', when),
      'GitBat_20260907_080503.gif',
    );
    expect(OutputService.brandedFileName('', when), 'GitBat_20260907_080503');
  });

  test('cópia com o nome da marca, sem mexer no original', () async {
    final dir = await Directory.systemTemp.createTemp('saida_');
    addTearDown(() => dir.delete(recursive: true));
    final original = await File('${dir.path}/mp4_123.mp4').writeAsString('x');

    final branded = await OutputService.brandedCopy(
      original,
      now: DateTime(2026, 1, 2, 3, 4, 5),
    );

    expect(branded.uri.pathSegments.last, 'GitBat_20260102_030405.mp4');
    expect(await branded.readAsString(), 'x');
    expect(await original.exists(), isTrue);
    // Já com a marca: usa o próprio arquivo.
    expect((await OutputService.brandedCopy(branded)).path, branded.path);
  });

  test('cópia com o nome escolhido pela pessoa', () async {
    final dir = await Directory.systemTemp.createTemp('saida_');
    addTearDown(() => dir.delete(recursive: true));
    final original = await File('${dir.path}/moldura_1.png').writeAsString('x');

    final named = await OutputService.brandedCopy(
      original,
      fileName: 'Férias 2026.png',
    );

    expect(named.uri.pathSegments.last, 'Férias 2026.png');
    expect(await named.readAsString(), 'x');
    expect(await original.exists(), isTrue);
    // Mesmo um arquivo que já tem a marca ganha o nome escolhido.
    final branded = await OutputService.brandedCopy(original);
    final renamed = await OutputService.brandedCopy(
      branded,
      fileName: 'capa.png',
    );
    expect(renamed.uri.pathSegments.last, 'capa.png');
  });

  test('falha inesperada ao salvar vira um aviso, não um erro solto', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('gal');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'hasAccess' ? true : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    // Copiar um arquivo que sumiu falha como copiar sem espaço livre.
    await expectLater(
      const OutputService().saveToGallery(File('/nao/existe/gif_1.gif')),
      throwsA(isA<OutputException>()),
    );
  });
}
