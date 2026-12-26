import '../../app/language_controller.dart';

import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/models/aspect_preset.dart';
import '../../core/models/crop_rect.dart';
import '../../core/models/drawing_layer.dart';
import '../../core/models/output_transform.dart';
import 'models/svg_edit_settings.dart';
import 'models/svg_info.dart';
import '../../core/services/output_service.dart';
import 'models/svg_export_options.dart';
import 'services/svg_raster_export.dart';
import 'services/svg_sticker_art.dart';
import 'widgets/svg_export_sheet.dart';
import '../../core/ffmpeg/ffmpeg_service.dart';
import '../../core/ui/file_name_dialog.dart';
import 'services/svg_xml_editor.dart';
import '../../core/ui/app_bar_title.dart';
import '../../core/ui/app_message.dart';
import '../../core/ui/checkerboard_background.dart';
import '../../core/ui/color_adjust_controls.dart';
import '../../core/ui/crop/crop_controller.dart';
import '../../core/ui/crop/crop_tab.dart';
import '../../core/models/frame_settings.dart';
import '../../core/ui/frame/border_ring.dart';
import '../../core/ui/frame/frame_border_panel.dart';
import '../../core/ui/photo_placement_view.dart';
import '../../core/ui/frame/frame_color_row.dart';
import '../../core/ui/frame/frame_style_picker.dart';
import '../../core/ui/crop/crop_overlay.dart';
import '../../core/ui/crop/cropped_view.dart';
import '../../core/ui/drawing/drawing_canvas.dart';
import '../../core/ui/drawing/drawing_panel.dart';
import '../../core/ui/drawing/drawn_image.dart';
import '../../core/ui/editor_app_bar_actions.dart';
import '../../core/ui/editor_overlay_layers.dart';
import '../../core/ui/editor_tabs_footer.dart';
import '../../core/ui/preview_settings_panel.dart';
import '../../core/ui/rotate_flip_panel.dart';
import '../../core/ui/sticker_overlay_editor.dart';
import '../../core/ui/text_overlay_editor.dart';
import '../../core/ui/transparent_background_panel.dart';
import '../../core/ui/saved_dialog.dart';
import '../../core/ui/edit_history.dart';
import '../../core/services/opaque_bounds.dart';
import '../../app/editor_defaults.dart';

/// Tela de recorte/edição de um SVG — mantém o arquivo como vetor o tempo
/// todo: a prévia é só composição de widgets (nunca mexe no XML), e o XML só
/// é reescrito de verdade na hora de salvar/compartilhar
/// (`svg_xml_editor.dart`). Separada de `PhotoFramePage` de propósito: as
/// duas telas não compartilham nada da exportação (uma sempre sai PNG
/// rasterizado, a outra sempre sai SVG de verdade).
class SvgEditPage extends StatefulWidget {
  const SvgEditPage({super.key, required this.svg});

  final SvgInfo svg;

  @override
  State<SvgEditPage> createState() => _SvgEditPageState();
}

class _SvgEditPageState extends State<SvgEditPage> {
  static const _output = OutputService();

  /// Ancorada no `RepaintBoundary` em volta da prévia — [_renderPreviewImage]
  /// usa isso para rasterizar exatamente o que está na tela para o
  /// conta-gotas do seletor de cor, mesma técnica de `PhotoFramePage`.
  final _colorPreviewKey = GlobalKey();

  SvgEditSettings _settings = SvgEditSettings(
    backgroundColor: EditorDefaults.background,
    border: EditorDefaults.frameSettings(),
  );

  /// Aba "Recorte", com as regras compartilhadas com as telas de vídeo e
  /// foto. O SVG usa uma janela mínima menor que o padrão: 32 quebraria um
  /// ícone de 24x24, bem comum no formato.
  late final _cropTab = CropTabController(
    rules: CropController(
      sourceWidth: _sourceWidth,
      sourceHeight: _sourceHeight,
      minHandleSize: _minCropSize,
    ),
    customPreset: AspectPreset.custom,
    trimPreset: AspectPreset.trim,
  );

  CropController get _crop => _cropTab.rules;

  final _history = EditHistory<SvgEditSettings>();

  int? _activeSection = 0;
  bool _saving = false;
  bool _sharing = false;

  /// Seleção, edição e fontes da aba "Texto" — o mesmo controlador de
  /// "Editar imagem"/"Editar vídeo".
  final _textOverlay = TextOverlayController();
  final _stickerOverlay = StickerOverlayController();

  /// Aba "Stickers" aberta — atualizado a cada build, antes da prévia.
  bool _stickersTabActive = false;

  /// Gestos de posicionar o desenho ligados — atualizado a cada build.
  bool _placementGestures = true;

  /// Aba "Pincel": o pincel em uso (estado de tela — só os traços entram no
  /// desfazer, dentro de [SvgEditSettings.drawing]).
  DrawingBrush _brush = DrawingBrush(color: EditorDefaults.text);
  final _drawingCanvasKey = GlobalKey<DrawingCanvasState>();

  @override
  void initState() {
    super.initState();
    _textOverlay.loadFonts();
    _stickerOverlay.load();
  }

  int get _sourceWidth => widget.svg.width.round();
  int get _sourceHeight => widget.svg.height.round();

