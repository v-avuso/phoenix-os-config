# emoji-color

Gives Mermaid diagram nodes colors that follow their emoji, so a diagram's
palette stays consistent without hand-picking hex values.

## Intentions

- One tone family: every fill shares OKLCH lightness 0.93 and chroma 0.04,
  every stroke 0.55 and 0.08; only the hue comes from the emoji. Chroma is
  reduced where needed to stay inside sRGB.
- Readable in light and dark themes: text stays `#1f2937` on the pale fill
  (contrast ≥ 11:1), strokes keep ≥ 3:1 against white and GitHub's dark page.
- Emojis that are mostly grey (fewer than 15% of opaque pixels with OKLCH
  chroma ≥ 0.04) fall back to a neutral slate instead of an accent hue.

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
