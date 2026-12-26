// Números do vídeo como a tela de edição os mostra.

/// Formata segundos como "Ns" ou "Mm Ns" quando passa de um minuto.
String formatSeconds(double seconds) {
  final minutes = seconds ~/ 60;
  final rest = seconds - minutes * 60;
  return minutes > 0
      ? '${minutes}m ${rest.toStringAsFixed(1)}s'
      : '${rest.toStringAsFixed(1)}s';
}

/// Formata a velocidade com no máximo duas casas decimais, sem zeros
/// desnecessários (1 em vez de 1.00, 1.5 em vez de 1.50). Arredondar antes
/// de formatar evita artefatos de ponto flutuante vindos dos passos do
/// slider (ex.: 1.9500000000000002).
String formatSpeed(double speed) {
  final rounded = (speed * 100).round() / 100;
  if (rounded == rounded.roundToDouble()) return '${rounded.round()}';
  var text = rounded.toStringAsFixed(2);
  if (text.endsWith('0')) text = text.substring(0, text.length - 1);
  return text;
}

/// Reduz "largura×altura" para a proporção "W:H" mais simples (ex.:
/// 1920×1080 → 16:9), usado para mostrar o formato original do vídeo.
String ratioLabel(int width, int height) {
  if (width <= 0 || height <= 0) return '$width×$height';
  int gcd(int a, int b) => b == 0 ? a : gcd(b, a % b);
  final g = gcd(width, height);
  return '${width ~/ g}:${height ~/ g}';
}
