import '../../app/language_controller.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/models/aspect_preset.dart';
import '../../core/models/canvas_window.dart';
import '../../core/models/crop_rect.dart';
import '../../core/models/drawing_layer.dart';
import '../../core/models/frame_settings.dart';
import '../../core/models/image_frame.dart';
import '../../core/models/photo_info.dart';
import 'models/eraser_mask.dart';
import '../../core/services/imported_frame_store.dart';
import '../../core/services/output_service.dart';
import 'services/magic_eraser.dart';
import '../../core/services/opaque_bounds.dart';
import 'services/photo_frame_compositor.dart';
import '../../core/ui/app_bar_title.dart';
import '../../core/ui/app_message.dart';
import '../../core/ui/checkerboard_background.dart';
import '../../core/ui/color_adjust_controls.dart';
import '../../core/ui/crop/crop_controller.dart';
import '../../core/ui/crop/crop_tab.dart';
import '../../core/ui/frame/frame_border_panel.dart';
import '../../core/ui/frame/border_ring.dart';
import '../../core/ui/frame/frame_color_row.dart';
import '../../core/ui/frame/frame_style_picker.dart';
import '../../core/ui/frame/image_frame_panel.dart';
import '../../core/ui/frame/image_framed_preview.dart';
import '../../core/ui/frame/imported_frame_library.dart';
import '../../core/ui/crop/crop_overlay.dart';
import '../../core/ui/crop/cropped_view.dart';
import '../../core/ui/drawing/drawing_canvas.dart';
import '../../core/ui/drawing/drawing_panel.dart';
import '../../core/ui/drawing/drawn_image.dart';
import '../../core/ui/drawing/zoomable_draw_surface.dart';
import '../../core/ui/editor_app_bar_actions.dart';
import '../../core/ui/editor_overlay_layers.dart';
import '../../core/ui/editor_tabs_footer.dart';
import '../../core/ui/export_progress_dialog.dart';
import 'widgets/canvas_size_panel.dart';
import 'widgets/eraser_mask_overlay.dart';
import '../../core/ui/option_pill_button.dart';
import '../../core/ui/photo_placement_view.dart';
import '../../core/ui/preview_settings_panel.dart';
import '../../core/ui/rotate_flip_panel.dart';
import '../../core/ui/sticker_overlay_editor.dart';
import '../../core/ui/text_overlay_editor.dart';
import '../../core/ui/transparent_background_panel.dart';
import '../../core/ui/file_name_dialog.dart';
import '../../core/ui/saved_dialog.dart';
import '../../core/ui/edit_history.dart';
import '../../app/editor_defaults.dart';

/// Tela dedicada a aplicar uma moldura (procedural ou de imagem) a uma foto
/// estática. Reaproveita o mesmo modelo ([FrameSettings], [ImageFrameAsset])
/// e a mesma biblioteca de molduras ([ImportedFrameStore]) da aba "Frame" de
/// `EditorPage`, mas sem as abas "Ajustar"/"Frame" nem a linha do tempo — a
/// tela inteira é sobre moldura, e a composição final é feita com
/// `dart:ui`/[Canvas] puro (ver `photo_frame_compositor.dart`), sem FFmpeg.
/// Um passo de desfazer: a moldura mais qual arquivo de foto estava em uso.
/// Os dois andam juntos porque a borracha mágica troca o arquivo, e voltar
/// só a moldura deixaria o desfazer pela metade.
typedef _EditStep = ({FrameSettings frame, PhotoInfo photo});

class PhotoFramePage extends StatefulWidget {
  const PhotoFramePage({super.key, required this.photo});

  final PhotoInfo photo;

  @override
  State<PhotoFramePage> createState() => _PhotoFramePageState();
}

class _PhotoFramePageState extends State<PhotoFramePage> {
  static const _output = OutputService();
  final _frameLibrary = ImportedFrameLibrary();

  /// Ancorada no `RepaintBoundary` em volta da prévia — [_renderPreviewImage]
  /// usa isso para rasterizar exatamente o que está na tela para o
  /// conta-gotas do seletor de cor.
  final _colorPreviewKey = GlobalKey();

  FrameSettings _frame = EditorDefaults.frameSettings();

  /// A foto em edição. Começa sendo a que chegou pela rota e é **trocada** a
  /// cada apagada da borracha mágica, por um PNG temporário já corrigido. As
  /// dimensões nunca mudam, então `_frame.crop` e o [CropController] abaixo
  /// (ambos em pixels da foto) continuam valendo.
  late PhotoInfo _photo = widget.photo;

  /// Os PNGs que a borracha gerou nesta sessão de edição. Ficam vivos
  /// enquanto a tela existe porque a pilha de desfazer aponta para eles;
  /// somem todos juntos no [dispose].
  final List<String> _erasedFiles = [];

  /// Estado da aba "Borracha": a seleção atual e como ela é desenhada.
  EraserMask _eraserMask = EraserMask.empty;
  EraserTool _eraserTool = EraserTool.brush;
  EraserQuality _eraserQuality = EraserQuality.normal;

  /// Tamanho do pincel como porcentagem do menor lado da foto — ver
  /// [brushRadiusFor]. Em pixels fixos, o mesmo valor seria um respingo numa
  /// foto grande e um borrão numa pequena.
  double _brushPercent = 4;

  /// Sobe a cada apagada para que "Tentar de novo" mude de verdade o
  /// resultado em vez de repetir o mesmo sorteio.
  int _eraseSeed = 0;

  /// A última seleção apagada, para o "Tentar de novo" repetir a mesma
  /// região com outra semente.
  EraserMask? _lastErased;

  /// O arquivo que a última apagada produziu e a edição logo depois dela.
  /// "Tentar de novo" desfaz um passo antes de apagar outra vez, então só
  /// vale enquanto a apagada é mesmo o último passo: comparar só o arquivo
  /// deixava passar um traço do Pincel ou uma borda feitos depois (a foto
  /// continua a mesma), e o desfazer derrubaria essa outra mudança.
  String? _lastErasedPath;
  FrameSettings? _frameAfterErase;

  bool get _canRetryErase =>
      _lastErased != null &&
      _lastErasedPath == _photo.path &&
      identical(_frameAfterErase, _frame);

  final _eraserCanvasKey = GlobalKey<EraserCanvasState>();

  /// Aba "Pincel": o pincel em uso (estado de tela — só os traços entram no
  /// desfazer, dentro de [FrameSettings.drawing]).
  DrawingBrush _brush = DrawingBrush(color: EditorDefaults.text);

