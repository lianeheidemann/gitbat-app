import '../../app/language_controller.dart';
import 'dart:async';
import 'dart:io';
import 'dart:ui' show Color, Size;

import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_video/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_video/return_code.dart';
import 'package:ffmpeg_kit_flutter_new_video/statistics.dart';
import 'package:ffmpeg_kit_flutter_new_video/stream_information.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import '../models/color_adjustments.dart';
import '../models/conversion_settings.dart';
import '../models/frame_settings.dart';
import '../models/image_frame.dart';
import '../models/quick_convert_format.dart';
import '../models/size_estimate.dart';
import '../models/video_info.dart';
import 'ffmpeg_primitives.dart';
import 'filter_graph.dart';
import 'gif_args.dart';
import 'mp4_rotation.dart';
import 'probe_parsing.dart';
import 'webp_args.dart';
import '../painting/frame_painter.dart';
import '../services/size_estimator.dart';
import '../services/text_overlay_render.dart';

/// Resultado de uma conversão bem-sucedida: o arquivo GIF e seus metadados.
class ConversionResult {
  const ConversionResult({
    required this.file,
    required this.bytes,
    required this.width,
    required this.height,
    required this.frames,
    required this.elapsed,
    required this.format,
  });

  final File file;
  final int bytes;
  final int width;
  final int height;
  final int frames;
  final Duration elapsed;
  final OutputFormat format;

  String get formattedSize => SizeEstimate.formatBytes(bytes);
}

/// Erro de uma operação do FFmpeg/FFprobe, com mensagem amigável em
/// português e, opcionalmente, os logs brutos para depuração.
class FfmpegException implements Exception {
  FfmpegException(this.message, {this.logs = ''});

  final String message;
  final String logs;

  @override
  String toString() => 'FfmpegException: $message';
}

/// Envolve o FFmpeg: leitura de metadados, medição de amostra e conversão.
///
/// Toda a montagem de linha de comando vive aqui, para que a calibração e a
/// conversão final usem *exatamente* a mesma cadeia de filtros — é isso que
/// faz a estimativa medida bater com o resultado.
class FfmpegService {
  FfmpegService() {
    // Sem isso a saída do FFmpeg vai para o log do sistema e polui o Logcat.
    FFmpegKitConfig.enableLogCallback((_) {});
  }

  int? _activeSessionId;
  bool _cancelled = false;

  // ------------------------------------------------------------------
  // Metadados
  // ------------------------------------------------------------------

  /// Lê os metadados do vídeo em [path] (dimensões, duração, fps, bitrate,
  /// codec e rotação) usando o FFprobe. Lança [FfmpegException] se o
  /// arquivo não existir, não puder ser lido ou não tiver faixa de vídeo.
  Future<VideoInfo> probe(String path) async {
    final file = File(path);
    if (!file.existsSync()) {
      throw FfmpegException(
        tr('Arquivo não encontrado: $path', 'File not found: $path'),
      );
    }

    final session = await FFprobeKit.getMediaInformation(path);
    final info = session.getMediaInformation();
    if (info == null) {
      throw FfmpegException(
        tr(
          'Não foi possível ler este arquivo. Ele pode estar corrompido ou em um formato não suportado.',
          'Could not read this file. It may be corrupted or in an unsupported format.',
        ),
        logs: await session.getAllLogsAsString() ?? '',
      );
    }

    final streams = info.getStreams();
    final video = streams.cast<StreamInformation?>().firstWhere(
      (s) => s?.getType() == 'video',
      orElse: () => null,
    );
    if (video == null) {
      throw FfmpegException(
        tr(
          'Este arquivo não tem faixa de vídeo.',
          'This file has no video track.',
        ),
      );
    }

    final width = video.getWidth() ?? 0;
    final height = video.getHeight() ?? 0;
    if (width <= 0 || height <= 0) {
      throw FfmpegException(
        tr(
          'Não foi possível descobrir o tamanho do vídeo.',
          'Could not find out the video size.',
        ),
      );
    }

    final duration =
        double.tryParse(info.getDuration() ?? '') ?? durationFrom(video) ?? 0;
    if (duration <= 0) {
      throw FfmpegException(
        tr(
          'Não foi possível descobrir a duração do vídeo.',
          'Could not find out the video duration.',
        ),
      );
    }

    // Desempate, não substituto: quando o FFprobe informa uma rotação, ela
    // vale. O leitor do container só entra quando o FFprobe não informou
    // nada — existe vídeo de celular cuja rotação está só na matriz de
    // exibição do MP4, e tratá-lo como sem rotação deixa um vídeo gravado
    // em pé achatado na prévia e na exportação.
    final probeRotation = rotationOf(video);
    final rotation = probeRotation != 0
        ? probeRotation
        : (await readMp4Rotation(path) ?? 0);

    return VideoInfo(
      path: path,
      fileName: path.split('/').last,
      rawWidth: width,
      rawHeight: height,
      durationSeconds: duration,
      frameRate: frameRateOf(video),
      bitrateBps: int.tryParse(info.getBitrate() ?? '') ?? 0,
      fileSizeBytes: file.lengthSync(),
      codec: video.getCodec() ?? 'desconhecido',
      rotationDegrees: rotation,
    );
  }

  /// Cadeia de filtros da conversão — ver `filter_graph.dart`.
  String buildVideoFilter(ConversionSettings settings, VideoInfo video) =>
      buildConversionVideoFilter(settings, video);

  /// Filtros de brilho/contraste/saturação/temperatura — ver
  /// `filter_graph.dart`.
  @visibleForTesting
  List<String> colorAdjustFilters(ColorAdjustments adjustments) =>
      buildColorAdjustFilters(adjustments);

