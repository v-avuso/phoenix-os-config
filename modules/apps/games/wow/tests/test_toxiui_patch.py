"""Check the ToxiUI Damage Meter adapter against stock, moved and fixed sources."""
import shutil
import runpy
from pathlib import Path
import tempfile
import unittest

patcher = runpy.run_path(str(Path(__file__).resolve().parents[1] / "patchers" / "toxiui-damage-meter.py"))
stage, SKIN, MARKER = patcher["stage"], patcher["SKIN"], patcher["MARKER"]

# Excerpt of ElvUI_ToxiUI 7.6.4 Modules/Skins/DamageMeter.lua around the anchor.
STOCK = """local function ApplySpecIcon(content)
  if content.spellID then return end

  local texData

  -- Priority 1: Spec icon if available
  if hasSpecIcons and content.specIconID then
    local specID = M.BlizzardToSpecID[content.specIconID]
    if specID and M.SpecIcons[specID] then texData = GetTexCoords() end
  end
end
"""


class ToxiUIPatchTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.source = Path(work.name) / "ElvUI_ToxiUI"
        self.stage = Path(work.name) / "staged" / "ElvUI_ToxiUI"
        (self.source / SKIN).parent.mkdir(parents=True)
        (self.source / "ElvUI_ToxiUI.toc").write_text("## Version: 7.6.4\n")

    def run_stage(self, text):
        (self.source / SKIN).write_bytes(text.encode())
        stage(self.source, self.stage)
        return (self.stage / SKIN).read_bytes().decode() if self.stage.exists() else None

    def test_stock_release_skips_secret_values(self):
        patched = self.run_stage(STOCK)
        self.assertIn("not (issecretvalue and issecretvalue(content.specIconID))", patched)
        self.assertEqual(patched.count(MARKER), 1)
        self.assertEqual((self.source / SKIN).read_text(), STOCK)

    def test_crlf_endings_are_preserved(self):
        crlf = STOCK.replace("\n", "\r\n")
        patched = self.run_stage(crlf)
        self.assertIn(MARKER, patched)
        self.assertEqual(patched.count("\n"), patched.count("\r\n"))
        self.assertEqual(len(patched.splitlines()), len(crlf.splitlines()))

    def test_reindented_source_still_matches(self):
        moved = STOCK.replace("  if hasSpecIcons", "\t\tif hasSpecIcons").replace(
            "content.specIconID then", "content.specIconID\n    then")
        self.assertIn(MARKER, self.run_stage(moved))

    def test_patched_or_upstream_fixed_source_is_left_alone(self):
        patched = self.run_stage(STOCK)
        shutil.rmtree(self.stage)
        for text in (patched, "local function GetPlayerSpecID()\nend\n"):
            self.assertIsNone(self.run_stage(text))

    def test_changed_source_fails_with_version(self):
        with self.assertRaisesRegex(ValueError, r"7\.6\.4 changed .*DamageMeter.lua.*found 0"):
            self.run_stage(STOCK.replace("content.specIconID then", "content.icon then"))
        self.assertFalse(self.stage.exists())


if __name__ == "__main__":
    unittest.main()