  /// Tamanho de [_sourceWidth]/[_sourceHeight] depois de girar — 90°/270°
  /// trocam largura por altura. É o que a aba "Recorte" mostra e mede: a
  /// prévia ali reflete girar/espelhar (ver [_rawPreviewWithHandles]), então
  /// a janela de recorte é medida no espaço já girado, não no original.
  int get _displayWidth =>
      _settings.rotationQuarterTurns.isOdd ? _sourceHeight : _sourceWidth;
  int get _displayHeight =>
      _settings.rotationQuarterTurns.isOdd ? _sourceWidth : _sourceHeight;

  /// Janela mínima arrastável pela alça — 32 (o padrão do recorte de vídeo/
  /// foto, que nunca é menor que isso) quebraria um ícone de 24x24, bem
  /// comum em SVG. Escala com o próprio tamanho do SVG.
  double get _minCropSize =>
      (math.min(_sourceWidth, _sourceHeight) / 40).clamp(1, kMinCropHandle);

  @override
  void dispose() {
    _cropTab.dispose();
    _textOverlay.dispose();
    _stickerOverlay.dispose();
    super.dispose();
  }

  void _update(SvgEditSettings settings, {bool pushUndo = true}) {
    if (pushUndo) _history.push(_settings);
    setState(() => _settings = settings);
  }

  /// Empilha o estado atual antes de um gesto contínuo (slider/roda de cor),
  /// para o arrasto inteiro virar UM passo de desfazer.
  void _pushUndoCheckpoint() => _history.push(_settings);

  void _undo() {
    final previous = _history.undo(_settings);
    if (previous == null) return;
    setState(() => _settings = previous);
  }

  void _redo() {
    final next = _history.redo(_settings);
    if (next == null) return;
    setState(() => _settings = next);
  }

  void _message(String text) => showAppMessage(context, text);

  // ---------------------------------------------------------------------
  // Abas
  // ---------------------------------------------------------------------

