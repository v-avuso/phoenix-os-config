"""Run the real guard against stub Hyprland, event sources and a recorded sleep."""

import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "refresh-guard.sh"
# Each `monitors` call consumes one reading; the last one repeats.
HYPRCTL = """#!/usr/bin/env bash
if [ "$1" = eval ]; then echo "$2" >>"$STUB/rules"; exit 0; fi
IFS= read -r rate <"$STUB/rates"
[ "$(wc -l <"$STUB/rates")" -le 1 ] || sed -i 1d "$STUB/rates"
if [ "$rate" = absent ]; then echo '[]'; else
  printf '[{"name":"HDMI-A-2","refreshRate":%s,"availableModes":["3840x2160@240.00Hz"]}]' "$rate"
fi
"""


class RefreshGuardTests(unittest.TestCase):
    def guard(self, rates, socat="exit 0", gdbus="exec real/sleep 30"):
        with tempfile.TemporaryDirectory() as directory:
            stub = Path(directory)
            (stub / "rates").write_text("\n".join(map(str, rates)) + "\n")
            (stub / "rules").touch()
            real_sleep = subprocess.check_output(["bash", "-c", "type -P sleep"], text=True).strip()
            (stub / "real").mkdir()
            (stub / "real/sleep").symlink_to(real_sleep)
            for name, body in {
                "hyprctl": HYPRCTL,
                "sleep": '#!/usr/bin/env bash\necho "$1" >>"$STUB/sleeps"\n',
                "socat": f"#!/usr/bin/env bash\n{socat}\n",
                "gdbus": f"#!/usr/bin/env bash\n{gdbus}\n",
            }.items():
                (stub / name).write_text(body)
                (stub / name).chmod(0o755)
            result = subprocess.run(
                ["bash", "-euo", "pipefail", str(SCRIPT), "HDMI-A-2", "3840x2160@240"], text=True, capture_output=True, timeout=20, cwd=stub,
                start_new_session=True,
                env={**os.environ, "PATH": f"{stub}:{os.environ['PATH']}", "STUB": str(stub),
                     "XDG_RUNTIME_DIR": str(stub), "HYPRLAND_INSTANCE_SIGNATURE": "test"})
            return result, (stub / "rules").read_text().splitlines()

    def test_lost_event_source_is_a_failure_so_systemd_restarts_the_guard(self):
        result, rules = self.guard([240])
        self.assertEqual(1, result.returncode, result)
        self.assertIn("event source exited", result.stderr)
        self.assertEqual([], rules)

    def test_an_event_source_that_fails_does_not_leave_the_guard_deaf(self):
        result, _ = self.guard([240], socat="exit 7")
        self.assertEqual(1, result.returncode, result)

    def test_retries_alternate_the_rate_until_restored(self):
        result, rules = self.guard([60, 60, 240])
        self.assertIn("restored HDMI-A-2 to 240 Hz after 2 attempt(s)", result.stdout)
        self.assertEqual(["239.99", "240"], [rule.split("@")[1].split('"')[0] for rule in rules])

    def test_gives_up_after_the_last_delay(self):
        result, rules = self.guard([60])
        self.assertIn("gave up", result.stdout)
        self.assertEqual(7, len(rules))

    def test_disconnect_ends_the_attempts(self):
        result, rules = self.guard([60, "absent"])
        self.assertIn("disconnected; waiting for hotplug", result.stdout)
        self.assertEqual(1, len(rules))

    def test_resume_and_hotplug_of_this_output_trigger_a_check(self):
        for event, reason in (("monitoradded>>HDMI-A-2", "hotplug"), ("x: PrepareForSleep (false,)", "resume")):
            with self.subTest(reason):
                result, _ = self.guard([240], socat=f"echo '{event}'")
                self.assertIn(f"{reason}: HDMI-A-2 at 240 Hz", result.stdout)
        result, _ = self.guard([240], socat="echo 'monitoradded>>DP-1'")
        self.assertNotIn("hotplug", result.stdout)


if __name__ == "__main__":
    unittest.main()
