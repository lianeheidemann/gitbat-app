import 'dart:ui' show Color, ColorFilter;

import '../../../core/models/collage_sticker.dart';
import '../../../core/models/collage_text.dart';
import '../../../core/models/color_adjustments.dart';
import '../../../core/models/crop_rect.dart';
import '../../../core/models/drawing_layer.dart';
import '../../../core/models/default_colors.dart';
import '../../../core/models/frame_settings.dart';
import '../../../core/models/photo_placement.dart';
import '../../../app/translations.dart';

/// Filtro de cor aplicado ao SVG inteiro — via `ColorFiltered` na prévia e
/// via `<feColorMatrix>` (nativo do SVG, sem rasterizar) na exportação.
enum SvgFilterType {
  none('Nenhum'),
  grayscale('Preto e branco'),
  invert('Inverter');

  const SvgFilterType(this.labelPt);

  final String labelPt;
  String get label => trKey(labelPt);
}

/// Configurações da tela "Editar SVG": tudo imutável, num objeto só, para o
/// mesmo padrão de desfazer/refazer de `FrameSettings` (pilhas do próprio
/// objeto, ver `SvgEditPage._updateSettings`/`_pushUndoCheckpoint`).
///
/// Não existe um campo separado de "tamanho do canvas": digitar uma
/// largura/altura na aba "Recorte" edita o mesmo [crop], recentralizando —
/// exatamente como o recorte de vídeo já funciona em `EditorPage`. Esticar a
/// arte não é uma opção; encolher/ampliar a janela é.
class SvgEditSettings {
  const SvgEditSettings({
    this.crop,
    this.rotationQuarterTurns = 0,
    this.flipHorizontal = false,
    this.flipVertical = false,
    this.transparentBackground = true,
    this.backgroundColor = defaultBackgroundColor,
    this.filterType = SvgFilterType.none,
    this.adjustments = ColorAdjustments.neutral,
    this.opacity = 1.0,
    this.texts = const [],
    this.stickers = const [],
    this.border = const FrameSettings(),
    this.placement = PhotoPlacement.identity,
    this.drawing = DrawingLayer.empty,
  });

  /// `null` = o SVG inteiro, no tamanho nativo (`SvgInfo.width`/`height`).
  /// Em espaço de exibição — o mesmo que `CropOverlay`/`CroppedView` usam,
  /// não o `viewBox` nativo do XML (a conversão entre os dois espaços é
  /// feita só na exportação, em `svg_xml_editor.dart`).
  final CropRect? crop;

  /// 0 a 3, cada unidade = 90° no sentido horário.
  final int rotationQuarterTurns;

  final bool flipHorizontal;
  final bool flipVertical;

  /// Ligado (padrão), a área fora da arte sai transparente no SVG salvo.
  /// Desligado, ela usa [backgroundColor] — mesma semântica de
  /// `FrameSettings.transparentBackground`.
  final bool transparentBackground;
  final Color backgroundColor;

  final SvgFilterType filterType;

  /// Ajuste fino (brilho, exposição, contraste, realces, sombras, saturação,
  /// matiz, temperatura) — a mesma aba "Cor" de `EditorPage`/`PhotoFramePage`/
  /// `CollagePage`, para os "mais opções de filtro" que só os três presets de
  /// [filterType] não cobrem. Composto por cima do filtro (ver
  /// [previewColorFilter]/`svg_xml_editor.dart`'s `applyColorAdjustmentsSvg`),
  /// não em vez dele: os dois podem estar ativos ao mesmo tempo.
  final ColorAdjustments adjustments;

  /// 0 a 1.
  final double opacity;

  /// Caixas de texto da aba "Texto" — o mesmo modelo e a mesma interação de
  /// "Editar imagem"/"Editar vídeo" (`TextOverlayStack`/`TextOverlayPanel`),
  /// com o centro normalizado ao resultado final (já recortado e girado).
  /// Saem no SVG como `<text>` de verdade, por cima de tudo e fora do filtro
  /// e da opacidade (ver `svg_xml_editor.dart`'s `applyTextsSvg`).
  final List<CollageTextItem> texts;

