import '../models/conversion_settings.dart';
import '../models/frame_settings.dart';
import '../models/video_info.dart';
import 'filter_graph.dart';
import 'input_args.dart';

/// Argumentos das saídas em cor cheia, sem paleta: WebP animado e MP4.
///
/// Os dois formatos usam a mesma composição (a mesma cadeia de filtros,
/// moldura e giro de [buildWebpArgs]/[buildWebpImageFramedArgs]); só o fim
/// da linha de comando muda — ver [streamEncodeArgs].

/// O fim da linha de comando para o formato de [settings]: [mp4EncodeArgs]
/// no MP4, [webpEncodeArgs] no WebP. O MP4 nunca tem alfa — a conversão já
/// chega aqui com "Fundo transparente" desligado nele
/// ([ConversionSettings.forOutput]).
List<String> streamEncodeArgs(
  ConversionSettings settings,
  VideoInfo video, {
  required bool hasAlpha,
  bool shortest = false,
  int? frameLimit,
}) => settings.format == OutputFormat.mp4
    ? mp4EncodeArgs(settings, video, shortest: shortest, frameLimit: frameLimit)
    : webpEncodeArgs(
        settings,
        hasAlpha: hasAlpha,
        shortest: shortest,
        frameLimit: frameLimit,
      );

/// Fim da linha de comando do MP4: H.264 pelo encoder de hardware do
/// Android (`h264_mediacodec`) — a variante LGPL do FFmpeg deste app não
/// traz `libx264`, o mesmo motivo de `FfmpegService.quickConvertVideoArgs`.
/// Sem áudio, `yuv420p` (o que todo player aceita) e `+faststart` para o
/// vídeo começar a tocar antes de baixar inteiro.
List<String> mp4EncodeArgs(
  ConversionSettings settings,
  VideoInfo video, {
  bool shortest = false,
  int? frameLimit,
}) {
  final (width, height) = settings.outputDimensions(video);
  return [
    '-map',
    '[out]',
    '-c:v',
    'h264_mediacodec',
    '-b:v',
    '${mp4Bitrate(width, height, settings.fps)}',
    '-pix_fmt',
    'yuv420p',
    '-an',
    if (shortest) '-shortest',
    if (frameLimit != null) ...['-frames:v', '$frameLimit'],
    '-movflags',
    '+faststart',
    '-f',
    'mp4',
  ];
}

/// Taxa de bits do MP4, em bits por segundo: ~0,15 bit por pixel por
/// quadro, com piso de 1 Mbps. O encoder de hardware não tem `-crf`, e sem
/// uma taxa explícita ele usa um padrão baixo demais para vídeo com texto e
/// moldura nítidos.
int mp4Bitrate(int width, int height, int fps) {
  final bits = (width * height * fps * 0.15).round();
  return bits < 1000000 ? 1000000 : bits;
}

/// Cauda de encode comum a todo caminho de WebP: um único passe, sem
/// paleta nenhuma. Diferente do GIF — que precisa de `palettegen`/
/// `paletteuse` em dois passes e, no caso transparente, do hack de
/// `reserve_transparent`/`alpha_threshold`/`-gifflags -transdiff` por só
/// suportar 1 bit de alfa —, o `libwebp` aceita cor cheia e alfa real em
/// 8 bits direto do grafo de composição (o mesmo usado pelo GIF). Por
/// isso [hasAlpha] só decide o `-pix_fmt` final, nada mais.
///
/// `-compression_level 2` (em vez do padrão `4` do próprio `libwebp`): essa
/// opção é o "method" do libwebp — quanto o codificador se esforça
/// procurando a melhor compressão. Não muda a qualidade visual (isso é só
/// `-quality`, acima), só troca tempo de CPU por tamanho de arquivo. Nunca
/// tinha sido ajustada de propósito aqui (diferente do caminho da
/// sequência de quadros da montagem, que sobe pra `6` com uma troca
/// documentada) — 4 era só o que sobrava de não setar nada. Baixar pra 2
/// acelera bastante a conversão, principalmente a montagem final do
/// contêiner WebP (`WebPAnimEncoderAssemble`), que roda tudo de uma vez no
/// final e é onde a demora "trava" mais se sente.
List<String> webpEncodeArgs(
  ConversionSettings settings, {
  required bool hasAlpha,
  bool shortest = false,
  int? frameLimit,
}) {
  return [
    '-map',
    '[out]',
    '-c:v',
    'libwebp',
    '-quality',
    '${settings.webpQuality}',
    '-compression_level',
    '2',
    '-pix_fmt',
    hasAlpha ? 'yuva420p' : 'yuv420p',
    '-loop',
    settings.loop ? '0' : '1',
    '-an',
    if (shortest) '-shortest',
    if (frameLimit != null) ...['-frames:v', '$frameLimit'],
    '-f',
    'webp',
  ];
}