  Future<String?> _prepareImageFrameArt({
    required ConversionSettings settings,
    required VideoInfo video,
    required Directory dir,
    required String stamp,
  }) async {
    final asset = settings.frame.imageFrame;
    if (asset == null) return null;

    final (canvasWidth, canvasHeight) = settings.imageFrameCanvasDimensions(
      video,
    );
    final bytes = switch (asset.source) {
      ImageFrameSource.bundledSvg => await rasterizeSvgAsset(
        asset.svgAssetPath!,
        canvasWidth,
        canvasHeight,
      ),
      ImageFrameSource.importedSvg => await rasterizeSvgFile(
        asset.imageFilePath!,
        canvasWidth,
        canvasHeight,
      ),
      ImageFrameSource.importedImage => await rasterizeImportedImage(
        asset.imageFilePath!,
        canvasWidth,
        canvasHeight,
      ),
    };

    final path = '${dir.path}/moldura_img_$stamp.png';
    await File(path).writeAsBytes(bytes);
    return path;
  }

  /// Sobrepõe `FrameSettings.texts` no arquivo já pronto em [outputPath] —
  /// um segundo passo simples por cima do resultado final (que já saiu com
  /// moldura/recorte/cor aplicados), em vez de acrescentar mais uma entrada/
  /// `overlay` dentro de cada grafo de composição (que já são vários e
  /// complexos o bastante — ver [framedGraph]/[imageFramedGraph]/
  /// [paletteGenArgs]). Os textos não animam, então a camada é um único PNG
  /// estático (ver `text_overlay_render.dart`), sobreposto a cada quadro do
  /// arquivo de saída; para o GIF, a paleta é recalculada depois da mistura
  /// pelo mesmo motivo de [paletteGenArgs]/[paletteUseArgs] — os textos
  /// podem trazer cores que a paleta original não reservou. Sem efeito
  /// nenhum (nem um arquivo temporário criado) quando não há texto algum.
  Future<void> _applyTextOverlay({
    required String outputPath,
    required ConversionSettings settings,
    required VideoInfo video,
    required Directory dir,
    required String stamp,
  }) async {
    final texts = settings.frame.texts;
    final stickers = settings.frame.stickers;
    if (texts.isEmpty && stickers.isEmpty) return;

    final (width, height) = settings.outputDimensions(video);
    final layerBytes = await renderTextOverlayLayer(
      texts,
      width,
      height,
      stickers: stickers,
    );
    final layerPath = '${dir.path}/texto_$stamp.png';
    await File(layerPath).writeAsBytes(layerBytes);

    final format = settings.format;
    final mergedPath =
        '${dir.path}/texto_merge_$stamp.${settings.format.extension}';
    // Só existe transparência de verdade a preservar com uma moldura
    // (procedural ou de imagem) que a deixou ligada — sem moldura nenhuma o
    // resultado já sai sempre opaco (mesma condição de [webpArgs]/
    // [paletteGenArgs]).
    final transparent =
        settings.frame.transparentBackground &&
        (settings.frame.hasImageFrame ||
            settings.frame.style != FrameStyle.none);

    try {
      final args = format != OutputFormat.gif
          ? [
              '-y',
              '-i',
              outputPath,
              '-loop',
              '1',
              '-i',
              layerPath,
              '-lavfi',
              '[0:v]format=rgba[base];'
                  '[base][1:v]overlay=0:0:shortest=1[out]',
              ...streamEncodeArgs(settings, video, hasAlpha: transparent),
              mergedPath,
            ]
          : [
              '-y',
              '-i',
              outputPath,
              '-loop',
              '1',
              '-i',
              layerPath,
              '-lavfi',
              '[0:v]format=rgba[base];'
                  '[base][1:v]overlay=0:0:shortest=1[merged];'
                  '[merged]split=2[palette_source][gif_source];'
                  '[palette_source]palettegen=max_colors=${settings.colors}'
                  ':stats_mode=${settings.palette.statsMode}'
                  '${transparent ? ':reserve_transparent=1' : ''}[palette];'
                  '[gif_source][palette]paletteuse='
                  'dither=${settings.dither.ffmpegValue}'
                  '${transparent ? ':alpha_threshold=128' : ''}[out]',
              '-map',
              '[out]',
              '-loop',
              settings.loop ? '0' : '-1',
              '-an',
              mergedPath,
            ];
      await _run(
        args,
        step: tr(
          'texto sobre o ${settings.format.shortLabel}',
          'text over the ${settings.format.shortLabel}',
        ),
      );

      final merged = File(mergedPath);
      if (!merged.existsSync() || merged.lengthSync() == 0) {
        throw FfmpegException(
          tr(
            'Não foi possível desenhar o texto sobre o resultado.',
            'Could not draw the text over the result.',
          ),
        );
      }
      await merged.copy(outputPath);
    } finally {
      _deleteQuietly(layerPath);
      _deleteQuietly(mergedPath);
    }
  }

  /// Argumentos do GIF dentro de moldura de imagem — ver `gif_args.dart`.
  @visibleForTesting
  List<String> imageFramedGifArgs({
    required VideoInfo video,
    required ConversionSettings settings,
    required String artPath,
    required String outputPath,
    int? frameLimit,
  }) => buildImageFramedGifArgs(
    video: video,
    settings: settings,
    artPath: artPath,
    outputPath: outputPath,
    frameLimit: frameLimit,
  );

  /// Argumentos do WebP animado — ver `webp_args.dart`.
  @visibleForTesting
  List<String> webpArgs({
    required VideoInfo video,
    required ConversionSettings settings,
    required String outputPath,
    String? maskPath,
    int? frameLimit,
  }) => buildWebpArgs(
    video: video,
    settings: settings,
    outputPath: outputPath,
    maskPath: maskPath,
    frameLimit: frameLimit,
  );

