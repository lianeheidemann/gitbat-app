<div align="center">

<img width="140" src="code/assets/readme/gitbat-logo.png" alt="GitBat"/>

# GitBat

<img width="460" src="code/assets/badge/gitbat-badges-adaptive-v10.svg"/>

<p align="center"><a href="https://github.com/lianeheidemann/gitbat-app/actions/workflows/ci.yml"><img height="22" alt="CI" src="https://img.shields.io/github/actions/workflow/status/lianeheidemann/gitbat-app/ci.yml?branch=main&style=flat-square&label=CI&logo=github&logoColor=white&labelColor=111A2D&color=5B9CFF"></a>&nbsp;<a href="https://github.com/lianeheidemann/gitbat-app/actions/workflows/release.yml"><img height="22" alt="Release" src="https://img.shields.io/github/actions/workflow/status/lianeheidemann/gitbat-app/release.yml?branch=main&style=flat-square&label=Release&logo=github&logoColor=white&labelColor=111A2D&color=20D5E8"></a></p>

<p align="center">
  <a href="https://github.com/lianeheidemann/gitbat-app/releases/latest">
    <img width="120" src="code/assets/icon/icon-download-v1.svg" width="210" alt="Download do GitBat">
  </a>
</p>

**Create GIF, WebP and SVG content for your GitHub README<br>
directly on Android — animated, transparent, high-resolution and offline.**

<img src="code/assets/linha-morceguinho.svg"/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="code/assets/interface-v2/gitbat-interface-escuro-v3.webp">
  <source media="(prefers-color-scheme: light)" srcset="code/assets/interface-v2/gitbat-interface-claro-v3.webp">
  <img alt="Telas do GitBat" src="code/assets/interface-v2/gitbat-interface-claro-v3.webp">
</picture><br><br>

</div>

## Overview

GitBat started as a simple app to convert videos into GIFs. It kept gaining
features and grew into an app for **creating content for GitHub READMEs**:
demos, badges, collages and illustrations in **GIF, animated WebP, SVG and PNG**.

- **Transparency everywhere** — every editing screen supports a transparent
  background.
- **Animated or still** — videos, GIFs and animated WebPs stay animated
  through frames, collages, stickers and text.
- **High resolution** — exports keep the original resolution by default;
  shrinking is always your choice.

It's an Android app built with Flutter. Everything runs on the device with
FFmpeg — the app has **no internet permission**.

| Tool | Purpose |
|---|---|
| **Video → GIF / WebP / MP4** | Converts MP4, MOV, AVI, MKV, WebM and 3GP into GIF, animated WebP or an edited MP4, and **estimates the GIF size before converting**. |
| **Edit image** | Frames a single photo (border or phone mockup), adjusts color, **draws with a brush** and removes objects with a **magic eraser**. |
| **Edit SVG** | Crops, rotates, recolors, draws on and decorates an SVG, and saves it **as a vector** or as a **PNG / WebP** image. |
| **Photo collage** | Combines photos into one composition — grids, custom layouts, stickers, text and a brush per photo. Start with one photo or several. Exports animated when any photo is animated. |
| **Convert format** | Re-encodes a video, GIF or animated WebP to GIF, WebP or MP4. |

| Output | Best for |
|---|---|
| **GIF** | Maximum compatibility; includes size estimation and destination limits. |
| **Animated WebP** | Better color, real transparency and smaller files; has its own quality slider. |
| **MP4** | Posting the same edit outside GitHub (social media, messaging apps); no sound, and a transparent background comes out in the chosen background color. |

## Features

### Video → GIF / WebP / MP4

- Timeline preview, trim and crop (presets or free)
- Rotate in 90° steps and mirror
- Speed 0.25×–4×, resolution as % of the original, 5–24 fps, loop or play once
- GIF: up to 256 colors, five dithering levels, three palette strategies
- **Size estimate** with a confidence range, destination checks and a
  **Measure** button that calibrates on two short real conversions —
  methodology in [`docs/en/HOW_THE_ESTIMATE_WORKS.md`](docs/en/HOW_THE_ESTIMATE_WORKS.md)

### Edit image

- **Tamanho** (size) — widens or lengthens the canvas around the image by
  aspect ratio, slider or pixels, without cropping or resizing the image
- **Borda** (procedural border) and **Moldura** (bundled or imported phone
  mockups, with automatic window detection)
