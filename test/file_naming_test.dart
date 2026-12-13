import 'package:flutter_test/flutter_test.dart';
import 'package:gitbat/core/services/file_naming.dart';

// O nome que a pessoa digita antes de salvar passa por aqui.

void main() {
  const fallback = 'GitBat_20261213_101530';

  test('nome sugerido é o nome automático, sem extensão', () {
    expect(
      defaultFileBaseName(DateTime(2026, 12, 13, 10, 15, 30)),
      'GitBat_20261213_101530',
    );
  });

  test('mantém um nome comum, com acento e espaço no meio', () {
    expect(
      sanitizeFileName('Férias na praia', fallback: fallback),
      'Férias na praia',
    );
  });

  test('troca caracteres proibidos por _', () {
    expect(
      sanitizeFileName(r'a/b\c:d*e?f"g<h>i|j', fallback: fallback),
      'a_b_c_d_e_f_g_h_i_j',
    );
  });

  test('tira espaços e pontos das pontas', () {
    expect(sanitizeFileName('  .foto.  ', fallback: fallback), 'foto');
  });

  test('vazio (ou só espaços) volta para o nome sugerido', () {
    expect(sanitizeFileName('', fallback: fallback), fallback);
    expect(sanitizeFileName('   ', fallback: fallback), fallback);
    expect(sanitizeFileName('...', fallback: fallback), fallback);
  });

  test('a extensão digitada junto não duplica', () {
    expect(
      sanitizeFileName('capa.PNG', fallback: fallback, extension: 'png'),
      'capa',
    );
    expect(
      sanitizeFileName('capa.gif', fallback: fallback, extension: 'png'),
      'capa.gif',
    );
  });

  test('corta nomes longos demais', () {
    final long = 'a' * 300;
    expect(
      sanitizeFileName(long, fallback: fallback).length,
      maxFileBaseNameLength,
    );
  });

  test('withExtension junta o ponto só quando há extensão', () {
    expect(withExtension('capa', 'png'), 'capa.png');
    expect(withExtension('capa', ''), 'capa');
  });
}
