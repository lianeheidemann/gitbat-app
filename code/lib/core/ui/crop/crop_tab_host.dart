import '../../../app/language_controller.dart';
import 'package:flutter/material.dart';

import '../../models/aspect_preset.dart';
import '../../models/crop_rect.dart';
import '../../models/output_transform.dart';
import '../app_message.dart';
import 'crop_overlay.dart';
import 'crop_tab.dart';

/// Um texto nas duas línguas do app, para quem monta a frase em volta dele.
typedef CropText = ({String pt, String en});

/// O que a aba "Recorte" responde numa tela de edição: escolher a proporção,
/// digitar largura e altura, centralizar, arrastar a janela na prévia e
/// "Ajustar" — igual em Editar vídeo, Editar imagem e Editar SVG.
///
/// A tela diz só o que é dela: onde o recorte fica guardado ([crop],
/// [setCrop], com a própria pilha de desfazer) e como chamar a fonte nos
/// avisos ([cropSourceName]).
mixin CropTabHost<T extends StatefulWidget> on State<T> {
  CropTabController get cropTab;

  /// O recorte atual, em pixels da fonte — `null` em "Original".
  CropRect? get crop;

  /// Guarda [crop] nas configurações da tela e redesenha. Com [pushUndo], o
  /// estado anterior vira um passo de desfazer.
  void setCrop(CropRect? crop, {bool pushUndo = true});

  /// Empilha o estado atual antes de um gesto contínuo.
  void pushUndoCheckpoint();

  /// Como os avisos de tamanho máximo chamam a fonte: "tamanho original".
  CropText get cropSourceName;

  /// Unidade colada aos números dos avisos e campos ("px" no vídeo).
  String get cropUnit => '';

  /// Distância, em pixels da prévia, em que a janela "gruda" no centro da
  /// fonte ao ser movida — `null` para não grudar.
  double? get cropCenterSnap => null;

  /// Giro e espelho já aplicados à prévia em que a janela é arrastada — o
  /// recorte continua medido na fonte original.
  OutputTransform get cropPreviewTransform => OutputTransform.identity;

  bool _trimming = false;

  /// Resumo do cabeçalho: o tamanho da fonte no recorte livre e em
  /// "Original", ou a proporção escolhida.
  String get cropLabel {
    final aspect = cropTab.aspect;
    final rules = cropTab.rules;
    return aspect.ratio == null
        ? '${rules.sourceWidth}×${rules.sourceHeight}'
        : aspect.label;
  }

  /// O painel da aba, já ligado às ações daqui.
  Widget buildCropTabPanel() => CropTabPanel(
    tab: cropTab,
    crop: crop,
    onSelectPreset: selectCropPreset,
    onSubmitWidth: submitCropWidth,
    onSubmitHeight: submitCropHeight,
    onResizeStart: pushUndoCheckpoint,
    onResized: (crop) => setCrop(crop, pushUndo: false),
    onCenter: centerCrop,
    showPixelUnit: cropUnit.isNotEmpty,
  );

  /// Aplica o preset de proporção escolhido: cria um recorte customizado,
  /// remove o recorte ("Original") ou centraliza um recorte na proporção
  /// fixa selecionada. As telas com "Ajustar" tratam esse chip antes de
  /// chegar aqui (ver [trimCropTo]).
  void selectCropPreset(AspectPreset preset) {
    final before = crop;
    final next = cropTab.select(
      preset,
      before,
      turned: cropPreviewTransform.swapsAxes,
    );
    // Tocar em "Personalizado" só libera as alças: a janela é a mesma, e um
    // passo de desfazer ali não desfaria nada visível.
    final same = next == null || before == null
        ? next == before
        : next.sameAs(before);
    setCrop(next, pushUndo: !same);
  }

  /// Acerta o chip marcado depois de desfazer ou refazer: sem isso, a
  /// proporção de antes continuava travando as alças de um recorte que já
  /// era outro.
  void syncCropPreset() =>
      cropTab.matchTo(crop, turned: cropPreviewTransform.swapsAxes);

  /// Interpreta o texto do campo de largura e aplica, se válido. Avisa
  /// quando o valor é ajustado por passar dos limites da fonte.
  void submitCropWidth(String value) {
    final width = int.tryParse(value.trim());
    if (width == null) return;
    _warnOutOfRange(
      width,
      max: cropTab.rules.sourceWidth,
      side: (pt: 'Largura', en: 'width'),
    );
    final crop = this.crop;
    if (crop == null) return;
    setCrop(
      cropTab.rules.withWidth(width, crop: crop, ratio: cropTab.lockedRatio),
    );
  }

  /// O mesmo que [submitCropWidth], para a altura.
  void submitCropHeight(String value) {
    final height = int.tryParse(value.trim());
    if (height == null) return;
    _warnOutOfRange(
      height,
      max: cropTab.rules.sourceHeight,
      side: (pt: 'Altura', en: 'height'),
    );
    final crop = this.crop;
    if (crop == null) return;
    setCrop(
      cropTab.rules.withHeight(height, crop: crop, ratio: cropTab.lockedRatio),
    );
  }

  void _warnOutOfRange(int value, {required int max, required CropText side}) {
    final min = cropTab.rules.minSide;
    if (value > max) {
      showAppMessage(
        context,
        tr(
          '${side.pt} máxima é $max$cropUnit (${cropSourceName.pt}).',
          'Maximum ${side.en} is $max$cropUnit (${cropSourceName.en}).',
        ),
      );
    } else if (value < min) {
      showAppMessage(
        context,
        tr(
          'A ${side.pt.toLowerCase()} mínima é $min$cropUnit.',
          'Minimum ${side.en} is $min$cropUnit.',
        ),
      );
    }
  }

  /// Botão "Centralizar": leva a janela atual para o centro da mídia sem
  /// mudar o tamanho dela.
  void centerCrop() {
    final crop = this.crop;
    if (crop == null) return;
    setCrop(cropTab.rules.centered(crop));
  }

  /// Arraste de uma alça na prévia, livre ou travado à proporção escolhida.
  /// O passo de desfazer é um por gesto, dado por [pushUndoCheckpoint] no
  /// `CropOverlay.onGestureStart`.
  void resizeCropFromHandle(
    CropHandle handle,
    Offset displayDelta,
    Size previewSize,
  ) {
    final next = cropTab.resizeFromDisplay(
      crop,
      handle,
      displayDelta,
      previewSize,
      preview: cropPreviewTransform,
    );
    if (next != null) setCrop(next, pushUndo: false);
  }

  /// Arraste do botão de mover: desloca a janela inteira sem sair da fonte.
  void moveCropFromHandle(Offset displayDelta, Size previewSize) {
    final next = cropTab.moveFromDisplay(
      crop,
      displayDelta,
      previewSize,
      centerSnap: cropCenterSnap,
      preview: cropPreviewTransform,
    );
    if (next != null) setCrop(next, pushUndo: false);
  }

  /// "Ajustar": encosta o recorte no que [detect] achar visível. Se, quando
  /// a varredura acabar, [isStale] disser que a fonte já é outra, o
  /// resultado é descartado.
  Future<void> trimCropTo(
    Future<CropRect?> Function() detect, {
    required CropTrimTexts texts,
    bool Function()? isStale,
  }) async {
    if (_trimming) return;
    _trimming = true;
    final CropRect? bounds;
    try {
      bounds = await detect();
    } catch (_) {
      if (mounted) showAppMessage(context, texts.unreadable);
      return;
    } finally {
      _trimming = false;
    }
    if (!mounted || (isStale?.call() ?? false)) return;

    if (bounds == null) {
      showAppMessage(context, texts.allTransparent);
      return;
    }
    final rules = cropTab.rules;
    if (bounds.x == 0 &&
        bounds.y == 0 &&
        bounds.width == rules.sourceWidth &&
        bounds.height == rules.sourceHeight) {
      showAppMessage(context, texts.nothingToTrim);
      return;
    }
    cropTab.aspect = AspectPreset.trim;
    setCrop(bounds);
  }
}

/// Os avisos de "Ajustar", já na língua do app.
typedef CropTrimTexts = ({
  String unreadable,
  String allTransparent,
  String nothingToTrim,
});
