#!/usr/bin/env python3
"""Exercise a Rustic repository on two disposable loopback Syncthing peers."""

import argparse
from contextlib import ExitStack
import hashlib
import json
import os
from pathlib import Path
import random
import secrets
import shutil
import socket
import subprocess
from tempfile import TemporaryDirectory
import time
from urllib import error, request
import xml.etree.ElementTree as ET


FOLDER = "phone-recovery"
REPO_ENTRIES = ("config", "keys", "snapshots", "index", "data")


def run(command, *, root, env):
    result = subprocess.run(command, cwd=root, env=env, capture_output=True, timeout=10)
    if result.returncode:
        raise RuntimeError(f"{command[0]} failed: {result.stderr.decode()}\n{result.stdout.decode()}")
    return result.stdout


def wait_for(description, ready):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        if ready():
            return
        time.sleep(0.1)
    raise TimeoutError(f"Timed out waiting for {description}")


def files(root, entries=REPO_ENTRIES):
    result = {}
    for entry in entries:
        path = root / entry
        for item in [path] if path.is_file() else path.rglob("*"):
            if item.is_file():
                try:
                    with item.open("rb") as stream:
                        digest = hashlib.file_digest(stream, "sha256").hexdigest()
                except FileNotFoundError:
                    continue  # Syncthing can apply a deletion during inventory.
                result[item.relative_to(root).as_posix()] = digest
    return result


class Peer:
    def __init__(self, binary, root, env, name, gui_port, sync_port):
        self.command = [binary, "serve", f"--home={root / name}", "--no-browser",
                        "--no-restart", "--no-upgrade"]
        self.root = root
        self.env = env
        self.name = name
        self.home = root / name
        self.repo = root / f"{name}-repository"
        self.repo.mkdir()
        (self.repo / ".stfolder").mkdir()
        self.gui = f"127.0.0.1:{gui_port}"
        self.address = f"tcp://127.0.0.1:{sync_port}"
        self.log = self.home / "test.log"
        run([binary, "generate", f"--home={self.home}", "--no-port-probing"], root=root, env=env)
        self.config = ET.parse(self.home / "config.xml")
        self.id = self.config.find("device").get("id")
        self.api_key = self.config.findtext("gui/apikey")

    def configure(self, remote, folder_type):
        options = self.config.find("options")
        for key in ("globalAnnounceEnabled", "localAnnounceEnabled", "relaysEnabled",
                    "natEnabled", "crashReportingEnabled", "startBrowser"):
            options.find(key).text = "false"
        options.find("listenAddress").text = self.address
        options.find("reconnectionIntervalS").text = "5"
        options.find("autoUpgradeIntervalH").text = "0"
        options.find("urAccepted").text = "-1"
        self.config.find("gui/address").text = self.gui
        config = self.config.getroot()
        peer = ET.SubElement(config, "device", {"id": remote.id, "name": remote.name})
        ET.SubElement(peer, "address").text = remote.address
        folder = ET.SubElement(config, "folder", {
            "id": FOLDER, "path": str(self.repo), "type": folder_type,
            "rescanIntervalS": "0", "fsWatcherEnabled": "false", "ignorePerms": "true",
        })
        for device_id in (self.id, remote.id):
            ET.SubElement(folder, "device", {"id": device_id})
        self.config.write(self.home / "config.xml")

    def start(self, stack):
        with self.log.open("w") as log:
            process = subprocess.Popen(self.command, cwd=self.root, env=self.env,
                                       stdout=log, stderr=subprocess.STDOUT)

        def stop():
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()

        stack.callback(stop)

    def api(self, endpoint, *, post=False, body=None):
        call = request.Request(
            f"http://{self.gui}/rest/{endpoint}", method="POST" if post else "GET",
            headers={"X-API-Key": self.api_key, "Content-Type": "application/json"},
            data=json.dumps(body).encode() if body is not None else None,
        )
        with request.urlopen(call, timeout=2) as response:
            return response.read()

    def ready(self):
        try:
            return json.loads(self.api("system/ping"))["ping"] == "pong"
        except error.URLError:
            return False

    def scan(self):
        self.api(f"db/scan?folder={FOLDER}", post=True)

    def ignore(self, paths):
        self.api(f"db/ignores?folder={FOLDER}", post=True, body={"ignore": paths})
        self.scan()