  /// Argumentos do WebP dentro de moldura de imagem — ver `webp_args.dart`.
  @visibleForTesting
  List<String> webpImageFramedArgs({
    required VideoInfo video,
    required ConversionSettings settings,
    required String artPath,
    required String outputPath,
    int? frameLimit,
  }) => buildWebpImageFramedArgs(
    video: video,
    settings: settings,
    artPath: artPath,
    outputPath: outputPath,
    frameLimit: frameLimit,
  );

  Future<String?> _prepareMaskFile({
    required ConversionSettings settings,
    required VideoInfo video,
    required Directory dir,
    required String stamp,
  }) async {
    final frame = settings.frame;
    if (frame.style == FrameStyle.none ||
        frame.imageFrame != null ||
        !frame.transparentBackground) {
      return null;
    }

    final (canvasWidth, canvasHeight) = settings.outputDimensions(video);
    final outerRadius = FrameGeometry.of(
      Size(canvasWidth.toDouble(), canvasHeight.toDouble()),
      frame,
    ).outerRadius;

    final bytes = await rasterizeCornerMask(
      canvasWidth,
      canvasHeight,
      outerRadius,
    );
    final path = '${dir.path}/mascara_$stamp.png';
    await File(path).writeAsBytes(bytes);
    return path;
  }

  Future<ConversionResult> convert({
    required VideoInfo video,
    required ConversionSettings settings,
    void Function(double progress)? onProgress,
  }) async {
    _cancelled = false;
    final stopwatch = Stopwatch()..start();
    // No MP4, "Fundo transparente" sai com a cor do fundo — daqui em diante
    // a conversão só vê a moldura como ela vai para o arquivo.
    settings = settings.forOutput;

    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final palettePath = '${dir.path}/paleta_$stamp.png';
    // WebP e MP4: cor cheia, sem paleta — mesma composição, só o encoder
    // muda (ver `webp_args.dart`).
    final fullColor = settings.format != OutputFormat.gif;
    final outputPath =
        '${dir.path}/${settings.format.extension}_$stamp.${settings.format.extension}';

    final totalMs = settings.outputDurationSeconds * 1000;
    String? maskPath;
    String? frameArtPath;

    try {
      if (settings.frame.imageFrame != null) {
        frameArtPath = await _prepareImageFrameArt(
          settings: settings,
          video: video,
          dir: dir,
          stamp: '$stamp',
        );
        await _run(
          fullColor
              ? webpImageFramedArgs(
                  video: video,
                  settings: settings,
                  artPath: frameArtPath!,
                  outputPath: outputPath,
                )
              : imageFramedGifArgs(
                  video: video,
                  settings: settings,
                  artPath: frameArtPath!,
                  outputPath: outputPath,
                ),
          onTimeMs: (ms) => onProgress?.call(_ratio(ms, totalMs)),
          step: tr(
            'montagem do ${settings.format.shortLabel} com moldura de imagem',
            'assembly of the ${settings.format.shortLabel} with an image frame',
          ),
        );
        var output = File(outputPath);
        if (!output.existsSync() || output.lengthSync() == 0) {
          throw FfmpegException(
            tr(
              'O arquivo saiu vazio. Tente outro trecho do vídeo.',
              'The file came out empty. Try another part of the video.',
            ),
          );
        }
        await _applyTextOverlay(
          outputPath: outputPath,
          settings: settings,
          video: video,
          dir: dir,
          stamp: '$stamp',
        );
        output = File(outputPath);
        onProgress?.call(1.0);

        final (width, height) = settings.outputDimensions(video);
        return ConversionResult(
          file: output,
          bytes: output.lengthSync(),
          width: width,
          height: height,
          frames: settings.frameCount,
          elapsed: stopwatch.elapsed,
          format: settings.format,
        );
      }

      maskPath = await _prepareMaskFile(
        settings: settings,
        video: video,
        dir: dir,
        stamp: '$stamp',
      );

      if (fullColor) {
        await _run(
          webpArgs(
            video: video,
            settings: settings,
            outputPath: outputPath,
            maskPath: maskPath,
          ),
          onTimeMs: (ms) => onProgress?.call(_ratio(ms, totalMs)),
          step: tr(
            'montagem do ${settings.format.shortLabel}',
            '${settings.format.shortLabel} assembly',
          ),
        );
      } else if (maskPath != null && settings.frame.transparentBackground) {
        await _run(
          transparentGifArgs(
            video: video,
            settings: settings,
            maskPath: maskPath,
            outputPath: outputPath,
          ),
          onTimeMs: (ms) => onProgress?.call(_ratio(ms, totalMs)),
          step: tr('montagem do GIF transparente', 'transparent GIF assembly'),
        );
      } else {
        await _run(
          paletteGenArgs(
            video: video,
            settings: settings,
            palettePath: palettePath,
            maskPath: maskPath,
          ),
          onTimeMs: (ms) => onProgress?.call(_ratio(ms, totalMs) * 0.35),
          step: tr('geração da paleta', 'palette generation'),
        );

        await _run(
          paletteUseArgs(
            video: video,
            settings: settings,
            palettePath: palettePath,
            outputPath: outputPath,
            maskPath: maskPath,
          ),
          onTimeMs: (ms) => onProgress?.call(0.35 + _ratio(ms, totalMs) * 0.65),
          step: tr('montagem do GIF', 'GIF assembly'),
        );
      }

      var output = File(outputPath);
      if (!output.existsSync() || output.lengthSync() == 0) {
        throw FfmpegException(
          tr(
            'O arquivo saiu vazio. Tente outro trecho do vídeo.',
            'The file came out empty. Try another part of the video.',
          ),
        );
      }
      await _applyTextOverlay(
        outputPath: outputPath,
        settings: settings,
        video: video,
        dir: dir,
        stamp: '$stamp',
      );
      output = File(outputPath);
      onProgress?.call(1.0);

      final (width, height) = settings.outputDimensions(video);
      return ConversionResult(
        file: output,
        bytes: output.lengthSync(),
        width: width,
        height: height,
        frames: settings.frameCount,
        elapsed: stopwatch.elapsed,
        format: settings.format,
      );
    } finally {
      _activeSessionId = null;
      _deleteQuietly(palettePath);
      if (maskPath != null) _deleteQuietly(maskPath);
      if (frameArtPath != null) _deleteQuietly(frameArtPath);
    }
  }

