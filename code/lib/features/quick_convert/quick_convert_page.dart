import '../../app/editor_defaults.dart';
import '../../app/language_controller.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../core/models/animation_decoration.dart';
import '../../core/models/conversion_settings.dart';
import '../../core/models/quick_convert_format.dart';
import '../../core/models/size_estimate.dart';
import '../../core/models/video_info.dart';
import '../../core/ffmpeg/ffmpeg_service.dart';
import '../../core/services/animation_transparency.dart';
import '../../core/services/output_service.dart';
import '../../core/ui/app_bar_title.dart';
import '../../core/ui/frame/frame_color_row.dart';
import 'widgets/decoration_panel.dart';
import 'widgets/decoration_preview.dart';
import 'widgets/loop_repeat_slider.dart';
import 'widgets/source_file_card.dart';
import '../../core/ui/file_name_dialog.dart';
import '../../core/ui/saved_dialog.dart';
import '../../core/ui/theme_mode_button.dart';
import '../../core/services/animated_webp_source.dart';

/// Tela única de "Converter formato": escolher o arquivo e escolher para qual
/// formato converter acontecem no mesmo lugar.
///
/// Antes eram duas telas empilhadas — uma só com o botão de escolher, outra só
/// com as informações e os formatos, sem como trocar de arquivo sem voltar.
/// Aqui o arquivo vive no estado da tela: escolher um atualiza o cartão de
/// informações no lugar, e o botão de escolher continua visível para trocar
/// quantas vezes quiser.
///
/// Aceita MP4, GIF e WebP ([quickConvertSourceExtensions]) — o seletor do
/// sistema só deixa escolher esses —, validando depois se o conteúdo pode
/// ser convertido.
/// Extensões que "Converter formato" aceita como origem.
const quickConvertSourceExtensions = ['mp4', 'gif', 'webp'];

class QuickConvertPage extends StatefulWidget {
  const QuickConvertPage({super.key, this.initialVideo, this.initialStructure});

  /// Só para teste: o estado com arquivo depende de um `probe()` de verdade,
  /// que não roda em `flutter test`. Em produção a tela sempre nasce vazia.
  @visibleForTesting
  final VideoInfo? initialVideo;

  /// Só para teste, junto de [initialVideo]: o que `_pickFile` leria do
  /// cabeçalho do arquivo (transparência e quadro mais curto).
  @visibleForTesting
  final AnimationStructure? initialStructure;

  @override
  State<QuickConvertPage> createState() => _QuickConvertPageState();
}

class _QuickConvertPageState extends State<QuickConvertPage> {
  /// `late`: o construtor de [FfmpegService] chama `enableLogCallback`, um
  /// canal de plataforma que lança `MissingPluginException` em `flutter test`.
  /// Adiando a construção até o primeiro toque, a tela vazia fica testável.
  late final _ffmpeg = FfmpegService();

  bool _loading = false;
  VideoInfo? _video;

  /// Quadro do arquivo escolhido para a miniatura do cartão — `null` até
  /// ficar pronto (ou se não der para extrair), e aí o cartão mostra o
  /// ícone de arquivo.
  File? _thumbnail;
  QuickConvertFormat? _selected;

  /// Porcentagem da resolução original — 100% por padrão, então nenhum
  /// arquivo sai menor que o original sem a pessoa arrastar o slider.
  int _resolutionPercent = 100;

  /// Quantas vezes a animação toca no MP4 — só para GIF/WebP → MP4 (ver
  /// [_showsRepeat]). 1 é o arquivo como ele é.
  int _repeat = minQuickConvertRepeat;

  /// A régua "Repetições" só faz sentido saindo de uma animação (GIF/WebP)
  /// para vídeo: GIF e WebP de saída já repetem sozinhos, e um MP4 de origem
  /// não é uma animação em loop.
  bool get _showsRepeat =>
      _selected == QuickConvertFormat.mp4 &&
      (_sourceExtension == 'gif' || _sourceExtension == 'webp');

  /// Cabeçalho do GIF/WebP escolhido (`null` para MP4 ou se não deu para
  /// ler): diz se há transparência e qual o quadro mais curto do GIF.
  AnimationStructure? _structure;

