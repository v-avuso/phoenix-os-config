# emoji-color

Gives Mermaid diagram nodes colors that follow their emoji, so a diagram's
palette stays consistent without hand-picking hex values.

## Intentions

- Two separate concerns: **emoji hue extraction** only reports what hue an
  emoji has (or none), and a **theme** decides how any hue looks. Either can
  change without touching the other.
- A theme is a color space: it fixes OKLCH lightness and chroma per role, so
  each role is a ring of hues that look equally light and equally colorful.
  The default glass theme uses fill 0.955/0.025, 1px stroke 0.60/0.06, text
  `#1f2937`, and the golden fallback hue 85 for grey emojis.
- sRGB gamut: a screen cannot show every OKLCH color, and near white some
  hues run out of room. Rather than clip RGB (which shifts hue and
  lightness), the theme lowers chroma just enough to fit, so lightness and
  hue stay exact and those hues look slightly greyer.
- Readable in light and dark themes: text on the pale fill keeps contrast
  ≥ 12:1, strokes ≥ 3.5:1 against white and GitHub's dark page.

## Usage

One script installed under three names:

```sh
emoji-hue 🌳 ⚪                   # 130, none: dominant hue only, no fallback
theme-color 130 none gold         # fill=… stroke=… text=… on the theme rings
emoji-color 🤖=agent 🧪=tests     # both composed: Mermaid classDef lines
emoji-color --style 🌳=Repo       # style line for a node or subgraph
```

`theme-color` takes degrees, a palette name, or `none` (fallback hue).
`theme-color` and `emoji-color` accept `--theme FILE`, a JSON object with
any of `fill`/`stroke` (`[L, C]`), `text`, `fallback_hue` and `palette`
(name → hue); omitted fields keep the default theme.

`emoji-hue` renders with the packaged Noto Color Emoji font (`--font` or
`EMOJI_COLOR_FONT` override it). The hue is the chroma-weighted peak of a
36-bin OKLCH hue histogram, ignoring transparent and grey pixels; it is
`none` when fewer than 15% of opaque pixels have chroma ≥ 0.04. It prints
whole degrees, so piping into `theme-color` can differ from `emoji-color`
by one RGB step.

`test.py` runs during the package build against the real font.