  /// Stickers sobrepostos (aba "Stickers"), com o centro normalizado ao
  /// resultado final, como [texts]. Desenhados por baixo dos textos.
  final List<CollageSticker> stickers;

  /// Borda em volta do resultado (aba "Borda") — o mesmo modelo das outras
  /// telas; aqui só `style`, `color`, `thicknessAtReference` e
  /// `cornerRatio` importam. Sai vetorial no arquivo (ver
  /// `applyBorderSvg`).
  final FrameSettings border;

  /// Posição livre do desenho (arrastar, pinçar, girar e as alças na
  /// prévia), como em "Editar imagem" — ver [PhotoPlacement]. No arquivo
  /// vira um `transform` no grupo do conteúdo (ver `applyPlacementSvg`).
  final PhotoPlacement placement;

  /// Desenho da aba "Pincel", preso à arte: os traços são normalizados ao
  /// SVG inteiro (antes do recorte) e saem como `<path>` dentro do grupo de
  /// conteúdo, então recorte, giro, espelho, filtro, opacidade, posição e
  /// borda o alcançam como alcançam o desenho original (ver
  /// `svg_xml_editor.dart`'s `applyDrawingSvg`). Sem transparência: só
  /// pincel e borracha de traços.
  final DrawingLayer drawing;

  /// Filtro equivalente ao [filterType] para a prévia (widget), com os
  /// mesmos coeficientes usados na exportação (`svg_xml_editor.dart`'s
  /// `applyFilterSvg`) — preto e branco reaproveita
  /// `buildAdjustmentColorFilter` (saturação -1, os mesmos pesos de
  /// luminância que o `<feColorMatrix type="saturate">` do SVG usa);
  /// inverter é a matriz clássica de inversão, sem equivalente em
  /// `ColorAdjustments`.
  ColorFilter? get previewColorFilter => switch (filterType) {
    SvgFilterType.none => null,
    SvgFilterType.grayscale => buildAdjustmentColorFilter(
      brightness: 0,
      contrast: 0,
      saturation: -1,
    ),
    SvgFilterType.invert => const ColorFilter.matrix([
      -1, 0, 0, 0, 255, //
      0, -1, 0, 0, 255, //
      0, 0, -1, 0, 255, //
      0, 0, 0, 1, 0, //
    ]),
  };

  /// Filtros de cor do conteúdo, na ordem em que são aplicados: ajuste fino
  /// (aba "Cor") primeiro, preset ([filterType]) por cima — a mesma ordem de
  /// `applyFilterSvg`. Usado pela prévia e pela exportação em PNG/WebP
  /// (`svg_raster_export.dart`), para as duas nunca divergirem.
  List<ColorFilter> get contentColorFilters => [
    if (adjustments.hasAdjustments) adjustments.filter,
    ?previewColorFilter,
  ];

  /// Cria uma cópia substituindo apenas os campos informados.
  /// [clearCrop] remove o recorte mesmo que [crop] não seja passado.
  SvgEditSettings copyWith({
    CropRect? crop,
    bool clearCrop = false,
    int? rotationQuarterTurns,
    bool? flipHorizontal,
    bool? flipVertical,
    bool? transparentBackground,
    Color? backgroundColor,
    SvgFilterType? filterType,
    ColorAdjustments? adjustments,
    double? opacity,
    List<CollageTextItem>? texts,
    List<CollageSticker>? stickers,
    FrameSettings? border,
    PhotoPlacement? placement,
    DrawingLayer? drawing,
  }) {
    return SvgEditSettings(
      crop: clearCrop ? null : (crop ?? this.crop),
      rotationQuarterTurns: rotationQuarterTurns ?? this.rotationQuarterTurns,
      flipHorizontal: flipHorizontal ?? this.flipHorizontal,
      flipVertical: flipVertical ?? this.flipVertical,
      transparentBackground:
          transparentBackground ?? this.transparentBackground,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      filterType: filterType ?? this.filterType,
      adjustments: adjustments ?? this.adjustments,
      opacity: opacity ?? this.opacity,
      texts: texts ?? this.texts,
      stickers: stickers ?? this.stickers,
      border: border ?? this.border,
      placement: placement ?? this.placement,
      drawing: drawing ?? this.drawing,
    );
  }
}
