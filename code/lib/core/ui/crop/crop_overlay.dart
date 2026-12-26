import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../models/crop_rect.dart';

/// Qual alça de [CropOverlay] está sendo arrastada — as 4 de canto sempre
/// existem; as 4 de borda (meio de cada lado) só aparecem no modo livre
/// (`freeform: true`), para redimensionar um lado por vez.
enum CropHandle {
  topLeft,
  topRight,
  bottomLeft,
  bottomRight,
  top,
  bottom,
  left,
  right,
}

/// Arredonda para o número par mais próximo abaixo (mínimo 2) — exigência do
/// FFmpeg para recorte/escala de vídeo, inofensiva para fotos.
int _evenFloor(int value) {
  if (value <= 2) return 2;
  return value.isEven ? value : value - 1;
}

/// Menor janela (em pixels da fonte) que as alças deixam o recorte ter.
const double kMinCropHandle = 6.4;

/// Redimensiona o recorte movendo só o canto/lado arrastado, sem travar a
/// proporção (usado no preset "Personalizado" do vídeo; não usado pelo
/// recorte de foto da montagem, que é sempre travado).
///
/// [minSize] é [kMinCropHandle] por padrão (o suficiente pra não sumir numa
/// tela de vídeo/foto) — o editor de SVG passa um valor menor, calculado a
/// partir do tamanho do próprio SVG, por causa dos ícones de 24x24.
CropRect resizeFreeCrop(
  CropRect crop,
  CropHandle handle,
  double dx,
  double dy, {
  required int boundsWidth,
  required int boundsHeight,
  double minSize = kMinCropHandle,
}) {
  var left = crop.x.toDouble();
  var top = crop.y.toDouble();
  var right = (crop.x + crop.width).toDouble();
  var bottom = (crop.y + crop.height).toDouble();

  switch (handle) {
    case CropHandle.topLeft:
      left += dx;
      top += dy;
    case CropHandle.topRight:
      right += dx;
      top += dy;
    case CropHandle.bottomLeft:
      left += dx;
      bottom += dy;
    case CropHandle.bottomRight:
      right += dx;
      bottom += dy;
    case CropHandle.top:
      top += dy;
    case CropHandle.bottom:
      bottom += dy;
    case CropHandle.left:
      left += dx;
    case CropHandle.right:
      right += dx;
  }

  left = left.clamp(0.0, right - minSize);
  top = top.clamp(0.0, bottom - minSize);
  right = right.clamp(left + minSize, boundsWidth.toDouble());
  bottom = bottom.clamp(top + minSize, boundsHeight.toDouble());

  var width = _evenFloor((right - left).round());
  var height = _evenFloor((bottom - top).round());
  width = width.clamp(2, boundsWidth);
  height = height.clamp(2, boundsHeight);

  var x = left.round().clamp(0, boundsWidth - width);
  var y = top.round().clamp(0, boundsHeight - height);

  if (handle == CropHandle.topLeft ||
      handle == CropHandle.bottomLeft ||
      handle == CropHandle.left) {
    x = (right.round() - width).clamp(0, boundsWidth - width);
  }
  if (handle == CropHandle.topLeft ||
      handle == CropHandle.topRight ||
      handle == CropHandle.top) {
    y = (bottom.round() - height).clamp(0, boundsHeight - height);
  }

  return CropRect(x: x, y: y, width: width, height: height);
}

