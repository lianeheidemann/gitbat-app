import '../../app/editor_defaults.dart';
import '../../app/language_controller.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/models/animation_decoration.dart';
import '../../core/models/conversion_settings.dart';
import '../../core/models/quick_convert_format.dart';
import '../../core/models/video_info.dart';
import '../../core/ffmpeg/ffmpeg_service.dart';
import '../../core/services/animation_transparency.dart';
import '../../core/ui/app_bar_title.dart';
import '../../core/ui/frame/frame_color_row.dart';
import 'widgets/decoration_panel.dart';
import 'widgets/decoration_preview.dart';
import 'widgets/loop_repeat_slider.dart';
import 'widgets/pick_dropzone.dart';
import 'widgets/quick_convert_dialog.dart';
import 'widgets/source_file_card.dart';
import '../../core/ui/theme_mode_button.dart';
import '../../core/services/animated_webp_source.dart';

/// Extensões que "Converter formato" aceita como origem.
const quickConvertSourceExtensions = ['mp4', 'gif', 'webp'];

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
  /// tem uma tela própria para fotos ("Editar imagem"). Mesma checagem de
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
            'Essa é uma foto parada, sem vídeo ou animação. "Converter formato" é para vídeos, GIF ou WebP animado — para fotos, use "Editar imagem" na tela inicial.',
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
      unawaited(_loadThumbnail(video));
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
              PickDropzone(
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
                      builder: (_) => QuickConvertDialog(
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
