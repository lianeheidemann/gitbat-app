import 'dart:ui' show Color;

import 'canvas_window.dart';
import 'collage_sticker.dart';
import 'collage_text.dart';
import 'color_adjustments.dart';
import 'crop_rect.dart';
import 'drawing_layer.dart';
import 'default_colors.dart';
import 'image_frame.dart';
import 'output_transform.dart';
import 'photo_placement.dart';
import '../../app/language_controller.dart';
import '../../app/translations.dart';

/// Estilo da borda (moldura procedural) desenhada ao redor do GIF/foto. Cada
/// estilo é só um atalho para um par de valores — espessura da borda e
/// arredondamento dos cantos — que o usuário ainda pode ajustar livremente
/// nos dois sliders da aba "Borda". O tamanho e a proporção do GIF são
/// definidos na aba "Ajustar", nunca aqui.
enum FrameStyle {
  none('Sem borda', defaultThickness: 0, defaultCornerRatio: 0),
  thin('Borda fina', defaultThickness: 4, defaultCornerRatio: 0.06),
  medium('Borda média', defaultThickness: 10, defaultCornerRatio: 0.12),
  thick('Borda grossa', defaultThickness: 18, defaultCornerRatio: 0.20);

  const FrameStyle(
    this.labelPt, {
    required this.defaultThickness,
    required this.defaultCornerRatio,
  });

  final String labelPt;
  String get label => trKey(labelPt);

  /// Espessura sugerida (px numa largura de referência de 480px).
  final double defaultThickness;

  /// Arredondamento sugerido, como razão do menor lado do canvas — ver
  /// [FrameSettings.cornerRatio].
  final double defaultCornerRatio;
}

/// Como o vídeo se encaixa dentro da área de conteúdo da moldura quando a
/// proporção da área é diferente da proporção do recorte feito em "Ajustar".
enum ContentFitMode {
  auto('Ajuste automático', 'Melhor enquadramento para o vídeo'),
  fill('Preencher', 'Preenche toda a moldura (pode cortar)'),
  fit('Encaixar', 'Mostra o vídeo inteiro com barras'),
  expand('Expandir sem cortar', 'Preenche com fundo estendido');

  const ContentFitMode(this.labelPt, this.subtitlePt);

  final String labelPt;
  String get label => trKey(labelPt);
  final String subtitlePt;
  String get subtitle => trKey(subtitlePt);
}

/// Em que resolução o canvas de uma moldura de imagem é gerado — só se
/// aplica quando [FrameSettings.imageFrame] está definido. O vídeo em si
/// continua sendo convertido pelas configurações de "Ajustar"
/// (fps/cores/velocidade/[ConversionSettings.targetWidth]) nos dois casos;
/// só o tamanho do canvas/arte da moldura muda.
enum ImageFrameResolutionMode {
  matchAjustar(
    'Igual à escolhida em Ajustar',
    'Resolução do vídeo define o tamanho da moldura',
  ),
  nativeMax(
    'Resolução máxima da imagem',
    'Usa a resolução original da arte, no maior tamanho possível',
  );

  const ImageFrameResolutionMode(this.labelPt, this.subtitlePt);

  final String labelPt;
  String get label => trKey(labelPt);
  final String subtitlePt;
  String get subtitle => trKey(subtitlePt);
}

/// Resolve [ContentFitMode.auto] para [ContentFitMode.fill] ou
/// [ContentFitMode.fit] conforme a proporção do conteúdo estiver perto o
/// suficiente da proporção da área — compartilhado entre a exportação
/// (`ffmpeg_service.dart`) e a prévia ao vivo de moldura de imagem
/// (`editor_page.dart`), para as duas nunca divergirem.
ContentFitMode resolveContentFit(
  ContentFitMode mode,
  double contentAspect,
  double areaAspect,
) {
  if (mode != ContentFitMode.auto) return mode;
  final ratio = contentAspect / areaAspect;
  return (ratio >= 0.8 && ratio <= 1.25)
      ? ContentFitMode.fill
      : ContentFitMode.fit;
}

