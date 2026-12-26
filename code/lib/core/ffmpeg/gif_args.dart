import '../models/conversion_settings.dart';
import '../models/frame_settings.dart';
import '../models/video_info.dart';
import 'filter_graph.dart';
import 'input_args.dart';

/// Argumentos das saídas em GIF: geração e uso da paleta, GIF com fundo
/// transparente e GIF dentro de uma moldura de imagem.

/// A paleta é só uma contagem de cores: girar ou espelhar não muda nenhuma
/// delas, então [FrameSettings.finalTransform] não entra aqui — só nos
/// caminhos que produzem quadros de verdade.
List<String> paletteGenArgs({
  required VideoInfo video,
  required ConversionSettings settings,
  required String palettePath,
  String? maskPath,
}) {
  if (settings.frame.style == FrameStyle.none) {
    final filter = buildConversionVideoFilter(settings, video);
    return [
      ...clipInputArgs(settings, video),
      '-vf',
      '$filter,palettegen=max_colors=${settings.colors}'
          ':stats_mode=${settings.palette.statsMode}',
      '-frames:v',
      '1',
      palettePath,
    ];
  }

  final transparent = settings.frame.transparentBackground;
  final graph = framedGraph(settings, video, input: '0:v', output: 'framed');
  final reserve = transparent ? ':reserve_transparent=1' : '';
  final paletteLabel = transparent ? 'alpha' : 'framed';
  final maskStage = transparent
      ? ';[framed][1:v]alphamerge[$paletteLabel]'
      : '';

  return [
    ...clipInputArgs(settings, video),
    if (maskPath != null) ...timedStillInputArgs(settings, maskPath),
    '-lavfi',
    '$graph$maskStage;'
        '[$paletteLabel]palettegen=max_colors=${settings.colors}'
        ':stats_mode=${settings.palette.statsMode}$reserve',
    '-frames:v',
    '1',
    palettePath,
  ];
}

List<String> paletteUseArgs({
  required VideoInfo video,
  required ConversionSettings settings,
  required String palettePath,
  required String outputPath,
  String? maskPath,
  int? frameLimit,
}) {
  final newPalette = settings.palette == PaletteMode.perFrame ? ':new=1' : '';

  if (settings.frame.style == FrameStyle.none) {
    final filter = buildConversionVideoFilter(settings, video);
    final (label, tail) = transformedTail(settings.finalTransform, 'v');
    return [
      ...clipInputArgs(settings, video),
      '-i',
      palettePath,
      '-lavfi',
      '[0:v]$filter[v]$tail;'
          '[$label][1:v]paletteuse=dither=${settings.dither.ffmpegValue}'
          ':diff_mode=rectangle$newPalette',
      ...gifOutputArgs(settings, outputPath, frameLimit: frameLimit),
    ];
  }

  final transparent = settings.frame.transparentBackground;
  final graph = framedGraph(settings, video, input: '0:v', output: 'framed');
  final composed = transparent ? 'alpha' : 'framed';
  final maskStage = transparent ? ';[framed][2:v]alphamerge[$composed]' : '';
  final (useLabel, tail) = transformedTail(settings.finalTransform, composed);
  final alphaThreshold = transparent ? ':alpha_threshold=128' : '';

  return [
    ...clipInputArgs(settings, video),
    '-i',
    palettePath,
    if (maskPath != null) ...timedStillInputArgs(settings, maskPath),
    '-lavfi',
    '$graph$maskStage$tail;'
        '[$useLabel][1:v]paletteuse=dither=${settings.dither.ffmpegValue}'
        ':diff_mode=rectangle$newPalette$alphaThreshold',
    ...gifOutputArgs(
      settings,
      outputPath,
      keepFullFrames: transparent,
      frameLimit: frameLimit,
    ),
  ];
}

