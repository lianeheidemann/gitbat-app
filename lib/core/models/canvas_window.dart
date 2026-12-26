import 'dart:math' as math;
import 'dart:ui' show Rect;

/// Janela em volta da imagem (aba "Tamanho" de "Editar imagem"): aumenta a
/// largura e/ou a altura do resultado sem cortar nem redimensionar a imagem,
/// que fica inteira no centro. A sobra é fundo.
///
/// Guarda só proporção e escalas, nunca pixels: assim a janela continua
/// valendo quando o recorte muda depois. "Imagem" aqui é a já recortada, e
/// as medidas dela entram em cada conta como [width]/[height].
class CanvasWindow {
  /// Lados independentes: cada um é um múltiplo (a partir de 1) do lado
  /// correspondente da imagem.
  const CanvasWindow.free({this.widthScale = 1, this.heightScale = 1})
    : ratio = null;

  /// Proporção (largura/altura) fixa: [scale] multiplica a menor janela
  /// dessa proporção em que a imagem cabe inteira.
  const CanvasWindow.ratio(double this.ratio, {double scale = 1})
    : widthScale = scale,
      heightScale = scale;

  final double? ratio;
  final double widthScale;
  final double heightScale;

  /// Fim da barra: três vezes o tamanho da imagem.
  static const maxScale = 3.0;

  /// Maior lado do resultado, em pixels — acima disso muitos celulares não
  /// conseguem gerar a imagem. Uma imagem que já é maior não é reduzida.
  static const maxSide = 8192;

  static double _limit(int width, int height) =>
      math.max(maxSide, math.max(width, height)).toDouble();

  /// Lados pedidos, antes do limite de [maxSide].
  (double, double) _requested(int width, int height) {
    final ratio = this.ratio;
    if (ratio == null) return (width * widthScale, height * heightScale);
    return width / height < ratio
        ? (height * ratio * widthScale, height * heightScale)
        : (width * widthScale, width / ratio * heightScale);
  }

  /// Redução do resultado inteiro para caber no limite; 1 quando já cabe.
  double _reduction(int width, int height) {
    final (w, h) = _requested(width, height);
    return math.min(1, _limit(width, height) / math.max(w, h));
  }

  /// Tamanho do resultado, em pixels.
  (int, int) outputSize(int width, int height) {
    final (w, h) = _requested(width, height);
    final k = _reduction(width, height);
    return (math.max(1, (w * k).round()), math.max(1, (h * k).round()));
  }

  /// Onde a imagem fica dentro de [outputSize]: centralizada, e em pixels
  /// inteiros para não perder nitidez.
  Rect contentRect(int width, int height) {
    final (outWidth, outHeight) = outputSize(width, height);
    final k = _reduction(width, height);
    final w = math.min(width * k, outWidth.toDouble());
    final h = math.min(height * k, outHeight.toDouble());
    return Rect.fromLTWH(
      ((outWidth - w) / 2).floorToDouble(),
      ((outHeight - h) / 2).floorToDouble(),
      w,
      h,
    );
  }

  /// Quanto [axis] da janela mede em relação à imagem (1 = igual). Em
  /// [CanvasAxis.both], o lado que menos sobra.
  double scaleOf(CanvasAxis axis, int width, int height) {
    final (w, h) = _requested(width, height);
    return switch (axis) {
      CanvasAxis.width => w / width,
      CanvasAxis.height => h / height,
      CanvasAxis.both => math.min(w / width, h / height),
    };
  }

  /// Maior escala de [axis] dentro de [maxScale] e do limite de pixels.
  double maxScaleOf(CanvasAxis axis, int width, int height) {
    final limit = _limit(width, height);
    final (w, h) = _requested(width, height);
    final fits = switch (axis) {
      CanvasAxis.width => limit / width,
      CanvasAxis.height => limit / height,
      CanvasAxis.both => scaleOf(axis, width, height) * limit / math.max(w, h),
    };
    return fits.clamp(1.0, maxScale);
  }

  /// Muda só [axis]. Um lado sozinho solta a proporção; os dois juntos
  /// mantêm o formato atual da janela.
  CanvasWindow withScale(CanvasAxis axis, double scale, int width, int height) {
    final next = math.max(1.0, scale);
    final current = unlocked(width, height);
    switch (axis) {
      case CanvasAxis.width:
        return CanvasWindow.free(
          widthScale: next,
          heightScale: current.heightScale,
        );
      case CanvasAxis.height:
        return CanvasWindow.free(
          widthScale: current.widthScale,
          heightScale: next,
        );
      case CanvasAxis.both:
        final ratio = this.ratio;
        if (ratio != null) return CanvasWindow.ratio(ratio, scale: next);
        final factor = next / math.min(widthScale, heightScale);
        return CanvasWindow.free(
          widthScale: widthScale * factor,
          heightScale: heightScale * factor,
        );
    }
  }

  /// A mesma janela com os lados independentes ("Personalizado").
  CanvasWindow unlocked(int width, int height) => CanvasWindow.free(
    widthScale: scaleOf(CanvasAxis.width, width, height),
    heightScale: scaleOf(CanvasAxis.height, width, height),
  );

  /// Menor e maior valor aceitos no campo de pixels de [axis] (largura ou
  /// altura). Com proporção fixa, os dois lados precisam caber.
  (int, int) pixelRange(CanvasAxis axis, int width, int height) {
    assert(axis != CanvasAxis.both);
    final isWidth = axis == CanvasAxis.width;
    final limit = _limit(width, height);
    final ratio = this.ratio;
    if (ratio == null) return (isWidth ? width : height, limit.floor());
    final (w, h) = CanvasWindow.ratio(ratio)._requested(width, height);
    final side = isWidth ? w : h;
    final min = side.round();
    return (min, math.max(min, (side * limit / math.max(w, h)).floor()));
  }

  /// A janela com [axis] medindo [pixels] (já dentro de [pixelRange]). Com
  /// proporção fixa, o outro lado acompanha.
  CanvasWindow withPixels(CanvasAxis axis, int pixels, int width, int height) {
    assert(axis != CanvasAxis.both);
    final isWidth = axis == CanvasAxis.width;
    final ratio = this.ratio;
    if (ratio == null) {
      return withScale(
        axis,
        pixels / (isWidth ? width : height),
        width,
        height,
      );
    }
    final (w, h) = CanvasWindow.ratio(ratio)._requested(width, height);
    return CanvasWindow.ratio(
      ratio,
      scale: math.max(1.0, pixels / (isWidth ? w : h)),
    );
  }

  /// A mesma janela para a imagem deitada (giro de 90°).
  CanvasWindow get transposed {
    final ratio = this.ratio;
    return ratio == null
        ? CanvasWindow.free(widthScale: heightScale, heightScale: widthScale)
        : CanvasWindow.ratio(1 / ratio, scale: widthScale);
  }

  @override
  bool operator ==(Object other) =>
      other is CanvasWindow &&
      other.ratio == ratio &&
      other.widthScale == widthScale &&
      other.heightScale == heightScale;

  @override
  int get hashCode => Object.hash(ratio, widthScale, heightScale);
}

/// O que a barra da aba "Tamanho" ajusta.
enum CanvasAxis { width, height, both }