/// Configurações da moldura: estilo, cor, espessura, arredondamento dos
/// cantos, ajuste do conteúdo e transparência do fundo fora da moldura.
///
/// Espessura e raio de canto são guardados/calculados como proporção do
/// canvas de saída (ver [thicknessFor]/[cornerRadiusFor]), nunca como
/// pixels fixos — assim a moldura fica nítida e proporcional em qualquer
/// resolução escolhida em "Resolução", sem esticar nem pixelizar.
class FrameSettings {
  const FrameSettings({
    this.style = FrameStyle.none,
    this.color = defaultFrameColor,
    this.thicknessAtReference = 0,
    this.cornerRatio = 0,
    this.contentFit = ContentFitMode.auto,
    this.transparentBackground = true,
    this.backgroundColor = defaultBackgroundColor,
    this.imageFrame,
    this.frameResolutionMode = ImageFrameResolutionMode.matchAjustar,
    this.contentZoom = defaultContentZoom,
    this.adjustments = ColorAdjustments.neutral,
    this.crop,
    this.canvasWindow,
    this.texts = const [],
    this.stickers = const [],
    this.outputTransform = OutputTransform.identity,
    this.frameQuarterTurns = 0,
    this.expandBackgroundColor = const Color(0xFF000000),
    this.placement = PhotoPlacement.identity,
    this.drawing = DrawingLayer.empty,
  });

  final FrameStyle style;
  final Color color;

  /// Espessura em pixels numa largura de referência ([referenceWidth]).
  /// No mínimo (0) a moldura vira só o arredondamento dos cantos.
  final double thicknessAtReference;

  /// Arredondamento dos cantos como razão do menor lado do canvas — por ser
  /// proporcional (não pixels fixos), o arredondamento continua parecendo o
  /// mesmo em qualquer resolução de saída. `0` é canto reto;
  /// [maxCornerRatio] é a forma completamente arredondada.
  final double cornerRatio;

  final ContentFitMode contentFit;

  /// Ligado (padrão), a área fora da moldura sai transparente no GIF.
  /// Desligado, ela usa [backgroundColor] — ver `paintFrame` e
  /// `FfmpegService`.
  final bool transparentBackground;

  /// Cor usada na área externa à moldura quando [transparentBackground] está
  /// desligado. O preto preserva o comportamento anterior como padrão.
  final Color backgroundColor;

  /// Quando não-nula, substitui totalmente a moldura procedural (style/
  /// color/thickness/cornerRatio ficam ignorados) por uma arte de imagem — a
  /// arte já embute cor, espessura e cantos. [transparentBackground]
  /// continua valendo: é ele que decide se a área fora da arte sai
  /// transparente ou com [backgroundColor].
  final ImageFrameAsset? imageFrame;

  /// Em que resolução o canvas de [imageFrame] é gerado. Só tem efeito com
  /// [imageFrame] definido — ver [ImageFrameResolutionMode].
  final ImageFrameResolutionMode frameResolutionMode;

  /// Escala do vídeo principal sobre o fundo estendido, de
  /// [minContentZoom] a [maxContentZoom]. Só é efetiva quando há uma moldura
  /// de imagem e [contentFit] é [ContentFitMode.expand]; nos demais modos, a
  /// prévia e a exportação usam [defaultContentZoom].
  final double contentZoom;

  /// Ajustes de cor da foto — brilho, contraste, saturação e companhia.
  /// Valem só para a foto: a arte da moldura, o fundo e a cor da borda são
  /// desenhados fora do filtro (ver `photo_frame_compositor.dart`).
  ///
  /// Só a tela de moldura de foto usa este campo; na edição de GIF o mesmo
  /// ajuste mora em `ConversionSettings`, porque lá quem aplica é o FFmpeg e
  /// não o Canvas.
  final ColorAdjustments adjustments;

  /// Janela de recorte da foto, escolhida na aba "Recorte" (arrastando as
  /// alças ou digitando largura/altura) — `null` mantém a foto inteira, na
  /// proporção nativa (opção "Original"). Em pixels de exibição da foto,
  /// mesmo espaço que `CropOverlay`/`CroppedView` usam. Com moldura de
  /// imagem ativa, só afeta como a foto se encaixa na área de conteúdo da
  /// arte ([ContentFitMode]); sem moldura de imagem, é a própria janela do
  /// canvas final — em `PhotoFramePage` e em `photo_frame_compositor.dart`.
  final CropRect? crop;

  /// Janela em volta da foto já recortada, da aba "Tamanho" de "Editar
  /// imagem" — `null` mantém o resultado do tamanho dela. A borda, o fundo,
  /// os stickers e os textos valem para a janela inteira. Sem efeito com
  /// moldura de imagem, que tem canvas próprio; o vídeo não oferece a aba e
  /// nunca preenche.
  final CanvasWindow? canvasWindow;

