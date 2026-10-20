# Jhamgat — Split Bills & Plan · brand kit

Recreated as clean production assets from the approved logo (`Jhamgat split-bills app logo.png`) and the
approved splash (first screen of `Jhamgat onboarding_ Plan, split, settle.png`).

## Colours

| Token | Hex | Use |
|---|---|---|
| Deep teal | `#08685D` | App-icon background, splash background, tile |
| Cream | `#FCF7EF` | People + J; wordmark on teal |
| Mint | `#8BEAC4` | Heads; tagline on teal |
| Ink | `#182225` | Wordmark on light backgrounds |
| Dark teal | `#024241` | Tagline on light backgrounds |

## Type

- **Wordmark:** Fredoka Bold, 110% width (`fonts/Fredoka-JhamgatWordmark.ttf`, a static instance of the variable font)
- **Tagline:** Quicksand Bold (`fonts/Quicksand-Bold.ttf`)

Both are SIL Open Font License (`fonts/OFL-*.txt`): free to embed in the app and in artwork. They were
matched to the approved artwork, which didn't name a typeface. Swap in the official brand font if one exists.

## Files

| File | What it is |
|---|---|
| `source/jhamgat-symbol-master.svg` | **Single source of truth.** The symbol only, as two clean vector paths (no transforms). Edit this. |
| `source/jhamgat-symbol.svg` | Symbol with clear space, transparent. Use on deep teal. |
| `source/jhamgat-app-icon.svg` | Symbol on the rounded teal tile (approved composition). |
| `source/jhamgat-logo.svg` | Full logo for light backgrounds; text converted to outlines. |
| `source/jhamgat-logo-reverse.svg` | Splash lockup: symbol, cream wordmark, mint tagline on teal. |
| `source/jhamgat-logo-reverse-transparent.svg` | The same lockup without the background. |
| `source/jhamgat-logo-editable-text.svg` | Full logo with live text (needs the two fonts installed). |
| `png/*.png` | Transparent PNG exports: symbol 1024, app icon 1024, logo 2048, reverse logos 2048, Play Store icon 512. |

## In the Android app

- **Launcher icon:** adaptive (`mipmap-anydpi-v26`) with a vector foreground (symbol 48dp, inside the 66dp safe
  circle), a solid teal background and a monochrome layer for Android 13 themed icons. Legacy PNGs cover Android 7.
- **Launch screen, Android 12+:** system splash in teal with the symbol at 140dp. Its exit animation is disabled,
  so it hands over without a fade.
- **Launch screen, Android 7–11:** `drawable/launch_background.xml`, the same teal and the same 140dp symbol, centred.
- **Window background before Flutter's first frame:** the same drawable, so nothing flashes or blinks.
- **Flutter splash (`lib/splash.dart`):** the first frame is pixel-identical (symbol pre-decoded before `runApp`).
  The wordmark, tagline and arcs fade in while the session is restored. It fades out as soon as initialisation
  finishes, with no minimum display time, and the app continues into its existing navigation.

## Regenerate

```bash
pip install fonttools uharfbuzz && brew install librsvg     # once
python brand/tools/build_brand.py                          # rewrites brand/, Android res and Flutter splash assets
```

`tools/trace_to_master.py` documents how the master symbol was traced (potrace) from the approved PNG.