/// Redimensiona o recorte mantendo a proporção [ratio] fixa: o canto oposto
/// ao que foi arrastado fica ancorado, e a escala do arraste em ambos os
/// eixos é combinada para decidir o novo tamanho.
///
/// [minSide] tem o mesmo motivo de existir do [resizeFreeCrop] — ver o
/// comentário lá.
CropRect resizeLockedCrop(
  CropRect crop,
  CropHandle handle,
  double dx,
  double dy,
  double ratio, {
  required int boundsWidth,
  required int boundsHeight,
  double minSide = kMinCropHandle,
}) {
  // As alças de borda (top/bottom/left/right) só existem no modo livre
  // ("Personalizados"), que nunca chama esta função — os ramos delas abaixo
  // são inalcançáveis em tempo de execução e só existem para o switch
  // exaustivo sobre `CropHandle` compilar; foram agrupados com o canto/lado
  // correspondente para manter os valores plausíveis.
  final deltaW = switch (handle) {
    CropHandle.topLeft || CropHandle.bottomLeft || CropHandle.left => -dx,
    CropHandle.topRight || CropHandle.bottomRight || CropHandle.right => dx,
    CropHandle.top || CropHandle.bottom => 0.0,
  };
  final deltaH = switch (handle) {
    CropHandle.topLeft || CropHandle.topRight || CropHandle.top => -dy,
    CropHandle.bottomLeft || CropHandle.bottomRight || CropHandle.bottom => dy,
    CropHandle.left || CropHandle.right => 0.0,
  };

  final widthChange = deltaW / crop.width;
  final heightChange = deltaH / crop.height;
  final scaleChange = (widthChange + heightChange) / 2;

  var width = crop.width * (1 + scaleChange);
  var height = width / ratio;

  if (height < minSide) {
    height = minSide;
    width = height * ratio;
  }
  if (width < minSide) {
    width = minSide;
    height = width / ratio;
  }

  final anchorX = switch (handle) {
    CropHandle.topLeft ||
    CropHandle.bottomLeft ||
    CropHandle.left => (crop.x + crop.width).toDouble(),
    CropHandle.topRight ||
    CropHandle.bottomRight ||
    CropHandle.right ||
    CropHandle.top ||
    CropHandle.bottom => crop.x.toDouble(),
  };
  final anchorY = switch (handle) {
    CropHandle.topLeft ||
    CropHandle.topRight ||
    CropHandle.top => (crop.y + crop.height).toDouble(),
    CropHandle.bottomLeft ||
    CropHandle.bottomRight ||
    CropHandle.bottom ||
    CropHandle.left ||
    CropHandle.right => crop.y.toDouble(),
  };

  final maxWidthByX = switch (handle) {
    CropHandle.topLeft || CropHandle.bottomLeft || CropHandle.left => anchorX,
    CropHandle.topRight ||
    CropHandle.bottomRight ||
    CropHandle.right ||
    CropHandle.top ||
    CropHandle.bottom => boundsWidth - anchorX,
  };
  final maxHeightByY = switch (handle) {
    CropHandle.topLeft || CropHandle.topRight || CropHandle.top => anchorY,
    CropHandle.bottomLeft ||
    CropHandle.bottomRight ||
    CropHandle.bottom ||
    CropHandle.left ||
    CropHandle.right => boundsHeight - anchorY,
  };

  final maxWidth = maxWidthByX < maxHeightByY * ratio
      ? maxWidthByX
      : maxHeightByY * ratio;
  width = width.clamp(2.0, maxWidth);
  height = width / ratio;

  var evenWidth = _evenFloor(width.round());
  var evenHeight = _evenFloor((evenWidth / ratio).round());
  if (evenHeight > maxHeightByY) {
    evenHeight = _evenFloor(maxHeightByY.floor());
    evenWidth = _evenFloor((evenHeight * ratio).round());
  }

  evenWidth = evenWidth.clamp(2, boundsWidth);
  evenHeight = evenHeight.clamp(2, boundsHeight);

  final x = switch (handle) {
    CropHandle.topLeft || CropHandle.bottomLeft || CropHandle.left =>
      (anchorX.round() - evenWidth).clamp(0, boundsWidth - evenWidth),
    CropHandle.topRight ||
    CropHandle.bottomRight ||
    CropHandle.right ||
    CropHandle.top ||
    CropHandle.bottom => anchorX.round().clamp(0, boundsWidth - evenWidth),
  };
  final y = switch (handle) {
    CropHandle.topLeft || CropHandle.topRight || CropHandle.top =>
      (anchorY.round() - evenHeight).clamp(0, boundsHeight - evenHeight),
    CropHandle.bottomLeft ||
    CropHandle.bottomRight ||
    CropHandle.bottom ||
    CropHandle.left ||
    CropHandle.right => anchorY.round().clamp(0, boundsHeight - evenHeight),
  };

  return CropRect(x: x, y: y, width: evenWidth, height: evenHeight);
}