def exercise(root, rustic, syncthing):
    # Keep both tools independent of real user config, credentials, and proxy settings.
    env = {"HOME": str(root), "TZ": "UTC", "PATH": os.defpath,
           "RAYON_NUM_THREADS": "2", "GOMAXPROCS": "2"}
    if "TZDIR" in os.environ:
        env["TZDIR"] = os.environ["TZDIR"]
    password = root / "password"
    password.write_text(f"{secrets.token_urlsafe(32)}\n")
    password.chmod(0o600)
    profile = root / "rustic.toml"
    profile.write_text("[global]\n")
    source = root / "source"
    source.mkdir()

    with ExitStack() as ports:
        listeners = [ports.enter_context(socket.socket()) for _ in range(4)]
        for listener in listeners:
            listener.bind(("127.0.0.1", 0))
        numbers = [listener.getsockname()[1] for listener in listeners]
        sender = Peer(syncthing, root, env, "sender", *numbers[:2])
        receiver = Peer(syncthing, root, env, "receiver", *numbers[2:])
        sender.configure(receiver, "sendonly")
        receiver.configure(sender, "receiveonly")

    def rustic_at(peer, *args):
        return run([rustic, "--use-profile", str(profile), "--no-cache", "--no-progress",
                    "--repository", str(peer.repo), "--password-file", str(password), *args],
                   root=root, env=env)

    random_bytes = random.Random(64)
    stable = random_bytes.randbytes(128 * 1024)
    (source / "stable.bin").write_bytes(stable)

    def backup(day):
        edited = random_bytes.randbytes(256 * 1024 + day)
        (source / "edit.bin").write_bytes(edited)
        result = json.loads(rustic_at(sender, "backup", "--json", "--time",
                                      f"2026-11-{day:02d}T05:00", "source"))
        return result["id"], edited

    def restore(snapshot, contents, phase, *, check_index=False):
        restored = root / f"restored-{phase}"
        options = ["--check-index"] if check_index else []
        rustic_at(receiver, *options, "restore", "--no-ownership", snapshot, str(restored))
        assert (restored / "source/stable.bin").read_bytes() == stable, phase
        assert (restored / "source/edit.bin").read_bytes() == contents, phase

    def sync(phase, expected):
        sender.scan()
        wait_for(phase, lambda: files(receiver.repo) == expected)

    rustic_at(sender, "init", "--set-compression", "3")
    first, first_contents = backup(1)
    try:
        with ExitStack() as peers:
            sender.start(peers)
            wait_for("sender Syncthing API", sender.ready)
            receiver.start(peers)
            wait_for("receiver Syncthing API", receiver.ready)
            sync("initial replication", files(sender.repo))
            source_id = json.loads(rustic_at(sender, "cat", "config"))["id"]
            assert json.loads(rustic_at(receiver, "cat", "config"))["id"] == source_id
            restore(first, first_contents, "initial")
            print("Initial replication preserved repository identity and restored both files.", flush=True)

            initial_packs = files(sender.repo, ("data",))
            received_inodes = {name: (receiver.repo / name).stat().st_ino for name in initial_packs}
            second, second_contents = backup(2)
            second_packs = files(sender.repo, ("data",))
            assert initial_packs.items() < second_packs.items(), "daily backup rewrote existing packs"
            sync("daily delta", files(sender.repo))
            assert all((receiver.repo / name).stat().st_ino == inode
                       for name, inode in received_inodes.items()), "daily sync replaced unchanged packs"
            restore(second, second_contents, "daily")
            print("Daily replication added packs and a snapshot while retaining unchanged packs.", flush=True)

            third, third_contents = backup(3)
            updated = files(sender.repo)
            withheld = files(sender.repo, ("data",)).keys() - second_packs.keys()
            assert withheld, "third backup did not write packs"
            receiver.ignore([f"/{name}" for name in sorted(withheld)])
            partial = {name: digest for name, digest in updated.items() if name not in withheld}
            sync("partial replication with new packs withheld", partial)
            restore(second, second_contents, "interrupted")
            print("The prior snapshot restored while new packs were withheld.", flush=True)

            # Simulate the receiver observing snapshot expiry before the newest data packs.
            rustic_at(sender, "forget", "--keep-daily", "1", "--keep-id", first,
                      "--forget-time", "2026-11-04T05:00")
            del updated[f"snapshots/{second}"]
            del partial[f"snapshots/{second}"]
            assert files(sender.repo) == updated, "metadata retention changed more than one snapshot"
            sync("metadata retention with new packs still withheld", partial)
            restore(first, first_contents, "anchor", check_index=True)
            print("After snapshot expiry during partial sync, the permanent anchor restored with --check-index.",
                  flush=True)

            receiver.ignore([])
            sync("resumed replication", updated)
            restore(third, third_contents, "resumed")
            print("The newest snapshot restored after sync resumed.", flush=True)

            # Exercise physical prune only on this disposable pair, after the replica has converged.
            rustic_at(sender, "prune", "--max-unused", "0", "--instant-delete")
            remaining_packs = files(sender.repo, ("data",))
            assert second_packs.keys() - remaining_packs.keys(), "prune removed no packs"
            sync("physical prune replication", files(sender.repo))
            groups = json.loads(rustic_at(receiver, "snapshots", "--json"))
            assert {entry["id"] for group in groups for entry in group["snapshots"]} == {first, third}
            rustic_at(receiver, "check", "--read-data")
            restore(first, first_contents, "pruned-anchor")
            restore(third, third_contents, "pruned-latest")
            print("Physical prune converged in the disposable replica, which passed full integrity and restore checks.")
    except Exception:
        for peer in (sender, receiver):
            if peer.log.exists():
                print(f"\n{peer.name} Syncthing log:\n{peer.log.read_text()}", flush=True)
        raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rustic", nargs="?", default="rustic")
    parser.add_argument("syncthing", nargs="?", default="syncthing")
    args = parser.parse_args()
    binaries = [shutil.which(binary) for binary in (args.rustic, args.syncthing)]
    if None in binaries:
        parser.error("Rustic and Syncthing must be installed or passed as executable paths")
    with TemporaryDirectory(prefix="phoenix-phone-mirror-") as temp:
        exercise(Path(temp), *(str(Path(binary).resolve()) for binary in binaries))
