import 'output_service.dart';

/// Regras do nome que a pessoa digita antes de salvar (ver
/// `core/ui/file_name_dialog.dart`). Funções puras, sem Flutter, para os
/// testes de unidade.

/// Tamanho máximo do nome, sem a extensão. O Android aceita 255 bytes no
/// nome inteiro; 120 caracteres deixa folga para a extensão e para os
/// caracteres acentuados, que ocupam mais de um byte.
const maxFileBaseNameLength = 120;

/// Caracteres que o Android/MediaStore e o seletor de arquivos recusam (ou
/// que mudariam de pasta, como `/`), mais os de controle.
final _forbidden = RegExp(r'[\\/:*?"<>|\x00-\x1F\x7F]');

/// Nome sugerido no campo, sem extensão: `GitBat_AAAAMMDD_HHMMSS` — o mesmo
/// nome automático de antes, que a pessoa pode apagar e trocar.
String defaultFileBaseName(DateTime when) =>
    OutputService.brandedFileName('', when);

/// Limpa o que a pessoa digitou: troca caracteres proibidos por `_`, tira
/// espaços e pontos das pontas (um nome terminado em ponto vira extensão
/// estranha), tira a [extension] se ela foi digitada junto e corta no
/// [maxFileBaseNameLength]. Vazio no fim devolve [fallback].
String sanitizeFileName(
  String raw, {
  required String fallback,
  String extension = '',
}) {
  var name = raw.trim();
  if (extension.isNotEmpty &&
      name.toLowerCase().endsWith('.${extension.toLowerCase()}')) {
    name = name.substring(0, name.length - extension.length - 1);
  }
  name = name.replaceAll(_forbidden, '_');
  name = name.replaceAll(RegExp(r'^[\s.]+|[\s.]+$'), '');
  if (name.length > maxFileBaseNameLength) {
    name = name.substring(0, maxFileBaseNameLength).trimRight();
  }
  return name.isEmpty ? fallback : name;
}

/// [base] com `.extension` no fim (sem ponto quando [extension] é vazia).
String withExtension(String base, String extension) =>
    extension.isEmpty ? base : '$base.$extension';
