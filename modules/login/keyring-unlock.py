"""Unlock GNOME Keyring collections with a password read from stdin.

`gnome-keyring-daemon --unlock` cannot unlock an already running daemon, so
this uses the daemon's own D-Bus unlock call over a plain Secret Service
session. The password arrives on stdin and is never logged.

Usage:
  keyring-unlock.py --all            try every locked collection
  keyring-unlock.py --verify NAME    lock NAME, then unlock it (enrollment check)
"""

import sys

from jeepney import DBusAddress, new_method_call
from jeepney.io.blocking import open_dbus_connection

BUS = "org.freedesktop.secrets"
ROOT = "/org/freedesktop/secrets"
SERVICE = DBusAddress(ROOT, bus_name=BUS, interface="org.freedesktop.Secret.Service")
INTERNAL = DBusAddress(
    ROOT, bus_name=BUS, interface="org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface"
)


def call(conn, address, method, signature=None, body=()):
    reply = conn.send_and_get_reply(new_method_call(address, method, signature, body))
    if reply.header.message_type.name == "error":
        return None
    return reply.body


def properties(path):
    return DBusAddress(path, bus_name=BUS, interface="org.freedesktop.DBus.Properties")


def locked(conn, path):
    body = call(conn, properties(path), "Get", "ss", ("org.freedesktop.Secret.Collection", "Locked"))
    return None if body is None else bool(body[0][1])


def unlock(conn, session, path, password):
    secret = (session, b"", password, "text/plain")
    return call(conn, INTERNAL, "UnlockWithMasterPassword", "o(oayays)", (path, secret)) is not None


def main(argv):
    if argv[:1] not in (["--all"], ["--verify"]) or (argv[0] == "--verify" and len(argv) != 2):
        print(__doc__, file=sys.stderr)
        return 2
    password = sys.stdin.buffer.read()
    if not password:
        print("keyring-unlock: no password on stdin", file=sys.stderr)
        return 2

    conn = open_dbus_connection(bus="SESSION")
    opened = call(conn, SERVICE, "OpenSession", "sv", ("plain", ("s", "")))
    if opened is None:
        print("keyring-unlock: Secret Service unavailable", file=sys.stderr)
        return 1
    session = opened[1]

    if argv[0] == "--verify":
        path = f"{ROOT}/collection/{argv[1]}"
        if locked(conn, path) is None:
            print(f"keyring-unlock: collection {argv[1]} not found", file=sys.stderr)
            return 1
        call(conn, SERVICE, "Lock", "ao", ([path],))
        return 0 if unlock(conn, session, path, password) and locked(conn, path) is False else 1

    collections = call(conn, properties(ROOT), "Get", "ss", ("org.freedesktop.Secret.Service", "Collections"))
    paths = collections[0][1] if collections else []
    unlocked = still_locked = 0
    for path in paths:
        if locked(conn, path) is not True:
            continue
        name = path.rsplit("/", 1)[-1]
        if unlock(conn, session, path, password):
            unlocked += 1
            print(f"keyring-unlock: unlocked {name}")
        else:
            still_locked += 1
            print(f"keyring-unlock: {name} uses a different password; left locked")
    return 1 if still_locked and not unlocked else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