  /// Converte [video] para [format], sem nenhuma configuração exposta —
  /// usado pela tela "Converter formato" (`quick_convert_*`), que é um
  /// recurso à parte de "Editar vídeo": só troca de formato, arquivo inteiro,
  /// sem corte/moldura/qualidade.
  ///
  /// GIF/WebP: monta um [ConversionSettings] fixo (arquivo inteiro, largura
  /// escolhida do mesmo jeito que [ConversionSettings.recommendedFor], sem
  /// ampliar) e reaproveita [convert] — mesmo pipeline de paleta/WebP já
  /// usado por "Editar vídeo" (com a mesma correção de velocidade do WebP).
  ///
  /// MP4: linha de comando própria ([quickConvertVideoArgs]) — só limita a
  /// largura (nunca amplia) e codifica o áudio quando existir. As áreas
  /// transparentes de um GIF ou WebP saem com [background]. [repeat] é
  /// quantas vezes a animação toca no MP4 (1 = uma vez só, como o arquivo
  /// original); só vale para o MP4 — GIF/WebP já repetem sozinhos.
  Future<File> quickConvert({
    required VideoInfo video,
    required QuickConvertFormat format,
    required int targetWidth,
    Color background = const Color(0xFFFFFFFF),
    int repeat = 1,
    void Function(double progress)? onProgress,
  }) async {
    if (format.isAnimatedImage) {
      final settings = ConversionSettings(
        startSeconds: 0,
        endSeconds: video.durationSeconds,
        targetWidth: targetWidth,
        format: format == QuickConvertFormat.gif
            ? OutputFormat.gif
            : OutputFormat.webp,
      );
      final result = await convert(
        video: video,
        settings: settings,
        onProgress: onProgress,
      );
      return result.file;
    }

    _cancelled = false;
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final outputPath =
        '${dir.path}/${format.extension}_$stamp.${format.extension}';
    final width = targetWidth;
    final plays = clampQuickConvertRepeat(repeat);
    // Com repetições o FFmpeg relata o tempo do arquivo inteiro, já somado.
    final totalMs = video.durationSeconds * 1000 * plays;

    try {
      await _run(
        quickConvertVideoArgs(
          video: video,
          format: format,
          width: width,
          outputPath: outputPath,
          background: background,
          repeat: plays,
        ),
        onTimeMs: (ms) => onProgress?.call(_ratio(ms, totalMs)),
        step: tr(
          'conversão para ${format.label}',
          'conversion to ${format.label}',
        ),
      );
      onProgress?.call(1.0);

      final output = File(outputPath);
      if (!output.existsSync() || output.lengthSync() == 0) {
        throw FfmpegException(
          tr('O arquivo saiu vazio.', 'The file came out empty.'),
        );
      }
      return output;
    } finally {
      _activeSessionId = null;
    }
  }

