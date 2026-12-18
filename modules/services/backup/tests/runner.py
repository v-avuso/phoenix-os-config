"""Exercise the job and notification output with a disposable native repo."""

import importlib.util
import json
import os
from pathlib import Path
import shutil
import stat
import sys
import tempfile
from unittest.mock import patch


spec = importlib.util.spec_from_file_location(
    "backup_runner", Path(__file__).resolve().parents[1] / "runner.py",
)
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)


with tempfile.TemporaryDirectory() as work:
    base = Path(work).resolve()
    state = base / "state"
    state.mkdir(mode=0o700)
    source = base / "source"
    source.mkdir()
    notices = base / "notices"
    notices.mkdir()
    profile = base / "rustic.toml"
    # Fixtures contain only ordinary file bytes, including on builders whose
    # scratch filesystem does not support xattrs.
    profile.write_text('[backup]\nset-xattrs = "no"\n')
    (source / "keep").write_text("first ingest\n")
    (source / "excluded").write_text("excluded\n")
    settings = {
        "compression": 3, "keepDaily": 28, "keepWeekly": 8, "minFreeBytes": 1,
        "changeCount": 1, "changePercent": 20, "changePercentMinCount": 2,
        "growthBytes": 1, "growthPercent": 25, "growthPercentMinBytes": 64 * 2**20,
        "gitIgnore": False, "excludes": ["excluded"],
    }
    group = {
        "sources": [str(source)], "optionalSources": [], "settings": settings,
        "verificationDirectory": str(source), "ignoreFile": None,
    }
    config = {
        "state": str(state), "destination": str(state / "repositories"),
        "notices": str(notices), "rustic": sys.argv[1], "du": shutil.which("du"), "profile": str(profile),
        "groups": {"personal": group},
    }
    # The fixture runs without privilege and substitutes only the root ownership check.
    with patch.object(runner, "private", side_effect=lambda path, directory: path), patch.object(
        runner, "mount_table", return_value={Path("/"): ("fixture", "fixture", "0:0")},
    ):
        assert runner.main(config, "initial") == 0
        assert not (notices / "warnings").exists()
        latest = state / "status/personal.last"
        first = json.loads(latest.read_text())
        assert first["logical_bytes"] == len("first ingest\n")
        assert runner.main(config, "initial") == 0
        assert json.loads(latest.read_text()) == first
        (source / "keep").write_text("changed bytes\n")
        (source / "new").write_text("added bytes\n")
        assert runner.main(config, "daily") == 0
        assert json.loads(latest.read_text())["snapshot"] != first["snapshot"]
        warning_file = notices / "warnings"
        warning = warning_file.read_text()
        assert "files added" in warning and "files changed" in warning and "packed data" in warning
        assert stat.S_IMODE(warning_file.stat().st_mode) == 0o644
        assert runner.main(config, "weekly") == 0
        assert runner.main(config, "full") == 0
        # Exercise upgrading an existing private repository, with its binding intact.
        config["phone"] = {
            "gid": os.getgid(), "warnBytes": 1024**2,
        }
        repo = runner.Repository(config, "personal", group, [])
        assert runner.main(config, "initial") == 0
        anchor = json.loads(latest.read_text())["snapshot"]
        assert repo.read_mirror_state() == {"anchor": anchor, "baseline": anchor}
        assert stat.S_IMODE(repo.path.stat().st_mode) == 0o2750
        assert stat.S_IMODE(repo.key.stat().st_mode) == 0o600
        assert all(
            item.stat().st_gid == os.getgid() and stat.S_IMODE(item.stat().st_mode) == 0o640
            for item in repo.path.rglob("*") if item.is_file()
        )

        warning_file.unlink()
        (source / "keep").write_text("")
        assert runner.main(config, "daily") == 0
        emptied = json.loads(latest.read_text())["snapshot"]
        warning = warning_file.read_text()
        assert "1 file became empty (e.g. " + str(source / "keep") + ")" in warning, warning
        assert " 0 " not in warning and "No action needed" in warning
        mirror = repo.read_mirror_state()
        assert mirror["baseline"] == emptied and set(mirror["keep"]) == {anchor}
        # One notice per change: the next run compares against the advanced baseline.
        warning_file.unlink()
        assert runner.main(config, "daily") == 0
        assert not warning_file.exists()
        assert runner.main(config, "weekly") == 0
        assert not warning_file.exists()
        assert (repo.path / "snapshots" / anchor).exists()

        (source / "keep").write_text("recovered personal content\n")
        assert runner.main(config, "daily") == 0
        new_snapshot = json.loads(latest.read_text())["snapshot"]
        assert repo.read_mirror_state()["baseline"] == new_snapshot
        assert stat.S_IMODE((repo.path / "snapshots" / new_snapshot).stat().st_mode) == 0o640
        packs = set((repo.path / "data").rglob("*"))
        indexes = set((repo.path / "index").iterdir())
        assert runner.main(config, "weekly") == 0
        assert packs == set((repo.path / "data").rglob("*"))
        assert indexes == set((repo.path / "index").iterdir())
        assert (repo.path / "snapshots" / anchor).exists()

        # Moves and deletions are routine and produce no phone notice or pin.
        (source / "archive").mkdir()
        (source / "keep").rename(source / "archive" / "keep")
        (source / "new").unlink()
        assert runner.main(config, "daily") == 0
        assert "No action needed" not in warning_file.read_text()
        mirror = repo.read_mirror_state()
        assert mirror["baseline"] == json.loads(latest.read_text())["snapshot"]
        assert set(mirror["keep"]) == {anchor}
        # Expired pins are dropped at the next retention.
        mirror = repo.read_mirror_state()
        mirror["keep"] = {snapshot: 1 for snapshot in mirror["keep"]}
        runner.atomic_write(repo.mirror_state, json.dumps(mirror) + "\n")
        assert runner.main(config, "weekly") == 0
        assert repo.read_mirror_state().get("keep") == {}
        settings["minFreeBytes"] = 2**63
        assert runner.main(config, "daily") == 1
        assert "only" in warning_file.read_text() and "GiB available" in warning_file.read_text()
        binding = state / "status/personal.binding"
        identity = json.loads(binding.read_text())
        identity["id"] = "unexpected"
        binding.write_text(json.dumps(identity))
        assert runner.main(config, "weekly") == 1

