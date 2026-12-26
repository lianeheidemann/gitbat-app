import '../../../app/editor_defaults.dart';
import '../../../app/language_controller.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/models/animation_decoration.dart';
import '../../../core/models/quick_convert_format.dart';
import '../../../core/models/size_estimate.dart';
import '../../../core/models/video_info.dart';
import '../../../core/ffmpeg/ffmpeg_service.dart';
import '../../../core/ui/percent_progress_ring.dart';
import '../../../core/ui/technical_details_dialog.dart';
import '../../../core/services/output_service.dart';
import '../../../core/ui/file_name_dialog.dart';
import '../../../core/ui/saved_dialog.dart';
import '../../../core/services/animated_webp_source.dart';

/// Em que ponto a conversão está. As três fases moram no mesmo popup, em
/// vez das duas telas cheias que o fluxo empilhava antes.
enum _ConvertPhase { converting, failed, done }

/// Popup que conduz a conversão do começo ao fim por cima da tela de
/// "Converter formato": progresso, erro e resultado sem nunca sair de onde
/// o arquivo e o formato foram escolhidos.
class QuickConvertDialog extends StatefulWidget {
  const QuickConvertDialog({
    super.key,
    required this.video,
    required this.format,
    required this.targetWidth,
    this.repeat = 1,
    this.decoration,
    this.shortestFrameMs,
  });

  final VideoInfo video;
  final QuickConvertFormat format;

  /// Fundo, margem e borda, já ajustados ao formato de saída
  /// ([AnimationDecoration.forOutput]) — `null` para origem sem
  /// transparência.
  final AnimationDecoration? decoration;

  /// Quadro mais curto do GIF, para a taxa fixa do intermediário decorado.
  final int? shortestFrameMs;

  /// Quantas vezes a animação toca no MP4 (régua "Repetições").
  final int repeat;

  /// Já calculado a partir do slider de resolução da tela anterior — este
  /// popup só executa a conversão, não decide o tamanho.
  final int targetWidth;

  @override
  State<QuickConvertDialog> createState() => _QuickConvertDialogState();
}

class _QuickConvertDialogState extends State<QuickConvertDialog> {
  final _ffmpeg = FfmpegService();
  static const _output = OutputService();

  _ConvertPhase _phase = _ConvertPhase.converting;
  double _progress = 0;
  bool _cancelling = false;

  File? _file;
  String? _error;
  String? _errorLogs;

  bool _saving = false;
  bool _saved = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      // WebP animado: o intermediário que o FFmpeg entende só é gerado
      // agora, e não ao escolher o arquivo.
      // A barra é dividida: primeira metade para preparar os quadros,
      // segunda para a conversão em si.
      final decoration = widget.decoration;
      // Fundo, margem ou borda: cada quadro é pintado no Flutter antes do
      // FFmpeg (ver `animation_decoration_painter.dart`), para GIF e WebP.
      final decorate =
          decoration != null &&
          decoration.needsComposition(
            outputSupportsAlpha: widget.format.isAnimatedImage,
          );
      final intermediate = decorate || needsWebpIntermediate(widget.video);
      void halfProgress(double value) {
        if (mounted) setState(() => _progress = value / 2);
      }

      final VideoInfo video;
      if (decorate) {
        video = await buildAnimationIntermediate(
          widget.video.path,
          _ffmpeg,
          codecLabel: widget.video.codec,
          maxWidth: widget.targetWidth,
          sourceWidth: widget.video.width,
          shortestFrameMs: widget.shortestFrameMs,
          decoration: decoration,
          onProgress: halfProgress,
        );
      } else if (intermediate) {
        video = await probeAnimatedWebp(
          widget.video.path,
          _ffmpeg,
          maxWidth: widget.targetWidth,
          onProgress: halfProgress,
        );
      } else {
        video = widget.video;
      }
      if (!mounted || _cancelling) return;
      final file = await _ffmpeg.quickConvert(
        video: video,
        format: widget.format,
        // Decorado, o intermediário já sai no tamanho final (animação mais a
        // margem): é ele que manda na largura.
        targetWidth: decorate ? video.width : widget.targetWidth,
        // Só pesa no MP4 de um GIF/WebP com transparência: a cor escolhida
        // em "Fundo e borda" (por padrão a mesma das telas de edição).
        background: decoration?.backgroundColor ?? EditorDefaults.background,
        repeat: widget.repeat,
        onProgress: (value) {
          if (mounted) {
            setState(() => _progress = intermediate ? 0.5 + value / 2 : value);
          }
        },
      );
      if (_cancelling) return;

