"""Local, on-demand controls for an unmodified Huenicorn process."""
import argparse
import json
import math
import os
from pathlib import Path
import signal
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
import uuid
from http.server import BaseHTTPRequestHandler, HTTPServer
import bridge
import sources

NATIVE = "http://127.0.0.1:8215"
CONFIG = ".config/huenicorn/config.json"
STATE = ".local/state/phoenix-hue-control"
PANEL = "127.0.0.1:8217"


# Huenicorn applies float brightness ** (2 ** (-2 * gammaFactor)).
# At 16, every positive float brightness rounds to 1; zero remains zero.
MAX_GAMMA = 16


def boost_to_gamma(level):
    if level <= 0:
        return level
    return MAX_GAMMA if level == 1 else min(MAX_GAMMA, -math.log2(1 - level) / 2)


def gamma_to_boost(gamma):
    if gamma <= 0:
        return gamma
    return 1 if gamma >= MAX_GAMMA else 1 - 2 ** (-2 * gamma)


def write_private_json(path, value):
    """Atomically replace a private JSON file, keeping mode 600 via the umask."""
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as output:
            temporary = Path(output.name)
            json.dump(value, output, indent=2)
            output.write("\n")
        temporary.replace(path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def native(path, data=None, method="GET"):
    body = None if method == "GET" else json.dumps(data).encode()
    request = urllib.request.Request(NATIVE + path, data=body, method=method,
                                    headers={"Content-Type": "application/json"})
    # Local control traffic must never go through an HTTP proxy.
    with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(request, timeout=2) as reply:
        return json.load(reply)


class Controller:
    def __init__(self, executable, systemd_run="systemd-run"):
        self.executable = executable
        self.systemd_run = systemd_run
        self.process = None
        self.level = None

    def running(self):
        return self.process is not None and self.process.poll() is None

    def start(self, manual=False):
        if self.running():
            return
        config = json.loads((Path.home() / CONFIG).read_text())
        if config.get("boundBackendIP") != "127.0.0.1" or config.get("restServerPort") != 8215:
            raise ValueError("Huenicorn must bind to 127.0.0.1:8215 in its private config.")
        with socket.socket() as probe:
            if probe.connect_ex(("127.0.0.1", 8215)) == 0:
                raise ValueError("Another Huenicorn instance is running. Stop it in its control page first.")
        directory = Path.home() / STATE
        directory.mkdir(parents=True, exist_ok=True, mode=0o700)
        self.locate_bridge(config, directory / "bridge-id")
        environment = os.environ.copy()
        environment.update(OPENCV_FOR_THREADS_NUM="1", OPENBLAS_NUM_THREADS="1", OMP_NUM_THREADS="1")
        # Keep only the latest run: a disconnected stream logs an error per frame.
        unit = "app-" + sources.APP_ID + "-" + uuid.uuid4().hex + ".scope"
        # One-shot picker grant naming this exact scope; see sources.auto_pick.
        write_private_json(Path.home() / sources.GRANT,
                           {"mode": "manual" if manual else "auto", "unit": unit,
                            "expires": time.time() + sources.GRANT_SECONDS})
        with (directory / "huenicorn.log").open("wb") as log:
            # --scope execs the workload in this child; process ownership stays here.
            command = [self.systemd_run, "--user", "--scope", "--quiet", "--unit",
                       unit, "--", self.executable]
            self.process = subprocess.Popen(command, stdout=log, stderr=log,
                                            env=environment, start_new_session=True)

    def locate_bridge(self, config, id_file):
        # Huenicorn only times out when the bridge moves; follow it while stopped.
        username = config.get("credentials", {}).get("username")
        if not username:
            raise ValueError("Pair Huenicorn with the Hue Bridge first.")
        known = id_file.read_text().strip() if id_file.exists() else None
        address = config.get("bridgeAddress")
        if address and bridge.paired(address, username):
            current = bridge.public_id(address)
            if current and current != known:
                id_file.write_text(current)
            return
        match = bridge.discover(username, known)
        if match is None:
            raise ValueError("Hue Bridge not found on this network. Check that it is powered and connected.")
        config["bridgeAddress"] = match[0]
        write_private_json(Path.home() / CONFIG, config)
        id_file.write_text(match[1])

    def stop(self):
        if not self.running():
            return
        # Never signal an externally managed instance or a name-matched PID.
        self.process.terminate()
        try:
            self.process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()

    def channels(self):
        channels = native("/api/channels")
        active = [c for c in channels if c["active"]]
        if not active:
            raise ValueError("No active channels. Configure an edge profile in Huenicorn first.")
        return active

    def choose_screen(self):
        if not self.running():
            raise ValueError("Enable sync before choosing a screen.")
        # Upstream's documented Wayland reset: stop, remove only restoreToken,
        # restart. Never rewrite a config while its owner can still save it.
        self.stop()
        self.clear_restore_token()
        self.start(manual=True)

    def clear_restore_token(self):
        path = Path.home() / CONFIG
        config = json.loads(path.read_text())
        if "restoreToken" not in config:
            return
        config.pop("restoreToken", None)
        write_private_json(path, config)

    def set_level(self, value, save=True):
        if isinstance(value, bool) or not isinstance(value, (float, int)) or not math.isfinite(value) or not -1 <= value <= 1:
            raise ValueError("Glow level must be between -1 and 1.")
        if not self.running():
            raise ValueError("Enable sync and approve screen capture before adjusting glow.")
        # Read the current area each time; channel IDs are not hardcoded to this bridge.
        for channel in self.channels():
            result = native("/api/setChannelGammaFactor/" + str(channel["channelId"]),
                            {"gammaFactor": boost_to_gamma(value)}, "PUT")
            if not result.get("succeeded"):
                raise ValueError("Huenicorn rejected a channel update. Retry to apply to all segments.")
        # Live drag updates only apply; the value on release persists the profile.
        if save:
            native("/api/saveProfile", None, "POST")
        self.level = value

    def state(self):
        if not self.running():
            return {"enabled": False, "ready": False, "level": self.level, "message": "Sync off"}
        try:
            channels = self.channels()
            values = {round(c["gammaFactor"], 4) for c in channels}
            self.level = gamma_to_boost(next(iter(values))) if len(values) == 1 else None
            return {"enabled": True, "ready": True, "level": self.level,
                    "message": "Sync on"}
        except (OSError, ValueError, KeyError):
            return {"enabled": True, "ready": False, "level": self.level,
                    "message": "Starting…"}


def handler_for(controller):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_args):
            pass

        def reply(self, status, value, content_type="application/json"):
            data = value.encode() if isinstance(value, str) else json.dumps(value).encode()
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Content-Security-Policy", "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; connect-src 'self'")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def valid_host(self):
            return self.headers.get("Host") == PANEL

        def do_GET(self):
            if not self.valid_host():
                return self.reply(403, {"error": "Invalid host"})
            if self.path == "/":
                return self.reply(200, Path(__file__).with_name("panel.html").read_text(), "text/html; charset=utf-8")
            if self.path == "/edge-test":
                return self.reply(200, Path(__file__).with_name("edge-test.html").read_text(), "text/html; charset=utf-8")
            if self.path == "/api/state":
                return self.reply(200, controller.state())
            self.reply(404, {"error": "Not found"})

        def do_POST(self):
            # JSON + an exact Origin prevents cross-site forms, fetches and DNS rebinding.
            if not self.valid_host() or self.headers.get("Origin") != "http://" + PANEL:
                return self.reply(403, {"error": "Only the local panel may change sync"})
            try:
                size = int(self.headers.get("Content-Length", "0"))
                if not 0 < size <= 1024 or self.headers.get("Content-Type") != "application/json":
                    raise ValueError("Expected a small JSON request")
                data = json.loads(self.rfile.read(size))
                if not isinstance(data, dict):
                    raise ValueError("Expected a JSON object")
                if self.path == "/api/sync" and type(data.get("enabled")) is bool:
                    controller.start() if data["enabled"] else controller.stop()
                elif self.path == "/api/level" and type(data.get("live", False)) is bool:
                    controller.set_level(data.get("level"), save=not data.get("live", False))
                elif self.path == "/api/screen" and data == {}:
                    controller.choose_screen()
                else:
                    raise ValueError("Unknown control")
                self.reply(200, controller.state())
            except (ValueError, OSError, KeyError, subprocess.SubprocessError) as error:
                # Do not expose native responses/config contents or credentials.
                message = str(error) if isinstance(error, ValueError) else "Huenicorn is unavailable. Check its local setup and try again."
                self.reply(400, {"error": message})
    return Handler


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--huenicorn", required=True)
    parser.add_argument("--open-browser", action="store_true")
    parser.add_argument("--systemd-run", default="systemd-run")
    args = parser.parse_args()
    os.umask(0o077)
    controller = Controller(args.huenicorn, args.systemd_run)
    server = HTTPServer(("127.0.0.1", 8217), handler_for(controller))
    # Signal handlers unwind the server rather than calling shutdown from its own thread.
    def shutdown(*_args):
        raise KeyboardInterrupt
    signal.signal(signal.SIGTERM, shutdown)
    signal.signal(signal.SIGINT, shutdown)
    print("Hue controls: http://127.0.0.1:8217 (sync starts off)", flush=True)
    if args.open_browser:
        subprocess.Popen(["xdg-open", "http://127.0.0.1:8217/"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        controller.stop()
        server.server_close()


if __name__ == "__main__":
    main()