  /// Linha de comando de conversão para MP4, usada por [quickConvert].
  /// Público (sem `_`) só para os testes de unidade.
  ///
  /// Usa `h264_mediacodec` (o encoder de hardware do Android) em vez de
  /// `libx264` — este app usa a variante LGPL do FFmpeg
  /// (`ffmpeg_kit_flutter_new_video`, ver `docs/pt-Br/LICENCAS.md`), que não
  /// traz nenhum codec H.264 por software (GPL). Por ser um encoder de
  /// hardware, não aceita `-preset`/`-crf` (específicos do `libx264`).
  ///
  /// O que segura a qualidade, já que não há `-crf`:
  ///  - `-b:v` explícito ([mp4Bitrate], a mesma conta do MP4 de "Editar
  ///    vídeo"). Sem ele o FFmpeg entrega ao encoder o padrão de 200 kb/s,
  ///    e era isso que borrava o resultado — sobretudo de WebP e GIF, que
  ///    costumam ser texto e interface com bordas nítidas;
  ///  - a conversão para YUV feita aqui, com `lanczos` + arredondamento
  ///    exato e a matriz BT.709, e as mesmas etiquetas BT.709 no arquivo —
  ///    sem elas a conversão automática usava BT.601 e o player lia como
  ///    BT.709, desviando as cores;
  ///  - GIF e WebP ([_hasAlphaSource]) achatados sobre [background]: o
  ///    H.264 não tem alfa, e o que fica por baixo de um pixel transparente
  ///    (quase sempre preto) aparecia como fundo e como borda suja.
  ///
  /// [repeat] > 1 põe `-stream_loop <repeat - 1>` **antes** do `-i` (é uma
  /// opção de entrada): o FFmpeg relê o arquivo do começo essa quantidade de
  /// vezes, e o MP4 sai com a animação tocando [repeat] vezes seguidas. Vale
  /// tanto para o `.gif` quanto para o `.mov` intermediário do WebP
  /// animado. (Se algum dia o demuxer de GIF não aceitar voltar ao começo,
  /// a alternativa é o filtro `loop=loop=<repeat - 1>:size=<quadros>`.)
  @visibleForTesting
  List<String> quickConvertVideoArgs({
    required VideoInfo video,
    required QuickConvertFormat format, // só mp4 chega aqui hoje
    required int width,
    required String outputPath,
    Color background = const Color(0xFFFFFFFF),
    int repeat = 1,
  }) {
    final plays = clampQuickConvertRepeat(repeat);
    final height = video.width <= 0
        ? evenAtLeast2(width)
        : evenAtLeast2(width * video.height / video.width);
    final fps = video.frameRate > 0 ? video.frameRate.clamp(1.0, 60.0) : 30.0;
    const toYuv =
        'scale=flags=lanczos+accurate_rnd+full_chroma_int:'
        'out_color_matrix=bt709:out_range=tv,format=yuv420p';
    final resize =
        'scale=$width:$height:flags=lanczos+accurate_rnd+full_chroma_int';
    return [
      '-y',
      if (plays > 1) ...['-stream_loop', '${plays - 1}'],
      '-i',
      video.path,
      if (_hasAlphaSource(video)) ...[
        '-filter_complex',
        '[0:v]$resize,format=rgba,split=2[bg][fg];'
            '[bg]drawbox=x=0:y=0:w=iw:h=ih:'
            'color=${ffmpegColor(background)}:t=fill[bg_solid];'
            // `format=rgb`: compõe em RGB, como a moldura do vídeo, para a
            // borda suave do alfa não passar antes pela subamostragem.
            '[bg_solid][fg]overlay=0:0:format=rgb,$toYuv[out]',
        '-map',
        '[out]',
        // O `?` deixa o áudio opcional: GIF e WebP nunca têm.
        '-map',
        '0:a?',
      ] else ...[
        '-vf',
        '$resize:out_color_matrix=bt709:out_range=tv,'
            'format=yuv420p',
      ],
      '-c:v',
      'h264_mediacodec',
      '-b:v',
      '${mp4Bitrate(width, height, fps.round())}',
      '-pix_fmt',
      'yuv420p',
      '-colorspace',
      'bt709',
      '-color_primaries',
      'bt709',
      '-color_trc',
      'bt709',
      '-color_range',
      'tv',
      '-c:a',
      'aac',
      '-b:a',
      '128k',
      '-movflags',
      '+faststart+write_colr',
      '-f',
      'mp4',
      outputPath,
    ];
  }

  /// GIF ou WebP animado (este já como o `.mov` intermediário, ver
  /// `animated_webp_source.dart`): os dois formatos de origem que podem ter
  /// transparência.
  static bool _hasAlphaSource(VideoInfo video) =>
      video.codec == 'gif' || video.codec == 'webp';

  /// Teto abaixo de 100% enquanto a sessão do FFmpeg ainda não terminou de
  /// verdade — sobretudo no WebP, o `-f webp` do FFmpeg relata os quadros
  /// (o que move essa razão via `onTimeMs`) bem antes da compressão de
  /// verdade + montagem do contêiner (`WebPAnimEncoderAssemble`) acabarem,
  /// numa chamada só, bloqueante, no final. Sem este teto a barra parecia
  /// chegar em ~100% e travar/arrastar. O salto pra 100% de verdade
  /// acontece só depois, no `onProgress?.call(1.0)` que já existe logo após
  /// cada `_run` (ver `convert`) — este teto não muda o tempo real nenhum,
  /// só evita que a barra "minta" que já terminou antes de terminar.
  static const _inProgressCeiling = 0.92;

  double _ratio(double ms, double totalMs) => totalMs <= 0
      ? 0
      : (ms / totalMs).clamp(0.0, _inProgressCeiling).toDouble();

  Future<void> _run(
    List<String> arguments, {
    required String step,
    void Function(double ms)? onTimeMs,
  }) async {
    // Um Cancelar tocado entre dois comandos (ou enquanto o Flutter prepara
    // a moldura e o texto) não tem sessão para parar: vale aqui.
    if (_cancelled) throw _cancelledException();
    final completer = Completer<void>();

    final session = await FFmpegKit.executeWithArgumentsAsync(
      arguments,
      (session) async {
        final code = await session.getReturnCode();
        if (ReturnCode.isSuccess(code)) {
          completer.complete();
        } else if (ReturnCode.isCancel(code)) {
          completer.completeError(_cancelledException());
        } else {
          completer.completeError(
            FfmpegException(
              tr(
                'O FFmpeg falhou durante a $step.',
                'FFmpeg failed during $step.',
              ),
              logs: await session.getAllLogsAsString() ?? '',
            ),
          );
        }
      },
      (_) {},
      (Statistics statistics) {
        onTimeMs?.call(statistics.getTime().toDouble());
      },
    );

    final sessionId = session.getSessionId();
    _activeSessionId = sessionId;
    // Cancelado enquanto a sessão nascia, antes de haver um id para parar.
    // Sem esperar: quem chamou precisa estar ouvindo o fim da sessão.
    if (_cancelled && sessionId != null) {
      unawaited(FFmpegKit.cancel(sessionId));
    }
    return completer.future;
  }

  static FfmpegException _cancelledException() =>
      FfmpegException(tr('Conversão cancelada.', 'Conversion cancelled.'));