assert runner.diff_counts("Files   : 5 =, 3 +, 2 -, 1 M, 4 U\n") == (3, 2, 5)
file_row = '-rw-r----- 1000 100 8 ? "a\\nfile" '
assert runner.examples(['"/a"', '"/b\\nc"', '"/d"', '"/e"']) == 'e.g. /a, "/b\\nc", /d, …'
assert runner.snapshot_file_sizes(file_row + "\ntotal: 0 dirs, 1 files, 8 bytes\n") == {'"a\\nfile"': 8}
try:
    runner.snapshot_file_sizes(
        'lrwxrwxrwx 1000 100 0 ? "link" -> target\n' + file_row + "\ntotal: 0 dirs, 1 files, 0 bytes\n"
    )
except ValueError:
    pass
else:
    raise AssertionError("multiline symlink text passed as a listing record")

retry_config = {"groups": {"first": {}, "second": {}}, "retryDelays": [60, 300, 900]}
with patch.object(runner.time, "sleep") as sleep, patch.object(
    runner, "run_attempt", side_effect=[["second"], ["second"], ["second"], []],
) as attempt:
    assert runner.main(retry_config, "daily") == 0
    assert [call.args[0] for call in sleep.call_args_list] == [60, 300, 900]
    assert [call.args[2] for call in attempt.call_args_list] == [
        ["first", "second"], ["second"], ["second"], ["second"],
    ]
    assert [call.kwargs["final"] for call in attempt.call_args_list] == [False, False, False, True]

with patch.object(runner.time, "sleep") as sleep, patch.object(
    runner, "run_attempt", return_value=["second"],
):
    assert runner.main(retry_config, "daily") == 1
    assert [call.args[0] for call in sleep.call_args_list] == [60, 300, 900]

with patch.object(runner.time, "sleep") as sleep, patch.object(
    runner, "run_attempt", side_effect=[OSError("temporary setup failure"), []],
):
    assert runner.main(retry_config, "daily") == 0
    sleep.assert_called_once_with(60)

print("runner fixture passed")