  List<EditorSection> get _sections => [
    EditorSection(
      icon: Icons.crop_rounded,
      title: tr('Recorte', 'Crop'),
      value: _cropLabel,
      builder: (_) => _cropSection(),
    ),
    // O Pincel vem logo depois do Recorte (em "Editar imagem" ele é a
    // penúltima aba). Lá ele tem também a transparência e a Borracha mágica; aqui não, que
    // um SVG não tem pixels para furar nem para reconstruir.
    EditorSection(
      icon: Icons.brush_rounded,
      title: tr('Pincel', 'Brush'),
      value: drawingSummary(_settings.drawing),
      builder: (_) => _drawingSection(),
    ),
    EditorSection(
      icon: Icons.rotate_90_degrees_ccw_rounded,
      title: tr('Girar/Espelhar', 'Rotate/Flip'),
      label: tr('Girar', 'Rotate'),
      value: _rotateFlipLabel,
      builder: (_) => RotateFlipPanel(
        transform: _transform,
        onChanged: (transform) => _update(
          _settings.copyWith(
            rotationQuarterTurns: transform.quarterTurns,
            flipHorizontal: transform.flipHorizontal,
            flipVertical: transform.flipVertical,
          ),
        ),
      ),
    ),
    EditorSection(
      icon: Icons.check_box_outline_blank_rounded,
      title: tr('Borda', 'Border'),
      value: _settings.border.style.label,
      builder: (_) => _borderSection(),
    ),
    EditorSection(
      icon: Icons.wallpaper_rounded,
      title: tr('Fundo', 'Background'),
      value: _settings.transparentBackground
          ? tr('Transparente', 'Transparent')
          : tr('Cor', 'Color'),
      builder: (_) => _backgroundSection(),
    ),
    EditorSection(
      icon: Icons.filter_b_and_w_rounded,
      title: tr('Filtro', 'Filter'),
      value: _settings.filterType.label,
      builder: (_) => _filterSection(),
    ),
    EditorSection(
      icon: Icons.tune_rounded,
      title: tr('Ajustar cor', 'Adjust color'),
      label: tr('Cor', 'Color'),
      value: _settings.adjustments.hasAdjustments
          ? tr('Ajustada', 'Adjusted')
          : tr('Original', 'Original'),
      builder: (_) => _colorAdjustSection(),
    ),
    EditorSection(
      icon: Icons.opacity_rounded,
      title: tr('Opacidade', 'Opacity'),
      value: '${(_settings.opacity * 100).round()}%',
      builder: (_) => _opacitySection(),
    ),
    EditorSection(
      icon: Icons.emoji_emotions_outlined,
      title: tr('Stickers', 'Stickers'),
      value: _settings.stickers.isEmpty
          ? tr('Nenhum', 'None')
          : '${_settings.stickers.length}',
      builder: (_) => _stickerSection(),
    ),
    EditorSection(
      icon: Icons.text_fields_rounded,
      title: tr('Texto', 'Text'),
      builder: (_) => _textSection(),
    ),
    // Última aba da barra nas três telas de edição (vídeo, foto e montagem)
    // — configurações gerais, não deste SVG em si.
    EditorSection(
      icon: Icons.settings_rounded,
      title: tr('Configurações', 'Settings'),
      label: tr('Configurações', 'Settings'),
      builder: (_) => const PreviewSettingsPanel(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final busy = _saving || _sharing;
    final sections = _sections;
    final active = _activeSection == null
        ? null
        : (_activeSection! < sections.length ? _activeSection : null);
    // As alças de recorte só aparecem na própria aba "Recorte" — nas outras,
    // a prévia já mostra o resultado recortado, igual ao vídeo em
    // `EditorPage`.
    final showCropHandles =
        active != null && sections[active].title == tr('Recorte', 'Crop');
    final textTabActive =
        active != null && sections[active].title == tr('Texto', 'Text');
    _stickersTabActive =
        active != null && sections[active].title == tr('Stickers', 'Stickers');
    final drawingTabActive =
        active != null && sections[active].title == tr('Pincel', 'Brush');
    // Arrastar/pinçar/girar o desenho vale fora das abas que usam o toque
    // para outra coisa (Recorte, Pincel, Texto e Stickers).
    _placementGestures =
        !showCropHandles &&
        !textTabActive &&
        !_stickersTabActive &&
        !drawingTabActive;

    return Scaffold(
      appBar: AppBar(
        title: AppBarTitle(tr('Editar SVG', 'Edit SVG')),
        actions: [
          ...undoRedoActions(
            canUndo: _history.canUndo,
            canRedo: _history.canRedo,
            onUndo: _undo,
            onRedo: _redo,
          ),
          BusyIconButton(
            busy: _saving,
            tooltip: tr('Salvar', 'Save'),
            busyTooltip: tr('Salvando…', 'Saving…'),
            onPressed: busy ? null : _save,
            icon: const Icon(Icons.save_alt_rounded),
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
    if (showCropHandles) return _rawPreviewWithHandles();
    if (drawingTabActive) return _drawingPreview();
    return _withTextOverlay(_croppedDecoratedPreview(), textTabActive);
  }

  /// O SVG inteiro, no tamanho de exibição, com o desenho do Pincel por
  /// cima — o conteúdo que recorte, giro e o resto recebem, como no
  /// arquivo salvo (ver `applyDrawingSvg`).
  Widget _drawnSvg([DrawingLayer? drawing]) => DrawingOverlay(
    layer: drawing ?? _settings.drawing,
    child: SvgPicture.file(File(widget.svg.path), fit: BoxFit.fill),
  );

  /// Prévia do Pincel: o SVG inteiro e sem giro (como a foto em "Editar
  /// imagem"), já com filtro, cor e opacidade — que no arquivo também valem
  /// para o desenho —, e os gestos de desenhar e dar zoom.
  Widget _drawingPreview() {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: DrawingCanvas(
        key: _drawingCanvasKey,
        sourceWidth: widget.svg.width,
        sourceHeight: widget.svg.height,
        layer: _settings.drawing,
        brush: _brush,
        enabled: !_saving && !_sharing,
        onStroke: (stroke) =>
            _update(_settings.copyWith(drawing: _settings.drawing.add(stroke))),
        onZoomChanged: (_) => setState(() {}),
        contentBuilder: (layer) => _withColorAndOpacity(_drawnSvg(layer)),
      ),
    );
  }

  /// Só pincel e borracha: um SVG não tem pixels para a transparência furar.
  Widget _drawingSection() {
    final canvas = _drawingCanvasKey.currentState;
    return DrawingPanel(
      brush: _brush,
      onBrushChanged: (brush) => setState(() => _brush = brush),
      tools: const [DrawingTool.pen, DrawingTool.eraser],
      sourceShortestSide: math.min(widget.svg.width, widget.svg.height),
      onPickColor: () => showFrameColorPicker(
        context: context,
        title: tr('Cor do pincel', 'Brush color'),
        selectedColor: _brush.color,
        onSelected: (color) =>
            setState(() => _brush = _brush.copyWith(color: color)),
        // Trocar a cor do pincel não muda o SVG: nada a desfazer.
        onFirstChange: () {},
        previewImageBuilder: _renderPreviewImage,
      ),
      onClear: _settings.drawing.isEmpty
          ? null
          : () => _update(_settings.copyWith(drawing: DrawingLayer.empty)),
      onFitView: (canvas?.isZoomed ?? false) ? canvas!.resetZoom : null,
      enabled: !_saving && !_sharing,
    );
  }

  /// Caixas de texto arrastáveis (aba "Texto") por cima do resultado — o
  /// `LayoutBuilder` mede exatamente a caixa do resultado recortado/girado,
  /// então as coordenadas normalizadas batem com o `viewBox` final que
  /// `applyTextsSvg` usa na exportação. Mesma técnica de
  /// `EditorPage._withTextOverlay`.
  Widget _withTextOverlay(Widget content, bool textTabActive) =>
      EditorOverlayLayers(
        content: content,
        stickerController: _stickerOverlay,
        stickers: _settings.stickers,
        onStickersChanged: (stickers) =>
            _update(_settings.copyWith(stickers: stickers), pushUndo: false),
        stickersInteractive: _stickersTabActive,
        textController: _textOverlay,
        texts: _settings.texts,
        onTextsChanged: (texts) =>
            _update(_settings.copyWith(texts: texts), pushUndo: false),
        textsInteractive: textTabActive,
        onGestureStart: _pushUndoCheckpoint,
      );

  Widget _stickerSection() {
    _stickerOverlay.dropSelectionIfGone(_settings.stickers);
    return StickerOverlayPanel(
      controller: _stickerOverlay,
      stickers: _settings.stickers,
      onChanged: (stickers) => _update(_settings.copyWith(stickers: stickers)),
    );
  }

  Widget _textSection() {
    _textOverlay.dropSelectionIfGone(_settings.texts);
    return TextOverlayPanel(
      controller: _textOverlay,
      texts: _settings.texts,
      onChanged: (texts) => _update(_settings.copyWith(texts: texts)),
      previewImageBuilder: _renderPreviewImage,
      onGestureStart: _pushUndoCheckpoint,
    );
  }

  /// SVG inteiro (sem recorte aplicado) com o véu + alças por cima, igual à
  /// aba "Ajustar" do recorte de vídeo — mas, ao contrário de antes, já
  /// mostrado girado/espelhado (ver [_displayWidth]/[_displayHeight] e o
  /// `Transform`/`RotatedBox` abaixo), pra não parecer que "Girar" foi
  /// desfeito ao abrir esta aba. A janela de recorte em si continua guardada
  /// em espaço original (ver [SvgEditSettings.crop]) — [_toDisplayCrop]
  /// converte só pra desenhar aqui, e [_resizeCropFromHandle]/
  /// [_moveCropFromHandle] convertem o arrasto de volta.
  Widget _rawPreviewWithHandles() {
    final theme = Theme.of(context);
    Widget picture = _drawnSvg();
    if (_settings.rotationQuarterTurns != 0) {
      picture = RotatedBox(
        quarterTurns: _settings.rotationQuarterTurns,
        child: picture,
      );
    }
    if (_settings.flipHorizontal || _settings.flipVertical) {
      picture = Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(
          _settings.flipHorizontal ? -1.0 : 1.0,
          _settings.flipVertical ? -1.0 : 1.0,
          1.0,
        ),
        child: picture,
      );
    }

    final crop = _settings.crop;
    return AspectRatio(
      aspectRatio: _displayWidth / _displayHeight,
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
            picture,
            CropOverlay(
              bounds: Size(_displayWidth.toDouble(), _displayHeight.toDouble()),
              crop: crop == null ? null : _toDisplayCrop(crop),
              onResize: _resizeCropFromHandle,
              onMove: _moveCropFromHandle,
              freeform: _cropTab.isFreeform,
            ),
          ],
        ),
      ),
    );
  }

  /// O resultado já recortado/girado/espelhado/com filtro e opacidade — o
  /// que efetivamente vai para o arquivo salvo, mesma ordem de composição
  /// de `svg_xml_editor.dart`'s `renderEditedSvg`.
  Widget _croppedDecoratedPreview() {
    final theme = Theme.of(context);
    Widget content = CroppedView(
      sourceWidth: _sourceWidth,
      sourceHeight: _sourceHeight,
      crop: _settings.crop,
      child: _drawnSvg(),
    );

    if (_settings.rotationQuarterTurns != 0) {
      content = RotatedBox(
        quarterTurns: _settings.rotationQuarterTurns,
        child: content,
      );
    }
    if (_settings.flipHorizontal || _settings.flipVertical) {
      content = Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(
          _settings.flipHorizontal ? -1.0 : 1.0,
          _settings.flipVertical ? -1.0 : 1.0,
          1.0,
        ),
        child: content,
      );
    }
    content = _withColorAndOpacity(content);
    // Posição livre com os dedos e as alças, como em "Editar imagem".
    content = PhotoPlacementView(
      placement: _settings.placement,
      enabled: _placementGestures,
      mirrored: false,
      onGestureStart: _pushUndoCheckpoint,
      onChanged: (placement) =>
          _update(_settings.copyWith(placement: placement), pushUndo: false),
      child: content,
    );

    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: _settings.transparentBackground
          ? BorderedPreview(frame: _settings.border, child: content)
          : ColoredBox(
              color: _settings.backgroundColor,
              child: BorderedPreview(frame: _settings.border, child: content),
            ),
    );
  }

  /// Ajuste fino, filtro e opacidade sobre [content]. Ajuste fino primeiro,
  /// preset por cima — mesma ordem de `svg_xml_editor.dart`'s
  /// `applyFilterSvg`, para a prévia nunca divergir do arquivo exportado.
  Widget _withColorAndOpacity(Widget content) {
    for (final filter in _settings.contentColorFilters) {
      content = ColorFiltered(colorFilter: filter, child: content);
    }
    if (_settings.opacity < 1) {
      content = Opacity(opacity: _settings.opacity, child: content);
    }
    return content;
  }

  // ---------------------------------------------------------------------
  // Seção "Borda"
  // ---------------------------------------------------------------------

  /// Mesmos controles da aba "Borda" de Editar imagem/vídeo: estilo, cor,
  /// espessura e arredondamento dos cantos.
  Widget _borderSection() {
    final border = _settings.border;
    void set(FrameSettings next, {bool pushUndo = true}) =>
        _update(_settings.copyWith(border: next), pushUndo: pushUndo);
    return FrameBorderPanel(
      frame: border,
      activeStyle: border.style,
      onSelectStyle: (style) => set(frameWithStyle(border, style)),
      onPickColor: () => _pickColor(
        title: tr('Cor da borda', 'Border color'),
        selectedColor: border.color,
        onSelected: (color) =>
            set(_settings.border.copyWith(color: color), pushUndo: false),
      ),
      onChangeStart: _pushUndoCheckpoint,
      onChanged: (next) => set(next, pushUndo: false),
    );
  }

  // ---------------------------------------------------------------------
  // Seção "Recorte"
  // ---------------------------------------------------------------------

  String get _cropLabel => _cropTab.aspect.ratio == null
      ? '$_sourceWidth×$_sourceHeight'
      : _cropTab.aspect.label;

  Widget _cropSection() => CropTabPanel(
    tab: _cropTab,
    crop: _settings.crop,
    onSelectPreset: _selectAspectPreset,
    onSubmitWidth: _applyCropWidth,
    onSubmitHeight: _applyCropHeight,
    onResizeStart: _pushUndoCheckpoint,
    onResized: (crop) =>
        _update(_settings.copyWith(crop: crop), pushUndo: false),
    onCenter: _centerCurrentCrop,
  );

  /// Aplica o preset de proporção escolhido: cria um recorte customizado,
  /// remove o recorte ("Original") ou centraliza um recorte na proporção
  /// fixa selecionada.
  void _selectAspectPreset(AspectPreset preset) {
    if (preset == AspectPreset.trim) {
      _trimTransparentEdges();
      return;
    }
    setState(() {
      final crop = _cropTab.select(preset, _settings.crop);
      _settings = crop == null
          ? _settings.copyWith(clearCrop: true)
          : _settings.copyWith(crop: crop);
    });
  }

  /// Proporção travada pelo preset atual, ou `null` num recorte livre.
  double? get _lockedRatio => _cropTab.lockedRatio;

  bool _trimming = false;

  /// "Ajustar": rasteriza o SVG no espaço original do recorte e encosta a
  /// janela nos pixels visíveis.
  Future<void> _trimTransparentEdges() async {
    if (_trimming) return;
    setState(() => _trimming = true);
    CropRect? bounds;
    try {
      bounds = await detectSvgOpaqueBounds(
        widget.svg.path,
        _sourceWidth,
        _sourceHeight,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _trimming = false);
      _message(tr('Não foi possível ler o SVG.', 'Could not read the SVG.'));
      return;
    }
    if (!mounted) return;
    setState(() => _trimming = false);
    // O que o Pincel pintou também é conteúdo, mesmo sobre a margem vazia.
    bounds = _withDrawingBounds(bounds);
    if (bounds == null) {
      _message(
        tr('O SVG está todo transparente.', 'The SVG is fully transparent.'),
      );
      return;
    }
    if (bounds.x == 0 &&
        bounds.y == 0 &&
        bounds.width == _sourceWidth &&
        bounds.height == _sourceHeight) {
      _message(
        tr(
          'O SVG não tem bordas transparentes para remover.',
          'The SVG has no transparent edges to remove.',
        ),
      );
      return;
    }
    _cropTab.aspect = AspectPreset.trim;
    _update(_settings.copyWith(crop: bounds));
  }

  /// [bounds] somado à caixa do que o Pincel pintou, arredondada para fora.
  CropRect? _withDrawingBounds(CropRect? bounds) {
    final paint = _settings.drawing.paintBoundsIn(
      Size(_sourceWidth.toDouble(), _sourceHeight.toDouble()),
    );
    if (paint == null) return bounds;
    var rect = Rect.fromLTRB(
      paint.left.floorToDouble(),
      paint.top.floorToDouble(),
      paint.right.ceilToDouble(),
      paint.bottom.ceilToDouble(),
    );
    if (bounds != null) {
      rect = rect.expandToInclude(
        Rect.fromLTWH(
          bounds.x.toDouble(),
          bounds.y.toDouble(),
          bounds.width.toDouble(),
          bounds.height.toDouble(),
        ),
      );
    }
    return CropRect(
      x: rect.left.round(),
      y: rect.top.round(),
      width: rect.width.round(),
      height: rect.height.round(),
    );
  }

  void _applyCropWidth(String value) {
    final parsed = int.tryParse(value.trim());
    if (parsed == null) return;
    if (parsed > _sourceWidth) {
      _message(
        tr(
          'Largura máxima é $_sourceWidth (tamanho original do SVG).',
          'Maximum width is $_sourceWidth (original SVG size).',
        ),
      );
    } else if (parsed < 1) {
      _message(tr('A largura mínima é 1.', 'Minimum width is 1.'));
    }
    final crop = _settings.crop;
    if (crop == null) return;
    _update(
      _settings.copyWith(
        crop: _crop.withWidth(parsed, crop: crop, ratio: _lockedRatio),
      ),
    );
  }

  void _applyCropHeight(String value) {
    final parsed = int.tryParse(value.trim());
    if (parsed == null) return;
    if (parsed > _sourceHeight) {
      _message(
        tr(
          'Altura máxima é $_sourceHeight (tamanho original do SVG).',
          'Maximum height is $_sourceHeight (original SVG size).',
        ),
      );
    } else if (parsed < 1) {
      _message(tr('A altura mínima é 1.', 'Minimum height is 1.'));
    }
    final crop = _settings.crop;
    if (crop == null) return;
    _update(
      _settings.copyWith(
        crop: _crop.withHeight(parsed, crop: crop, ratio: _lockedRatio),
      ),
    );
  }

  /// Botão "Centralizar": leva a janela atual para o centro da mídia sem
  /// mudar o tamanho dela (antes também voltava ao tamanho padrão do preset).
  void _centerCurrentCrop() {
    final crop = _settings.crop;
    if (crop == null) return;
    _update(_settings.copyWith(crop: _crop.centered(crop)), pushUndo: true);
  }

  /// Converte um [CropRect] do espaço original do SVG pro espaço de exibição
  /// atual (já girado/espelhado) — só pra desenhar a janela por cima da
  /// prévia transformada em [_rawPreviewWithHandles]; [SvgEditSettings.crop]
  /// continua sempre guardado no espaço original.
  CropRect _toDisplayCrop(CropRect crop) {
    var x = crop.x;
    var y = crop.y;
    var w = crop.width;
    var h = crop.height;
    var boundsW = _sourceWidth;
    var boundsH = _sourceHeight;

    for (var i = 0; i < _settings.rotationQuarterTurns; i++) {
      final newX = boundsH - (y + h);
      final newY = x;
      x = newX;
      y = newY;
      final newW = h;
      final newH = w;
      w = newW;
      h = newH;
      final newBoundsW = boundsH;
      final newBoundsH = boundsW;
      boundsW = newBoundsW;
      boundsH = newBoundsH;
    }
    if (_settings.flipHorizontal) x = boundsW - (x + w);
    if (_settings.flipVertical) y = boundsH - (y + h);

    return CropRect(x: x, y: y, width: w, height: h);
  }

  CropHandle _mirrorHandleHorizontally(CropHandle handle) => switch (handle) {
    CropHandle.topLeft => CropHandle.topRight,
    CropHandle.topRight => CropHandle.topLeft,
    CropHandle.bottomLeft => CropHandle.bottomRight,
    CropHandle.bottomRight => CropHandle.bottomLeft,
    CropHandle.left => CropHandle.right,
    CropHandle.right => CropHandle.left,
    CropHandle.top => CropHandle.top,
    CropHandle.bottom => CropHandle.bottom,
  };

  CropHandle _mirrorHandleVertically(CropHandle handle) => switch (handle) {
    CropHandle.topLeft => CropHandle.bottomLeft,
    CropHandle.bottomLeft => CropHandle.topLeft,
    CropHandle.topRight => CropHandle.bottomRight,
    CropHandle.bottomRight => CropHandle.topRight,
    CropHandle.top => CropHandle.bottom,
    CropHandle.bottom => CropHandle.top,
    CropHandle.left => CropHandle.left,
    CropHandle.right => CropHandle.right,
  };

  /// Um passo pra trás no ciclo horário de cantos/lados — desfaz um quarto
  /// de volta de rotação na identidade do handle (ex.: o que a pessoa vê
  /// como canto superior-direito, com a arte girada 90°, é o canto
  /// superior-esquerdo no espaço original).
  CropHandle _undoQuarterTurn(CropHandle handle) => switch (handle) {
    CropHandle.topLeft => CropHandle.bottomLeft,
    CropHandle.topRight => CropHandle.topLeft,
    CropHandle.bottomRight => CropHandle.topRight,
    CropHandle.bottomLeft => CropHandle.bottomRight,
    CropHandle.top => CropHandle.left,
    CropHandle.right => CropHandle.top,
    CropHandle.bottom => CropHandle.right,
    CropHandle.left => CropHandle.bottom,
  };

  /// Converte o handle e o delta arrastados na prévia — que mostra a arte já
  /// girada/espelhada — para o handle e o delta equivalentes no espaço
  /// original, onde [SvgEditSettings.crop] é definido. Sem isso, arrastar um
  /// canto com rotação/espelhamento ativos mexeria no lado errado do
  /// recorte. Desfaz na ordem inversa de como a prévia compõe a transformação
  /// (girar primeiro, espelhar depois — ver [_rawPreviewWithHandles]):
  /// primeiro desfaz o espelhamento, depois a rotação.
  (CropHandle, Offset) _toSourceHandleAndDelta(
    CropHandle handle,
    Offset delta,
  ) {
    var h = handle;
    var dx = delta.dx;
    var dy = delta.dy;

    if (_settings.flipHorizontal) {
      h = _mirrorHandleHorizontally(h);
      dx = -dx;
    }
    if (_settings.flipVertical) {
      h = _mirrorHandleVertically(h);
      dy = -dy;
    }
    for (var i = 0; i < _settings.rotationQuarterTurns; i++) {
      h = _undoQuarterTurn(h);
      final nextDx = dy;
      final nextDy = -dx;
      dx = nextDx;
      dy = nextDy;
    }

    return (h, Offset(dx, dy));
  }

  /// Converte o arraste de uma alça (em pixels da prévia exibida) para
  /// unidades do SVG e recalcula o recorte, livre ou travado à proporção
  /// selecionada.
  ///
  /// O recorte é medido no espaço original do SVG, mas a alça é arrastada
  /// sobre a prévia já girada/espelhada — daí o [_toSourceHandleAndDelta]
  /// antes de entregar o delta ao [CropController], que cuida da sobra
  /// fracionária de um frame de gesto pro próximo. Sem acumular essa sobra,
  /// num SVG pequeno exibido bem maior que o tamanho nativo a maioria dos
  /// frames arredondaria pra zero e, de vez em quando, um frame com delta
  /// maior daria um salto de vários pixels — o "pulando de um lado pro
  /// outro" que motivou o acúmulo.
  void _resizeCropFromHandle(
    CropHandle displayHandle,
    Offset rawDisplayDelta,
    Size previewSize,
  ) {
    final crop = _settings.crop;
    if (crop == null || previewSize.width <= 0 || previewSize.height <= 0) {
      return;
    }

    final scaledDelta = Offset(
      rawDisplayDelta.dx * _displayWidth / previewSize.width,
      rawDisplayDelta.dy * _displayHeight / previewSize.height,
    );
    final (handle, sourceDelta) = _toSourceHandleAndDelta(
      displayHandle,
      scaledDelta,
    );

    // `_lockedRatio` não é invertido para 90°/270° — um preset travado
    // (não "Personalizado") combinado com rotação ímpar pode desenhar a
    // janela um pouco fora da proporção que aparece na tela. O caso
    // relatado (arraste "pulando"/reset visual) usa sempre "Personalizado"
    // (sem proporção travada), então não esbarra nisso.
    final next = _crop.resizeBy(
      crop: crop,
      handle: handle,
      sourceDelta: sourceDelta,
      ratio: _lockedRatio,
    );
    if (next == null) return;
    _update(_settings.copyWith(crop: next));
  }

  /// Mesma conversão de espaço de [_resizeCropFromHandle], para o botão de
  /// mover a janela inteira. Mover não tem "handle" (é sempre a janela
  /// inteira), então só o delta precisa ser desfeito, sem
  /// [_toSourceHandleAndDelta] remapear identidade de canto/lado.
  void _moveCropFromHandle(Offset rawDisplayDelta, Size previewSize) {
    final crop = _settings.crop;
    if (crop == null || previewSize.width <= 0 || previewSize.height <= 0) {
      return;
    }

    var dx = rawDisplayDelta.dx * _displayWidth / previewSize.width;
    var dy = rawDisplayDelta.dy * _displayHeight / previewSize.height;
    if (_settings.flipHorizontal) dx = -dx;
    if (_settings.flipVertical) dy = -dy;
    for (var i = 0; i < _settings.rotationQuarterTurns; i++) {
      final nextDx = dy;
      final nextDy = -dx;
      dx = nextDx;
      dy = nextDy;
    }

    final next = _crop.moveBy(crop: crop, sourceDelta: Offset(dx, dy));
    if (next == null) return;
    _update(_settings.copyWith(crop: next));
  }

  /// O giro/espelhamento desta tela no formato que [RotateFlipPanel] usa.
  /// Aqui ele gira o espaço de trabalho inteiro (o recorte passa a ser
  /// medido já girado), diferente das telas de vídeo e foto, onde o mesmo
  /// painel controla o último passo antes de exportar — por isso os três
  /// campos continuam soltos em `SvgEditSettings`, e só a interface é
  /// compartilhada.
  OutputTransform get _transform => OutputTransform(
    quarterTurns: _settings.rotationQuarterTurns,
    flipHorizontal: _settings.flipHorizontal,
    flipVertical: _settings.flipVertical,
  );

  String get _rotateFlipLabel {
    final transform = _transform;
    return transform.isIdentity ? tr('Nenhum', 'None') : transform.label;
  }

  // ---------------------------------------------------------------------
  // Seção "Fundo"
  // ---------------------------------------------------------------------

  Widget _backgroundSection() {
    return TransparentBackgroundPanel(
      transparent: _settings.transparentBackground,
      color: _settings.backgroundColor,
      onTransparentChanged: (v) =>
          _update(_settings.copyWith(transparentBackground: v)),
      onPickColor: _pickBackgroundColor,
    );
  }

  void _pickBackgroundColor() => _pickColor(
    title: tr('Cor do fundo', 'Background color'),
    selectedColor: _settings.backgroundColor,
    onSelected: (color) =>
        _update(_settings.copyWith(backgroundColor: color), pushUndo: false),
  );

  /// Mesma folha de cor das outras duas telas de edição (swatches + conta-
  /// gotas na prévia atual + roda HSV completa).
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

  /// Rasteriza a prévia atual para o conta-gotas da folha de cor poder
  /// amostrar um pixel dela.
  Future<ui.Image> _renderPreviewImage() =>
      renderPreviewImage(context, _colorPreviewKey);

  // ---------------------------------------------------------------------
  // Seção "Filtro"
  // ---------------------------------------------------------------------

  Widget _filterSection() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final type in SvgFilterType.values)
          ChoiceChip(
            label: Text(type.label),
            selected: _settings.filterType == type,
            onSelected: (_) => _update(_settings.copyWith(filterType: type)),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Seção "Cor"
  // ---------------------------------------------------------------------

  /// Mesmo painel de `EditorPage`/`PhotoFramePage`/`CollagePage` — brilho,
  /// exposição, contraste, realces, sombras, saturação, matiz e temperatura,
  /// compostos por cima do preset de [SvgFilterType] (ver
  /// [SvgEditSettings.adjustments]), não em vez dele.
  Widget _colorAdjustSection() {
    return ColorAdjustmentsPanel(
      adjustments: _settings.adjustments,
      onChangeStart: _pushUndoCheckpoint,
      onChanged: (adjustments) => _update(
        _settings.copyWith(adjustments: adjustments),
        pushUndo: false,
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Seção "Opacidade"
  // ---------------------------------------------------------------------

  Widget _opacitySection() {
    final theme = Theme.of(context);
    final percent = (_settings.opacity * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('Opacidade', 'Opacity'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Text(
              '$percent%',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
        Slider(
          min: 0,
          max: 1,
          divisions: 100,
          value: _settings.opacity,
          label: '$percent%',
          onChangeStart: (_) => _pushUndoCheckpoint(),
          onChanged: (v) =>
              _update(_settings.copyWith(opacity: v), pushUndo: false),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Salvar / compartilhar
  // ---------------------------------------------------------------------

  Future<String> _buildEditedSvg() async {
    final source = await File(widget.svg.path).readAsString();
    final stickerArt = await loadStickerSvgArt(_settings.stickers);
    return renderEditedSvg(
      source,
      widget.svg,
      _settings,
      stickerArt: stickerArt,
    );
  }

  /// Tamanho do resultado em unidades de exibição — o recorte (guardado no
  /// espaço do SVG original) ou o SVG inteiro, com largura e altura trocadas
  /// num giro de 90°/270°. Base dos tamanhos 1x/2x/4x/8x do PNG/WebP.
  (double, double) get _resultSize {
    final crop = _settings.crop;
    final w = crop?.width.toDouble() ?? widget.svg.width;
    final h = crop?.height.toDouble() ?? widget.svg.height;
    return _settings.rotationQuarterTurns.isOdd ? (h, w) : (w, h);
  }

  /// Última escolha da folha "Salvar como", para ela já abrir marcada.
  SvgExportOptions _lastExport = const SvgExportOptions(
    format: SvgExportFormat.svg,
  );

  /// Salvar: formato (e tamanho) → nome do arquivo → arquivo. O SVG vai para
  /// a pasta escolhida no seletor do sistema (a galeria não aceita SVG); PNG
  /// e WebP vão para a galeria, como em "Editar imagem".
  Future<void> _save() async {
    final (baseWidth, baseHeight) = _resultSize;
    final options = await showSvgExportSheet(
      context,
      baseWidth: baseWidth,
      baseHeight: baseHeight,
      initial: _lastExport,
    );
    if (options == null || !mounted) return;
    _lastExport = options;
    final fileName = await askFileName(
      context,
      extension: options.format.extension,
    );
    if (fileName == null || !mounted) return;

    setState(() => _saving = true);
    try {
      if (options.format.isRaster) {
        await _saveRaster(options, fileName);
      } else {
        await _saveSvg(fileName);
      }
    } on SvgEditException catch (e) {
      if (!mounted) return;
      _message(e.message);
    } on OutputException catch (e) {
      if (!mounted) return;
      _message(e.message);
    } on FfmpegException catch (e) {
      if (!mounted) return;
      _message(e.message);
    } catch (_) {
      if (!mounted) return;
      _message(
        options.format.isRaster
            ? tr(
                'Não foi possível gerar a imagem.',
                'Could not create the image.',
              )
            : tr('Não foi possível salvar o SVG.', 'Could not save the SVG.'),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveSvg(String fileName) async {
    final xml = await _buildEditedSvg();
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(xml)),
      mimeType: 'image/svg+xml',
      dialogTitle: tr('Salvar SVG editado', 'Save edited SVG'),
      type: FileType.custom,
      allowedExtensions: ['svg'],
    );
    if (!mounted) return;
    if (uri != null) {
      await showSavedDialog(context, tr('SVG salvo.', 'SVG saved.'));
    }
  }

  /// PNG ou WebP na galeria — ver `svg_raster_export.dart`.
  Future<void> _saveRaster(SvgExportOptions options, String fileName) async {
    final (baseWidth, baseHeight) = _resultSize;
    final source = await File(widget.svg.path).readAsString();
    final stickerArt = await loadStickerSvgArt(_settings.stickers);
    final png = await rasterizeEditedSvg(
      source: source,
      info: widget.svg,
      settings: _settings,
      baseWidth: baseWidth,
      baseHeight: baseHeight,
      scale: options.scale,
      stickerArt: stickerArt,
    );
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final pngFile = File('${dir.path}/svg_editado_$stamp.png');
    await pngFile.writeAsBytes(png, flush: true);
    var file = pngFile;
    if (options.format == SvgExportFormat.webp) {
      file = await FfmpegService().encodeStillWebp(
        inputPng: pngFile.path,
        outputPath: '${dir.path}/svg_editado_$stamp.webp',
      );
    }
    await _output.saveToGallery(file, fileName: fileName);
    if (!mounted) return;
    await showSavedDialog(
      context,
      tr('Imagem salva na galeria.', 'Image saved to the gallery.'),
    );
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      final xml = await _buildEditedSvg();
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/svg_editado_${DateTime.now().millisecondsSinceEpoch}.svg',
      );
      await file.writeAsString(xml);
      await _output.share(
        file,
        mimeType: 'image/svg+xml',
        text: tr(
          'SVG editado com o app GitBat',
          'SVG edited with the GitBat app',
        ),
      );
    } on SvgEditException catch (e) {
      if (!mounted) return;
      _message(e.message);
    } catch (_) {
      if (!mounted) return;
      _message(
        tr('Não foi possível gerar o SVG.', 'Could not create the SVG.'),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}
