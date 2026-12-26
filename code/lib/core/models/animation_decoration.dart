import 'dart:math' as math;
import 'dart:ui' show Color, Offset, Rect, Size;

import 'default_colors.dart';
import 'frame_settings.dart';

/// Fundo, margem e borda acrescentados a um GIF/WebP transparente em
/// "Converter formato" — a seção "Fundo e borda". A prévia
/// (`decoration_preview.dart`) e a exportação
/// (`animation_decoration_painter.dart`) leem a mesma geometria daqui.
///
/// O padrão ([AnimationDecoration.new] sem argumentos) é neutro: fundo
/// transparente, sem margem e sem borda — a conversão fica igual à de antes.
class AnimationDecoration {
  const AnimationDecoration({
    this.transparentBackground = true,
    this.backgroundColor = defaultBackgroundColor,
    this.marginRatio = 0,
    this.border = const FrameSettings(),
  });

  /// Ligado, o que era transparente continua transparente (GIF/WebP). No
  /// MP4, que não tem alfa, vale sempre [backgroundColor] (ver [forOutput]).
  final bool transparentBackground;
  final Color backgroundColor;

  /// Margem de cada lado, como fração do menor lado da animação — de 0 a
  /// [maxMarginRatio]. É pintada com o fundo (ou fica transparente).
  final double marginRatio;

  /// Borda em volta do resultado — o mesmo modelo da aba "Borda" das outras
  /// telas; aqui só `style`, `color`, `thicknessAtReference` e `cornerRatio`
  /// importam. Desenhada para dentro, por cima da margem.
  final FrameSettings border;

  static const maxMarginRatio = 0.30;

  bool get hasMargin => marginRatio > 0;
  bool get hasBorder => border.style != FrameStyle.none;

  /// Nada a acrescentar: a conversão segue como antes.
  bool get isNeutral => transparentBackground && !hasMargin && !hasBorder;

  /// Precisa pintar os quadros antes de converter? Com margem, com borda, ou
  /// com uma cor de fundo numa saída que aceita transparência (GIF/WebP). No
  /// MP4 uma cor sozinha não precisa: a conversão já achata o alfa sobre a
  /// cor de fundo que receber.
  bool needsComposition({required bool outputSupportsAlpha}) =>
      hasMargin || hasBorder || (!transparentBackground && outputSupportsAlpha);

  /// Como sai num formato com ou sem transparência: sem ela (MP4),
  /// "Transparente" vira a cor escolhida.
  AnimationDecoration forOutput({required bool supportsAlpha}) =>
      supportsAlpha || !transparentBackground
      ? this
      : copyWith(transparentBackground: false);

  /// Margem em pixels para uma animação de [contentWidth]×[contentHeight].
  int marginPixels(int contentWidth, int contentHeight) =>
      (math.min(contentWidth, contentHeight) * marginRatio).round();

  /// Tamanho do quadro final: a animação mais a margem dos dois lados,
  /// arredondado para número par (exigência do H.264 e do redimensionamento
  /// do FFmpeg).
  (int, int) canvasSize(int contentWidth, int contentHeight) {
    final margin = marginPixels(contentWidth, contentHeight);
    int even(int v) => math.max(2, v + (v.isOdd ? 1 : 0));
    return (even(contentWidth + margin * 2), even(contentHeight + margin * 2));
  }

  /// Onde a animação fica dentro de um quadro de [canvas]: centralizada,
  /// com a margem em volta, na proporção [contentAspect] (largura/altura).
  /// Vale para qualquer escala — a prévia na tela e o arquivo usam a mesma
  /// conta.
  Rect contentRect(Size canvas, double contentAspect) {
    // Com s = menor lado da animação, ela mede (wu·s)×(hu·s) e o quadro
    // (wu + 2r)·s × (hu + 2r)·s. O `min` absorve o arredondamento para par
    // de [canvasSize].
    final aspect = contentAspect > 0 ? contentAspect : 1.0;
    final wu = aspect >= 1 ? aspect : 1.0;
    final hu = aspect >= 1 ? 1.0 : 1 / aspect;
    final r = marginRatio;
    final s = math.min(
      canvas.width / (wu + 2 * r),
      canvas.height / (hu + 2 * r),
    );
    return Rect.fromCenter(
      center: Offset(canvas.width / 2, canvas.height / 2),
      width: wu * s,
      height: hu * s,
    );
  }

  /// A borda pronta para `paintFrame`/`BorderedPreview`: os cantos de fora
  /// do arredondamento seguem o fundo (transparentes ou na cor escolhida).
  FrameSettings get borderForPainting => border.copyWith(
    transparentBackground: transparentBackground,
    backgroundColor: backgroundColor,
  );

  AnimationDecoration copyWith({
    bool? transparentBackground,
    Color? backgroundColor,
    double? marginRatio,
    FrameSettings? border,
  }) => AnimationDecoration(
    transparentBackground: transparentBackground ?? this.transparentBackground,
    backgroundColor: backgroundColor ?? this.backgroundColor,
    marginRatio: (marginRatio ?? this.marginRatio).clamp(0.0, maxMarginRatio),
    border: border ?? this.border,
  );
}