  /// A seção "Fundo e borda" só aparece para GIF/WebP com transparência:
  /// num arquivo opaco a cor de fundo não teria onde aparecer.
  bool get _sourceHasAlpha => _structure?.hasTransparency ?? false;

  /// Fundo, margem e borda — começa neutro (nada muda na conversão) e volta
  /// ao padrão a cada arquivo novo. A cor inicial é a mesma que o MP4 já
  /// usava para achatar a transparência.
  late AnimationDecoration _decoration = _initialDecoration();

  /// Envolve a prévia: o conta-gotas da folha de cor amostra dela.
  final _previewKey = GlobalKey();

  static AnimationDecoration _initialDecoration() =>
      AnimationDecoration(backgroundColor: EditorDefaults.background);

  /// GIF e WebP guardam transparência; o MP4 não (lá só existe a cor).
  bool get _outputSupportsAlpha => _selected != QuickConvertFormat.mp4;

  @override
  void initState() {
    super.initState();
    _video = widget.initialVideo;
    _structure = widget.initialStructure;
  }

  /// Extensões de imagem que podem ser estáticas ou animadas — só para elas
  /// vale a pena decodificar o arquivo e conferir `frameCount` (ver
  /// [_isStaticImage]). Extensões de vídeo nunca entram aqui: o arquivo pode
  /// ser enorme, e `ui.instantiateImageCodec` exigiria ler tudo em memória só
  /// para falhar a decodificação.
  static const _imageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'bmp',
    'heic',
    'heif',
    'tif',
    'tiff',
    'gif',
    'webp',
  };

  /// Extensão do arquivo escolhido (sem o ponto, minúscula) — serve para o
  /// selo no cartão e para desmarcar a opção igual ao formato de origem:
  /// converter um arquivo para o próprio formato não faz sentido nesta tela.
  String get _sourceExtension {
    final name = _video?.fileName;
    if (name == null) return '';
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  /// O FFprobe trata uma foto parada (JPG/PNG/...) como um "vídeo" de um
  /// quadro só (por isso `probe()` não rejeita), mas converter isso para
  /// vídeo de verdade (MP4) não faz sentido e falha no FFmpeg — o app já
  /// tem uma tela própria para fotos ("Colocar moldura"). Mesma checagem de
  /// `frameCount` que `home_page.dart._pickPhoto` usa, só que invertida
  /// (aqui rejeita a estática, lá rejeitava a animada).
  Future<bool> _isStaticImage(String path) async {
    final extension = path.split('.').last.toLowerCase();
    if (!_imageExtensions.contains(extension)) return false;

    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final isStatic = codec.frameCount <= 1;
      codec.dispose();
      return isStatic;
    } catch (_) {
      // Não decodificou como imagem — não é uma foto estática, então segue
      // o fluxo normal (o probe() abaixo decide se o arquivo é utilizável).
      return false;
    }
  }

  /// Extrai um quadro do começo do arquivo (FFmpeg, pequeno) para a
  /// miniatura do cartão. Melhor esforço: sem ele, fica o ícone.
  Future<void> _loadThumbnail(VideoInfo video) async {
    // GIF/WebP: o próprio arquivo serve de miniatura (o Flutter mostra na
    // hora), sem esperar o FFmpeg.
    final ext = video.path.split('.').last.toLowerCase();
    if (ext == 'webp' || ext == 'gif') {
      if (mounted && identical(_video, video)) {
        setState(() => _thumbnail = File(video.path));
      }
      return;
    }
    final at = video.durationSeconds > 1 ? 0.5 : 0.0;
    File? frame;
    try {
      frame = await _ffmpeg.extractFrame(
        video: video,
        atSeconds: at,
        width: 240,
      );
    } catch (_) {
      frame = null;
    }
    // Só vale se o arquivo ainda é o mesmo (a pessoa pode ter trocado).
    if (!mounted || frame == null || !identical(_video, video)) return;
    setState(() => _thumbnail = frame);
  }

  Future<void> _pickFile() async {
    setState(() => _loading = true);

    try {
      // Só os formatos que esta tela converte: o seletor do sistema mostra
      // apenas MP4, GIF e WebP (o resto aparece apagado).
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: quickConvertSourceExtensions,
        dialogTitle: tr('Escolha um arquivo', 'Choose a file'),
      );

      final path = picked?.path;
      if (path == null) {
        if (mounted) setState(() => _loading = false);
        return;
      }

      if (await _isStaticImage(path)) {
        if (mounted) setState(() => _loading = false);
        _showPickError(
          tr(
            'Essa é uma foto parada, sem vídeo ou animação. "Converter formato" é para vídeos, GIF ou WebP animado — para fotos, use "Colocar moldura" na tela inicial.',
            'This is a still photo, with no video or animation. "Convert format" is for videos, GIFs or animated WebPs — for photos, use "Edit image" on the home screen.',
          ),
        );
        return;
      }

      // WebP animado: o FFmpeg do app não decodifica. Aqui só lemos o
      // cabeçalho (instantâneo); a conversão pesada para o intermediário
      // fica para quando tocar "Converter" (ver `animated_webp_source.dart`).
      final video =
          await readAnimatedWebpInfo(path) ??
          (await isAnimatedWebp(path)
              ? await probeAnimatedWebp(path, _ffmpeg)
              : await _ffmpeg.probe(path));
      // Só o cabeçalho (sem decodificar quadros): decide se a seção "Fundo e
      // borda" aparece. MP4 não tem transparência para ler.
      final extension = path.split('.').last.toLowerCase();
      final structure = extension == 'gif' || extension == 'webp'
          ? await readAnimationStructure(path)
          : null;
      if (!mounted) return;

      setState(() {
        _loading = false;
        _video = video;
        _thumbnail = null;
        // O chip do formato igual ao da origem vem desabilitado. Sem zerar a
        // escolha, quem pega GIF para um MP4 e depois troca para um arquivo
        // GIF fica com uma seleção apontando para o formato do próprio
        // arquivo.
        _selected = null;
        // Cada arquivo novo recomeça em 100%: um ajuste feito para o
        // arquivo anterior não devia sobreviver silenciosamente para o
        // próximo.
        _resolutionPercent = 100;
        _repeat = minQuickConvertRepeat;
        _structure = structure;
        _decoration = _initialDecoration();
      });
      _loadThumbnail(video);
    } on FfmpegException catch (e) {
      if (mounted) setState(() => _loading = false);
      _showPickError(e.message);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
      _showPickError(
        tr('Não foi possível abrir este arquivo.', 'Could not open this file.'),
      );
    }
  }

  /// Popup por cima desta mesma tela — em vez de um aviso fixo no layout,
  /// que ficava exibido até a próxima tentativa. Fechar o popup não navega
  /// nem reseta nada: quem já tinha um arquivo bom e tentou um inválido volta
  /// para o estado que tinha, não para a tela vazia.
  void _showPickError(String message) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          tr('Não é possível usar este arquivo', 'This file cannot be used'),
        ),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr('Entendi', 'Got it')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final video = _video;

    return Scaffold(
      appBar: AppBar(
        title: AppBarTitle(tr('Converter formato', 'Convert format')),
        actions: const [ThemeModeButton()],
      ),
      body: SafeArea(
        // Os dois estados têm a mesma estrutura, alinhada ao topo: anexar um
        // arquivo troca só o bloco de cima e liga os controles de baixo, que
        // nunca mudam de lugar.
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (video == null)
              _PickDropzone(
                loading: _loading,
                onTap: _loading ? null : _pickFile,
              )
            else ...[
              SourceFileCard(
                video: video,
                extension: _sourceExtension,
                thumbnail: _thumbnail,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _loading ? null : _pickFile,
                icon: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.folder_open_outlined),
                label: Text(
                  _loading
                      ? tr('Abrindo…', 'Opening…')
                      : tr('Escolher outro arquivo', 'Choose another file'),
                ),
              ),
              const SizedBox(height: 28),
              _resolutionSection(video),
            ],
            // Sem o botão contornado ocupando espaço, o estado vazio precisa
            // de um vão maior para o miolo não subir.
            SizedBox(height: video == null ? 40 : 28),
            Text(
              tr('Formato de saída', 'Output format'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final format in QuickConvertFormat.values)
                  ChoiceChip(
                    label: Text(format.label),
                    selected: _selected == format,
                    // Desligado enquanto não há arquivo, e desligado para o
                    // formato do próprio arquivo: converter algo para o
                    // formato que ele já tem não faz sentido aqui.
                    onSelected:
                        video == null || format.extension == _sourceExtension
                        ? null
                        : (value) =>
                              setState(() => _selected = value ? format : null),
                  ),
              ],
            ),
            if (video != null && _showsRepeat) ...[
              const SizedBox(height: 24),
              LoopRepeatSlider(
                repeat: _repeat,
                loopSeconds: video.durationSeconds,
                onChanged: (value) => setState(() => _repeat = value),
              ),
            ],
            if (video != null && _sourceHasAlpha) ...[
              const SizedBox(height: 28),
              _decorationSection(video),
            ],
            const SizedBox(height: 32),
            FilledButton.icon(
              // O `video == null` é redundante hoje (sem arquivo não dá para
              // marcar chip, e `_pickFile` zera a escolha), mas deixa a
              // garantia no próprio botão.
              onPressed: video == null || _selected == null
                  ? null
                  : () => showDialog<void>(
                      context: context,
                      // Só fecha pelos botões do próprio popup: tocar fora
                      // durante a conversão abandonaria o FFmpeg rodando.
                      barrierDismissible: false,
                      builder: (_) => _QuickConvertDialog(
                        video: video,
                        format: _selected!,
                        repeat: _showsRepeat ? _repeat : 1,
                        decoration: _sourceHasAlpha
                            ? _decoration.forOutput(
                                supportsAlpha: _outputSupportsAlpha,
                              )
                            : null,
                        shortestFrameMs: _structure?.shortestFrameMs,
                        targetWidth: ConversionSettings.dimensionsForPercent(
                          video,
                          _resolutionPercent,
                        ).$1,
                      ),
                    ),
              icon: const Icon(Icons.auto_fix_high_rounded),
              label: Text(tr('Converter', 'Convert')),
            ),
          ],
        ),
      ),
    );
  }

  /// Slider de resolução: 100% (o arquivo original) por padrão, e a única
  /// configuração que esta tela oferece — o resto (formato) continua sendo a
  /// única outra escolha. Reduzir gera um arquivo mais leve, ao custo de
  /// nitidez.
  Widget _resolutionSection(VideoInfo video) {
    final theme = Theme.of(context);
    final (contentWidth, contentHeight) =
        ConversionSettings.dimensionsForPercent(video, _resolutionPercent);
    // Com margem, o arquivo final cresce em volta da animação: o rótulo
    // mostra o tamanho que vai sair, não só o da animação.
    final (width, height) = _sourceHasAlpha
        ? _decoration.canvasSize(contentWidth, contentHeight)
        : (contentWidth, contentHeight);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              tr('Resolução', 'Resolution'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '$_resolutionPercent% · $width×$height px',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        Slider(
          min: ConversionSettings.minResolutionPercent.toDouble(),
          max: 100,
          divisions: 100 - ConversionSettings.minResolutionPercent,
          value: _resolutionPercent.toDouble(),
          // O balão que segue o dedo já mostra o tamanho em pixels, não só a
          // porcentagem — não precisa soltar o slider para ver o resultado.
          label: '$_resolutionPercent% · $width×$height',
          onChanged: (value) =>
              setState(() => _resolutionPercent = value.round()),
        ),
      ],
    );
  }

  /// Prévia ao vivo e controles de fundo, margem e borda — só para GIF/WebP
  /// com transparência ([_sourceHasAlpha]).
  Widget _decorationSection(VideoInfo video) {
    // A prévia mostra como o arquivo vai sair: no MP4, "Transparente" já
    // aparece na cor escolhida.
    final shown = _decoration.forOutput(supportsAlpha: _outputSupportsAlpha);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          key: _previewKey,
          child: DecorationPreview(
            file: File(video.path),
            contentWidth: video.width,
            contentHeight: video.height,
            decoration: shown,
          ),
        ),
        const SizedBox(height: 16),
        DecorationPanel(
          decoration: shown,
          outputSupportsAlpha: _outputSupportsAlpha,
          onChanged: (value) => setState(() {
            // No MP4 o interruptor de transparência não aparece: guarda o
            // resto sem apagar a escolha feita para GIF/WebP.
            _decoration = _outputSupportsAlpha
                ? value
                : value.copyWith(
                    transparentBackground: _decoration.transparentBackground,
                  );
          }),
          onPickBackgroundColor: () => _pickColor(
            title: tr('Cor do fundo', 'Background color'),
            selected: _decoration.backgroundColor,
            onSelected: (color) =>
                _decoration = _decoration.copyWith(backgroundColor: color),
          ),
          onPickBorderColor: () => _pickColor(
            title: tr('Cor da borda', 'Border color'),
            selected: _decoration.border.color,
            onSelected: (color) => _decoration = _decoration.copyWith(
              border: _decoration.border.copyWith(color: color),
            ),
          ),
        ),
      ],
    );
  }

  void _pickColor({
    required String title,
    required Color selected,
    required void Function(Color color) onSelected,
  }) {
    showFrameColorPicker(
      context: context,
      title: title,
      selectedColor: selected,
      onSelected: (color) => setState(() => onSelected(color)),
      // Esta tela não tem desfazer.
      onFirstChange: () {},
      previewImageBuilder: () => renderPreviewImage(context, _previewKey),
    );
  }
}

