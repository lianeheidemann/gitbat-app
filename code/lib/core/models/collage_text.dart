import 'dart:ui' show Color;

import 'default_colors.dart';

/// Uma caixa de texto sobreposta à montagem — mesma forma de posicionamento/
/// escala/rotação/z-order de [CollageSticker] (ver `collage_sticker.dart`),
/// para as duas entrarem na mesma lista ordenada de sobreposições ao
/// desenhar.
class CollageTextItem {
  const CollageTextItem({
    required this.id,
    required this.text,
    this.color = defaultTextColor,
    this.backgroundColor,
    this.backgroundCornerRatio = defaultBackgroundCornerRatio,
    this.fontSizeRatio = defaultFontSizeRatio,
    this.bold = true,
    required this.centerX,
    required this.centerY,
    this.scale = 1.0,
    this.rotation = 0.0,
    required this.zIndex,
    this.fontFamily,
  });

  final String id;
  final String text;
  final Color color;

  /// Cor da caixa desenhada atrás do texto. `null` (padrão) é sem fundo
  /// nenhum — o texto fica direto sobre a montagem, como sempre foi.
  final Color? backgroundColor;

  /// Arredondamento dos cantos dessa caixa, como razão do menor lado dela
  /// (mesma unidade proporcional de `CollageCellSettings.cornerRatio`):
  /// `0` é canto reto e [maxBackgroundCornerRatio] é a cápsula completa.
  final double backgroundCornerRatio;

  bool get hasBackground => backgroundColor != null;

  /// Respiro entre o texto e a borda da caixa de fundo, proporcional ao
  /// tamanho da fonte — a mesma conta na prévia e na exportação, para as
  /// duas desenharem a mesma caixa.
  static (double horizontal, double vertical) backgroundPaddingFor(
    double fontSize,
  ) => (fontSize * 0.34, fontSize * 0.16);

  /// `null` = fonte padrão do tema (nenhum asset embutido para carregar).
  /// Um dos nomes de família registrados no bloco `fonts:` do `pubspec.yaml`
  /// (ver [bundledCollageFonts]) quando o usuário escolhe uma fonte
  /// embutida.
  final String? fontFamily;

  /// Tamanho da fonte como fração do menor lado do canvas — proporcional,
  /// nunca pixels fixos, mesmo princípio do resto do app.
  final double fontSizeRatio;

  final bool bold;

  /// Centro do texto, normalizado ao tamanho do canvas (`0..1`).
  final double centerX;
  final double centerY;

  /// Escala adicional sobre [fontSizeRatio], aplicada pelo gesto de pinça.
  final double scale;

  /// Rotação livre, em radianos.
  final double rotation;

  final int zIndex;

  /// Tamanho inicial do texto novo: 35% do menor lado do canvas — cinco
  /// vezes o 0.07 de antes, que saía pequeno demais para ler na prévia e
  /// obrigava a esticar a alça logo depois de escrever. Continua sendo só o
  /// ponto de partida: a pinça e a alça mexem em [scale] a partir daí.
  static const defaultFontSizeRatio = 0.35;
  static const minScale = 0.6;
  static const maxScale = 4.0;
  static const defaultBackgroundCornerRatio = 0.3;
  static const maxBackgroundCornerRatio = 0.5;

  /// Limites do controle "Tamanho da fonte" das abas de texto.
  static const minFontSizePoints = 1;
  static const maxFontSizePoints = 80;

  /// Tamanho da fonte em pontos do controle "Tamanho da fonte": 1 ponto =
  /// 1% do menor lado do canvas, já com a [scale] da alça/pinça — o texto
  /// novo (0,35 × 1) aparece como 35.
  int get fontSizePoints => (fontSizeRatio * scale * 100).round().clamp(
    minFontSizePoints,
    maxFontSizePoints,
  );

  /// Cópia com o tamanho de fonte [points] do controle "Tamanho da fonte".
  /// Zera a [scale] da alça/pinça em 1, para o controle e a alça partirem
  /// do mesmo tamanho daí em diante.
  CollageTextItem withFontSizePoints(int points) => copyWith(
    fontSizeRatio: points.clamp(minFontSizePoints, maxFontSizePoints) / 100,
    scale: 1.0,
  );

  /// Cópia com [id] próprio, um pouco deslocada para não nascer escondida
  /// em cima do original.
  CollageTextItem duplicated({required String id, required int zIndex}) =>
      copyWith(
        id: id,
        centerX: (centerX + 0.05).clamp(0.0, 1.0),
        centerY: (centerY + 0.05).clamp(0.0, 1.0),
        zIndex: zIndex,
      );

  CollageTextItem copyWith({
    String? id,
    String? text,
    Color? color,
    Color? backgroundColor,
    bool clearBackgroundColor = false,
    double? backgroundCornerRatio,
    double? fontSizeRatio,
    bool? bold,
    double? centerX,
    double? centerY,
    double? scale,
    double? rotation,
    int? zIndex,
    String? fontFamily,
    bool clearFontFamily = false,
  }) {
    return CollageTextItem(
      id: id ?? this.id,
      text: text ?? this.text,
      color: color ?? this.color,
      backgroundColor: clearBackgroundColor
          ? null
          : (backgroundColor ?? this.backgroundColor),
      backgroundCornerRatio:
          backgroundCornerRatio ?? this.backgroundCornerRatio,
      fontSizeRatio: fontSizeRatio ?? this.fontSizeRatio,
      bold: bold ?? this.bold,
      centerX: centerX ?? this.centerX,
      centerY: centerY ?? this.centerY,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      zIndex: zIndex ?? this.zIndex,
      fontFamily: clearFontFamily ? null : (fontFamily ?? this.fontFamily),
    );
  }
}

/// Operações puras de lista compartilhadas por qualquer tela com caixas de
/// texto sobrepostas (Montagem, e — via `text_overlay_editor.dart` — Editar
/// imagem/GIF), para não duplicar a mesma busca/substituição por `id` em
/// cada uma.
extension CollageTextListOps on List<CollageTextItem> {
  /// Próximo `zIndex` livre — um a mais que o maior já usado, para o item
  /// novo sempre nascer por cima de todos os outros.
  int get nextTextZIndex =>
      isEmpty ? 0 : map((t) => t.zIndex).reduce((a, b) => a > b ? a : b) + 1;

  /// Menor `zIndex` em uso menos um, para "enviar para trás" sempre deixar o
  /// item atrás de todos os outros.
  int get minTextZIndex =>
      isEmpty ? 0 : map((t) => t.zIndex).reduce((a, b) => a < b ? a : b) - 1;

  CollageTextItem? findText(String id) {
    for (final item in this) {
      if (item.id == id) return item;
    }
    return null;
  }

  List<CollageTextItem> replacingText(String id, CollageTextItem item) => [
    for (final t in this) t.id == id ? item : t,
  ];

  List<CollageTextItem> removingText(String id) =>
      where((t) => t.id != id).toList();
}

/// Fontes oferecidas para o texto da montagem: "Padrão" (`null`, a fonte do
/// tema) seguida das que vieram empacotadas em `assets/fonts`.
///
/// Preenchida no `main()` por `BundledFontStore`, que varre a pasta e
/// registra cada arquivo. Antes era uma lista fixa aqui, que precisava ser
/// editada junto com o `pubspec.yaml` a cada fonte nova — soltar um `.ttf`
/// na pasta não fazia efeito nenhum. Fica aqui como variável, e não como
/// `const`, justamente para o model não depender do serviço.
var bundledCollageFonts = const <(String? family, String label)>[
  (null, 'Padrão'),
];