  /// Caixas de texto sobrepostas à foto/moldura já composta — mesmo modelo e
  /// mesma interação de arrastar/pinçar/girar da aba "Texto" de `CollagePage`
  /// (ver `CollageTextItem`), com o centro normalizado ao canvas final
  /// (incluindo moldura e fundo), não só à foto.
  final List<CollageTextItem> texts;

  /// Stickers sobrepostos (aba "Stickers"), mesmo modelo e mesma
  /// interação da Montagem, com o centro normalizado ao canvas final — ver
  /// [texts]. Desenhados por baixo dos textos.
  final List<CollageSticker> stickers;

  /// Giro e espelhamento da aba "Girar" — ver [OutputTransform].
  ///
  /// Sem moldura de imagem, vale para o resultado já composto (a borda
  /// procedural acompanha a foto/vídeo de qualquer jeito). Com moldura de
  /// imagem, vale só para o conteúdo dentro da janela da arte: a moldura
  /// fica parada na orientação dela ([frameQuarterTurns]) e a foto/vídeo
  /// gira lá dentro — ver [contentTransform] e [finalTransform].
  ///
  /// Mora aqui, e não num campo só da tela de foto, porque as duas telas
  /// que oferecem a aba guardam seu desfazer/refazer em cima do objeto que
  /// as contém: a de foto empilha [FrameSettings], e a de vídeo empilha
  /// `ConversionSettings`, que carrega este. Um campo só também impede que
  /// as duas divirjam — `ConversionSettings.outputTransform` é só um atalho
  /// para este.
  ///
  /// Apesar do nome da classe, não é uma propriedade da moldura. [crop],
  /// [adjustments] e [texts] já moram aqui pelo mesmo motivo.
  final OutputTransform outputTransform;

  /// Quartos de volta (horário, 0 a 3) da moldura de imagem **junto com o
  /// conteúdo** — o botão "90°" da aba "Moldura". Gira o resultado inteiro
  /// (arte, foto/vídeo e textos), como se o celular do mockup fosse
  /// deitado. Sem moldura de imagem não tem efeito: aí quem gira o
  /// resultado é [outputTransform].
  final int frameQuarterTurns;

  /// Cor do fundo dentro da janela da moldura de imagem em "Expandir sem
  /// cortar" — o que aparece em volta do conteúdo quando ele não cobre a
  /// janela (principalmente com o zoom abaixo de 100%). Preto por padrão,
  /// que era a única opção antes. Só vale com moldura de imagem e
  /// [ContentFitMode.expand]; as barras de "Ajuste automático"/"Encaixar"
  /// continuam pretas.
  final Color expandBackgroundColor;

  /// Posição livre da foto dentro da janela dela (arrastar, pinçar e girar
  /// na prévia de "Editar imagem") — ver [PhotoPlacement]. Vale só para a
  /// foto: moldura, fundo e textos ficam onde estão.
  final PhotoPlacement placement;

  /// O desenho da aba "Pincel" de "Editar imagem", preso à foto: os traços
  /// são normalizados a ela inteira (antes do recorte), então acompanham o
  /// recorte, a posição, o giro, a moldura e o ajuste de cor — ver
  /// `drawing_painting.dart`. O vídeo não oferece a aba e nunca preenche.
  final DrawingLayer drawing;

  /// O que girar/espelhar só o conteúdo, antes de encaixá-lo na janela da
  /// moldura de imagem: [outputTransform] quando há uma, nada quando não há.
  OutputTransform get contentTransform =>
      hasImageFrame ? outputTransform : OutputTransform.identity;

  /// O que girar/espelhar o resultado já composto, no fim: só o giro da
  /// moldura ([frameQuarterTurns]) quando há moldura de imagem, ou o
  /// [outputTransform] inteiro quando não há.
  OutputTransform get finalTransform => hasImageFrame
      ? OutputTransform(quarterTurns: frameQuarterTurns)
      : outputTransform;

  /// Zoom que realmente deve ser aplicado pela prévia e pela exportação.
  /// Manter o valor escolhido em [contentZoom] permite recuperá-lo quando o
  /// usuário volta para "Expandir sem cortar", sem deixar que ele afete os
  /// outros modos de ajuste.
  double get effectiveContentZoom =>
      hasImageFrame && contentFit == ContentFitMode.expand
      ? contentZoom.clamp(minContentZoom, maxContentZoom).toDouble()
      : defaultContentZoom;

  bool get hasImageFrame => imageFrame != null;

  /// Somente molduras de imagem têm canvas próprio. Molduras procedurais
  /// respeitam sempre o formato de janela escolhido pelo usuário.
  bool get hasFixedAspect => imageFrame != null;

