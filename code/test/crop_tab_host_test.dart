import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/aspect_preset.dart';
import 'package:gitbat/core/models/crop_rect.dart';
import 'package:gitbat/core/ui/crop/crop_controller.dart';
import 'package:gitbat/core/ui/crop/crop_tab.dart';
import 'package:gitbat/core/ui/crop/crop_tab_host.dart';

// O comportamento da aba "Recorte" comum às três telas de edição, numa tela
// mínima que só guarda o recorte.

class _Host extends StatefulWidget {
  const _Host({this.unit = '', this.evenOnly = false});

  final String unit;
  final bool evenOnly;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> with CropTabHost<_Host> {
  int undoSteps = 0;

  @override
  CropRect? crop;

  @override
  late final cropTab = CropTabController(
    rules: CropController(
      sourceWidth: 200,
      sourceHeight: 100,
      evenOnly: widget.evenOnly,
    ),
    customPreset: AspectPreset.custom,
    trimPreset: AspectPreset.trim,
  );

  @override
  void setCrop(CropRect? crop, {bool pushUndo = true}) => setState(() {
    if (pushUndo) undoSteps++;
    this.crop = crop;
  });

  @override
  void pushUndoCheckpoint() => undoSteps++;

  @override
  CropText get cropSourceName => (pt: 'tamanho original', en: 'original size');

  @override
  String get cropUnit => widget.unit;

  @override
  void dispose() {
    cropTab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: SingleChildScrollView(child: buildCropTabPanel()));
}

const _texts = (
  unreadable: 'ilegível',
  allTransparent: 'toda transparente',
  nothingToTrim: 'nada a remover',
);

const _crop = CropRect(x: 0, y: 0, width: 50, height: 40);

void main() {
  Future<_HostState> pump(
    WidgetTester tester, {
    String unit = '',
    bool evenOnly = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: _Host(unit: unit, evenOnly: evenOnly),
      ),
    );
    return tester.state<_HostState>(find.byType(_Host));
  }

  testWidgets('"Original" mostra o tamanho da fonte e tira o recorte', (
    tester,
  ) async {
    final host = await pump(tester);
    expect(host.cropLabel, '200×100');

    host.selectCropPreset(
      AspectPreset.presets.firstWhere((preset) => preset.ratio == 1),
    );
    expect(host.crop!.width, host.crop!.height);
    expect(host.cropLabel, host.cropTab.aspect.label);

    host.selectCropPreset(AspectPreset.presets.first);
    expect(host.crop, isNull);
    await tester.pump();
  });

  testWidgets('largura acima do máximo avisa e fica no limite', (tester) async {
    final host = await pump(tester);
    host.cropTab.aspect = AspectPreset.custom;
    host.setCrop(_crop);
    host.submitCropWidth(' 999 ');
    await tester.pump();
    expect(find.text('Largura máxima é 200 (tamanho original).'), findsOne);
    expect(host.crop!.width, 200);
    expect(host.undoSteps, 2);
  });

  testWidgets('altura abaixo do mínimo avisa com a unidade da tela', (
    tester,
  ) async {
    final host = await pump(tester, unit: 'px', evenOnly: true);
    host.cropTab.aspect = AspectPreset.custom;
    host.setCrop(_crop);
    host.submitCropHeight('0');
    await tester.pump();
    expect(find.text('A altura mínima é 2px.'), findsOne);
    expect(host.crop!.height, 2);
  });

  testWidgets('texto que não é número não muda nada', (tester) async {
    final host = await pump(tester);
    host.setCrop(_crop);
    host.submitCropWidth('abc');
    expect(host.crop, same(_crop));
    expect(host.undoSteps, 1);
    await tester.pump();
  });

  testWidgets('centralizar mantém o tamanho', (tester) async {
    final host = await pump(tester);
    host.setCrop(_crop);
    host.centerCrop();
    expect((host.crop!.x, host.crop!.y), (75, 30));
    expect((host.crop!.width, host.crop!.height), (50, 40));
    await tester.pump();
  });

  group('Ajustar', () {
    testWidgets('grava o que achou e marca o chip', (tester) async {
      final host = await pump(tester);
      await host.trimCropTo(() async => _crop, texts: _texts);
      expect(host.crop, same(_crop));
      expect(host.cropTab.aspect, AspectPreset.trim);
      await tester.pump();
    });

    testWidgets('cada caso sem recorte tem o próprio aviso', (tester) async {
      final host = await pump(tester);
      Future<void> expectMessage(
        Future<CropRect?> Function() detect,
        String message,
      ) async {
        await host.trimCropTo(detect, texts: _texts);
        await tester.pumpAndSettle();
        expect(find.text(message), findsOne);
        expect(host.crop, isNull);
      }

      await expectMessage(() async => null, 'toda transparente');
      await expectMessage(
        () async => const CropRect(x: 0, y: 0, width: 200, height: 100),
        'nada a remover',
      );
      await expectMessage(() async => throw StateError('x'), 'ilegível');
    });

    testWidgets('ignora um segundo toque e uma fonte que já mudou', (
      tester,
    ) async {
      final host = await pump(tester);
      final pending = Completer<CropRect?>();
      var calls = 0;
      Future<CropRect?> detect() {
        calls++;
        return pending.future;
      }

      final first = host.trimCropTo(detect, texts: _texts, isStale: () => true);
      await host.trimCropTo(detect, texts: _texts);
      expect(calls, 1);
      pending.complete(_crop);
      await first;
      expect(host.crop, isNull);
    });
  });
}
