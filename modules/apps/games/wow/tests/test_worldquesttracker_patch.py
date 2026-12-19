"""Check the WorldQuestTracker race minimap adapter against stock, moved and fixed sources."""
import shutil
import runpy
from pathlib import Path
import tempfile
import unittest

patcher = runpy.run_path(str(Path(__file__).resolve().parents[1] / "patchers" / "worldquesttracker-race-minimap.py"))
stage, HELPER, MARKER = patcher["stage"], patcher["HELPER"], patcher["MARKER"]

# Excerpt of WorldQuestTracker v12.1.7.562 racing_helper.lua around the anchor.
STOCK = """dragonRidingRaceFrame:SetScript("OnEvent", function(self, event, questId, bIsStartingRace)
\tif (bIsStartingRace) then
        currentRaceId = questId
\telse
\t\tif (currentRaceId == questId) then
\t\t\tdragonRidingRaceFrame:SetScript("OnUpdate", nil)
\t\tend
\tend
end)
"""


class WorldQuestTrackerPatchTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.source = Path(work.name) / "WorldQuestTracker"
        self.stage = Path(work.name) / "staged" / "WorldQuestTracker"
        self.source.mkdir(parents=True)
        (self.source / "WorldQuestTracker.toc").write_text("## Version: v12.1.7.562-Retail\n")

    def run_stage(self, text):
        (self.source / HELPER).write_bytes(text.encode())
        stage(self.source, self.stage)
        return (self.stage / HELPER).read_bytes().decode() if self.stage.exists() else None

    def test_stock_release_starts_only_known_races(self):
        patched = self.run_stage(STOCK)
        self.assertIn("if (bIsStartingRace and (WQT_RaceData[questId] or WQT_UseSameTrack[questId])) then", patched)
        self.assertEqual(patched.count(MARKER), 1)
        self.assertEqual((self.source / HELPER).read_text(), STOCK)

    def test_crlf_endings_are_preserved(self):
        crlf = STOCK.replace("\n", "\r\n")
        patched = self.run_stage(crlf)
        self.assertIn(MARKER, patched)
        self.assertEqual(patched.count("\n"), patched.count("\r\n"))
        self.assertEqual(len(patched.splitlines()), len(crlf.splitlines()))

    def test_reindented_source_still_matches(self):
        moved = STOCK.replace("\tif (bIsStartingRace) then", "    if (bIsStartingRace)\n    then")
        self.assertIn(MARKER, self.run_stage(moved))

    def test_patched_or_upstream_fixed_source_is_left_alone(self):
        patched = self.run_stage(STOCK)
        shutil.rmtree(self.stage)
        fixed = STOCK.replace("(bIsStartingRace)", "(bIsStartingRace and (WQT_RaceData[questId] or x))")
        for text in (patched, fixed):
            self.assertIsNone(self.run_stage(text))

    def test_changed_source_fails_with_version(self):
        with self.assertRaisesRegex(ValueError, r"12\.1\.7\.562-Retail changed racing_helper.lua.*found 0"):
            self.run_stage(STOCK.replace("(bIsStartingRace)", "(isStart)"))
        self.assertFalse(self.stage.exists())


if __name__ == "__main__":
    unittest.main()