/// Moldura de recorte arrastável sobre uma prévia de [bounds] (pixels do
/// conteúdo original — vídeo ou foto): véu escuro fora da janela de recorte,
/// borda branca, alças nos 4 cantos (sempre) e nos 4 lados (só quando
/// [freeform]), mais um botão para mover a janela inteira. Puramente visual +
/// gestos; quem decide a nova geometria são [resizeFreeCrop]/
/// [resizeLockedCrop], chamados pelo dono deste widget via [onResize].
///
/// Uma alça (ou o botão de mover) segurada fica em [activeColor], um pouco
/// maior, e a borda da janela acompanha: o dedo cobre a própria alça, então
/// só a cor dela não bastaria para saber que ela foi pega.
class CropOverlay extends StatefulWidget {
  const CropOverlay({
    super.key,
    required this.bounds,
    required this.crop,
    required this.onResize,
    required this.onMove,
    required this.freeform,
    this.onGestureStart,
    this.onPinchStart,
    this.onPinch,
    this.centerGuides = false,
  });

  final Size bounds;
  final CropRect? crop;
  final void Function(CropHandle handle, Offset delta, Size previewSize)
  onResize;
  final void Function(Offset delta, Size previewSize) onMove;

  /// Se true (preset "Personalizados"), também mostra as quatro alças de
  /// borda (meio de cada lado) para redimensionar um lado por vez.
  final bool freeform;

  /// Chamado uma vez por gesto, antes da primeira mudança dele — o ponto de
  /// desfazer. Segurar e soltar sem arrastar não chama.
  final VoidCallback? onGestureStart;

  /// Com os dois dados, tocar dentro da janela também a controla: um dedo
  /// arrasta (como o botão de mover) e dois dedos em pinça redimensionam —
  /// [onPinch] recebe a escala desde [onPinchStart].
  final VoidCallback? onPinchStart;
  final ValueChanged<double>? onPinch;

  /// Mostra guias no centro horizontal/vertical enquanto a janela é movida e
  /// está travada nele (a trava em si é do [CropController.moveBy]).
  final bool centerGuides;

  static const _handleBoxSize = 34.0;

  /// Cor do que está sendo segurado — longe do branco das alças, da cor do
  /// tema no botão de mover e do rosa das guias de centro.
  static const activeColor = Color(0xFFFFB300);

  /// Chaves da marca de cada alça e do botão de mover.
  static Key handleKey(CropHandle handle) => ValueKey(('cropHandle', handle));
  static const moveButtonKey = ValueKey('cropMoveButton');

  @override
  State<CropOverlay> createState() => _CropOverlayState();
}

const _handleShadow = [
  BoxShadow(color: Colors.black45, blurRadius: 4, offset: Offset(0, 1)),
];

/// Arraste que ganha o gesto no toque, sem esperar o dedo andar.
class _GrabRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }

  @override
  String get debugDescription => 'crop grab';
}

class _CropOverlayState extends State<CropOverlay> {
  static const _handleBoxSize = CropOverlay._handleBoxSize;

  /// Um gesto de mover (botão ou dentro da janela) em andamento.
  bool _moving = false;
  int _pointers = 0;

  /// Se o gesto em andamento já mudou o recorte.
  bool _changed = false;

  void _beforeChange() {
    if (_changed) return;
    _changed = true;
    widget.onGestureStart?.call();
  }

  /// A alça segurada agora, ou `null`.
  CropHandle? _activeHandle;

  void _setMoving(bool value) {
    if (_moving != value) setState(() => _moving = value);
  }

  void _setActiveHandle(CropHandle? value) {
    if (_activeHandle != value) setState(() => _activeHandle = value);
  }