      if (!mounted) return;
      setState(() {
        _file = file;
        _phase = _ConvertPhase.done;
      });
    } on FfmpegException catch (e) {
      // Cancelar faz o FFmpeg falhar de propósito: o popup já fechou.
      if (!mounted || _cancelling) return;
      setState(() {
        _error = e.message;
        _errorLogs = e.logs.trim().isEmpty ? null : e.logs;
        _phase = _ConvertPhase.failed;
      });
    } catch (_) {
      if (!mounted || _cancelling) return;
      setState(() {
        _error = tr(
          'Algo deu errado durante a conversão.',
          'Something went wrong during the conversion.',
        );
        _phase = _ConvertPhase.failed;
      });
    }
  }

  /// Fecha o popup na hora e manda o FFmpeg parar em segundo plano — sem
  /// esperar a resposta dele, que podia não vir e deixava a tela presa em
  /// "Cancelando…".
  void _cancel() {
    if (_cancelling) return;
    _cancelling = true;
    unawaited(_ffmpeg.cancel().catchError((_) {}));
    Navigator.of(context).pop();
  }

  Future<void> _save() async {
    final fileName = await askFileName(
      context,
      extension: widget.format.extension,
    );
    if (fileName == null || !mounted) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await _output.saveToGallery(
        _file!,
        asVideo: !widget.format.isAnimatedImage,
        fileName: fileName,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saved = true;
      });
      await showSavedDialog(
        context,
        tr('Arquivo salvo na galeria.', 'File saved to the gallery.'),
      );
    } on OutputException catch (e) {
      if (!mounted) return;
      // Dentro de um popup o SnackBar sairia atrás do véu do diálogo, por
      // isso o erro vem aqui no corpo. O sucesso abre o pop-up "Salvo!"
      // por cima, e o botão passa a dizer "Salvo na galeria".
      setState(() {
        _saving = false;
        _saveError = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      // Durante a conversão o "voltar" do sistema não fecha o popup: parar
      // é pelo botão Cancelar, que também encerra o FFmpeg.
      canPop: _phase != _ConvertPhase.converting,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        // A fase de resultado tem cartão e três botões: em tela baixa, ou
        // com fonte grande do sistema, precisa rolar em vez de estourar.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: switch (_phase) {
              _ConvertPhase.converting => _converting(theme),
              _ConvertPhase.failed => _failed(theme),
              _ConvertPhase.done => _done(theme),
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _converting(ThemeData theme) {
    return [
      Center(child: PercentProgressRing(value: _progress)),
      const SizedBox(height: 28),
      Text(
        _cancelling
            ? tr('Cancelando…', 'Cancelling…')
            : tr(
                'Convertendo para ${widget.format.label}',
                'Converting to ${widget.format.label}',
              ),
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge,
      ),
      const SizedBox(height: 20),
      TextButton.icon(
        onPressed: _cancelling ? null : _cancel,
        icon: const Icon(Icons.close),
        label: Text(tr('Cancelar', 'Cancel')),
      ),
    ];
  }

  List<Widget> _failed(ThemeData theme) {
    return [
      Icon(Icons.error_outline, size: 56, color: theme.colorScheme.error),
      const SizedBox(height: 16),
      Text(
        tr('Não deu certo', 'It did not work'),
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      Text(
        _error!,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium,
      ),
      if (_errorLogs != null)
        TextButton(
          onPressed: () => showTechnicalDetailsDialog(context, _errorLogs!),
          child: Text(tr('Ver detalhes técnicos', 'See technical details')),
        ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(tr('Fechar', 'Close')),
      ),
    ];
  }

  List<Widget> _done(ThemeData theme) {
    final scheme = theme.colorScheme;
    final bytes = _file!.lengthSync();

    return [
      Text(
        tr('${widget.format.label} pronto', '${widget.format.label} ready'),
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        child: Column(
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 52,
              color: scheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              SizeEstimate.formatBytes(bytes),
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.format.label,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      if (_saveError != null) ...[
        const SizedBox(height: 14),
        Text(
          _saveError!,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
        ),
      ],
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: _saving || _saved ? null : _save,
        icon: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(_saved ? Icons.check_rounded : Icons.download_rounded),
        label: Text(
          _saving
              ? tr('Salvando…', 'Saving…')
              : _saved
              ? tr('Salvo na galeria', 'Saved to gallery')
              : tr('Salvar na galeria', 'Save to gallery'),
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => _output.share(
          _file!,
          mimeType: widget.format.mimeType,
          text: tr(
            '${widget.format.label} feito com o app GitBat',
            '${widget.format.label} made with the GitBat app',
          ),
        ),
        icon: const Icon(Icons.share_outlined),
        label: Text(tr('Compartilhar', 'Share')),
      ),
      const SizedBox(height: 4),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(tr('Fechar', 'Close')),
      ),
    ];
  }
}
