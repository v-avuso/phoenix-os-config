"""Exercise publication and fallback on disposable addon trees."""
import runpy
import shutil
from pathlib import Path
import sys
import tempfile
import unittest

apply = runpy.run_path(str(Path(__file__).resolve().parents[1] / "apply-addon-patches.py"))["apply"]


class PatchTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name) / "AddOns"
        self.live = self.root / "Example"
        self.live.mkdir(parents=True)
        self.file = self.live / "entry"
        self.file.write_text("stock")

    def apply_code(self, code, running="false"):
        script = "from pathlib import Path\nimport sys\nsource, stage = map(Path, sys.argv[1:])\n"
        apply(self.root, self.live.name, [sys.executable, "-c", script + code], shutil.which(running))

    def test_publishes_complete_tree(self):
        self.apply_code("stage.mkdir(); (stage / 'entry').write_text('patched')")
        self.assertEqual(self.file.read_text(), "patched")

    def test_noop_preserves_tree(self):
        self.apply_code("pass")
        self.assertEqual(self.file.read_text(), "stock")

    def test_failed_adapter_preserves_tree(self):
        with self.assertRaisesRegex(ValueError, "unsupported"):
            self.apply_code("stage.mkdir(); sys.exit('unsupported')")
        self.assertEqual(self.file.read_text(), "stock")

    def test_game_start_blocks_publication(self):
        with self.assertRaisesRegex(ValueError, "WoW is running"):
            self.apply_code("stage.mkdir()", running="true")
        self.assertEqual(self.file.read_text(), "stock")

    def test_concurrent_update_blocks_publication(self):
        with self.assertRaisesRegex(ValueError, "changed files"):
            self.apply_code("stage.mkdir(); (source / 'entry').write_text('new stock')")
        self.assertEqual(self.file.read_text(), "new stock")


if __name__ == "__main__":
    unittest.main()