  /// Área de toque das alças e do botão de mover. Responde já no toque, e
  /// não depois de o dedo andar: é o que faz a cor mudar na hora e impede a
  /// rolagem da prévia de ficar com o gesto.
  Widget _grabArea({
    required VoidCallback onGrab,
    required VoidCallback onRelease,
    required ValueChanged<Offset> onDrag,
    required Widget child,
  }) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    gestures: {
      _GrabRecognizer: GestureRecognizerFactoryWithHandlers<_GrabRecognizer>(
        _GrabRecognizer.new,
        (recognizer) => recognizer
          ..onStart = ((_) => onGrab())
          ..onUpdate = ((details) {
            if (details.delta == Offset.zero) return;
            _beforeChange();
            onDrag(details.delta);
          })
          ..onEnd = ((_) {
            _changed = false;
            onRelease();
          })
          ..onCancel = () {
            _changed = false;
            onRelease();
          },
      ),
    },
    child: SizedBox(
      width: _handleBoxSize,
      height: _handleBoxSize,
      child: Center(child: child),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bounds = widget.bounds;
    final onResize = widget.onResize;
    final onMove = widget.onMove;
    final freeform = widget.freeform;
    final rect = widget.crop;
    if (rect == null) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final previewSize = Size(constraints.maxWidth, constraints.maxHeight);
        final scaleX = constraints.maxWidth / bounds.width;
        final scaleY = constraints.maxHeight / bounds.height;
        final left = rect.x * scaleX;
        final top = rect.y * scaleY;
        final width = rect.width * scaleX;
        final height = rect.height * scaleY;
        const veil = Color(0x8C000000);

        // Mantém a bolinha inteira dentro da prévia, mesmo quando o canto da
        // janela de recorte encosta na borda do conteúdo — senão ela é
        // cortada pelo clipe arredondado do preview e fica "escondida".
        double clampLeft(double raw) =>
            raw.clamp(0.0, previewSize.width - _handleBoxSize);
        double clampTop(double raw) =>
            raw.clamp(0.0, previewSize.height - _handleBoxSize);

        // Constrói uma alça arrastável na posição dada (já limitada para não
        // sair da área visível da prévia). As de canto são bolinhas; as de
        // borda (meio de cada lado) são retângulos pequenos, para
        // diferenciar visualmente que só movem um lado por vez.
        Widget handle(CropHandle handle, double rawLeft, double rawTop) {
          final isEdge =
              handle == CropHandle.top ||
              handle == CropHandle.bottom ||
              handle == CropHandle.left ||
              handle == CropHandle.right;
          final isVertical =
              handle == CropHandle.left || handle == CropHandle.right;
          final active = _activeHandle == handle;
          final grow = active ? 6.0 : 0.0;
          final markWidth = (isEdge ? (isVertical ? 8.0 : 22.0) : 15.0) + grow;
          final markHeight = (isEdge ? (isVertical ? 22.0 : 8.0) : 15.0) + grow;

          return Positioned(
            left: clampLeft(rawLeft),
            top: clampTop(rawTop),
            child: _grabArea(
              onGrab: () => _setActiveHandle(handle),
              onRelease: () => _setActiveHandle(null),
              onDrag: (delta) => onResize(handle, delta, previewSize),
              child: Container(
                key: CropOverlay.handleKey(handle),
                width: markWidth,
                height: markHeight,
                decoration: BoxDecoration(
                  color: active ? CropOverlay.activeColor : Colors.white,
                  shape: isEdge ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: isEdge ? BorderRadius.circular(3) : null,
                  border: Border.all(color: Colors.black54, width: 1.5),
                  boxShadow: _handleShadow,
                ),
              ),
            ),
          );
        }

        // Botão para mover a janela inteira, ao lado dela — também travado
        // dentro da área da prévia.
        final moveLeft = clampLeft(left + width + 10);
        final moveTop = clampTop(top + height / 2 - _handleBoxSize / 2);
        final moveButton = Positioned(
          left: moveLeft,
          top: moveTop,
          child: _grabArea(
            onGrab: () => _setMoving(true),
            onRelease: () => _setMoving(false),
            onDrag: (delta) => onMove(delta, previewSize),
            child: Container(
              key: CropOverlay.moveButtonKey,
              width: _handleBoxSize,
              height: _handleBoxSize,
              decoration: BoxDecoration(
                color: _moving
                    ? CropOverlay.activeColor
                    : Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: _handleShadow,
              ),
              child: Icon(
                Icons.open_with_rounded,
                color: _moving ? Colors.black : Colors.white,
                size: 18,
              ),
            ),
          ),
        );

        final interactiveInside =
            widget.onPinch != null && widget.onPinchStart != null;
        final interior = interactiveInside
            ? Positioned(
                key: const ValueKey('cropInteriorGesture'),
                left: left,
                top: top,
                width: width,
                height: height,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: (details) {
                    _pointers = details.pointerCount;
                    if (_pointers >= 2) {
                      widget.onPinchStart!();
                    } else {
                      _setMoving(true);
                    }
                  },
                  onScaleUpdate: (details) {
                    if (details.pointerCount >= 2) {
                      if (_pointers < 2) {
                        // O segundo dedo chegou depois: vira pinça daqui.
                        _pointers = details.pointerCount;
                        _setMoving(false);
                        widget.onPinchStart!();
                        return;
                      }
                      _beforeChange();
                      widget.onPinch!(details.scale);
                    } else if (_pointers < 2) {
                      _beforeChange();
                      onMove(details.focalPointDelta, previewSize);
                    }
                  },
                  onScaleEnd: (details) {
                    // Pôr ou tirar o segundo dedo encerra e recomeça a
                    // escala: o gesto só acaba quando não sobra nenhum.
                    if (details.pointerCount == 0) _changed = false;
                    _pointers = 0;
                    _setMoving(false);
                  },
                ),
              )
            : null;

