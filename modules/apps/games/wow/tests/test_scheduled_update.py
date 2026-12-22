"""Deterministic boundary tests; no network, add-on writes, or real sleeps."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

HELPER = Path(__file__).resolve().parents[1] / "scheduled-update.sh"


class ScheduledUpdateTests(unittest.TestCase):
    def run_update(self, sync_failures=0, update_failures=0, guards="1", native_guard=False, existing=(), forever=True, force=False, routes="1", failures=None, lock_lost=False):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for profile in existing:
                (root / f"{profile}.last-success").write_text("2026-12-02\n")
            for profile, line in (failures or {}).items():
                (root / f"{profile}.failures").write_text(line + "\n")
            # Executable stubs preserve exit status and externally visible call order.
            for name, body in {
                "pgrep": '''i=$(cat "$TEST_ROOT/guard-index" 2>/dev/null || echo 0)
read -ra statuses <<< "$GUARDS"
status=${statuses[$i]:-${statuses[-1]}}
echo $((i+1)) > "$TEST_ROOT/guard-index"
exit "$status"''',
                # ROUTES lists per-check route presence (1) or absence (0); the last value repeats.
                "ip": '''[[ $* == "-4 route show default" ]] || exit 0
i=$(cat "$TEST_ROOT/route-index" 2>/dev/null || echo 0)
read -ra routes <<< "$ROUTES"
echo $((i+1)) > "$TEST_ROOT/route-index"
if (( ${routes[$i]:-${routes[-1]}} )); then echo "default via 192.0.2.1 dev test0"; fi''',
                # While waiting, others may use the lock; while working, they may not.
                "sleep": '''echo "sleep:$1" >> "$TEST_ROOT/events"
flock -n "$TEST_ROOT/lock" true || echo locked-while-waiting >> "$TEST_ROOT/events"
[[ $LOCK_LOST != true ]] || touch "$TEST_ROOT/taken"''',
                # Another command that takes the lock during the wait and keeps it.
                "flock": '''[[ ! -e $TEST_ROOT/taken || $1 == -u ]] || exit 1
exec "$REAL_FLOCK" "$@"''',
                "instawow": '''echo "update:$3" >> "$TEST_ROOT/events"
! flock -n "$TEST_ROOT/lock" true || echo unlocked-while-writing >> "$TEST_ROOT/events"
i=$(cat "$TEST_ROOT/update-index" 2>/dev/null || echo 0)
echo $((i+1)) > "$TEST_ROOT/update-index"
(( i >= UPDATE_FAILURES )) || exit 23''',
            }.items():
                if native_guard and name == "pgrep":
                    continue
                path = root / name
                path.write_text("#!/usr/bin/env bash\n" + body + "\n")
                path.chmod(0o755)
            script = '''set -euo pipefail
wow_sync() {
  echo sync >> "$TEST_ROOT/events"
  local i
  i=$(cat "$TEST_ROOT/sync-index" 2>/dev/null || echo 0)
  echo $((i+1)) > "$TEST_ROOT/sync-index"
  (( i >= SYNC_FAILURES )) || return 17
}
wow_sync_forever() { echo forever-sync >> "$TEST_ROOT/events"; }
wow_manifest=fixture
wow_state=$TEST_ROOT
exec 9>"$TEST_ROOT/lock"
flock 9
wow_forever_enabled=$FOREVER_ENABLED
wow_retail_enabled=true
date() { echo '2026-12-02 12'; }
helper=$1
shift
source "$helper"
'''
            result = subprocess.run(
                ["bash", "-c", script, "test", str(HELPER), *(["--force"] if force else [])],
                env={**os.environ, "PATH": f"{root}:{os.environ['PATH']}",
                     "TEST_ROOT": str(root), "GUARDS": guards, "ROUTES": routes, "FOREVER_ENABLED": str(forever).lower(),
                     "LOCK_LOST": str(lock_lost).lower(), "REAL_FLOCK": shutil.which("flock"),
                     "SYNC_FAILURES": str(sync_failures), "UPDATE_FAILURES": str(update_failures)},
                capture_output=True, text=True,
            )
            events = (root / "events").read_text().splitlines() if (root / "events").exists() else []
            result.stamps = {p.stem: p.read_text().strip() for p in root.glob("*.last-success")}
            result.failures = {p.stem: p.read_text().strip() for p in root.glob("*.failures")}
            return result, events

    def test_success_stops_after_one_attempt(self):
        result, events = self.run_update()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["forever-sync", "update:phoenix-forever", "sync", "update:phoenix-retail"])

    def test_catchup_skips_the_client_that_already_succeeded(self):
        result, events = self.run_update(existing=("phoenix-forever",))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["sync", "update:phoenix-retail"])
        self.assertEqual(result.stamps, {"phoenix-forever": "2026-12-02", "phoenix-retail": "2026-12-02"})

    def test_disabled_forever_stays_disabled_when_forced(self):
        result, events = self.run_update(existing=("phoenix-retail",), forever=False, force=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["sync", "update:phoenix-retail"])

    def test_transient_sync_failure_retries_whole_sequence(self):
        result, events = self.run_update(sync_failures=1)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["forever-sync", "update:phoenix-forever", "sync", "sleep:60", "sync", "update:phoenix-retail"])

    def test_a_lock_that_stays_taken_stops_both_clients(self):
        result, events = self.run_update(update_failures=1, lock_lost=True)
        self.assertEqual(events, ["forever-sync", "update:phoenix-forever", "sleep:60"])
        self.assertEqual(result.failures, {"phoenix-forever": "2026-12-02 1", "phoenix-retail": "2026-12-02 1"})

    ALL_RETRIES = ["sleep:60", "sleep:300", "sleep:900"]

    def test_failed_day_retries_after_1_5_15_minutes_then_skips_quietly(self):
        result, events = self.run_update(update_failures=99, forever=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["sync", "update:phoenix-retail", "sleep:60", "sync", "update:phoenix-retail",
                                  "sleep:300", "sync", "update:phoenix-retail", "sleep:900", "sync", "update:phoenix-retail"])
        self.assertEqual(result.failures, {"phoenix-retail": "2026-12-02 1"})
        self.assertEqual(result.stamps, {})

    def test_later_runs_skip_a_day_that_already_failed(self):
        result, events = self.run_update(failures={"phoenix-forever": "2026-12-02 1", "phoenix-retail": "2026-12-02 2"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, [])

    def test_second_failed_day_stays_quiet(self):
        result, _ = self.run_update(update_failures=99, forever=False, failures={"phoenix-retail": "2026-12-01 1"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.failures, {"phoenix-retail": "2026-12-02 2"})

    def test_third_consecutive_failed_day_notifies(self):
        result, _ = self.run_update(update_failures=99, forever=False, failures={"phoenix-retail": "2026-12-01 2"})
        self.assertEqual(result.returncode, 23, result.stderr)
        self.assertEqual(result.failures, {"phoenix-retail": "2026-12-02 3"})

    def test_success_clears_the_failure_streak(self):
        result, _ = self.run_update(failures={"phoenix-forever": "2026-12-01 2", "phoenix-retail": "2026-12-01 2"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.failures, {})
        self.assertEqual(result.stamps, {"phoenix-forever": "2026-12-02", "phoenix-retail": "2026-12-02"})

    def test_forced_run_retries_a_failed_day(self):
        result, events = self.run_update(forever=False, force=True, failures={"phoenix-retail": "2026-12-02 1"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["sync", "update:phoenix-retail"])
        self.assertEqual(result.failures, {})

    def test_one_client_failure_does_not_skip_the_other(self):
        result, events = self.run_update(update_failures=4)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("update:phoenix-retail", events)
        self.assertEqual(result.stamps, {"phoenix-retail": "2026-12-02"})
        self.assertEqual(result.failures, {"phoenix-forever": "2026-12-02 1"})

    def test_notifying_failure_survives_the_other_client_succeeding(self):
        result, _ = self.run_update(update_failures=4, failures={"phoenix-forever": "2026-12-01 2"})
        self.assertEqual(result.returncode, 23, result.stderr)
        self.assertEqual(result.stamps, {"phoenix-retail": "2026-12-02"})

    def test_running_game_skips_without_mutation(self):
        result, events = self.run_update(guards="0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, [])
        self.assertEqual(result.stamps, {})

    def test_game_started_during_sync_skips_update(self):
        result, events = self.run_update(guards="1 0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["forever-sync"])

    def test_game_started_after_forever_update_skips_retail(self):
        result, events = self.run_update(guards="1 1 0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["forever-sync", "update:phoenix-forever"])

    def test_game_started_during_retry_delay_skips_next_attempt(self):
        result, events = self.run_update(update_failures=1, guards="1 1 0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["forever-sync", "update:phoenix-forever", "sleep:60"])

    @unittest.skipUnless(sys.platform == "linux", "native Linux comm detection")
    def test_native_process_name_is_detected(self):
        for name in ("Wow.exe", "WoW-64.exe", "WowClassicT.exe"):
            with self.subTest(name=name):
                process = subprocess.Popen(
                    [sys.executable, "-c",
                     "import ctypes, sys, time; "
                     "assert ctypes.CDLL(None).prctl(15, sys.argv[1].encode(), 0, 0, 0) == 0; "
                     "print('ready', flush=True); time.sleep(30)", name],
                    stdout=subprocess.PIPE, text=True,
                )
                try:
                    self.assertEqual(process.stdout.readline().strip(), "ready")
                    result, events = self.run_update(native_guard=True)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(events, [])
                    self.assertIsNone(process.poll(), "updater must leave game process alive")
                finally:
                    process.terminate()
                    process.wait()
                    process.stdout.close()

    def test_offline_day_retries_without_contacting_sources(self):
        result, events = self.run_update(routes="0")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, self.ALL_RETRIES * 2)
        self.assertEqual(result.stamps, {})
        self.assertEqual(result.failures, {"phoenix-forever": "2026-12-02 1", "phoenix-retail": "2026-12-02 1"})

    def test_network_returning_during_retries_completes_the_update(self):
        result, events = self.run_update(routes="0 1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(events, ["sleep:60", "forever-sync", "update:phoenix-forever", "sync", "update:phoenix-retail"])
        self.assertEqual(result.failures, {})

    def test_process_detection_error_fails_closed(self):
        result, events = self.run_update(guards="2")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(events, [])


if __name__ == "__main__":
    unittest.main()