  /// Junta quadros RGBA crus ([width]×[height], um atrás do outro) num
  /// `.mov` com codec PNG — sem perda e com transparência — a [fps] quadros
  /// por segundo. É o intermediário do WebP animado em "Converter formato":
  /// o FFmpeg desta build não sabe decodificar WebP animado, então o Flutter
  /// decodifica os quadros e o resto do app trabalha em cima deste arquivo
  /// (ver `animated_webp_source.dart`).
  ///
  /// [writeFrames] escreve os quadros no `IOSink` recebido. Primeiro tenta
  /// por um pipe do FFmpegKit (sem arquivo intermediário e sem esperar o
  /// último quadro para começar); se o pipe falhar, chama [writeFrames] de
  /// novo para um arquivo cru em [scratchDir]. Crus, e não PNGs, porque
  /// codificar PNG quadro a quadro no Flutter era o que deixava a abertura
  /// lenta.
  Future<void> rawRgbaToMov({
    required int width,
    required int height,
    required double fps,
    required String outputPath,
    required String scratchDir,
    required Future<void> Function(IOSink sink) writeFrames,
  }) async {
    // Sem zerar `_cancelled`: um Cancelar tocado enquanto os quadros ainda
    // eram preparados tem que valer aqui também.
    final step = tr('leitura do WebP animado', 'animated WebP reading');
    List<String> args(String input) => rawRgbaToMovArgs(
      input: input,
      width: width,
      height: height,
      fps: fps,
      outputPath: outputPath,
    );

    String? pipe;
    try {
      pipe = await FFmpegKitConfig.registerNewFFmpegPipe();
    } catch (_) {
      pipe = null;
    }
    if (pipe != null) {
      final pipePath = pipe;
      try {
        final done = _run(args(pipePath), step: step);
        Future<void> write() async {
          final sink = File(pipePath).openWrite();
          try {
            await writeFrames(sink);
          } finally {
            await sink.close();
          }
          await done;
        }

        // Se o FFmpeg falhar antes de ler o pipe, a escrita ficaria parada
        // para sempre esperando um leitor — o erro dele encerra a espera.
        await Future.any([write(), done.then((_) => Completer<void>().future)]);
        return;
      } catch (_) {
        // Cancelado: nada de recomeçar pelo arquivo abaixo (era o que
        // deixava o app parado depois do Cancelar).
        if (_cancelled) throw _cancelledException();
        // Senão, cai para o arquivo abaixo.
      } finally {
        unawaited(FFmpegKitConfig.closeFFmpegPipe(pipePath).catchError((_) {}));
      }
    }

    final rawPath = '$scratchDir/quadros.rgba';
    final sink = File(rawPath).openWrite();
    try {
      await writeFrames(sink);
    } finally {
      await sink.close();
    }
    try {
      await _run(args(rawPath), step: step);
    } finally {
      _deleteQuietly(rawPath);
    }
  }

  /// Codifica uma sequência de PNGs numerados (`.../quadro_%05d.png`, gerada
  /// por `collage_animation.dart`) num GIF ou WebP animado.
  ///
  /// GIF: mesmo par `palettegen`/`paletteuse` do caminho de vídeo, com
  /// `reserve_transparent`/`alpha_threshold` — a montagem pode ter fundo
  /// transparente, e o GIF só suporta 1 bit de alfa. Em **duas passadas**
  /// (paleta num arquivo, depois o GIF): num passo só, o `split` segurava
  /// todos os quadros crus na memória até o `palettegen` terminar — com
  /// centenas de quadros grandes isso passava de 1 GB e o Android fechava
  /// o app. WebP: um passe só no `libwebp`, que aceita alfa de verdade (ver
  /// [webpEncodeArgs]).
  ///
  /// Os argumentos são montados por [collageSequenceArgs], separado para os
  /// testes poderem conferir a linha de comando sem rodar o FFmpeg.
  Future<File> encodeCollageSequence({
    required String framePattern,
    required int fps,
    required String outputPath,
    required bool webp,
    int colors = 256,
    bool loop = true,
    int? frameCount,
    void Function(double progress)? onProgress,
  }) async {
    // Com o número de quadros dá para transformar o tempo já codificado
    // (relatado pelo FFmpeg em ms de mídia) em fração — sem isso a barra
    // ficaria parada durante toda a codificação.
    final totalMs = (frameCount ?? 0) > 0 && fps > 0
        ? frameCount! * 1000 / fps
        : 0.0;
    final palettePath = collagePalettePath(outputPath);
    // GIF: 40% da barra para a paleta, o resto para o GIF.
    final paletteShare = webp ? 0.0 : 0.4;
    if (!webp) {
      await _run(
        collagePaletteArgs(
          framePattern: framePattern,
          fps: fps,
          palettePath: palettePath,
          colors: colors,
        ),
        step: tr('paleta da montagem', 'collage palette'),
        onTimeMs: onProgress == null || totalMs <= 0
            ? null
            : (ms) => onProgress(_ratio(ms, totalMs) * paletteShare),
      );
    }
    try {
      await _run(
        collageSequenceArgs(
          framePattern: framePattern,
          fps: fps,
          outputPath: outputPath,
          webp: webp,
          loop: loop,
          palettePath: palettePath,
        ),
        step: tr('exportação da montagem', 'collage export'),
        // Mesmo teto de [_ratio] usado por [convert] — sem ele a barra
        // também parece travar perto do fim no WebP da montagem, pelo mesmo
        // motivo (a montagem do contêiner WebPAnimEncoderAssemble roda numa
        // chamada bloqueante só, depois do último quadro já ter sido
        // "reportado").
        onTimeMs: onProgress == null || totalMs <= 0
            ? null
            : (ms) => onProgress(
                paletteShare + _ratio(ms, totalMs) * (1 - paletteShare),
              ),
      );
    } finally {
      _deleteQuietly(palettePath);
    }
    onProgress?.call(1.0);

    final output = File(outputPath);
    if (!output.existsSync() || output.lengthSync() == 0) {
      throw FfmpegException(
        tr('O arquivo saiu vazio.', 'The file came out empty.'),
      );
    }
    return output;
  }