        final showGuides = widget.centerGuides && _moving;
        final centeredX =
            ((rect.x + rect.width / 2) - bounds.width / 2).abs() <= 0.5;
        final centeredY =
            ((rect.y + rect.height / 2) - bounds.height / 2).abs() <= 0.5;
        const guideColor = Color(0xFFFF4FD8);

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: top,
              child: const IgnorePointer(child: ColoredBox(color: veil)),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: top + height,
              bottom: 0,
              child: const IgnorePointer(child: ColoredBox(color: veil)),
            ),
            Positioned(
              left: 0,
              width: left,
              top: top,
              height: height,
              child: const IgnorePointer(child: ColoredBox(color: veil)),
            ),
            Positioned(
              left: left + width,
              right: 0,
              top: top,
              height: height,
              child: const IgnorePointer(child: ColoredBox(color: veil)),
            ),
            Positioned(
              left: left,
              top: top,
              width: width,
              height: height,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: _moving || _activeHandle != null
                          ? CropOverlay.activeColor
                          : Colors.white,
                      width: 2,
                    ),
                  ),
                ),
              ),
            ),
            ?interior,
            if (showGuides && centeredX)
              Positioned(
                key: const ValueKey('cropCenterGuideVertical'),
                left: previewSize.width / 2 - 0.75,
                top: 0,
                bottom: 0,
                width: 1.5,
                child: const IgnorePointer(
                  child: ColoredBox(color: guideColor),
                ),
              ),
            if (showGuides && centeredY)
              Positioned(
                key: const ValueKey('cropCenterGuideHorizontal'),
                top: previewSize.height / 2 - 0.75,
                left: 0,
                right: 0,
                height: 1.5,
                child: const IgnorePointer(
                  child: ColoredBox(color: guideColor),
                ),
              ),
            handle(CropHandle.topLeft, left - 17, top - 17),
            handle(CropHandle.topRight, left + width - 17, top - 17),
            handle(CropHandle.bottomLeft, left - 17, top + height - 17),
            handle(
              CropHandle.bottomRight,
              left + width - 17,
              top + height - 17,
            ),
            if (freeform) ...[
              handle(CropHandle.top, left + width / 2 - 17, top - 17),
              handle(
                CropHandle.bottom,
                left + width / 2 - 17,
                top + height - 17,
              ),
              handle(CropHandle.left, left - 17, top + height / 2 - 17),
              handle(
                CropHandle.right,
                left + width - 17,
                top + height / 2 - 17,
              ),
            ],
            moveButton,
          ],
        );
      },
    );
  }
}
