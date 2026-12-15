"""Source selection policy for Hue's capture requests."""
APP_ID = "org.phoenix.HueSync"
# One-shot grant the panel controller writes just before it starts capture.
GRANT = ".local/state/phoenix-hue-control/picker-grant"
GRANT_SECONDS = 30


def picker_arguments(app_id, arguments):
    arguments = list(arguments)
    if app_id == APP_ID and "--allow-token" not in arguments:
        arguments.append("--allow-token")
    return arguments


def auto_output(monitors):
    """Name the output Hue captures without asking, or None to ask.

    One monitor: that one. Three: the middle one by x position. A single
    portal stream cannot span two outputs, so two and four or more ask.
    """
    screens = sorted((m for m in monitors if m.get("mirrorOf", "none") == "none" and not m.get("disabled")),
                     key=lambda m: (m["x"], m["y"]))
    if len(screens) == 1:
        return screens[0]["name"]
    if len(screens) == 3:
        return screens[1]["name"]
    return None


def auto_pick(app_id, grant, units, monitors, now):
    """Auto-pick only for the panel's own pending start.

    The app ID alone is forgeable. Also require the controller's unexpired
    one-shot grant, and that the granted scope is the only Hue scope running,
    so a second process claiming Hue's ID makes this fall back to the picker.
    """
    if app_id != APP_ID or not isinstance(grant, dict) or grant.get("mode") != "auto":
        return None
    if not isinstance(grant.get("expires"), (int, float)) or now > grant["expires"]:
        return None
    if list(units) != [grant.get("unit")]:
        return None
    return auto_output(monitors())


def selection(output):
    # xdg-desktop-portal-hyprland's picker protocol. No `r` flag: an automatic
    # choice is never saved as a token, so each start follows the current layout.
    return "[SELECTION]/screen:" + output + "\n"
