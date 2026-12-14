# Fonts

## Roboto-*.ttf

The designer's only typeface (see `lib/styles/qaul_typography.dart`). Bundled so
the app renders in Roboto on every platform; iOS, macOS, Windows and most Linux
desktops don't ship it.

- Source: https://github.com/googlefonts/roboto-3-classic, release v3.016,
  `unhinted/Roboto[ital,wdth,wght].ttf`.
- License: SIL Open Font License 1.1, see `Roboto-LICENSE.txt`.
- Modified: static instances cut from the variable font at `wdth=100` for the
  weights the designs use (300, 400, 400 italic, 500, 600, 700). The classic
  release has no static SemiBold, which the designs use for menu and navigation
  labels.

To regenerate:

```sh
uv run --no-project --with fonttools python -c "
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
for name, w, i in [('Light',300,0),('Regular',400,0),('Medium',500,0),('SemiBold',600,0),('Bold',700,0),('Italic',400,1)]:
    f = instancer.instantiateVariableFont(TTFont('Roboto[ital,wdth,wght].ttf'), {'wght': w, 'wdth': 100, 'ital': i}, updateFontNames=True)
    f['OS/2'].usWeightClass = w
    f.save(f'Roboto-{name}.ttf')
"
```

## NotoColorEmoji.ttf

Bundled so emoji render identically on every platform (see `lib/styles/qaul_emoji.dart`).

- Source: https://github.com/googlefonts/noto-emoji, `2D/fonts/NotoColorEmoji.ttf`
  (commit `1ffdd21391`, font version 2.057). CBDT bitmap build.
- License: SIL Open Font License 1.1, see `NotoColorEmoji-LICENSE.txt`.
- Modified: U+0000, U+000D, U+0020, `#`, `*`, and `0`–`9` are removed from the
  cmap. The font is used as a fallback, and wherever a style's primary family is
  missing (for example `Roboto` on iOS/desktop, or on web before it loads) those
  codepoints would otherwise resolve to the emoji font and render as blank or
  oversized glyphs. Keycap emoji (`#️⃣`, `1️⃣`, ...) still render.

To regenerate from a new upstream release:

```sh
uv run --no-project --with fonttools pyftsubset NotoColorEmoji.ttf \
  --unicodes="$(uv run --no-project --with fonttools python -c "
from fontTools.ttLib import TTFont
drop = {0x00, 0x0D, 0x20, 0x23, 0x2A, *range(0x30, 0x3A)}
print(','.join(f'U+{c:04X}' for c in sorted(set(TTFont('NotoColorEmoji.ttf').getBestCmap()) - drop)))
")" \
  --layout-features='*' --name-IDs='*' --name-languages='*' --notdef-outline \
  --output-file=NotoColorEmoji.subset.ttf
```
