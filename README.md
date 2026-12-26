<div align="center">

<img width="140" src="assets/readme/gitbat-logo.png" alt="GitBat"/>

# GitBat


<p align="center"><a href="https://github.com/lianeheidemann/gitbat-app/actions/workflows/ci.yml"><img height="22" alt="CI" src="https://img.shields.io/github/actions/workflow/status/lianeheidemann/gitbat-app/ci.yml?branch=main&style=flat-square&label=CI&logo=github&logoColor=white&labelColor=111A2D&color=5B9CFF"></a>&nbsp;<a href="https://github.com/lianeheidemann/gitbat-app/actions/workflows/release.yml"><img height="22" alt="Release" src="https://img.shields.io/github/actions/workflow/status/lianeheidemann/gitbat-app/release.yml?branch=main&style=flat-square&label=Release&logo=github&logoColor=white&labelColor=111A2D&color=20D5E8"></a></p>


<img width="460" src="assets/badge/gitbat-badges-adaptive-v10.svg"/>



**Create GIF, WebP and SVG content for your GitHub README<br>
directly on Android — animated, transparent, high-resolution and offline.**




<br>
<p align="center">
  <a href="https://github.com/lianeheidemann/gitbat-app/releases/latest">
    <img width="20%" src="assets/icon/icon-download-v1.svg" alt="Download do GitBat">
  </a>
</p>


<img src="assets/linha-morceguinho.svg"/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/interface-v2/gitbat-interface-escuro-v3.webp">
  <source media="(prefers-color-scheme: light)" srcset="assets/interface-v2/gitbat-interface-claro-v3.webp">
  <img alt="Telas do GitBat" src="assets/interface-v2/gitbat-interface-claro-v3.webp">
</picture><br><br>






</div>

## Overview

GitBat is an Android app, built with Flutter, for **creating content for GitHub
READMEs**: demos, badges, collages and illustrations. Everything runs on the
device with FFmpeg — the app has **no internet permission**.

| Tool | What it does |
|---|---|
| **Video → GIF / WebP / MP4** | Trims, crops and decorates a video, and **predicts the GIF size before converting** |
| **Edit image** | Crop, canvas size, frames, color, brush and a **magic eraser** |
| **Edit SVG** | Crop, color, drawing, stickers and text, saved **as a vector** or as PNG / WebP |
| **Collage** | Combines photos, GIFs and WebPs in free layouts; animated when any of them is |
| **Convert format** | MP4, GIF or animated WebP to GIF, WebP or MP4 |

| Output | Best for |
|---|---|
| **GIF** | Maximum compatibility |
| **Animated WebP** | Better color, real transparency and smaller files |
| **MP4** | Social media and messaging; no sound and no transparency |
| **SVG / PNG** | Sharp illustrations and still images |

## Features

**In all four editors**

- Transparent or colored background
- Drag, resize and rotate on the preview, with snapping and undo/redo
- Crop with presets or free, color adjustment, stickers and text with your own
  fonts
- 33 color palettes, each with a light and a dark version
- You name the file; images and videos go to the **GitBat** album

**Video**

- Speed 0.25×–4×, 5–24 fps, resolution as % of the original
- GIF: 32 to 256 colors, five smoothing levels, three palette strategies
- **Recalculate** measures two short samples of your video to refine the size
  estimate ([how it works](docs/en/HOW_THE_ESTIMATE_WORKS.md))

**Image**

- Canvas size: extends the area around the photo without cropping it
- Phone and browser frames, bundled or imported
- Brush, transparency and magic eraser (mark, lasso or rectangle), which
  rebuilds the background with no AI model

**SVG**

- Drawing, stickers and text are saved as real SVG elements
- Opens `.svgz`, UTF-16 and files with no declared size
- PNG / WebP export at 1×, 2×, 4× or 8×, up to 4096 px

**Collage**

- Rows, columns, grids up to 6×6 and custom layouts with up to 16 areas
- Resize, lock and swap areas; crop, rotate, color and brush per photo
- Color, image or transparent background

**Convert format**

- GIF/WebP → MP4 with 1 to 20 repetitions
- Background color, margin and border for transparent animations

## Download

Each [Release](https://github.com/lianeheidemann/gitbat-app/releases) ships
ready-to-install APKs:

| File | Use |
|---|---|
| `arm64-v8a` | Recommended — virtually every current phone |
| `armeabi-v7a` | Older 32-bit devices |
| `universal` | Any device (larger download) |

Pre-releases named `teste-N` are test builds.

## Development

**Requirements:** Flutter 3.47.0, Android SDK (API 36) and NDK.

```bash
git clone https://github.com/lianeheidemann/gitbat-app.git
cd gitbat-app/code
flutter pub get
flutter test
flutter run
```

### Project structure

```
code/             # the Flutter project: run `flutter` and `dart` here
  lib/app/        # theme, palettes, licenses, app-wide controllers
  lib/core/       # shared code: ffmpeg, models, painting, services, ui
  lib/features/   # one folder per tool
  test/           # 900+ automated tests
  tool/           # icons, accuracy measurement, asset list
  assets/         # what ships in the app: backgrounds, fonts, frames,
                  # stickers and the logo
assets/           # README and social preview art, icon sources, old versions
docs/             # documentation (en, pt-Br) and Play Store material (loja)
```

How the code works, in Portuguese: [`code/README.md`](code/README.md).

- `core/` and `app/` never import `features/`, and only `home` opens the other
  tools. `code/test/architecture_test.dart` enforces it.
- Preview and export share the same painters, so what you see is what is saved.

### Adding bundled art

Drop files into `code/assets/fonts`, `frame` or `sticker`. For a **new
subfolder**, also run `python3 code/tool/sincronizar_assets.py`. A background
also needs an entry in
`code/lib/features/collage/models/background_image.dart`.

### Workflows

| Workflow | Runs on | Result |
|---|---|---|
| `ci.yml` | Every push and PR | Asset check, formatting, analysis, tests and a debug APK |
| `release.yml` | `v*` tag, manual, or a push to `main` that changes `code/pubspec.yaml` or the workflow | A new Release with the APKs, plus the AAB when signing is set up |
| `apk-testes.yml` | Manual, any branch | One arm64 APK as a `teste-N` pre-release |

## Documentation

| Topic | English | Português |
|---|---|---|
| Size estimate | [How it works](docs/en/HOW_THE_ESTIMATE_WORKS.md) | [Como funciona](docs/pt-Br/COMO_A_ESTIMATIVA_FUNCIONA.md) |
| Play Store | [Publishing](docs/en/PUBLISHING_TO_THE_PLAY_STORE.md) | [Publicar](docs/pt-Br/PUBLICAR_NA_PLAY_STORE.md) |
| Store listing | [Listing](docs/en/STORE_LISTING.md) | [Ficha](docs/loja/FICHA_DA_LOJA.md) |
| Privacy | [Policy](docs/en/PRIVACY_POLICY.md) | [Política](docs/pt-Br/POLITICA_DE_PRIVACIDADE.md) |
| Licenses | [Licenses](docs/en/LICENSES.md) | [Licenças](docs/pt-Br/LICENCAS.md) |

## License

App code: proprietary, all rights reserved ([LICENSE](LICENSE)).
FFmpeg: LGPL-2.1-or-later ([NOTICE](NOTICE)).

---

<p align="center">Developed by <strong>Liane Heidemann</strong></p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/gitbat-interface-claro-v3.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/readme/gitbat-interface-escuro-v3.png">
  <img alt="Telas do GitBat" src="assets/readme/gitbat-interface-escuro-v3.png">
</picture>