  /// Linha de comando de [encodeCollageSequence]. Público (sem `_`) só para
  /// os testes de unidade.
  @visibleForTesting
  List<String> collageSequenceArgs({
    required String framePattern,
    required int fps,
    required String outputPath,
    required bool webp,
    bool loop = true,
    String? palettePath,
  }) {
    final input = ['-y', '-framerate', '$fps', '-i', framePattern];
    if (webp) {
      return [
        ...input,
        '-c:v',
        'libwebp',
        // 92 no lugar de 85: a montagem costuma ter arte com linhas finas e
        // texto, onde 85 deixava halo visível em volta das bordas. Quem
        // resolve isso é só o -quality — o -compression_level (o "method"
        // do libwebp) não muda qualidade visual nenhuma, só troca tempo de
        // CPU por tamanho de arquivo (mesmo comentário em
        // [webpEncodeArgs]), por isso fica no mesmo 2 do caminho principal
        // em vez de um 6 que só deixava a montagem final do contêiner WebP
        // mais lenta sem ganho nenhum.
        '-quality',
        '92',
        '-compression_level',
        '2',
        '-pix_fmt',
        'yuva420p',
        '-loop',
        loop ? '0' : '1',
        '-an',
        '-f',
        'webp',
        outputPath,
      ];
    }
    // Segunda passada do GIF: a paleta já está pronta num arquivo, então
    // cada quadro é convertido e escrito na hora, sem acumular nada.
    return [
      ...input,
      '-i',
      palettePath ?? collagePalettePath(outputPath),
      '-lavfi',
      // sierra2_4a no lugar de bayer: o padrão quadriculado do bayer
      // aparecia em áreas lisas (parede, pele) da montagem. A difusão de
      // erro dá degradê mais limpo; em troca pode "fervilhar" um pouco
      // entre quadros, o que quase não se nota numa montagem de fotos.
      '[0:v][1:v]paletteuse=dither=sierra2_4a:alpha_threshold=128',
      '-gifflags',
      '-transdiff',
      '-loop',
      loop ? '0' : '-1',
      '-f',
      'gif',
      outputPath,
    ];
  }

  /// Primeira passada do GIF da montagem: só a paleta (256 cores, com uma
  /// reservada para transparência), num PNG em [palettePath]. O
  /// `palettegen` lê os quadros um a um e guarda só a contagem de cores.
  @visibleForTesting
  List<String> collagePaletteArgs({
    required String framePattern,
    required int fps,
    required String palettePath,
    int colors = 256,
  }) => [
    '-y',
    '-framerate',
    '$fps',
    '-i',
    framePattern,
    '-vf',
    'palettegen=max_colors=$colors:reserve_transparent=1',
    palettePath,
  ];

  /// Onde fica a paleta temporária do GIF de [outputPath].
  static String collagePalettePath(String outputPath) =>
      '$outputPath.paleta.png';

  /// Converte o PNG [inputPng] num WebP parado em [outputPath] — a
  /// exportação em WebP de "Editar SVG" (ver [stillWebpArgs]).
  Future<File> encodeStillWebp({
    required String inputPng,
    required String outputPath,
  }) async {
    _cancelled = false;
    try {
      await _run(
        stillWebpArgs(inputPng: inputPng, outputPath: outputPath),
        step: tr('codificação do WebP', 'WebP encoding'),
      );
    } finally {
      _activeSessionId = null;
    }
    final output = File(outputPath);
    if (!output.existsSync() || output.lengthSync() == 0) {
      throw FfmpegException(
        tr('O arquivo saiu vazio.', 'The file came out empty.'),
      );
    }
    return output;
  }

  /// `true` depois de [cancel] — quem escreve quadros para o FFmpeg (ver
  /// [rawRgbaToMov]) consulta para parar na hora.
  bool get isCancelled => _cancelled;

  /// Esquece um [cancel] anterior, para quem reaproveita o serviço num
  /// trabalho de vários passos (a exportação da montagem). [convert],
  /// [quickConvert] e [encodeStillWebp] já começam assim.
  void clearCancel() => _cancelled = false;

  Future<void> cancel() async {
    _cancelled = true;
    final id = _activeSessionId;
    if (id != null) {
      await FFmpegKit.cancel(id);
    }
  }

