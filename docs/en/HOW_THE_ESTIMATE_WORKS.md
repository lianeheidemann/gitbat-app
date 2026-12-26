# How the app predicts GIF size

The model behind the number shown in the video editor and, at the end,
recipes for choosing settings. The code lives in
`code/lib/core/services/size_estimator.dart`. The estimate covers GIF only.

## The formula

A GIF is a sequence of frames with up to 256 colors. The **first** frame is a
full image; the **others** store only the rectangle that changed.

```
bytes ≈ header + palette
        + width × height × k_key
        + (frames − 1) × width × height × k_delta
```

There are two `k` values because the two kinds of frame have very different
prices. With a single one, the cost of the first frame spread over the others,
and a still title card was predicted at almost 18 times its real size.

Each `k` is the product of two parts:

```
k = video complexity × settings factor
```

| Part | What it is | How it is obtained |
|---|---|---|
| Complexity | how much the scene moves and how detailed it is | by measuring the video |
| Factor | FPS, colors, smoothing, scale, speed | by calculation |

So measuring **once per video** is enough: the result stays valid while you
adjust the other controls.

With a frame or border, the area around the video only counts in the first
frame, because it doesn't change.

## Complexity

In bytes per pixel per frame, under the **reference conditions**: 12 FPS, 256
colors, balanced smoothing, single palette, 1x speed and half the original
width.

| Type of video | Complexity |
|---|---|
| Person talking, still camera | 0.05 – 0.10 |
| Ordinary phone video | 0.12 – 0.20 |
| Moving camera, lots of texture | 0.25 – 0.40 |
| Confetti, fireworks, water, rain | 0.40 or more |

Before measuring, the app infers complexity from the source file's bitrate.

## Settings factor

All of them equal 1.0 under the reference conditions.

| Control | Formula | Applies to the 1st frame? | Why |
|---|---|---|---|
| FPS | `(12 / fps) ^ 0.30` | no | closer frames look more alike |
| Colors | `(colors / 256) ^ 0.45` | yes | fewer colors compress better |
| Smoothing | 0.72 to 1.55 | yes | dithering is noise, and noise compresses poorly |
| Palette | 0.95 to 1.30 | yes | a palette per frame prevents reusing colors |
| Speed | `speed ^ 0.12` | no | speeding up widens the gap between frames |
| Scale | `(reduction / 0.5) ^ 0.12` | yes | shrinking the image smooths out detail |

So doubling the FPS doesn't double the file: it grows by about 62%.

## The "Recalculate" button

When you tap it, the app:

1. picks 2 points in the clip, at 20% and 60%;
2. converts up to 1 second at each point, with the current settings;
3. converts just the first frame again, with the same palette;
4. inverts the formula to get both complexities:

   ```
   k_key   = (bytes_1_frame − header) / (width × height) ÷ 1st-frame factor
   k_delta = (bytes_window − bytes_1_frame) / ((frames − 1) × width × height) ÷ factor
   ```

5. combines the two samples, giving more weight to the heavier one, because
   erring high is less annoying.

| Source of the number | Margin shown |
|---|---|
| Average value, no data from the video | ±55% |
| Source file's bitrate | ±40% |
| Measured with "Recalculate" | ±15% |

The result screen compares the predicted size with the real one.

## Measured accuracy

`code/tool/medir_precisao.py` converts five synthetic videos with the same
filters as the app. Conditions: 400×224 px, 12 FPS, 256 colors, balanced
smoothing, 43.1 s (517 frames), two 1-second samples.

| Video | Real | Predicted | Error | With a single `k` |
|---|---|---|---|---|
| Title card (still) | 0.04 MB | 0.02 MB | −44% | **+1683%** |
| Still background, moving object | 0.42 MB | 0.43 MB | +1% | +56% |
| Busy scene | 5.29 MB | 5.32 MB | +1% | +6% |
| Moving gradient | 17.81 MB | 16.62 MB | −7% | −6% |
| Noise (incompressible) | 42.80 MB | 42.98 MB | +0% | +1% |

On the title card, −44% is only 17 KB. That's why the test checks absolute
error below 100 KB and relative error above it.

To repeat the measurements, with `ffmpeg` and `ffprobe` installed:

```bash
python3 code/tool/medir_precisao.py
```

The script prints the constants to paste into
`code/test/size_estimator_medicoes_test.dart`. The model's rules are tested in
`code/test/size_estimator_test.dart`.

## Recipes

### What to change first

1. **Duration**: half the time, half the size, no quality loss.
2. **Resolution**: half the width, a quarter of the size.
3. **FPS**: going from 24 to 12 saves about 38%. Below 8 it stutters.
4. **Colors**: 128 is usually enough. Below 64, sky and skin show bands.
5. **Smoothing**: last, because it hurts gradients the most.

### Combinations

| Goal | Final width | FPS | Colors | Smoothing | Typical size (5 s) |
|---|---|---|---|---|---|
| Sticker or reaction | 240 px | 12 | 128 | Light | 300 KB – 1 MB |
| Social media | 480 px | 12 | 256 | Balanced | 1.5 – 4 MB |
| Screen demo | 640 px | 10 | 64 | No dithering | 1 – 3 MB |
| Maximum quality | 720 px | 20 | 256 | High | 10 – 30 MB |

### Special cases

- **Screen recordings, drawings, text:** "No dithering" and few colors.
- **Sky, smoke, skin:** "High" smoothing, or a lower resolution.
- **Still background with a moving object:** "Motion-focused" palette.
- **A scene that changes completely:** "Palette per frame", or two GIFs.

### The app's rating

| Size | Badge in the editor |
|---|---|
| up to 15 MB | Light |
| 15 to 25 MB | Moderate |
| 25 MB or more | Heavy |

If the GIF is above 2 MB per second, adjusting colors won't fix it: cut the
duration or the resolution.