  /// A Borracha mágica é a quarta ferramenta da aba "Pincel" (depois de
  /// Pincel, Borracha e Transparência): com ela escolhida, a prévia e o
  /// painel são os dela.
  bool _magicEraserActive = false;

  /// Um enquadramento só para a prévia do Pincel e a da Borracha mágica:
  /// trocar de ferramenta no meio de um zoom não volta à foto inteira.
  final _drawZoom = DrawZoomController();

  /// Aba "Recorte", com as regras compartilhadas com as telas de vídeo e
  /// SVG.
  late final _cropTab = CropTabController(
    rules: CropController(
      sourceWidth: _photo.width,
      sourceHeight: _photo.height,
    ),
    customPreset: AspectPreset.custom,
    trimPreset: AspectPreset.trim,
  );

  CropController get _crop => _cropTab.rules;

  final _textOverlay = TextOverlayController();
  final _stickerOverlay = StickerOverlayController();

  /// Aba "Stickers" aberta — atualizado a cada build, antes da prévia.
  bool _stickersTabActive = false;

  /// Aba aberta no rodapé (índice em [_sections]) — `null` fecha o painel e
  /// deixa a prévia com o máximo de espaço.
  int? _activeSection = 0;

  /// Histórico de desfazer/refazer da moldura, no mesmo formato da tela de
  /// montagem: estados do próprio [FrameSettings], com os arrastes contínuos
  /// (sliders) empilhando um checkpoint só no início do gesto.
  /// Guarda também qual foto estava em uso: antes da borracha bastava a
  /// moldura, mas apagar algo troca o arquivo, e desfazer tem que voltar os
  /// dois juntos.
  final _history = EditHistory<_EditStep>();

  bool _saving = false;
  bool _sharing = false;
  bool _erasing = false;
  bool _trimming = false;

  /// "Ajuste do conteúdo" aberto dentro da aba "Moldura" — começa recolhido,
  /// como no editor de vídeo.
  bool _contentFitExpanded = false;

  @override
  void initState() {
    super.initState();
    _loadImportedFrames();
    _textOverlay.loadFonts();
    _stickerOverlay.load();
  }

  @override
  void dispose() {
    _drawZoom.dispose();
    _cropTab.dispose();
    _textOverlay.dispose();
    _stickerOverlay.dispose();
    // Os PNGs da borracha só existem para esta edição: quem quis guardar já
    // salvou ou compartilhou.
    for (final path in _erasedFiles) {
      unawaited(File(path).delete().catchError((_) => File(path)));
    }
    super.dispose();
  }

  Future<void> _loadImportedFrames() async {
    await _frameLibrary.load();
    if (!mounted) return;
    setState(() {});
  }

  /// Proporção efetiva da foto depois do recorte da aba "Recorte" — a
  /// própria proporção nativa quando nenhuma janela foi escolhida
  /// ("Original").
  double get _photoAspectRatio =>
      _frame.crop?.aspectRatio ?? _photo.aspectRatio;

  /// Proporção da foto como ela entra na janela da moldura de imagem: a de
  /// [_photoAspectRatio], invertida quando a aba "Girar" deita a foto lá
  /// dentro ([FrameSettings.contentTransform]).
  double get _contentAspectRatio => _frame.contentTransform.swapsAxes
      ? 1 / _photoAspectRatio
      : _photoAspectRatio;

  /// A foto da prévia, já com o ajuste de cor por cima — o mesmo filtro que
  /// `photo_frame_compositor` aplica na exportação, para a tela mostrar o
  /// que vai sair. A moldura e o fundo ficam de fora, como lá.
  ///
  /// O desenho do Pincel entra aqui, na própria foto: tudo o que vem por
  /// fora (recorte, posição, moldura, giro e o ajuste de cor) o alcança como
  /// alcança a foto, igual ao `bakeDrawing` da exportação. [drawing] troca o
  /// desenho guardado pelo da aba "Pincel", que inclui o traço em andamento.
  Widget _photoPreview(BoxFit fit, {DrawingLayer? drawing}) {
    final layer = drawing ?? _frame.drawing;
    final Widget photo = layer.isEmpty
        ? Image.file(File(_photo.path), fit: fit)
        : DrawnImage(image: FileImage(File(_photo.path)), layer: layer);
    if (!_frame.adjustments.hasAdjustments) return photo;
    return ColorFiltered(colorFilter: _frame.adjustments.filter, child: photo);
  }

  /// A foto já recortada pela janela da aba "Recorte" (`_frame.crop`) — o
  /// que efetivamente vai para o arquivo salvo, mesma lógica de
  /// `photo_frame_compositor.dart`. `BoxFit.fill` porque [CroppedView] já
  /// desenha o filho no tamanho nativo da foto; não há reamostragem aqui.
  Widget _croppedPhotoPreview() => CroppedView(
    sourceWidth: _photo.width,
    sourceHeight: _photo.height,
    crop: _frame.crop,
    child: _photoPreview(BoxFit.fill),
  );

  /// Tamanho da foto já recortada, em pixels.
  (int, int) get _croppedSize {
    final crop = _frame.crop;
    return crop == null
        ? (_photo.width, _photo.height)
        : (crop.width, crop.height);
  }

  /// Tamanho do resultado sem moldura de imagem, antes do giro: a foto
  /// recortada mais a sobra da aba "Tamanho".
  (int, int) get _canvasSize {
    final (width, height) = _croppedSize;
    return _frame.canvasWindow?.outputSize(width, height) ?? (width, height);
  }

