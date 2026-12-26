# Licenças

O app é proprietário e usa o **FFmpeg**, que é software livre. Isso é
permitido, desde que se cumpram as obrigações abaixo.

## A regra principal: LGPL sim, GPL não

| Variante do FFmpeg | Licença | Serve num app de código fechado? |
|---|---|---|
| Padrão | LGPL 2.1 ou posterior | Sim |
| Com x264, x265, xvid ou vid.stab | GPL 2 ou posterior | Não: obrigaria a abrir o código do app |

O projeto usa o pacote **`ffmpeg_kit_flutter_new_video`**, da variante LGPL,
sem componentes GPL.

> **Nunca troque** por um pacote terminado em `_gpl` nem pelo pacote completo
> `ffmpeg_kit_flutter_new`, que também é GPL.

Nenhum formato de saída depende de componente GPL:

| Saída | Codificador |
|---|---|
| GIF | do próprio FFmpeg (LGPL) |
| WebP | `libwebp` (estilo BSD, do Google) |
| MP4 (H.264) | `h264_mediacodec`, que usa o codificador do Android em vez do x264 |

## O que a LGPL exige

| Exigência | Como é atendida |
|---|---|
| Dizer que usa o FFmpeg e sob qual licença | `code/lib/app/licenses.dart`, no botão *Sobre e licenças* da tela inicial |
| Indicar onde obter o código-fonte | link no mesmo aviso |
| Permitir a troca da biblioteca | o FFmpeg vai no APK como biblioteca dinâmica (`.so`) |
| Publicar modificações do FFmpeg | não há nenhuma |

Não remova a chamada `registerThirdPartyLicenses()` do `main.dart` nem o botão
*Sobre e licenças*. Descumprir a licença pode levar à remoção do app da loja.

## Dependências

O Flutter lista todas automaticamente na tela de licenças.

| Pacote | Licença |
|---|---|
| Flutter, `video_player`, `path_provider`, `shared_preferences`, `share_plus`, `gal` | BSD-3-Clause |
| `file_picker`, `flutter_svg`, `flutter_colorpicker`, `xml` | MIT |
| `ffmpeg_kit_flutter_new_video` | LGPL-3.0 |
| FFmpeg (binário) | LGPL-2.1 ou posterior |
| `libwebp` (dentro do binário do FFmpeg) | estilo BSD |
| Fontes de `code/assets/fonts` | SIL Open Font License 1.1 |

Ao incluir uma fonte nova no app, acrescente o autor em
`code/lib/app/licenses.dart`.