- Content fit — auto, fill, or zoom with a background color
- **Pincel** (brush) tab with three tools — **Pincel** (color, opacity and
  size, with a **Borracha** sub-option that erases only the brush strokes),
  **Transparência** (erases the photo itself, leaving it transparent or in
  the background color) and **Borracha mágica**. The drawing is attached to
  the photo, so crop, position, rotation, frames and color follow it, and
  the zoom is kept when switching tools
- **Borracha mágica** (magic eraser) — mark, lasso or rectangle; the
  background is rebuilt by PatchMatch inpainting written in plain Dart (no
  model, no APK growth)
- Transparent or solid background, color adjustment, stickers and text

### Edit SVG

- Crop, rotate, mirror, background, filter, color, opacity and **border**
- **Pincel** (brush) and **Borracha** (stroke eraser), saved as real
  `<path>` elements — the eraser becomes an SVG `<mask>`
- Stickers and text saved as real `<text>` / nested `<svg>` elements
- Tolerant loading: gzip (`.svgz`), UTF-16 and SVGs without a declared size
- Save as **SVG** (vector, to a folder you choose) or as a **PNG / WebP**
  image (to the gallery) at 1x, 2x, 4x or 8x the result size, up to 4096 px —
  filter, color, opacity and transparency are kept

### Photo collage

- Start with **a single photo**: it opens in a two-area row with the second
  area empty — tap it to add the next photo
- **Layouts** — row, column, fixed grids, free grid up to 6×6, and
  **Personalizada**: a "+" on each side of an area splits it, for montages
  that are not regular grids (up to 16 areas)
- **Áreas** — drag the handles between photos or set width/height in %;
  **Travar área** keeps an area's size fixed and slides it along when a
  neighbor is resized
- Aspect ratio (presets or free), margins, border and corner rounding for
  the montage and for the photos
