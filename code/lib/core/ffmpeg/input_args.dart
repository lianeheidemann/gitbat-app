import '../models/conversion_settings.dart';
import '../models/video_info.dart';
import 'ffmpeg_primitives.dart';

/// Entradas (`-i`) comuns às linhas de comando de conversão — ver
/// `gif_args.dart` e `webp_args.dart`.

/// Começo de toda conversão: sobrescrever a saída e ler só o trecho escolhido
/// de [video]. O corte vem antes do `-i` para o FFmpeg pular direto até ele,
/// em vez de decodificar o vídeo desde o início.
List<String> clipInputArgs(ConversionSettings settings, VideoInfo video) => [
  '-y',
  '-ss',
  ffmpegSeconds(settings.startSeconds),
  '-t',
  ffmpegSeconds(settings.sourceDurationSeconds),
  '-i',
  video.path,
];

/// A imagem parada [path] repetida como um fluxo sem fim, na taxa de quadros
/// da saída. Quem usa precisa encerrar a saída junto com o vídeo
/// (`shortest`).
List<String> endlessStillInputArgs(ConversionSettings settings, String path) =>
    ['-loop', '1', '-framerate', '${settings.fps}', '-i', path];

/// A imagem parada [path] repetida só pela duração da saída.
List<String> timedStillInputArgs(ConversionSettings settings, String path) => [
  '-loop',
  '1',
  '-t',
  ffmpegSeconds(settings.outputDurationSeconds),
  '-i',
  path,
];