  Future<ComplexityProfile> calibrate({
    required VideoInfo video,
    required ConversionSettings settings,
    int sampleCount = 2,
    void Function(double progress)? onProgress,
  }) async {
    final duration = settings.sourceDurationSeconds;
    if (duration <= 0) return ComplexityProfile.fallback;

    // O modelo de estimativa de tamanho é específico da paleta/LZW do GIF
    // (ver size_estimator.dart) — não existe um equivalente para WebP ainda,
    // e a UI já não chama calibrate() para WebP (ver editor_page.dart). Essa
    // guarda evita rodar a amostragem em GIF por engano caso algum caminho
    // esquecido chame calibrate() com um formato WebP.
    if (settings.format != OutputFormat.gif) {
      return SizeEstimator.profileFromSource(video);
    }

    final minWindow = 5 / settings.fps * settings.speed;
    var window = duration / 4;
    if (window < minWindow) window = minWindow;
    if (window > 1.0) window = 1.0;
    if (window > duration) window = duration;

    final positions = _samplePositions(
      start: settings.startSeconds,
      duration: duration,
      window: window,
      count: sampleCount,
    );

    final dir = await getTemporaryDirectory();
    final profiles = <ComplexityProfile>[];

    final maskPath = await _prepareMaskFile(
      settings: settings,
      video: video,
      dir: dir,
      stamp: 'calib_${DateTime.now().millisecondsSinceEpoch}',
    );
    final frameArtPath = await _prepareImageFrameArt(
      settings: settings,
      video: video,
      dir: dir,
      stamp: 'calib_${DateTime.now().millisecondsSinceEpoch}',
    );

    try {
      for (var i = 0; i < positions.length; i++) {
        final sample = settings.copyWith(
          startSeconds: positions[i],
          endSeconds: positions[i] + window,
        );

        final stamp = '${DateTime.now().millisecondsSinceEpoch}_$i';
        final palettePath = '${dir.path}/amostra_$stamp.png';
        final gifPath = '${dir.path}/amostra_$stamp.gif';
        final firstFramePath = '${dir.path}/amostra_${stamp}_q1.gif';

        try {
          Future<void> measure(List<String> args) =>
              _run(args, step: tr('medição', 'measurement'));

          // O mesmo GIF da conversão final, inteiro ou só o primeiro quadro.
          List<String> gifArgs(String outputPath, {int? frameLimit}) {
            if (frameArtPath != null) {
              return imageFramedGifArgs(
                video: video,
                settings: sample,
                artPath: frameArtPath,
                outputPath: outputPath,
                frameLimit: frameLimit,
              );
            }
            if (maskPath != null && sample.frame.transparentBackground) {
              return transparentGifArgs(
                video: video,
                settings: sample,
                maskPath: maskPath,
                outputPath: outputPath,
                frameLimit: frameLimit,
              );
            }
            return paletteUseArgs(
              video: video,
              settings: sample,
              palettePath: palettePath,
              outputPath: outputPath,
              maskPath: maskPath,
              frameLimit: frameLimit,
            );
          }

          // Só o caminho sem arte nem máscara lê a paleta de um arquivo à
          // parte; os outros a geram dentro do próprio grafo.
          final paletteInGraph =
              frameArtPath != null ||
              (maskPath != null && sample.frame.transparentBackground);
          if (!paletteInGraph) {
            await measure(
              paletteGenArgs(
                video: video,
                settings: sample,
                palettePath: palettePath,
                maskPath: maskPath,
              ),
            );
          }
          await measure(gifArgs(gifPath));
          await measure(gifArgs(firstFramePath, frameLimit: 1));

          final gif = File(gifPath);
          final firstFrame = File(firstFramePath);
          if (gif.existsSync() &&
              gif.lengthSync() > 0 &&
              firstFrame.existsSync() &&
              firstFrame.lengthSync() > 0) {
            profiles.add(
              SizeEstimator.calibrate(
                measuredBytes: gif.lengthSync(),
                firstFrameBytes: firstFrame.lengthSync(),
                sampleSettings: sample,
                video: video,
              ),
            );
          }
        } on FfmpegException {
          // Uma amostra inválida não deve interromper as demais medições.
        } finally {
          _activeSessionId = null;
          _deleteQuietly(palettePath);
          _deleteQuietly(gifPath);
          _deleteQuietly(firstFramePath);
          onProgress?.call((i + 1) / positions.length);
        }
      }
    } finally {
      if (maskPath != null) _deleteQuietly(maskPath);
      if (frameArtPath != null) _deleteQuietly(frameArtPath);
    }

    if (profiles.isEmpty) return SizeEstimator.profileFromSource(video);
    return SizeEstimator.combineSamples(profiles);
  }

  List<double> _samplePositions({
    required double start,
    required double duration,
    required double window,
    required int count,
  }) {
    final safeCount = count < 1 ? 1 : count;
    final fractions = switch (safeCount) {
      1 => const [0.4],
      2 => const [0.2, 0.6],
      _ => const [0.1, 0.45, 0.75],
    };

    final maxStart = start + duration - window;
    return fractions.take(safeCount).map((f) {
      final position = start + duration * f;
      return position > maxStart
          ? (maxStart < start ? start : maxStart)
          : position;
    }).toList();
  }

  Future<File?> extractFrame({
    required VideoInfo video,
    required double atSeconds,
    int width = 720,
  }) async {
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/quadro_${DateTime.now().millisecondsSinceEpoch}.jpg';

    try {
      await _run([
        '-y',
        '-ss',
        ffmpegSeconds(atSeconds),
        '-i',
        video.path,
        '-frames:v',
        '1',
        '-vf',
        'scale=$width:-2:flags=lanczos',
        '-q:v',
        '3',
        path,
      ], step: tr('extração de quadro', 'frame extraction'));
    } on FfmpegException {
      return null;
    } finally {
      _activeSessionId = null;
    }

    final file = File(path);
    return file.existsSync() ? file : null;
  }

  void _deleteQuietly(String path) {
    try {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    } on FileSystemException {
      // A limpeza é de melhor esforço; o arquivo temporário pode já ter sumido.
    }
  }
}

/// Argumentos de [FfmpegService.rawRgbaToMov], separados para os testes
/// conferirem a linha de comando sem rodar o FFmpeg. PNG com compressão
/// leve: sem perda e com alfa, e bem mais rápido de gravar que o padrão.
List<String> rawRgbaToMovArgs({
  required String input,
  required int width,
  required int height,
  required double fps,
  required String outputPath,
}) => [
  '-y',
  '-f',
  'rawvideo',
  '-pix_fmt',
  'rgba',
  '-s',
  '${width}x$height',
  '-framerate',
  filterNumber(fps),
  '-i',
  input,
  '-c:v',
  'png',
  '-compression_level',
  '1',
  '-pix_fmt',
  'rgba',
  outputPath,
];
