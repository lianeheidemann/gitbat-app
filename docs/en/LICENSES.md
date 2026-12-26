# Licenses

The app is proprietary and uses **FFmpeg**, which is free software. That is
allowed as long as the obligations below are met.

## The main rule: LGPL yes, GPL no

| FFmpeg variant | License | Usable in a closed-source app? |
|---|---|---|
| Default | LGPL 2.1 or later | Yes |
| With x264, x265, xvid or vid.stab | GPL 2 or later | No: it would require opening the app's code |

The project uses the **`ffmpeg_kit_flutter_new_video`** package, from the LGPL
variant, with no GPL components.

> **Never switch** to a package ending in `_gpl` or to the full
> `ffmpeg_kit_flutter_new` package, which is also GPL.

No output format depends on a GPL component:

| Output | Encoder |
|---|---|
| GIF | FFmpeg's own (LGPL) |
| WebP | `libwebp` (BSD-style, by Google) |
| MP4 (H.264) | `h264_mediacodec`, which uses Android's encoder instead of x264 |

## What the LGPL requires

| Requirement | How it is met |
|---|---|
| State that you use FFmpeg and under which license | `code/lib/app/licenses.dart`, behind the *About and licenses* button on the home screen |
| Say where to get the source code | link in the same notice |
| Allow the library to be replaced | FFmpeg ships in the APK as a dynamic library (`.so`) |
| Publish changes made to FFmpeg | there are none |

Don't remove the `registerThirdPartyLicenses()` call from `main.dart` or the
*About and licenses* button. Breaking the license can get the app removed from
the store.

## Dependencies

Flutter lists all of them automatically on the licenses screen.

| Package | License |
|---|---|
| Flutter, `video_player`, `path_provider`, `shared_preferences`, `share_plus`, `gal` | BSD-3-Clause |
| `file_picker`, `flutter_svg`, `flutter_colorpicker`, `xml` | MIT |
| `ffmpeg_kit_flutter_new_video` | LGPL-3.0 |
| FFmpeg (binary) | LGPL-2.1 or later |
| `libwebp` (inside the FFmpeg binary) | BSD-style |
| Fonts in `code/assets/fonts` | SIL Open Font License 1.1 |

When adding a new font to the app, add its author to
`code/lib/app/licenses.dart`.