/// Área tracejada que convida a anexar o arquivo, no lugar do cartão de
/// informações enquanto não há nenhum escolhido. A área inteira é o alvo do
/// toque, não só o "+".
class _PickDropzone extends StatelessWidget {
  const _PickDropzone({required this.loading, required this.onTap});

  final bool loading;
  final VoidCallback? onTap;

  static const _radius = 22.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      // Mesmo raio dos Card do tema, para a área vazia e o cartão que a
      // substitui terem a mesma silhueta.
      color: scheme.primary.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(_radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(_radius),
        child: CustomPaint(
          painter: _DashedBorderPainter(
            color: scheme.primary.withValues(alpha: 0.55),
            radius: _radius,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: loading
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: scheme.onPrimary,
                          ),
                        )
                      : Icon(
                          Icons.add_rounded,
                          size: 22,
                          color: scheme.onPrimary,
                        ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        loading
                            ? tr('Abrindo…', 'Opening…')
                            : tr('Escolher arquivo', 'Choose file'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr('Vídeo, GIF ou WebP', 'Video, GIF or WebP'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Contorno tracejado de canto arredondado. O `_DashedLine` da tela inicial
/// não serve aqui: ele é uma fileira de quadradinhos, que não acompanha
/// curva. Este percorre o contorno com `computeMetrics` e desenha pedaços.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const _stroke = 1.6;
  static const _dash = 7.0;
  static const _gap = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;

    // Encolhe meio traço para dentro: o traço é centrado no caminho, então
    // sem isso metade dele cairia fora da área do widget.
    final rect = (Offset.zero & size).deflate(_stroke / 2);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + _dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// Em que ponto a conversão está. As três fases moram no mesmo popup, em
/// vez das duas telas cheias que o fluxo empilhava antes.
enum _ConvertPhase { converting, failed, done }

/// Popup que conduz a conversão do começo ao fim por cima da tela de
/// "Converter formato": progresso, erro e resultado sem nunca sair de onde
/// o arquivo e o formato foram escolhidos.
class _QuickConvertDialog extends StatefulWidget {
  const _QuickConvertDialog({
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
  State<_QuickConvertDialog> createState() => _QuickConvertDialogState();
}

class _QuickConvertDialogState extends State<_QuickConvertDialog> {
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
    final percent = (_progress * 100).clamp(0, 100).round();

    return [
      Center(
        child: SizedBox(
          width: 120,
          height: 120,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: CircularProgressIndicator(
                  // Sem progresso ainda, roda indefinido em vez de fingir 0%.
                  value: _progress > 0.01 ? _progress : null,
                  strokeWidth: 8,
                ),
              ),
              Text(
                '$percent%',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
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
          onPressed: () => _showLogs(context),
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

  void _showLogs(BuildContext context) {
    final logs = _errorLogs!;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Detalhes técnicos', 'Technical details')),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: SelectableText(
              logs,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: logs));
              if (dialogContext.mounted) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(content: Text(tr('Log copiado.', 'Log copied.'))),
                );
              }
            },
            child: Text(tr('Copiar', 'Copy')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr('Fechar', 'Close')),
          ),
        ],
      ),
    );
  }
}