/// Argumentos completos do FFmpeg para WebP animado sem moldura de imagem:
/// cobre tanto "sem moldura nenhuma" quanto moldura procedural (opaca ou
/// com fundo transparente). [maskPath] é a máscara de cantos arredondados
/// preparada por `FfmpegService._prepareMaskFile` — só é usada quando há moldura
/// procedural com fundo transparente; nos outros dois casos é ignorada.
///
/// Público (sem `_`) só para dar acesso direto aos testes de unidade —
/// [convert] continua sendo o único ponto de entrada em uso normal.
List<String> buildWebpArgs({
  required VideoInfo video,
  required ConversionSettings settings,
  required String outputPath,
  String? maskPath,
  int? frameLimit,
}) {
  // O `-map [out]` de [webpEncodeArgs] fixa o rótulo final, então quem muda
  // de nome quando há giro é o rótulo que o grafo produz — ver
  // [transformedInto].
  final (composed, tail) = transformedInto(settings.finalTransform, 'out');

  if (settings.frame.style == FrameStyle.none) {
    final filter = buildConversionVideoFilter(settings, video);
    return [
      ...clipInputArgs(settings, video),
      '-lavfi',
      '[0:v]$filter[$composed]$tail',
      ...streamEncodeArgs(
        settings,
        video,
        hasAlpha: false,
        frameLimit: frameLimit,
      ),
      outputPath,
    ];
  }

  if (maskPath == null || !settings.frame.transparentBackground) {
    // Moldura procedural opaca: [framedGraph] já entrega um canvas RGB
    // "achatado" (sem transparência nenhuma), então basta ir direto ao
    // encoder — nem o `alphamerge` externo do GIF é necessário aqui.
    final graph = framedGraph(settings, video, input: '0:v', output: composed);
    return [
      ...clipInputArgs(settings, video),
      '-lavfi',
      '$graph$tail',
      ...streamEncodeArgs(
        settings,
        video,
        hasAlpha: false,
        frameLimit: frameLimit,
      ),
      outputPath,
    ];
  }

  // Moldura procedural com fundo transparente: mesmo grafo/máscara de
  // [transparentGifArgs], mas sem o `split`/`palettegen`/`paletteuse` —
  // o `[alpha]` já é RGBA de verdade, então vira `[out]` direto.
  final graph = framedGraph(settings, video, input: '0:v', output: 'framed');
  return [
    ...clipInputArgs(settings, video),
    ...endlessStillInputArgs(settings, maskPath),
    '-lavfi',
    '$graph;'
        '[framed]format=rgba,setpts=PTS-STARTPTS[framed_rgba];'
        '[1:v]format=gray,fps=${settings.fps},'
        'setpts=PTS-STARTPTS[mask_gray];'
        '[framed_rgba][mask_gray]alphamerge=shortest=1[$composed]$tail',
    ...streamEncodeArgs(
      settings,
      video,
      hasAlpha: true,
      frameLimit: frameLimit,
    ),
    outputPath,
  ];
}

/// Argumentos completos do FFmpeg para WebP animado com moldura de imagem.
/// Reaproveita [imageFramedGraph] — que já entrega alfa real via
/// `alphamerge` quando "Fundo transparente" está ligado — e, como em
/// [buildWebpArgs], dispensa paleta: o grafo vai direto para o `libwebp`.
///
/// Mantém o `-shortest` global que o [buildImageFramedGifArgs] também usa: a
/// arte é uma entrada infinita (`-loop 1`), e por segurança (builds de
/// FFmpeg que não propagam EOF por todos os filtros complexos) a saída é
/// encerrada junto com o fluxo de vídeo.
///
/// Público (sem `_`) só para dar acesso direto aos testes de unidade —
/// [convert] continua sendo o único ponto de entrada em uso normal.
List<String> buildWebpImageFramedArgs({
  required VideoInfo video,
  required ConversionSettings settings,
  required String artPath,
  required String outputPath,
  int? frameLimit,
}) {
  final transparent = settings.frame.transparentBackground;
  final (composed, tail) = transformedInto(settings.finalTransform, 'out');
  final graph = imageFramedGraph(
    settings,
    video,
    input: '0:v',
    artInput: '1:v',
    needsAreaMask: transparent,
    output: composed,
  );

  return [
    ...clipInputArgs(settings, video),
    ...endlessStillInputArgs(settings, artPath),
    '-lavfi',
    '$graph$tail',
    ...streamEncodeArgs(
      settings,
      video,
      hasAlpha: transparent,
      shortest: true,
      frameLimit: frameLimit,
    ),
    outputPath,
  ];
}

/// WebP **parado** a partir de um PNG ([inputPng]) — a exportação em WebP de
/// "Editar SVG" (o Flutter só codifica PNG). Um quadro só (`-frames:v 1`),
/// `libwebp` com perda na mesma qualidade 92 da montagem e `yuva420p` para
/// a transparência do PNG continuar transparente.
List<String> stillWebpArgs({
  required String inputPng,
  required String outputPath,
}) => [
  '-y',
  '-i',
  inputPng,
  '-frames:v',
  '1',
  '-c:v',
  'libwebp',
  '-quality',
  '92',
  '-compression_level',
  '4',
  '-pix_fmt',
  'yuva420p',
  '-an',
  '-f',
  'webp',
  outputPath,
];
