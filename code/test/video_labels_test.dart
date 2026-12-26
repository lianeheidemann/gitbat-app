import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/features/video/video_labels.dart';

void main() {
  test('segundos: só passa a mostrar minutos a partir de um', () {
    expect(formatSeconds(0), '0.0s');
    expect(formatSeconds(59.94), '59.9s');
    expect(formatSeconds(60), '1m 0.0s');
    expect(formatSeconds(135.5), '2m 15.5s');
  });

  test('velocidade: até duas casas, sem zeros sobrando', () {
    expect(formatSpeed(1), '1');
    expect(formatSpeed(1.5), '1.5');
    expect(formatSpeed(0.25), '0.25');
    // Sobra de ponto flutuante dos passos do slider.
    expect(formatSpeed(1.9500000000000002), '1.95');
  });

  test('proporção: a fração mais simples, ou o tamanho quando não há', () {
    expect(ratioLabel(1920, 1080), '16:9');
    expect(ratioLabel(1080, 1080), '1:1');
    expect(ratioLabel(0, 1080), '0×1080');
  });
}
