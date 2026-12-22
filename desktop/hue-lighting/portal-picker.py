"""Auto-pick Hue's screen for the panel's own start; otherwise run the native picker."""
import argparse
import json
import os
import socket
import subprocess
import sys
import time
from pathlib import Path
from sources import APP_ID, GRANT, auto_pick, picker_arguments, selection


def monitors():
    path = Path(os.environ["XDG_RUNTIME_DIR"], "hypr", os.environ["HYPRLAND_INSTANCE_SIGNATURE"], ".socket.sock")
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(2)
        client.connect(str(path))
        client.sendall(b"j/monitors")
        data = b"".join(iter(lambda: client.recv(65536), b""))
    return json.loads(data)


def hue_units(systemctl):
    result = subprocess.run([systemctl, "--user", "list-units", "--plain", "--no-legend", "--state=active",
                             "app-" + APP_ID + "-*.scope"], capture_output=True, text=True, timeout=5, check=True)
    return [line.split()[0] for line in result.stdout.splitlines() if line.strip()]


def take_grant():
    # Consume first so a grant can answer at most one picker request.
    path = Path.home() / GRANT
    try:
        grant = json.loads(path.read_text())
    except (OSError, ValueError):
        return None
    path.unlink(missing_ok=True)
    return grant


def automatic(app_id, systemctl):
    if app_id != APP_ID:
        return None
    grant = take_grant()
    try:
        return auto_pick(app_id, grant, hue_units(systemctl), monitors, time.time())
    except (OSError, KeyError, ValueError, TypeError, subprocess.SubprocessError):
        return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--picker", required=True)
    parser.add_argument("--systemctl", default="systemctl")
    args, forwarded = parser.parse_known_args()
    app_id = os.environ.get("XDPH_APP_ID", "")
    output = automatic(app_id, args.systemctl)
    if output:
        sys.stdout.write(selection(output))
        return
    os.execv(args.picker, [args.picker, *picker_arguments(app_id, forwarded)])


if __name__ == "__main__":
    main()
