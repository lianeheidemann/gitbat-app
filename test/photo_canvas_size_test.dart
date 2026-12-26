import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/models/canvas_window.dart';
import 'package:gitbat/core/models/crop_rect.dart';
import 'package:gitbat/core/models/frame_settings.dart';
import 'package:gitbat/core/models/image_frame.dart';
import 'package:gitbat/core/models/output_transform.dart';
import 'package:gitbat/core/models/photo_info.dart';
import 'package:gitbat/core/ui/editor_tabs_footer.dart';
import 'package:gitbat/features/photo/photo_frame_page.dart';
import 'package:gitbat/features/photo/services/photo_frame_compositor.dart';
import 'package:gitbat/features/photo/widgets/canvas_size_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _Decoded = (int, int, ByteData);

Future<_Decoded> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData();
  return (image.width, image.height, data!);
}

List<int> _rgba(_Decoded d, int x, int y) => [
  for (var i = 0; i < 4; i++) d.$3.getUint8((y * d.$1 + x) * 4 + i),
];

void main() {
  late Directory tempDir;
  late PhotoInfo photo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('canvas_size_test');
    // Xadrez de 1px: qualquer reamostragem borraria os pixels.
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (var y = 0; y < 100; y++) {
      for (var x = 0; x < 100; x++) {
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
          Paint()
            ..isAntiAlias = false
            ..color = (x + y).isEven
                ? const Color(0xFFFF0000)
                : const Color(0xFF0000FF),
        );
      }
    }
    final image = await recorder.endRecording().toImage(100, 100);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final path = '${tempDir.path}/foto.png';
    await File(path).writeAsBytes(bytes!.buffer.asUint8List());
    photo = PhotoInfo(path: path, width: 100, height: 100);
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<_Decoded> export(FrameSettings frame) async =>
      _decode(await composeFramedPhoto(photo: photo, frame: frame));

  group('exportação', () {
    test('a imagem sai com os mesmos pixels, no centro', () async {
      // Comparada com a exportação sem janela, pixel a pixel.
      final plain = await export(const FrameSettings());
      // 151 de largura: a sobra é ímpar e não pode borrar a imagem.
      final d = await export(
        const FrameSettings(canvasWindow: CanvasWindow.free(widthScale: 1.51)),
      );
      expect((d.$1, d.$2), (151, 100));
      expect(_rgba(d, 24, 50)[3], 0);
      expect(_rgba(d, 125, 50)[3], 0);
      for (final (x, y) in [(0, 0), (1, 0), (50, 50), (51, 50), (99, 99)]) {
        expect(_rgba(d, 25 + x, y), _rgba(plain, x, y), reason: '($x, $y)');
      }
    });

    test('a sobra usa a cor do fundo', () async {
      final d = await export(
        const FrameSettings(
          canvasWindow: CanvasWindow.ratio(0.5),
          transparentBackground: false,
          backgroundColor: Color(0xFF00FF00),
        ),
      );
      expect((d.$1, d.$2), (100, 200));
      expect(_rgba(d, 50, 10), [0, 255, 0, 255]);
      expect(_rgba(d, 50, 190), [0, 255, 0, 255]);
      expect(_rgba(d, 50, 100)[1], 0);
    });

    test('vale para a foto recortada e gira junto', () async {
      final d = await export(
        const FrameSettings(
          crop: CropRect(x: 0, y: 0, width: 100, height: 50),
          canvasWindow: CanvasWindow.ratio(4),
          outputTransform: OutputTransform(quarterTurns: 1),
        ),
      );
      expect((d.$1, d.$2), (50, 200));
      expect(_rgba(d, 25, 20)[3], 0);
      expect(_rgba(d, 25, 100)[3], 255);
    });

    test('a borda contorna a janela', () async {
      final d = await export(
        const FrameSettings(
          style: FrameStyle.medium,
          color: Color(0xFF00FF00),
          thicknessAtReference: 24,
          canvasWindow: CanvasWindow.ratio(2),
        ),
      );
      expect((d.$1, d.$2), (200, 100));
      expect(_rgba(d, 3, 50), [0, 255, 0, 255]);
      expect(_rgba(d, 25, 50)[3], 0);
      expect(_rgba(d, 100, 50)[3], 255);
    });
  });

  group('aba', () {
    Future<void> openPage(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: PhotoFramePage(photo: photo)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tamanho'));
      await tester.pumpAndSettle();
    }

    CanvasSizePanel panel(WidgetTester tester) =>
        tester.widget(find.byType(CanvasSizePanel));

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('o Pincel é a penúltima aba', (tester) async {
      await openPage(tester);
      final titles = tester
          .widget<EditorTabsFooter>(find.byType(EditorTabsFooter))
          .sections
          .map((s) => s.title)
          .toList();
      expect(titles.take(2), ['Recorte', 'Tamanho']);
      expect(titles[titles.length - 2], 'Pincel');
      expect(titles.last, 'Configurações');
    });

    testWidgets('proporção muda o tamanho e Original desfaz', (tester) async {
      await openPage(tester);
      expect(find.text('100×100'), findsOneWidget);
      await tap(tester, find.text('2:1'));
      expect(find.text('200×100'), findsOneWidget);
      await tap(tester, find.text('Original'));
      expect(find.text('100×100'), findsOneWidget);
      expect(panel(tester).window, isNull);
    });

    testWidgets('a barra muda só o lado escolhido, num só desfazer', (
      tester,
    ) async {
      await openPage(tester);
      await tap(tester, find.byKey(const ValueKey('canvasAxis_width')));
      final slider = find.byKey(const ValueKey('canvasSizeSlider'));
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getTopLeft(slider) + const Offset(26, 24),
      );
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(25, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();
      final (width, height) = panel(tester).window!.outputSize(100, 100);
      expect(width, greaterThan(120));
      expect(height, 100);

      await tester.tap(find.byIcon(Icons.undo_rounded).first);
      await tester.pumpAndSettle();
      expect(panel(tester).window, isNull);
    });

    testWidgets('pixels digitados, com mínimo', (tester) async {
      await openPage(tester);
      final width = find.widgetWithText(TextField, 'Largura (px)');
      await tester.ensureVisible(width);
      await tester.enterText(width, '250');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('250×100'), findsOneWidget);

      await tester.enterText(width, '10');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('100×100'), findsOneWidget);
      expect(find.textContaining('largura mínima é 100'), findsOneWidget);
      expect(tester.widget<TextField>(width).controller!.text, '100');
    });

    testWidgets('trocar de campo aplica o valor digitado', (tester) async {
      await openPage(tester);
      final width = find.widgetWithText(TextField, 'Largura (px)');
      final height = find.widgetWithText(TextField, 'Altura (px)');
      await tester.ensureVisible(width);
      await tester.enterText(width, '250');
      await tester.tap(height);
      await tester.pumpAndSettle();
      expect(find.text('250×100'), findsOneWidget);
    });

    testWidgets('girada, os lados aparecem trocados', (tester) async {
      await openPage(tester);
      await tap(tester, find.text('2:1'));
      await tap(tester, find.text('Girar'));
      await tester.tap(find.byIcon(Icons.rotate_right_rounded).first);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(600, 0));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Tamanho'));
      expect(find.text('100×200'), findsOneWidget);
      await tap(tester, find.text('2:1'));
      expect(find.text('200×100'), findsOneWidget);
    });

    testWidgets('desativada com moldura de imagem', (tester) async {
      await openPage(tester);
      await tap(tester, find.text('Moldura'));
      final asset = ImageFrameLibrary.bundled.first;
      await tap(tester, find.byKey(ValueKey('imageFrameThumb_${asset.id}')));
      await tester.drag(find.byType(ListView).last, const Offset(600, 0));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Tamanho'));
      expect(panel(tester).enabled, isFalse);
    });
  });
}