  double? get fixedAspectRatio => imageFrame?.nativeAspectRatio;

  /// O estilo procedural que a aba "Borda" marca. Com uma moldura de imagem
  /// ativa é sempre "Sem borda": as duas famílias são mutuamente
  /// exclusivas, então escolher uma deixa a outra visivelmente desativada.
  FrameStyle get activeStyle => imageFrame == null ? style : FrameStyle.none;

  /// Resumo da aba "Moldura": o nome da arte, com o giro dela quando houver.
  String get imageFrameLabel {
    final asset = imageFrame;
    if (asset == null) return tr('Sem moldura', 'No frame');
    final turns = frameQuarterTurns;
    return turns == 0 ? asset.label : '${asset.label} · ${turns * 90}°';
  }

  /// Largura de referência (px) usada para normalizar [thicknessAtReference].
  static const referenceWidth = 480.0;

  /// Arredondamento máximo: metade do menor lado, ou seja, a forma
  /// completamente arredondada (um círculo, num canvas quadrado).
  static const maxCornerRatio = 0.5;

  /// Limites do zoom disponível exclusivamente em "Expandir sem cortar".
  /// A escala neutra (100%) fica separada do mínimo porque o controle agora
  /// também permite afastar o vídeo e revelar mais do fundo estendido.
  static const minContentZoom = 0.1;
  static const defaultContentZoom = 1.0;
  static const maxContentZoom = 3.0;

  /// Nenhuma moldura: mesmo comportamento do app antes desta funcionalidade.
  factory FrameSettings.none() => const FrameSettings();

  /// Espessura em pixels para um canvas de largura [canvasWidth], mantendo a
  /// proporção visual da moldura em qualquer resolução de saída.
  double thicknessFor(double canvasWidth) {
    if (canvasWidth <= 0) return thicknessAtReference;
    return thicknessAtReference * (canvasWidth / referenceWidth);
  }

  /// Raio de canto em pixels para um canvas cujo menor lado mede
  /// [shorterSide].
  double cornerRadiusFor(double shorterSide) {
    if (shorterSide <= 0) return 0;
    return shorterSide * cornerRatio.clamp(0.0, maxCornerRatio);
  }

  /// Cria uma cópia substituindo apenas os campos informados.
  /// [clearImageFrame] remove a moldura de imagem mesmo que [imageFrame]
  /// não seja passado.
  FrameSettings copyWith({
    FrameStyle? style,
    Color? color,
    double? thicknessAtReference,
    double? cornerRatio,
    ContentFitMode? contentFit,
    bool? transparentBackground,
    Color? backgroundColor,
    ImageFrameAsset? imageFrame,
    bool clearImageFrame = false,
    ImageFrameResolutionMode? frameResolutionMode,
    double? contentZoom,
    ColorAdjustments? adjustments,
    CropRect? crop,
    bool clearCrop = false,
    CanvasWindow? canvasWindow,
    bool clearCanvasWindow = false,
    List<CollageTextItem>? texts,
    List<CollageSticker>? stickers,
    OutputTransform? outputTransform,
    int? frameQuarterTurns,
    Color? expandBackgroundColor,
    PhotoPlacement? placement,
    DrawingLayer? drawing,
  }) {
    return FrameSettings(
      style: style ?? this.style,
      color: color ?? this.color,
      thicknessAtReference: thicknessAtReference ?? this.thicknessAtReference,
      cornerRatio: cornerRatio ?? this.cornerRatio,
      contentFit: contentFit ?? this.contentFit,
      transparentBackground:
          transparentBackground ?? this.transparentBackground,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      imageFrame: clearImageFrame ? null : (imageFrame ?? this.imageFrame),
      frameResolutionMode: frameResolutionMode ?? this.frameResolutionMode,
      contentZoom: contentZoom ?? this.contentZoom,
      adjustments: adjustments ?? this.adjustments,
      crop: clearCrop ? null : (crop ?? this.crop),
      canvasWindow: clearCanvasWindow
          ? null
          : (canvasWindow ?? this.canvasWindow),
      texts: texts ?? this.texts,
      stickers: stickers ?? this.stickers,
      outputTransform: outputTransform ?? this.outputTransform,
      frameQuarterTurns: (frameQuarterTurns ?? this.frameQuarterTurns) % 4,
      expandBackgroundColor:
          expandBackgroundColor ?? this.expandBackgroundColor,
      placement: placement ?? this.placement,
      drawing: drawing ?? this.drawing,
    );
  }
}