/// Para GIF transparente, gera e aplica a paleta dentro do mesmo grafo.
/// Isso evita a segunda sessão com vídeo + paleta PNG + máscara, que é a
/// etapa que estava falhando no Android ao usar "Fundo transparente".
List<String> transparentGifArgs({
  required VideoInfo video,
  required ConversionSettings settings,
  required String maskPath,
  required String outputPath,
  int? frameLimit,
}) {
  final graph = framedGraph(settings, video, input: '0:v', output: 'framed');
  final newPalette = settings.palette == PaletteMode.perFrame ? ':new=1' : '';
  final (source, tail) = transformedTail(settings.finalTransform, 'alpha');

  return [
    ...clipInputArgs(settings, video),
    ...endlessStillInputArgs(settings, maskPath),
    '-lavfi',
    '$graph;'
        '[framed]format=rgba,setpts=PTS-STARTPTS[framed_rgba];'
        '[1:v]format=gray,fps=${settings.fps},'
        'setpts=PTS-STARTPTS[mask_gray];'
        '[framed_rgba][mask_gray]alphamerge=shortest=1[alpha]$tail;'
        '[$source]split=2[palette_source][gif_source];'
        '[palette_source]palettegen=max_colors=${settings.colors}'
        ':stats_mode=${settings.palette.statsMode}'
        ':reserve_transparent=1[palette];'
        '[gif_source][palette]paletteuse=dither=${settings.dither.ffmpegValue}'
        ':diff_mode=rectangle$newPalette:alpha_threshold=128[out]',
    '-map',
    '[out]',
    ...gifOutputArgs(
      settings,
      outputPath,
      keepFullFrames: true,
      frameLimit: frameLimit,
    ),
  ];
}

List<String> buildImageFramedGifArgs({
  required VideoInfo video,
  required ConversionSettings settings,
  required String artPath,
  required String outputPath,
  int? frameLimit,
}) {
  final transparent = settings.frame.transparentBackground;
  final graph = imageFramedGraph(
    settings,
    video,
    input: '0:v',
    artInput: '1:v',
    needsAreaMask: transparent,
    output: 'framed',
  );
  final newPalette = settings.palette == PaletteMode.perFrame ? ':new=1' : '';
  final reserve = transparent ? ':reserve_transparent=1' : '';
  final alphaThreshold = transparent ? ':alpha_threshold=128' : '';
  final (source, tail) = transformedTail(settings.finalTransform, 'framed');

  return [
    ...clipInputArgs(settings, video),
    ...endlessStillInputArgs(settings, artPath),
    '-lavfi',
    '$graph$tail;'
        '[$source]split=2[palette_source][gif_source];'
        '[palette_source]palettegen=max_colors=${settings.colors}'
        ':stats_mode=${settings.palette.statsMode}$reserve[palette];'
        '[gif_source][palette]paletteuse=dither=${settings.dither.ffmpegValue}'
        ':diff_mode=rectangle$newPalette$alphaThreshold[out]',
    '-map',
    '[out]',
    // As entradas da arte e da máscara são infinitas; encerra a saída junto
    // com o fluxo de vídeo, mesmo em builds do FFmpeg que não propagam o EOF
    // através de todos os filtros complexos.
    ...gifOutputArgs(
      settings,
      outputPath,
      shortest: true,
      keepFullFrames: transparent,
      frameLimit: frameLimit,
    ),
  ];
}

/// Fim da linha de comando de todo GIF: repetição, sem áudio e o muxer.
///
/// [keepFullFrames] desliga o reaproveitamento de pixels do muxer do GIF,
/// que marca os idênticos ao quadro anterior como "transparentes" para
/// economizar espaço, contando com o descarte (disposal) do quadro anterior
/// para redesenhá-los depois. Num GIF transparente, toda a área estática da
/// moldura acaba marcada assim — e visualizadores que não implementam esse
/// descarte corretamente (vários apps de galeria e mensagens) pintam essa
/// área com a cor reservada para transparência, que sai verde. Desligar
/// mantém cada quadro completo e correto sozinho.
List<String> gifOutputArgs(
  ConversionSettings settings,
  String outputPath, {
  bool keepFullFrames = false,
  bool shortest = false,
  int? frameLimit,
}) => [
  '-loop',
  settings.loop ? '0' : '-1',
  '-an',
  if (shortest) '-shortest',
  if (frameLimit != null) ...['-frames:v', '$frameLimit'],
  if (keepFullFrames) ...['-gifflags', '-transdiff'],
  '-f',
  'gif',
  outputPath,
];
