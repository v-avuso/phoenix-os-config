# emoji-color

Gives Mermaid diagram nodes colors that follow their emoji, so a diagram's
palette stays consistent without hand-picking hex values.

## Intentions

- One tone family, like tinted glass: every fill shares OKLCH lightness 0.955
  and chroma 0.025, every 1px stroke 0.60 and 0.06; only the hue comes from
  the emoji.
- sRGB gamut: a screen cannot show every OKLCH color, and near white some
  hues run out of room. Rather than clip RGB (which shifts hue and
  lightness), the tool lowers chroma just enough to fit, so lightness and
  hue stay exact and those hues look slightly greyer.
- Readable in light and dark themes: text stays `#1f2937` on the pale fill
  (contrast ≥ 12:1), strokes keep ≥ 3.5:1 against white and GitHub's dark page.
- Emojis that are mostly grey (fewer than 15% of opaque pixels with OKLCH
  chroma ≥ 0.04) take the golden main theme hue (OKLCH 85) on the same fill and stroke rings.

## Usage

```sh
emoji-color 🤖=agent 🧪=tests        # classDef lines
emoji-color --style 🌳=Repo          # style line for a node or subgraph
```

Each result is preceded by a `%%` comment with the detected hue. The emoji is
rendered with the packaged Noto Color Emoji font (`--font` or
`EMOJI_COLOR_FONT` override it); the dominant hue is the chroma-weighted peak
of a 36-bin hue histogram, ignoring transparent and grey pixels.

`test.py` runs during the package build against the real font.
