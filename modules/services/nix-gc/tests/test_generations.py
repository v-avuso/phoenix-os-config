import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parents[1]))
from generations import (Generation, orphaned_entries, pinned, read_generations, read_record,
                         record_boot, select_keep, select_menu)

DAY = 86400
NOW = 1000 * DAY


def sample(ages):
    """Generations 1..n, oldest first, from their ages in days."""
    return [Generation(i, NOW - age * DAY, f"/nix/store/{i}") for i, age in enumerate(ages, 1)]


class Retention(unittest.TestCase):
    def test_keeps_everything_from_the_last_14_days(self):
        generations = sample([30, 20, 15] + [13] * 40 + [1] * 20)
        self.assertEqual(select_keep(generations, set(), NOW), set(range(4, 64)))

    def test_keeps_ten_even_when_all_are_old(self):
        self.assertEqual(select_keep(sample(range(60, 30, -1)), set(), NOW), set(range(21, 31)))

    def test_fewer_than_ten_are_all_kept(self):
        self.assertEqual(select_keep(sample([90, 80, 70]), set(), NOW), {1, 2, 3})

    def test_booted_generation_survives_age_and_count(self):
        generations = sample([60, 50, 40] + [1] * 30)
        self.assertEqual(select_keep(generations, {2}, NOW), {2} | set(range(4, 34)))

    def test_pins_use_newest_generation_and_ignore_missing_systems(self):
        generations = [Generation(1, 0, "/a"), Generation(2, 0, "/b"), Generation(3, 0, "/a")]
        self.assertEqual(pinned(generations, ["/a", "/gone"]), {3})


class BootMenu(unittest.TestCase):
    def test_booted_generations_take_slots_within_the_limit(self):
        self.assertEqual(select_menu(sample([1] * 60), {2, 5}, 20), {2, 5} | set(range(43, 61)))

    def test_pins_among_the_newest_do_not_shrink_the_menu(self):
        self.assertEqual(select_menu(sample([1] * 30), {30}, 20), set(range(11, 31)))


class Files(unittest.TestCase):
    def test_reads_links_in_numeric_order_and_ignores_others(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for number in (9, 10, 100):
                (root / f"system-{number}-link").symlink_to("/nix/store/x")
                os.utime(root / f"system-{number}-link", (number, number), follow_symlinks=False)
            (root / "system").symlink_to("system-100-link")
            (root / "per-user-1-link").symlink_to("/nix/store/x")
            self.assertEqual([(g.number, g.created) for g in read_generations(root / "system")],
                             [(9, 9), (10, 10), (100, 100)])

    def test_record_keeps_the_last_five_distinct_boots(self):
        with tempfile.TemporaryDirectory() as directory:
            record = Path(directory) / "booted"
            self.assertEqual(read_record(record), [])
            for system in ("/a", "/b", "/a", "/c", "/d", "/e", "/f"):
                record_boot(record, system)
            self.assertEqual(read_record(record), ["/a", "/c", "/d", "/e", "/f"])

    def test_only_nixos_entries_with_a_missing_kernel_are_orphaned(self):
        with tempfile.TemporaryDirectory() as directory:
            esp = Path(directory)
            entries = esp / "loader/entries"
            self.assertEqual(orphaned_entries(esp), [])
            entries.mkdir(parents=True)
            (esp / "EFI/nixos").mkdir(parents=True)
            (esp / "EFI/nixos/kept.efi").touch()
            gone, kept = "linux /EFI/nixos/gone.efi\n", "linux /EFI/nixos/kept.efi\n"
            for name, text in {
                "nixos-generation-1.conf": "title NixOS\n" + gone + "initrd /EFI/nixos/i.efi\n",
                "nixos-generation-2.conf": "title NixOS\n" + kept,
                "nixos-generation-3.conf": "title NixOS\n",
                "nixos-generation-4.conf.bak": gone,
                "arch.conf": gone,
            }.items():
                (entries / name).write_text(text)
            (entries / "nixos-directory.conf").mkdir()
            self.assertEqual([path.name for path in orphaned_entries(esp)],
                             ["nixos-generation-1.conf"])

    def test_an_unreadable_kernel_path_is_an_error_not_a_missing_kernel(self):
        with tempfile.TemporaryDirectory() as directory:
            esp = Path(directory)
            (esp / "loader/entries").mkdir(parents=True)
            (esp / "loop").symlink_to("loop")
            (esp / "loader/entries/nixos-generation-1.conf").write_text("linux /loop\n")
            with self.assertRaises(OSError):
                orphaned_entries(esp)


if __name__ == "__main__":
    unittest.main()
