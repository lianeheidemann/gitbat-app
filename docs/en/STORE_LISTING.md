# Store listing

Copy ready to paste into the Play Console, within the character limits.
Portuguese version: [`../loja/FICHA_DA_LOJA.md`](../loja/FICHA_DA_LOJA.md).

## App name (up to 30 characters)

```
GitBat
```

## Short description (up to 80 characters)

```
Create GIF, WebP, SVG and animated collages on your phone, offline.
```

## Full description (up to 4000 characters)

```
Create GIFs, animated WebPs, SVGs and collages right on your phone, without sending anything to the internet.

VIDEO TO GIF, WEBP OR MP4
• Trim the clip, crop the picture, rotate and mirror
• Speed from 0.25x to 4x and 5 to 24 frames per second
• Resolution as a percentage of the original video
• Frames, borders, text, stickers and color adjustment
• Predicted GIF size before converting; tap "Recalculate" to measure with your own video

EDIT IMAGE
• Crop, rotate, borders and phone or browser frames
• Extend the area around the photo without cropping or resizing it
• Brush, transparency and a magic eraser to remove objects
• Color adjustment, stickers and text

EDIT SVG
• Crop, rotate, change colors, draw and write
• Save as SVG, with no quality loss, or as a PNG or WebP image

COLLAGE
• Ready-made grids or areas laid out your way
• Transparent, color or image background
• Stickers, text with your own fonts and a brush for each photo
• With an animated GIF or WebP, the whole collage comes out animated

CONVERT FORMAT
• From MP4, GIF or animated WebP to GIF, WebP or MP4
• Choose how many times the animation repeats in the MP4

TRANSPARENT BACKGROUND
GIF, WebP, PNG and SVG can come out with no background, ready for any page.

MAKE IT YOURS
Light or dark theme and 33 color palettes. Undo and redo freely.

REAL PRIVACY
Everything happens on your device. The app has no internet permission, collects no data and doesn't ask for access to your gallery: it only opens the files you choose.

SUPPORTED FORMATS
Video: MP4, MOV, AVI, MKV, WEBM and 3GP. Image: JPG, PNG, WebP, GIF and SVG.

MP4 videos are created without sound.

No ads. No sign-up. No charges.
```

## Images

| Item | Specification | Status |
|---|---|---|
| Icon | PNG, 512×512 | ready: `docs/loja/icone_512.png` |
| Feature graphic | 1024×500 | ready: `docs/loja/grafico_destaque_1024x500.png` |
| Screenshots | 2 to 8; short side ≥ 320 px, long side ≤ 3840 px | still to be taken |

To generate the icon and graphic again, from the repository root:

```bash
pip install Pillow
python3 code/tool/gerar_icones.py
```

The script also rebuilds the app icon in every density.

### Screenshot list

1. Home screen with the five tools
2. Video: editor with the predicted size
3. Edit image: photo with a phone frame
4. Collage with a transparent background
5. Edit SVG with the color tab open
6. Convert format

With the phone connected over USB:

```bash
# clean up the status bar
adb shell settings put global sysui_demo_allowed 1
adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 1000
adb shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false
adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false

adb exec-out screencap -p > screenshot1.png

# restore the bar
adb shell am broadcast -a com.android.systemui.demo -e command exit
```

## Form answers

Valid for the app as it is in this repository. They change if it ever gets ads,
analytics or server uploads.

| Form | Answer |
|---|---|
| Data safety: collects or shares data? | No |
| Ads | None |
| App access | All features available, no login |
| Target audience | 13 or older |
| Content rating (IARC) | "No" to everything; expected result: Everyone / 3+ |
| News, finance, health, government | No |
| Sensitive permissions | None |
| Privacy policy | Public URL with the text of [`PRIVACY_POLICY.md`](PRIVACY_POLICY.md) |

## Category

- **Category:** Tools
- **Suggested tags:** GIF, video converter, image editor, collage
