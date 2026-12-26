# Como o código funciona

Este é o projeto Flutter do GitBat. Tudo roda no aparelho, sem servidor e sem
internet. Para conhecer o app em si, veja o [README principal](../README.md).

## Rodar

De dentro desta pasta, com o Flutter 3.47.0:

```bash
flutter pub get
flutter run
flutter test
```

## A ideia geral

Todo editor funciona do mesmo jeito:

```
arquivo escolhido → configurações → prévia na tela
                          ↓
                      exportação → arquivo final → galeria ou compartilhar
```

1. A pessoa escolhe um arquivo na tela inicial.
2. Cada ajuste gera uma **nova cópia das configurações**, com `copyWith`. O
   arquivo original nunca é alterado.
3. A prévia é redesenhada a partir dessas configurações.
4. Ao exportar, as mesmas configurações geram o arquivo final.

Desfazer é voltar a uma cópia anterior, guardada em
[`EditHistory`](lib/core/ui/edit_history.dart).

## Pastas

| Pasta | O que tem |
|---|---|
| `lib/main.dart` | início do app: carrega preferências, fontes, stickers e molduras |
| `lib/app/` | tema, paletas, idioma e licenças |
| `lib/core/` | o que várias telas usam |
| `lib/features/` | uma pasta por ferramenta |
| `assets/` | fundos, fontes, molduras, stickers e logo; tudo vai no APK |
| `test/` | testes automáticos |
| `tool/` | scripts em Python: ícones, lista de assets e precisão da estimativa |
| `android/` | configuração do Android |

Dentro de `lib/core/`:

| Pasta | O que tem |
|---|---|
| `models/` | os dados: recorte, texto, sticker, moldura, conversão |
| `ui/` | peças de tela: abas, recorte, pincel, texto, stickers |
| `painting/` | desenho usado na prévia e na exportação |
| `services/` | arquivos, galeria, itens importados e estimativa de peso |
| `ffmpeg/` | comandos de conversão |

**Regra de dependência:** `core/` e `app/` não importam `features/`, e uma
ferramenta não importa outra. Só `home` abre todas. O teste
[`architecture_test.dart`](test/architecture_test.dart) confere isso.

## As ferramentas

| Ferramenta | Tela, em `lib/features/` | Configurações | Quem gera o arquivo |
|---|---|---|---|
| Vídeo | `video/editor_page.dart` | `ConversionSettings` | `FfmpegService.convert` |
| Editar imagem | `photo/photo_frame_page.dart` | `FrameSettings` | `composeFramedPhoto` |
| Editar SVG | `svg/svg_edit_page.dart` | `SvgEditSettings` | `renderEditedSvg` |
| Montagem | `collage/collage_page.dart` | `CollageSettings` | `composeCollage` ou, se animada, `CollageExportRunner` |
| Converter formato | `quick_convert/quick_convert_page.dart` | formato, resolução e fundo | `FfmpegService.quickConvert` |

## Como cada arquivo é gerado

- **Vídeo:** o Flutter desenha moldura, texto e stickers como imagens, e o
  FFmpeg junta tudo ao vídeo. No GIF, o FFmpeg primeiro calcula a melhor paleta
  de cores e depois converte. O MP4 usa o codificador do próprio Android.
- **Imagem:** o Flutter desenha o resultado e salva em PNG, sem FFmpeg.
- **SVG:** o app edita o XML do arquivo, então o resultado continua vetorial.
  Também pode virar PNG ou WebP.
- **Montagem:** parada, é uma imagem só. Animada, o app desenha quadro por
  quadro e o FFmpeg junta tudo em GIF ou WebP.
- **Borracha mágica:** copia partes parecidas da própria foto para cobrir o que
  foi apagado. Roda em segundo plano, para a tela não travar.

A estimativa de peso do GIF está explicada em
[Como a estimativa funciona](../docs/pt-Br/COMO_A_ESTIMATIVA_FUNCIONA.md).

## O que fica salvo no aparelho

- **Preferências** (tema, paleta, idioma) e a lista de itens importados: em
  `SharedPreferences`.
- **Fontes, stickers e molduras importados:** copiados para a área privada do
  app.
- **Edições em andamento:** não são salvas. Fechar a tela descarta.

## Onde mexer

| Quero… | Onde |
|---|---|
| Adicionar fonte, sticker ou moldura | solte o arquivo na pasta certa de `assets/` |
| Adicionar fundo | `assets/background/` e a lista em `lib/features/collage/models/background_image.dart` |
| Mudar uma cor do app | `lib/app/palettes/` |
| Mudar um texto da tela | na própria tela, em `tr('português', 'inglês')` |
| Mudar algo que aparece em vários editores | `lib/core/ui/` |
| Mudar só uma ferramenta | `lib/features/<ferramenta>/` |
| Mudar um comando do FFmpeg | `lib/core/ffmpeg/` |

Ao criar uma **subpasta** em `assets/`, rode
`python3 tool/sincronizar_assets.py`. Fonte nova também precisa do autor em
`lib/app/licenses.dart`.

As regras para enviar mudanças estão no [`AGENTS.md`](../AGENTS.md).
