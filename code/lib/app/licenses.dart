import 'package:flutter/foundation.dart';

/// Registra o aviso de licença do FFmpeg na tela de licenças do app.
///
/// A LGPL exige três coisas de quem distribui um binário fechado ligado a
/// uma biblioteca LGPL: dizer que a usa, dizer sob qual licença, e apontar
/// onde obter o código-fonte dela. Como o FFmpeg entra aqui como biblioteca
/// dinâmica (.so dentro do APK), o requisito de "permitir a substituição da
/// biblioteca" já está atendido pela própria forma de empacotamento.
///
/// Chame [registerThirdPartyLicenses] no `main()`. O texto aparece em
/// *Sobre → Licenças*, que é onde a revisão da Play Store procura.
void registerThirdPartyLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['FFmpeg'],
      'Este aplicativo usa o FFmpeg (https://ffmpeg.org), licenciado sob a '
      'GNU Lesser General Public License (LGPL) versão 2.1 ou posterior.\n\n'
      'O FFmpeg é usado nesta build SEM nenhum componente sob licença GPL '
      '(x264, x265, xvid e vid.stab não estão incluídos). A build inclui '
      'libwebp, dav1d, libvpx e libtheora — todas bibliotecas com licença '
      'permissiva/LGPL, sem nenhum componente GPL.\n\n'
      'O código-fonte do FFmpeg está disponível em '
      'https://github.com/FFmpeg/FFmpeg e o texto completo da LGPL em '
      'https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html\n\n'
      'As bibliotecas do FFmpeg são distribuídas neste aplicativo como '
      'bibliotecas compartilhadas (.so), sem modificações.',
    );

    yield const LicenseEntryWithLineBreaks(
      ['ffmpeg-kit-flutter-new'],
      'Empacotamento do FFmpeg para Flutter (variante "_video"), '
      'licenciado sob a GNU Lesser General Public License (LGPL) versão '
      '3.0.\n\n'
      'Código-fonte: https://github.com/sk3llo/ffmpeg_kit_flutter\n'
      'Texto da licença: https://www.gnu.org/licenses/lgpl-3.0.html',
    );

    yield const LicenseEntryWithLineBreaks(
      ['libwebp'],
      'Biblioteca de codificação WebP usada pelo FFmpeg para gerar o WebP '
      'animado, desenvolvida pelo Google e licenciada sob uma licença '
      'permissiva estilo BSD (não é GPL nem LGPL).\n\n'
      'Código-fonte: https://chromium.googlesource.com/webm/libwebp',
    );

    yield const LicenseEntryWithLineBreaks(
      ['Fontes do texto'],
      'Fontes incluídas sem modificações, todas sob a SIL Open Font License '
      '1.1 (https://openfontlicense.org), obtidas do Google Fonts '
      '(https://github.com/google/fonts):\n\n'
      'Abril Fatface — Copyright (c) 2011, TypeTogether\n\n'
      'Anton — Copyright 2020 The Anton Project Authors\n\n'
      'Audiowide — Copyright (c) 2012, Brian J. Bonislawsky DBA Astigmatic\n\n'
      'Bangers — Copyright 2010 The Bangers Project Authors\n\n'
      'Bebas Neue — Copyright 2019 The Bebas Neue Project Authors\n\n'
      'Creepster — Copyright (c) 2011, Font Diner, Inc\n\n'
      'Pacifico — Copyright 2018 The Pacifico Project Authors\n\n'
      'Patrick Hand — Copyright (c) 2010-2012 Patrick Wagesreiter\n\n'
      'Playfair Display — Copyright 2017 The Playfair Display Project '
      'Authors\n\n'
      'Poppins — Copyright 2020 The Poppins Project Authors\n\n'
      'Press Start 2P — Copyright 2012 The Press Start 2P Project Authors\n\n'
      'Space Mono — Copyright 2016 The Space Mono Project Authors',
    );
  });
}