  /// [_croppedPhotoPreview] no lugar dela dentro da janela da aba "Tamanho",
  /// com as mesmas contas da exportação. Ocupa o espaço todo que recebe, que
  /// já vem na proporção da janela.
  Widget _windowedPhotoPreview() {
    final window = _frame.canvasWindow;
    if (window == null) return _croppedPhotoPreview();
    final (width, height) = _croppedSize;
    final (outWidth, outHeight) = window.outputSize(width, height);
    final rect = window.contentRect(width, height);
    return LayoutBuilder(
      builder: (context, constraints) {
        final sx = constraints.maxWidth / outWidth;
        final sy = constraints.maxHeight / outHeight;
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: rect.left * sx,
              top: rect.top * sy,
              width: rect.width * sx,
              height: rect.height * sy,
              child: _croppedPhotoPreview(),
            ),
          ],
        );
      },
    );
  }

  /// A foto na posição livre escolhida com os dedos (arrastar, pinçar e
  /// girar na prévia) — ver [PhotoPlacementView]. [gestures] desliga os
  /// gestos quando outra coisa usa os toques (aba "Texto").
  Widget _placedPhoto(Widget photo, {required bool gestures}) =>
      PhotoPlacementView(
        placement: _frame.placement,
        enabled: gestures,
        // Espelhada por fora (sem moldura de imagem, a aba "Girar" vale
        // para o resultado todo), o giro dos dedos se inverte para a foto.
        mirrored:
            _frame.finalTransform.flipHorizontal !=
            _frame.finalTransform.flipVertical,
        onGestureStart: _pushUndoCheckpoint,
        onChanged: (placement) => _updateFrame(
          _frame.copyWith(placement: placement),
          pushUndo: false,
        ),
        child: photo,
      );

  _EditStep get _currentStep => (frame: _frame, photo: _photo);

  void _updateFrame(FrameSettings frame, {bool pushUndo = true}) {
    if (pushUndo) _history.push(_currentStep);
    setState(() => _frame = frame);
  }

  /// Empilha o estado atual antes de um gesto contínuo (slider), para o
  /// arrasto inteiro virar UM passo de desfazer em vez de um por quadro.
  void _pushUndoCheckpoint() => _history.push(_currentStep);

  void _undo() {
    final previous = _history.undo(_currentStep);
    if (previous == null) return;
    setState(() {
      _frame = previous.frame;
      _photo = previous.photo;
    });
  }

  void _redo() {
    final next = _history.redo(_currentStep);
    if (next == null) return;
    setState(() {
      _frame = next.frame;
      _photo = next.photo;
    });
  }

  void _message(String text) => showAppMessage(context, text);

  Future<File> _writeTempPng(Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/moldura_${DateTime.now().millisecondsSinceEpoch}.png';
    final file = File(path);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> _save() async {
    final fileName = await askFileName(context, extension: 'png');
    if (fileName == null || !mounted) return;
    setState(() => _saving = true);
    try {
      final bytes = await composeFramedPhoto(photo: _photo, frame: _frame);
      final file = await _writeTempPng(bytes);
      await _output.saveToGallery(file, fileName: fileName);
      if (!mounted) return;
      await showSavedDialog(
        context,
        tr('Foto salva na galeria.', 'Photo saved to the gallery.'),
      );
    } on OutputException catch (e) {
      if (!mounted) return;
      _message(e.message);
    } catch (_) {
      if (!mounted) return;
      _message(
        tr('Não foi possível gerar a imagem.', 'Could not create the image.'),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      final bytes = await composeFramedPhoto(photo: _photo, frame: _frame);
      final file = await _writeTempPng(bytes);
      await _output.share(
        file,
        mimeType: 'image/png',
        text: tr(
          'Foto com moldura feita com o app GitBat',
          'Framed photo made with the GitBat app',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _message(
        tr('Não foi possível gerar a imagem.', 'Could not create the image.'),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// As seções da tela, na ordem em que aparecem na barra de baixo — as
  /// mesmas de antes, só que como abas em vez de cards empilhados numa lista
  /// rolável (mesmo rodapé da tela de montagem).
  List<EditorSection> get _sections => [
    EditorSection(
      icon: Icons.crop_rounded,
      title: tr('Recorte', 'Crop'),
      value: _cropLabel,
      builder: (_) => _cropSection(),
    ),
    EditorSection(
      icon: Icons.aspect_ratio_rounded,
      title: tr('Tamanho', 'Size'),
      value: _canvasSizeLabel,
      builder: (_) => _canvasSizeSection(),
    ),
    EditorSection(
      icon: Icons.rotate_90_degrees_ccw_rounded,
      title: tr('Girar', 'Rotate'),
      value: _frame.outputTransform.label,
      builder: (_) => RotateFlipPanel(
        transform: _frame.outputTransform,
        onChanged: (transform) =>
            _updateFrame(_frame.copyWith(outputTransform: transform)),
      ),
    ),
    EditorSection(
      icon: Icons.check_box_outline_blank_rounded,
      title: tr('Borda', 'Border'),
      value: _frame.activeStyle.label,
      builder: (_) => _frameStyleSection(),
    ),
    EditorSection(
      icon: Icons.smartphone_rounded,
      title: tr('Moldura', 'Frame'),
      value: _frame.imageFrameLabel,
      builder: (_) => _imageFrameSection(),
    ),
    // Ordem desta tela: Recorte → Tamanho → Girar → Borda → Moldura →
    // Fundo → Cor → Stickers → Texto → Pincel → Configurações. O Pincel é a
    // penúltima aba só aqui; em Editar SVG ele vem logo depois do Recorte.
    EditorSection(
      icon: Icons.wallpaper_rounded,
      title: tr('Fundo', 'Background'),
      value: _frame.transparentBackground
          ? tr('Transparente', 'Transparent')
          : tr('Cor', 'Color'),
      builder: (_) => _backgroundSection(),
    ),
    EditorSection(
      icon: Icons.tune_rounded,
      title: tr('Ajustar cor', 'Adjust color'),
      label: tr('Cor', 'Color'),
      value: _frame.adjustments.hasAdjustments
          ? tr('Ajustada', 'Adjusted')
          : tr('Original', 'Original'),
      builder: (_) => _colorAdjustSection(),
    ),
    EditorSection(
      icon: Icons.emoji_emotions_outlined,
      title: tr('Stickers', 'Stickers'),
      value: _frame.stickers.isEmpty
          ? tr('Nenhum', 'None')
          : '${_frame.stickers.length}',
      builder: (_) => _stickerSection(),
    ),
    EditorSection(
      icon: Icons.text_fields_rounded,
      title: tr('Texto', 'Text'),
      builder: (_) => _textSection(),
    ),
    // A Borracha mágica mora dentro do Pincel (a quarta ferramenta), e o
    // resumo da aba acompanha a ferramenta: com ela, o estado da seleção.
    EditorSection(
      icon: Icons.brush_rounded,
      title: tr('Pincel', 'Brush'),
      value: _magicEraserActive
          ? (_eraserMask.isEmpty
                ? tr('Nenhuma seleção', 'No selection')
                : tr('Seleção pronta', 'Selection ready'))
          : drawingSummary(_frame.drawing),
      builder: (_) => _drawingSection(),
    ),
    // Última aba da barra nas três telas de edição (vídeo, foto e
    // montagem) — configurações gerais, não deste recorte/moldura em si.
    EditorSection(
      icon: Icons.settings_rounded,
      title: tr('Configurações', 'Settings'),
      label: tr('Configurações', 'Settings'),
      builder: (_) => const PreviewSettingsPanel(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _sharing || _erasing;
    final sections = _sections;
    final active = _activeSection == null
        ? null
        : (_activeSection! < sections.length ? _activeSection : null);
    // As alças de recorte só aparecem na própria aba "Recorte" — nas outras,
    // a prévia já mostra o resultado recortado, igual ao vídeo e ao SVG.
    final showCropHandles =
        active != null && sections[active].title == tr('Recorte', 'Crop');
    final textTabActive =
        active != null && sections[active].title == tr('Texto', 'Text');
    _stickersTabActive =
        active != null && sections[active].title == tr('Stickers', 'Stickers');
    final drawingTabActive =
        active != null && sections[active].title == tr('Pincel', 'Brush');
    return Scaffold(
      appBar: AppBar(
        title: AppBarTitle(tr('Editar imagem', 'Edit image')),
        actions: [
          ...undoRedoActions(
            canUndo: _history.canUndo,
            canRedo: _history.canRedo,
            onUndo: _undo,
            onRedo: _redo,
          ),
          BusyIconButton(
            busy: _saving,
            tooltip: tr('Salvar na galeria', 'Save to gallery'),
            busyTooltip: tr('Salvando…', 'Saving…'),
            onPressed: busy ? null : _save,
            icon: const Icon(Icons.download_rounded),
          ),
          BusyIconButton(
            busy: _sharing,
            tooltip: tr('Compartilhar', 'Share'),
            busyTooltip: tr('Preparando…', 'Preparing…'),
            onPressed: busy ? null : _share,
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PreviewAreaBackground(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: MediaCheckerboard(
                      child: RepaintBoundary(
                        key: _colorPreviewKey,
                        child: _preview(
                          showCropHandles: showCropHandles,
                          textTabActive: textTabActive,
                          drawingTabActive: drawingTabActive,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            EditorTabsFooter(
              sections: sections,
              activeIndex: active,
              onSelected: (index) => setState(() => _activeSection = index),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Prévia
  // ---------------------------------------------------------------------

  Widget _preview({
    required bool showCropHandles,
    required bool textTabActive,
    required bool drawingTabActive,
  }) {
    // A borracha trabalha sobre a foto inteira, sem recorte, moldura nem
    // rotação: o que se apaga é conteúdo da foto, e a seleção é medida em
    // pixels dela. Mesma razão pela qual as alças de recorte também ficam na
    // orientação original — e pela qual o Pincel, que desenha na foto,
    // também a mostra assim.
    if (drawingTabActive) {
      return _magicEraserActive ? _eraserPreview() : _drawingPreview();
    }
    return _previewForFrame(
      showCropHandles: showCropHandles,
      textTabActive: textTabActive,
    );
  }

  /// Prévia da Borracha mágica: a foto crua com o véu da seleção por cima —
  /// e o desenho do Pincel, que ela não apaga (reconstrói só a foto).
  Widget _eraserPreview() {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: EraserCanvas(
        key: _eraserCanvasKey,
        zoom: _drawZoom,
        photoWidth: _photo.width,
        photoHeight: _photo.height,
        mask: _eraserMask,
        tool: _eraserTool,
        brushRadius: brushRadiusFor(_brushPercent, _photo.width, _photo.height),
        enabled: !_erasing,
        onMaskChanged: (mask) => setState(() => _eraserMask = mask),
        onZoomChanged: (_) => setState(() {}),
        child: _photoPreview(BoxFit.fill),
      ),
    );
  }

  /// Prévia do Pincel: a foto crua, o desenho por cima e os gestos de
  /// desenhar e dar zoom. Cada traço é um passo de desfazer da tela.
  Widget _drawingPreview() {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: DrawingCanvas(
        zoom: _drawZoom,
        sourceWidth: _photo.width.toDouble(),
        sourceHeight: _photo.height.toDouble(),
        layer: _frame.drawing,
        brush: _brush,
        enabled: !_saving && !_sharing && !_erasing,
        onStroke: (stroke) =>
            _updateFrame(_frame.copyWith(drawing: _frame.drawing.add(stroke))),
        onZoomChanged: (_) => setState(() {}),
        contentBuilder: (layer) => _photoPreview(BoxFit.fill, drawing: layer),
      ),
    );
  }

  Widget _previewForFrame({
    required bool showCropHandles,
    required bool textTabActive,
  }) => showCropHandles
      // As alças ficam sempre na orientação original: o recorte é medido em
      // pixels da foto como ela veio, e arrastar uma alça girada moveria a
      // janela no sentido "errado" para quem está olhando.
      ? _rawCropPreviewWithHandles()
      // Sem moldura de imagem, gira o resultado inteiro (aba "Girar"); com
      // ela, só o giro da própria moldura (botão "90°") — o da aba "Girar"
      // fica por conta de [_imageFramedPreview], lá dentro da janela.
      : applyOutputTransform(
          _frame.finalTransform,
          _framedPreview(textTabActive),
        );

  /// Foto inteira (sem recorte aplicado) com o véu + alças por cima — mesma
  /// ideia da aba "Ajustar" do recorte de vídeo/"Recorte" do editor de SVG.
  /// As coordenadas do recorte são sempre relativas a este tamanho original.
  Widget _rawCropPreviewWithHandles() {
    final theme = Theme.of(context);
    return AspectRatio(
      aspectRatio: _photo.aspectRatio,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _photoPreview(BoxFit.fill),
            CropOverlay(
              bounds: Size(_photo.width.toDouble(), _photo.height.toDouble()),
              crop: _frame.crop,
              onResize: _resizeCropFromHandle,
              onMove: _moveCropFromHandle,
              freeform: _cropTab.isFreeform,
              onPinchStart: () {
                final crop = _frame.crop;
                if (crop != null) _crop.pinchStart(crop);
              },
              onPinch: _pinchCrop,
              centerGuides: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _framedPreview(bool textTabActive) {
    final frame = _frame;
    final double aspect;
    final Widget content;
    if (frame.imageFrame != null) {
      aspect = frame.imageFrame!.nativeAspectRatio;
      content = _imageFramedPreview(
        frame.imageFrame!,
        gestures: !textTabActive && !_stickersTabActive,
      );
    } else {
      final (width, height) = _canvasSize;
      aspect = width / height;
      content = frame.style == FrameStyle.none
          ? _plainPreview(gestures: !textTabActive && !_stickersTabActive)
          : _proceduralFramedPreview(
              gestures: !textTabActive && !_stickersTabActive,
            );
    }

    return AspectRatio(
      aspectRatio: aspect,
      child: EditorOverlayLayers(
        fit: StackFit.expand,
        content: content,
        stickerController: _stickerOverlay,
        stickers: _frame.stickers,
        onStickersChanged: (stickers) =>
            _updateFrame(_frame.copyWith(stickers: stickers), pushUndo: false),
        stickersInteractive: _stickersTabActive,
        textController: _textOverlay,
        texts: _frame.texts,
        onTextsChanged: (texts) =>
            _updateFrame(_frame.copyWith(texts: texts), pushUndo: false),
        textsInteractive: textTabActive,
        onGestureStart: _pushUndoCheckpoint,
      ),
    );
  }

  Widget _plainPreview({required bool gestures}) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      // "Fundo transparente" desligado: a cor aparece atrás da foto, como
      // na exportação (sem ela, o xadrez continuava à mostra).
      child: ColoredBox(
        color: _frame.transparentBackground
            ? Colors.transparent
            : _frame.backgroundColor,
        child: _placedPhoto(_windowedPhotoPreview(), gestures: gestures),
      ),
    );
  }

  Widget _proceduralFramedPreview({required bool gestures}) {
    final frame = _frame;
    // A borda é só o anel em volta (ver [BorderedPreview]): o miolo não é
    // pintado com a cor da borda, então as partes transparentes da foto
    // continuam transparentes (ou com a cor do fundo, com ele ligado).
    final bordered = BorderedPreview(
      frame: frame,
      child: _placedPhoto(_windowedPhotoPreview(), gestures: gestures),
    );
    if (frame.transparentBackground) return bordered;
    return ColoredBox(color: frame.backgroundColor, child: bordered);
  }

  /// Prévia ao vivo de uma moldura de imagem, com a foto já recortada dentro
  /// da janela dela (ver [ImageFramedPreview]). O giro da aba "Girar" entra
  /// aqui, dentro da janela: a moldura em volta fica parada.
  Widget _imageFramedPreview(ImageFrameAsset asset, {required bool gestures}) =>
      ImageFramedPreview(
        asset: asset,
        frame: _frame,
        contentAspectRatio: _contentAspectRatio,
        // Tamanho de referência qualquer, na proporção certa (a real do
        // recorte não importa aqui — o encaixe só olha para a proporção do
        // filho), mesma técnica de `EditorPage._imageFramedPreview`.
        child: _placedPhoto(
          applyOutputTransform(
            _frame.contentTransform,
            SizedBox(
              width: 1000,
              height: 1000 / _photoAspectRatio,
              child: _croppedPhotoPreview(),
            ),
          ),
          gestures: gestures,
        ),
      );

  // ---------------------------------------------------------------------
  // Seção "Recorte"
  // ---------------------------------------------------------------------

  String get _cropLabel => _cropTab.aspect.ratio == null
      ? '${_photo.width}×${_photo.height}'
      : _cropTab.aspect.label;

  Widget _cropSection() => CropTabPanel(
    tab: _cropTab,
    crop: _frame.crop,
    onSelectPreset: _selectAspectPreset,
    onSubmitWidth: _applyCropWidth,
    onSubmitHeight: _applyCropHeight,
    onResizeStart: _pushUndoCheckpoint,
    onResized: (crop) =>
        _updateFrame(_frame.copyWith(crop: crop), pushUndo: false),
    onCenter: _centerCurrentCrop,
  );

  /// Aplica o preset de proporção escolhido: cria um recorte customizado,
  /// remove o recorte ("Original") ou centraliza um recorte na proporção
  /// fixa selecionada.
  void _selectAspectPreset(AspectPreset preset) {
    if (preset == AspectPreset.trim) {
      unawaited(_trimTransparentEdges());
      return;
    }
    setState(() {
      final crop = _cropTab.select(preset, _frame.crop);
      _frame = crop == null
          ? _frame.copyWith(clearCrop: true)
          : _frame.copyWith(crop: crop);
    });
  }

  /// Proporção travada pelo preset atual, ou `null` num recorte livre.
  double? get _lockedRatio => _cropTab.lockedRatio;

  /// Encosta o recorte nos pixels visíveis da foto atual — já com o que a
  /// borracha apagou, porque lê `_photo` e não a foto que abriu a tela, e
  /// com o desenho do Pincel.
  Future<void> _trimTransparentEdges() async {
    if (_trimming) return;
    setState(() => _trimming = true);
    final path = _photo.path;
    CropRect? bounds;
    try {
      bounds = await detectOpaqueBounds(
        path,
        width: _photo.width,
        height: _photo.height,
        // O que a transparência do Pincel apagou também é margem.
        drawing: _frame.drawing,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _trimming = false);
      _message(
        tr('Não foi possível ler a imagem.', 'Could not read the image.'),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _trimming = false);
    // A foto pode ter mudado (desfazer/borracha) enquanto a varredura rodava.
    if (path != _photo.path) return;

    if (bounds == null) {
      _message(
        tr(
          'A imagem está toda transparente.',
          'The image is fully transparent.',
        ),
      );
      return;
    }
    if (bounds.x == 0 &&
        bounds.y == 0 &&
        bounds.width == _photo.width &&
        bounds.height == _photo.height) {
      _message(
        tr(
          'A imagem não tem bordas transparentes para remover.',
          'The image has no transparent edges to remove.',
        ),
      );
      return;
    }
    _cropTab.aspect = AspectPreset.trim;
    _updateFrame(_frame.copyWith(crop: bounds));
  }

  void _applyCropWidth(String value) {
    final parsed = int.tryParse(value.trim());
    if (parsed == null) return;
    if (parsed > _photo.width) {
      _message(
        tr(
          'Largura máxima é ${_photo.width} (tamanho original).',
          'Maximum width is ${_photo.width} (original size).',
        ),
      );
    } else if (parsed < 1) {
      _message(tr('A largura mínima é 1.', 'Minimum width is 1.'));
    }
    final crop = _frame.crop;
    if (crop == null) return;
    _updateFrame(
      _frame.copyWith(
        crop: _crop.withWidth(parsed, crop: crop, ratio: _lockedRatio),
      ),
    );
  }

  void _applyCropHeight(String value) {
    final parsed = int.tryParse(value.trim());
    if (parsed == null) return;
    if (parsed > _photo.height) {
      _message(
        tr(
          'Altura máxima é ${_photo.height} (tamanho original).',
          'Maximum height is ${_photo.height} (original size).',
        ),
      );
    } else if (parsed < 1) {
      _message(tr('A altura mínima é 1.', 'Minimum height is 1.'));
    }
    final crop = _frame.crop;
    if (crop == null) return;
    _updateFrame(
      _frame.copyWith(
        crop: _crop.withHeight(parsed, crop: crop, ratio: _lockedRatio),
      ),
    );
  }

  /// Botão "Centralizar": leva a janela atual para o centro da mídia sem
  /// mudar o tamanho dela (antes também voltava ao tamanho padrão do preset).
  void _centerCurrentCrop() {
    final crop = _frame.crop;
    if (crop == null) return;
    _updateFrame(_frame.copyWith(crop: _crop.centered(crop)), pushUndo: true);
  }

  /// Converte o arraste de uma alça (em pixels da prévia exibida) para pixels
  /// da foto e recalcula o recorte, livre ou travado à proporção selecionada.
  /// A sobra fracionária de cada frame de gesto fica guardada no
  /// [CropController] — sem isso, fotos de baixa resolução exibidas bem
  /// maiores que o tamanho nativo fariam o arrasto parecer travado e depois
  /// "pular".
  void _resizeCropFromHandle(
    CropHandle handle,
    Offset displayDelta,
    Size previewSize,
  ) {
    final next = _cropTab.resizeFromDisplay(
      _frame.crop,
      handle,
      displayDelta,
      previewSize,
    );
    if (next == null) return;
    _updateFrame(_frame.copyWith(crop: next));
  }

  /// Mesma conversão de [_resizeCropFromHandle], para o botão de mover a
  /// janela inteira.
  void _moveCropFromHandle(Offset displayDelta, Size previewSize) {
    final next = _cropTab.moveFromDisplay(
      _frame.crop,
      displayDelta,
      previewSize,
      // Trava no centro a até ~10 px (na tela) dele.
      centerSnap: _centerSnapDistance,
    );
    if (next == null) return;
    _updateFrame(_frame.copyWith(crop: next));
  }

  /// Distância, em pixels da prévia, em que a janela de recorte "gruda" no
  /// centro horizontal/vertical da foto ao ser movida.
  static const _centerSnapDistance = 10.0;

  /// Pinça com dois dedos dentro da janela de recorte: redimensiona mantendo
  /// o formato e o centro.
  void _pinchCrop(double scale) {
    final crop = _frame.crop;
    if (crop == null) return;
    final next = _crop.pinchTo(scale, crop: crop);
    if (next == null) return;
    _updateFrame(_frame.copyWith(crop: next));
  }

  // ---------------------------------------------------------------------
  // Seção "Tamanho"
  // ---------------------------------------------------------------------

  /// A aba mede a imagem como ela aparece: com o giro de 90°, largura e
  /// altura trocam de lugar.
  bool get _canvasTurned => _frame.outputTransform.swapsAxes;

  String get _canvasSizeLabel {
    if (_frame.hasImageFrame) return tr('Da moldura', 'From frame');
    final (width, height) = _canvasSize;
    return _canvasTurned ? '$height×$width' : '$width×$height';
  }

  Widget _canvasSizeSection() {
    final (width, height) = _croppedSize;
    final turned = _canvasTurned;
    // Guardada na orientação original da foto, como o recorte.
    CanvasWindow? turn(CanvasWindow? window) =>
        turned ? window?.transposed : window;
    FrameSettings withWindow(CanvasWindow? window) => window == null
        ? _frame.copyWith(clearCanvasWindow: true)
        : _frame.copyWith(canvasWindow: turn(window));
    return CanvasSizePanel(
      window: turn(_frame.canvasWindow),
      imageWidth: turned ? height : width,
      imageHeight: turned ? width : height,
      enabled: !_frame.hasImageFrame,
      onChanged: (window) => _updateFrame(withWindow(window)),
      onChangeStart: _pushUndoCheckpoint,
      onChangedContinuous: (window) =>
          _updateFrame(withWindow(window), pushUndo: false),
    );
  }

  // ---------------------------------------------------------------------
  // Seção "Borda" (moldura procedural)
  // ---------------------------------------------------------------------

  Widget _frameStyleSection() => FrameBorderPanel(
    frame: _frame,
    activeStyle: _frame.style,
    onSelectStyle: (style) => _updateFrame(frameWithStyle(_frame, style)),
    onPickColor: _pickFrameColor,
    onChangeStart: _pushUndoCheckpoint,
    onChanged: (next) => _updateFrame(next, pushUndo: false),
  );

  // ---------------------------------------------------------------------
  // Seção "Moldura" (moldura de imagem)
  // ---------------------------------------------------------------------

  Widget _imageFrameSection() => ImageFramePanel(
    frame: _frame,
    imported: _frameLibrary.frames,
    onSelected: _selectImageFrame,
    onClear: () => _updateFrame(_frame.copyWith(clearImageFrame: true)),
    onImport: _importFrameImage,
    onRemoveImported: _confirmRemoveImportedFrame,
    onPickWindowColor: _pickExpandBackgroundColor,
    resolutionFitLabel: tr('Da foto', 'From photo'),
    onChanged: _updateFrame,
    contentFitExpanded: _contentFitExpanded,
    onToggleContentFit: () =>
        setState(() => _contentFitExpanded = !_contentFitExpanded),
    onChangeStart: _pushUndoCheckpoint,
    onChangedContinuous: (next) => _updateFrame(next, pushUndo: false),
  );

  void _selectImageFrame(ImageFrameAsset asset) {
    _updateFrame(_frame.copyWith(style: FrameStyle.none, imageFrame: asset));
  }

  Future<void> _importFrameImage() async {
    try {
      final asset = await _frameLibrary.import();
      if (!mounted) return;
      setState(() {});
      _selectImageFrame(asset);
    } on ImportedFrameException catch (e) {
      _message(e.message);
    }
  }

  Future<void> _confirmRemoveImportedFrame(ImageFrameAsset asset) async {
    if (!await _frameLibrary.remove(context, asset)) return;
    if (!mounted) return;
    setState(() {
      if (_frame.imageFrame?.id == asset.id) {
        _updateFrame(_frame.copyWith(clearImageFrame: true));
      }
    });
  }

  // ---------------------------------------------------------------------
  // Cor (compartilhada entre borda e fundo)
  // ---------------------------------------------------------------------

  void _pickFrameColor() => _pickColor(
    title: tr('Cor da borda', 'Border color'),
    selectedColor: _frame.color,
    onSelected: (color) =>
        _updateFrame(_frame.copyWith(color: color), pushUndo: false),
  );

  void _pickExpandBackgroundColor() => _pickColor(
    title: tr('Cor do fundo da moldura', 'Frame background color'),
    selectedColor: _frame.expandBackgroundColor,
    onSelected: (color) => _updateFrame(
      _frame.copyWith(expandBackgroundColor: color),
      pushUndo: false,
    ),
  );

  void _pickBackgroundColor() => _pickColor(
    title: tr('Cor do fundo', 'Background color'),
    selectedColor: _frame.backgroundColor,
    onSelected: (color) =>
        _updateFrame(_frame.copyWith(backgroundColor: color), pushUndo: false),
  );

  /// Folha de cor da Montagem (swatches + conta-gotas na prévia atual + roda
  /// HSV completa) para os dois seletores de cor desta tela.
  void _pickColor({
    required String title,
    required Color selectedColor,
    required ValueChanged<Color> onSelected,
  }) {
    showFrameColorPicker(
      context: context,
      title: title,
      selectedColor: selectedColor,
      onSelected: onSelected,
      onFirstChange: _pushUndoCheckpoint,
      previewImageBuilder: _renderPreviewImage,
    );
  }

  /// Rasteriza a prévia atual (já dentro da moldura) para o conta-gotas da
  /// folha de cor poder amostrar um pixel dela.
  Future<ui.Image> _renderPreviewImage() =>
      renderPreviewImage(context, _colorPreviewKey);

  // ---------------------------------------------------------------------
  // Sliders da moldura procedural
  // ---------------------------------------------------------------------

  // ---------------------------------------------------------------------
  // "Ajuste do conteúdo" / "Resolução da moldura"
  // ---------------------------------------------------------------------

  // ---------------------------------------------------------------------
  // "Fundo transparente"
  // ---------------------------------------------------------------------

  /// Ajuste de cor da foto: o mesmo painel da montagem e da edição de GIF,
  /// aqui gravando em [FrameSettings.adjustments] — assim o desfazer/refazer
  /// da tela já cobre o ajuste, como cobre os outros controles.
  // ---------------------------------------------------------------------
  // Aba "Pincel"
  // ---------------------------------------------------------------------

  /// Pincel, Borracha e Transparência (numa foto parada a transparência
  /// também vale) e, por último, a Borracha mágica — que traz a própria
  /// prévia e os próprios controles ([_eraserSection]).
  Widget _drawingSection() {
    final busy = _saving || _sharing || _erasing;
    return DrawingPanel(
      brush: _brush,
      // Tocar numa ferramenta de traço com a Borracha mágica escolhida
      // também chega aqui: é o que a desliga.
      onBrushChanged: (brush) => setState(() {
        _brush = brush;
        _magicEraserActive = false;
      }),
      tools: DrawingTool.values,
      extraTools: [
        DrawingPanelExtraTool(
          id: 'magicEraser',
          label: tr('Borracha mágica', 'Magic eraser'),
          icon: Icons.auto_fix_high_rounded,
          selected: _magicEraserActive,
          onSelected: () => setState(() => _magicEraserActive = true),
        ),
      ],
      body: _magicEraserActive ? _eraserSection() : null,
      sourceShortestSide:
          (_photo.width < _photo.height ? _photo.width : _photo.height)
              .toDouble(),
      onPickColor: () => showFrameColorPicker(
        context: context,
        title: tr('Cor do pincel', 'Brush color'),
        selectedColor: _brush.color,
        onSelected: (color) =>
            setState(() => _brush = _brush.copyWith(color: color)),
        // Trocar a cor do pincel não muda a imagem: nada a desfazer.
        onFirstChange: () {},
        previewImageBuilder: _renderPreviewImage,
      ),
      onClear: _frame.drawing.isEmpty
          ? null
          : () => _updateFrame(_frame.copyWith(drawing: DrawingLayer.empty)),
      onFitView: _drawZoom.isZoomed ? _drawZoom.reset : null,
      // Durante a reconstrução da Borracha mágica nenhuma ferramenta troca:
      // a prévia e o painel são dela até o fim.
      enabled: !busy,
    );
  }

  // ---------------------------------------------------------------------
  // Borracha mágica (quarta ferramenta da aba "Pincel")
  // ---------------------------------------------------------------------

  /// O painel da Borracha mágica, abaixo da linha de ferramentas do Pincel.
  /// A ordem segue o uso: escolher como marcar, ajustar o tamanho e a
  /// qualidade, apagar — e só depois os botões de arrependimento. Divisórias
  /// separam os três blocos. O estado da seleção vai no resumo da aba.
  ///
  /// Tudo é compacto de propósito (rótulos de 13sp, botões de escolha de
  /// 34dp) para caber numa tela de 360dp, e nenhum texto usa reticências:
  /// o que não cabe encolhe um pouco em vez de virar "Nor…".
  Widget _eraserSection() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = brushRadiusFor(_brushPercent, _photo.width, _photo.height);
    final divider = Divider(
      height: 20,
      color: scheme.outlineVariant.withValues(alpha: 0.5),
    );
    final rowLabel = theme.textTheme.bodyMedium?.copyWith(fontSize: 13);
    final actionText = theme.textTheme.titleSmall?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );
    final linkText = theme.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );
    final linkStyle = TextButton.styleFrom(
      textStyle: linkText,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            // Marcar, Retângulo e Laço na primeira linha, como no mockup;
            // "Desmarcar" (que não está nele) vem por último e cai na linha
            // de baixo nas telas estreitas.
            for (final tool in const [
              EraserTool.brush,
              EraserTool.rectangle,
              EraserTool.lasso,
              EraserTool.unbrush,
            ])
              OptionPillButton(
                label: tool.label,
                icon: _eraserToolIcon(tool),
                selected: _eraserTool == tool,
                onPressed: _erasing
                    ? null
                    : () => setState(() => _eraserTool = tool),
              ),
          ],
        ),
        divider,
        // O slider só faz sentido para as ferramentas que têm espessura; o
        // laço e o retângulo desenham área fechada.
        if (!_eraserTool.isArea) ...[
          SizedBox(
            height: 36,
            child: Row(
              children: [
                Text(tr('Tamanho do pincel', 'Brush size'), style: rowLabel),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 14,
                      ),
                    ),
                    child: Slider(
                      min: 0.5,
                      max: 20,
                      divisions: 39,
                      value: _brushPercent,
                      label: '${radius.round() * 2}px',
                      onChanged: _erasing
                          ? null
                          : (v) => setState(() => _brushPercent = v),
                    ),
                  ),
                ),
                Text(
                  '${radius.round() * 2}px',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Text(tr('Qualidade', 'Quality'), style: rowLabel),
            const SizedBox(width: 12),
            for (final (i, quality) in EraserQuality.values.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: OptionPillButton(
                  label: quality.label,
                  selected: _eraserQuality == quality,
                  showCheck: true,
                  expand: true,
                  onPressed: _erasing
                      ? null
                      : () => setState(() => _eraserQuality = quality),
                ),
              ),
            ],
          ],
        ),
        divider,
        Row(
          children: [
            Expanded(
              flex: 72,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(40),
                  shape: const StadiumBorder(),
                  textStyle: actionText,
                ),
                onPressed: (_eraserMask.isEmpty || _erasing) ? null : _erase,
                icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                label: Text(tr('Apagar', 'Erase')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 28,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: const StadiumBorder(),
                  side: BorderSide(color: scheme.outline),
                  textStyle: actionText,
                ),
                onPressed: (_eraserMask.isEmpty || _erasing)
                    ? null
                    : () => setState(() => _eraserMask = EraserMask.empty),
                child: Text(tr('Limpar', 'Clear')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 4,
          children: [
            if (_eraserMask.strokes.isNotEmpty && !_erasing)
              TextButton.icon(
                style: linkStyle,
                onPressed: () =>
                    setState(() => _eraserMask = _eraserMask.removeLast()),
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: Text(tr('Desfazer traço', 'Undo stroke')),
              ),
            // Só aparece depois de uma apagada: outra semente dá outro
            // resultado para a mesma seleção, que é a saída quando o
            // primeiro preenchimento não convence.
            if (_canRetryErase && !_erasing)
              TextButton.icon(
                style: linkStyle,
                onPressed: _retryErase,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(tr('Tentar de novo', 'Try again')),
              ),
            if (_drawZoom.isZoomed)
              TextButton.icon(
                style: linkStyle,
                onPressed: _drawZoom.reset,
                icon: const Icon(Icons.zoom_out_map_rounded, size: 18),
                label: Text(tr('Enquadrar', 'Fit to view')),
              ),
          ],
        ),
      ],
    );
  }

  IconData _eraserToolIcon(EraserTool tool) => switch (tool) {
    // Marcador, e não pincel: o Pincel de verdade é a ferramenta de cima.
    EraserTool.brush => Icons.border_color_rounded,
    EraserTool.unbrush => Icons.remove_circle_outline_rounded,
    EraserTool.rectangle => Icons.crop_square_rounded,
    EraserTool.lasso => Icons.highlight_alt_rounded,
  };

  /// Apaga a seleção atual. Cada apagada é um passo de desfazer inteiro: a
  /// foto anterior continua no disco, então voltar é imediato.
  Future<void> _erase() => _runErase(_eraserMask, _eraseSeed + 1);

  /// Repete a última apagada com outra semente.
  Future<void> _retryErase() {
    final mask = _lastErased;
    if (mask == null || !_canRetryErase) return Future.value();
    // Desfazer primeiro: sem isso a segunda tentativa preencheria por cima do
    // primeiro preenchimento, empilhando borrão em vez de oferecer uma
    // alternativa. `_canRetryErase` garante que o topo da pilha é mesmo a
    // apagada, e não alguma outra mudança feita depois.
    _undo();
    return _runErase(mask, _eraseSeed + 1);
  }

  Future<void> _runErase(EraserMask mask, int seed) async {
    final progress = ValueNotifier(const ExportProgress());
    final before = _currentStep;
    setState(() => _erasing = true);

    final task = startMagicErase(
      photo: _photo,
      mask: mask,
      quality: _eraserQuality,
      seed: seed,
      onProgress: (value) =>
          progress.value = ExportProgress(value: value.clamp(0.0, 1.0)),
    );

    // O pop-up continua ouvindo `progress` durante a animação de saída, então
    // o notifier só pode ser descartado depois que a rota some de verdade —
    // daí guardar este future em vez de descartar no `finally`.
    final dialog = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExportProgressDialog(
        progress: progress,
        formatLabel: 'PNG',
        title: tr('Apagando da foto', 'Erasing from the photo'),
        width: _photo.width,
        height: _photo.height,
        onCancel: () {
          progress.value = ExportProgress(
            value: progress.value.value,
            cancelling: true,
          );
          task.cancel();
        },
      ),
    );

    try {
      final bytes = await task.done;
      final file = await _writeTempPng(bytes);
      final erased = PhotoInfo(
        path: file.path,
        // A recomposição desenha num canvas do tamanho da foto, então as
        // dimensões são as mesmas por construção — e é disso que o recorte,
        // o CropController e a moldura dependem para continuar válidos.
        width: _photo.width,
        height: _photo.height,
      );
      _erasedFiles.add(file.path);
      if (!mounted) return;
      setState(() {
        _history.push(before);
        _photo = erased;
        _eraserMask = EraserMask.empty;
        _lastErased = mask;
        _lastErasedPath = erased.path;
        _frameAfterErase = _frame;
        _eraseSeed = seed;
      });
    } on MagicEraserCancelled {
      // Cancelar não é erro: a pessoa pediu para parar.
    } on MagicEraserException catch (e) {
      if (mounted) _message(e.message);
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            'Não foi possível apagar essa área.',
            'Could not erase this area.',
          ),
        );
      }
    } finally {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        setState(() => _erasing = false);
      }
      unawaited(dialog.whenComplete(progress.dispose));
    }
  }

  Widget _colorAdjustSection() {
    return ColorAdjustmentsPanel(
      adjustments: _frame.adjustments,
      onChangeStart: _pushUndoCheckpoint,
      onChanged: (adjustments) => _updateFrame(
        _frame.copyWith(adjustments: adjustments),
        pushUndo: false,
      ),
    );
  }

  Widget _stickerSection() {
    _stickerOverlay.dropSelectionIfGone(_frame.stickers);
    return StickerOverlayPanel(
      controller: _stickerOverlay,
      stickers: _frame.stickers,
      onChanged: (stickers) =>
          _updateFrame(_frame.copyWith(stickers: stickers)),
    );
  }

  Widget _textSection() {
    _textOverlay.dropSelectionIfGone(_frame.texts);
    return TextOverlayPanel(
      controller: _textOverlay,
      texts: _frame.texts,
      onChanged: (texts) => _updateFrame(_frame.copyWith(texts: texts)),
      previewImageBuilder: _renderPreviewImage,
      onGestureStart: _pushUndoCheckpoint,
    );
  }

  Widget _backgroundSection() {
    final frame = _frame;
    return TransparentBackgroundPanel(
      transparent: frame.transparentBackground,
      color: frame.backgroundColor,
      onTransparentChanged: (v) =>
          _updateFrame(frame.copyWith(transparentBackground: v)),
      onPickColor: _pickBackgroundColor,
    );
  }

  // ---------------------------------------------------------------------
  // Ações
  // ---------------------------------------------------------------------

  // ---------------------------------------------------------------------
  // Utilitários visuais compartilhados
  // ---------------------------------------------------------------------
}