- Background — transparent, color or image, for the montage and per photo
- Per-photo replace, crop, rotate, flip, recenter, color adjustment and
  **Pincel** (brush, in the photo's "..." menu) — the drawing follows the
  photo through crop, zoom, rotation and swaps; still photos also get
  **Transparência**, animated ones keep the drawing on every frame
- **Trocar com…** (in the "..." menu) — tap any other area right on the
  preview, empty ones included, or its thumbnail in the bar below, to swap;
  one undo step
- Stickers (bundled or imported, in folders) and text with imported fonts
- Animated export (GIF or WebP) when any photo is animated, with frames
  decoded only at the size each area needs

### Convert format

- Video, GIF or animated WebP → GIF, WebP or MP4, with a resolution slider
- GIF/WebP → MP4: a **Repetições** slider (1–20) sets how many times the
  animation plays in the video, showing the final duration
- GIF/WebP with a transparent background: a **Fundo e borda** section with a
  live preview — keep the background transparent or pick a color (MP4 only
  offers the color), add a margin around the animation (0–30% of its shorter
  side) and the same border as the other editors (thin/medium/thick, color,
  thickness and rounded corners). Each frame is painted in Dart before
  FFmpeg, so the preview and the file share the same geometry
- Animated WebPs open instantly; conversion shows progress from the start
  and can be cancelled at any time
- MP4 is encoded with an explicit bitrate and BT.709 color, and transparent
  areas of a GIF/WebP come out in the chosen background color. H.264 stores color
  at half resolution (4:2:0), so thin colored text is a little softer than
  in WebP or GIF — prefer those for crisp README graphics

### Common to all editors

- One editor shell: bottom tabs, a collapsible panel, undo/redo, save and share
- **Tap to select** the picture: resize and rotate handles, with snapping
  to the center (pink guide), to 100% and to right angles
- Crop with a window-size slider, **Centralizar** and **Ajustar** (trims
  transparent margins)
- Shared color adjustment — brightness, exposure, contrast, highlights,
  shadows, saturation, hue and temperature — identical in preview and export
- **Configurações** tab with dark theme, preview checkerboard and **33 color
  palettes**, each with coordinated light and dark versions — including the
  official *Morceguinho* palette based on the GitBat mascot; the selected
  palette is remembered and also defines interface accents plus the default
  background, border and text colors used by the editors
- **File name prompt** before every save, pre-filled with
  `GitBat_YYYYMMDD_HHMMSS` (the extension stays fixed); confirmation pop-up
  afterwards; everything goes to the **GitBat** album

## Download

Each [Release](https://github.com/lianeheidemann/gitbat-app/releases)
ships ready-to-install APKs:

| File | Use |
|---|---|
| `arm64-v8a` | Recommended — virtually every current Android phone |
| `armeabi-v7a` | Older 32-bit devices |
| `universal` | Any device (larger download) |

Pre-releases named `teste-N` are test builds, not stable versions.

## Development

**Requirements:** Flutter 3.47.0 (Dart 3.12+), Android SDK (API 36) and NDK.

```bash
git clone https://github.com/lianeheidemann/gitbat-app.git
cd gitbat-app/code
flutter pub get
flutter test
flutter run
```

Release build (also from `code/`):

```bash
flutter build apk --release --split-per-abi
```

CI pins Flutter to **3.47.0** (`FLUTTER_VERSION` in the workflows). Run
`dart format` on that version if formatting differs locally.

### Continuous integration

| Workflow | Trigger | Result |
|---|---|---|
| `ci.yml` | Every push and PR | Asset-list check, formatting, analysis, tests and a debug APK |
| `release.yml` | Manual or version tag | Tests, then arm64, armeabi-v7a and universal APKs (plus the AAB when signing keys are set) in a new Release |
| `apk-testes.yml` | Manual, any branch | A single arm64 APK in ~3 min, published as a `teste-N` pre-release; the run summary links the APK |

The build workflows keep a Gradle cache between runs, and test builds are
signed with the release key and version code, so they install over the
published version.

### Project structure

```
code/             # the whole Flutter project: run `flutter` and `dart` here
  lib/
  ├── main.dart
  ├── app/          # theme, color palettes (palettes/), licenses,
  │                 # app-wide controllers
  ├── core/         # shared code: ffmpeg, models, painting, services, ui
  └── features/     # one folder per tool
      ├── collage/  ├── home/  ├── photo/  ├── quick_convert/
      ├── settings/  ├── svg/  └── video/
  test/             # unit, widget and golden-pixel tests
  tool/             # icon generation, accuracy script, asset-list sync
  recursos/         # stable copies of brand art used inside the app
  assets/           # backgrounds, fonts, frames, stickers; plus icon/,
                    # readme/ and interface-v2/ (brand art, not in the APK)
docs/             # en and pt-Br documentation; loja/ has the Play Store
                  # listing text and images
```

The layout is **feature-first**: code owned by one tool stays in
`features/<tool>`, and only reusable code lives in `core`. Preview and
export share the same painters and FFmpeg argument builders, so what is
shown is what gets saved.

Dependencies point one way: `core/` and `app/` never import `features/`,
and a tool never imports another one — only `home`, which opens them all.
`code/test/architecture_test.dart` fails the build if that changes. The four
editors share their building blocks from `core/ui`: undo history, app
bar actions, tabs footer, crop tab, frame tabs, the sticker and text
layers with their handles, and the brush (`core/ui/drawing`), whose strokes
are painted by a single function for preview and export
(`core/painting/drawing_painting.dart`).

### Adding bundled art

Drop files into `code/assets/fonts`, `code/assets/frame` or `code/assets/sticker` and
build — they are discovered at startup. A **new sub-folder** also needs:

```bash
python3 code/tool/sincronizar_assets.py
```

CI checks this on every push.

## Quality

- **700+ automated tests** — size model, FFmpeg arguments, crop and frame
  geometry, collage layout and compositing (golden pixels), animation
  timeline, SVG export and editor interactions
- `code/tool/medir_precisao.py` measures the size model against real FFmpeg
  output; once calibrated it lands within ±1% on three of five reference
  videos

## Stack

| Layer | Choice |
|---|---|
| UI | Flutter (Material 3) |
| Conversion | `ffmpeg_kit_flutter_new_video` — [FFmpeg](https://github.com/FFmpeg/FFmpeg), LGPL build with libwebp |
| Rendering | `dart:ui` — one painter for preview and export |
| Vector art | `flutter_svg`, `xml` |
| Files and output | `file_picker`, `gal`, `share_plus` |
| Magic eraser | Plain Dart PatchMatch in an `Isolate` |

## License

App code: proprietary — all rights reserved ([LICENSE](LICENSE)).
FFmpeg: LGPL-2.1-or-later — attribution in [`NOTICE`](NOTICE), details in
[`docs/en/LICENSES.md`](docs/en/LICENSES.md).

---

<p align="center">Developed by <strong>Liane Heidemann</strong></p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="code/assets/readme/gitbat-interface-claro-v3.png">
  <source media="(prefers-color-scheme: light)" srcset="code/assets/readme/gitbat-interface-escuro-v3.png">
  <img alt="Telas do GitBat" src="code/assets/readme/gitbat-interface-escuro-v3.png">
</picture>
