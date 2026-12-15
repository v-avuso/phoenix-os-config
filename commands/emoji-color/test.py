"""Tests for emoji-color. Run: python3 test.py /path/to/emoji-color [font]."""

import importlib.machinery
import importlib.util
import sys
import unittest

SCRIPT = sys.argv.pop(1)
FONT = sys.argv.pop(1) if len(sys.argv) > 1 else None
loader = importlib.machinery.SourceFileLoader("emoji_color", SCRIPT)
spec = importlib.util.spec_from_loader("emoji_color", loader)
ec = importlib.util.module_from_spec(spec)
loader.exec_module(ec)


def hue_distance(a, b):
    return abs((a - b + 180) % 360 - 180)


class ColorMath(unittest.TestCase):
    def test_roundtrip(self):
        for hex_color in ("#dbe6f2", "#a8843a", "#1f2937"):
            r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5))
            self.assertEqual(ec.oklch_to_hex(*ec.rgb_to_oklch(r, g, b)), hex_color)

    def test_out_of_gamut_chroma_is_clamped(self):
        rgb = ec.oklch_to_linear_rgb(0.93, 0.3, 140)
        self.assertFalse(ec.in_gamut(rgb))
        hex_color = ec.oklch_to_hex(0.93, 0.3, 140)
        r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5))
        lightness, chroma, hue = ec.rgb_to_oklch(r, g, b)
        self.assertAlmostEqual(lightness, 0.93, delta=0.01)
        self.assertLess(hue_distance(hue, 140), 3)

    def test_roles_keep_fixed_lightness(self):
        for hue in range(0, 360, 30):
            colors = ec.Theme().colors(hue)
            for hex_color, target in ((colors["fill"], ec.Theme.fill[0]),
                                      (colors["stroke"], ec.Theme.stroke[0])):
                r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5))
                self.assertAlmostEqual(ec.rgb_to_oklch(r, g, b)[0], target, delta=0.01)


    def test_theme_resolves_fallback_and_palette(self):
        theme = ec.Theme(fallback_hue=85, palette={"sea": 200})
        self.assertEqual(theme.colors(None), theme.colors(85))
        self.assertEqual(theme.colors("none"), theme.colors("85"))
        self.assertEqual(theme.colors("sea"), theme.colors(200))


class DominantHue(unittest.TestCase):
    def test_majority_color_wins_and_transparent_is_ignored(self):
        pixels = [(220, 40, 40, 255)] * 60 + [(40, 90, 220, 255)] * 30 + [(0, 200, 0, 0)] * 500
        red = ec.rgb_to_oklch(220 / 255, 40 / 255, 40 / 255)[2]
        self.assertLess(hue_distance(ec.dominant_hue(pixels), red), 2)

    def test_grey_pixels_do_not_vote(self):
        pixels = [(128, 128, 128, 255)] * 70 + [(40, 90, 220, 255)] * 30
        self.assertIsNotNone(ec.dominant_hue(pixels))
        self.assertIsNone(ec.dominant_hue([(128, 128, 128, 255)] * 95 + [(40, 90, 220, 255)] * 5))


@unittest.skipIf(FONT is None, "no color emoji font given")
class RenderedEmoji(unittest.TestCase):
    def hue(self, emoji):
        return ec.emoji_hue(emoji, FONT)

    def test_known_emojis(self):
        self.assertLess(hue_distance(self.hue("🍎"), 25), 25)  # red
        self.assertLess(hue_distance(self.hue("🌳"), 140), 30)  # green
        self.assertLess(hue_distance(self.hue("🫐"), 270), 35)  # blue
        self.assertIsNone(self.hue("⚪"))  # white circle
        self.assertIsNone(self.hue("🏛️"))  # grey building, with variation selector

    def cli(self, entry, argv):
        import io
        from contextlib import redirect_stdout

        out = io.StringIO()
        with redirect_stdout(out):
            ec.ENTRY_POINTS[entry](argv)
        return out.getvalue().splitlines()

    def test_emoji_hue_has_no_theme_fallback(self):
        lines = self.cli("emoji-hue", ["--font", FONT, "🌳", "⚪"])
        self.assertTrue(lines[0].isdigit())
        self.assertEqual(lines[1], "none")

    def test_composed_matches_parts(self):
        colors = ec.Theme().colors(ec.emoji_hue("🌳", FONT))
        line = self.cli("emoji-color", ["--font", FONT, "🌳=source"])[-1]
        self.assertIn(f"fill:{colors['fill']},stroke:{colors['stroke']}", line)

    def test_cli_prints_classdef(self):
        line = self.cli("emoji-color", ["--font", FONT, "🌳=source"])[-1]
        self.assertRegex(line, r"^classDef source fill:#[0-9a-f]{6},stroke:#[0-9a-f]{6},color:#1f2937,stroke-width:1px$")


if __name__ == "__main__":
    unittest.main()
