"""The README names the newest game version the manifest declares, and its links work."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ReadmeTests(unittest.TestCase):
    def test_badge_names_the_last_tested_version(self):
        manifest = (ROOT / 'PhoenixWoWToolkit.toc').read_text()
        newest = max(map(int, re.search(r'^## Interface: (.+)$', manifest, re.M)[1].split(',')))
        version = f'{newest // 10000}.{newest // 100 % 100}.{newest % 100}'
        badges = re.findall(r'last_tested-WoW_([\d.]+)-', (ROOT / 'README.md').read_text())
        self.assertEqual(badges, [version])

    def test_links_inside_the_add_on_exist(self):
        for page in ('README.md', 'docs/TECHNICAL.md'):
            text = (ROOT / page).read_text()
            for target in re.findall(r'\]\((?!https?:|#)([^)#\s]+)', text):
                self.assertTrue(((ROOT / page).parent / target).exists(), f'{page}: {target}')


if __name__ == '__main__':
    unittest.main()
