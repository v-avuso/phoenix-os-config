# Configuration and state

Nix/Home Manager is the source of truth for lasting configuration. Application
files may also contain private data or live experiments; identify ownership
before writing or reconciling them.

## Three ownership models

| Model | Behavior | Examples |
| --- | --- | --- |
| Declarative configuration | Store-backed files or managed keys; edits belong in Nix | Shell logic, static Hyprland files, security policies |
| Writable baseline | Ordinary writable settings file initialized from Nix; explicit activation reasserts its baseline | Caelestia `shell.json`, VSCodium settings/keybindings |
| Persistent application/user state | App owns it; restore separately and leave it out of reconciliation | Browser databases, credentials, documents, sessions |

CoolerControl uses a specialized, hardware-aware reconciler for Phoenix-owned
fan profiles. Its safety boundary and firmware fallback take precedence over
convenient settings experiments; preserve unrelated daemon state. Do not
replace this mechanism with generic file copying.

[Hue sync](../desktop/hue-lighting/README.md) declares an app-specific native
portal picker checkbox default in Nix. Capture still requires initial native
source approval. Bridge credentials, profiles and remembered capture restore tokens
remain private Huenicorn state, outside reconciliation.

## Writable baseline lifecycle

Caelestia's isolated `shell.json` on metal and VSCodium's `User/settings.json`
and `User/keybindings.json` use the same narrow JSON writer. The shared
NixOS/Home Manager integration applies this lifecycle to enabled baselines on
both hosts:

Caelestia's Super+Shift+L sleep shortcut and down gesture run
`systemctl suspend`. The launcher Sleep action and session menu keep their
upstream behavior and commands.

- A fresh home gets a writable file from the declared baseline; a legacy managed
  symlink can be migrated to an ordinary file.
- Live UI edits are allowed. Existing experiments survive logout and reboot.
- Explicit NixOS `switch`/`test` activation reasserts the baseline, even when
  reactivating the same generation. Direct Home Manager activation also
  reasserts it. `build`/`dry-build` do not change the file; `boot` does not
  reassert an existing runtime file on the next boot.
- To retain an experiment, inspect the runtime settings against the baseline,
  review meaningful changed keys, and update the Nix declaration **before**
  activating. Reassertion deliberately discards unpromoted changes.

SourceGit's `preference.json` is app-owned state; Home Manager activation
only pins `UseSystemWindowFrame` so Hyprland gaps are not doubled by its
shadow margin (see `modules/development/tools-git/default.nix`).

These rules cover registered settings files, not every mutable file. Static
Hyprland configuration remains store-backed. VSCodium has its own Home Manager
registration with writable settings/keybindings under its native `VSCodium`
configuration directory, while extensions remain immutable and workspace/app
state remains app-owned. Firefox needs a carefully selected preference
allowlist before any such change.

On metal, Caelestia owns the 300-second idle timeout and the manual `blank`
command used by Kando. Both show opaque overlays on all outputs and keep their
display signals active. Manual blanking ignores wake input for the first second.
See [display blanking](../desktop/caelestia/idle/README.md) for wake and restore behavior.

Hypr-persist on metal keeps private executable session state under
`~/.local/state/phoenix-hypr-persist`; Nix never reconciles it. Restore adopts
existing windows or relaunches missing apps and rebuilds tiling layouts; splash
closing is limited to Discord and Firefox windows return to their workspaces by
[window identity](../desktop/firefox-window-identity/README.md). Caelestia's logout,
reboot and power-off stop its daemon before clients close so native SIGTERM
saves current state; other paths fall back to the last two-minute save.
Exact Codex launch overrides preserve Native versus Sandboxed containment;
other applications use upstream resolution. Reboot fidelity is a prototype
acceptance check, not process/RAM continuation or a substitute for backups.

Metal's [monitor workspaces](../desktop/workspaces/README.md) use five dedicated
slots per screen: left 1–5, middle 6–10, right 11–15. Caelestia shows the active
monitor's numeric group, including empty slots. Kando's Global menu opens the
all-monitor HyprExpo overview and navigates within the pointer monitor's group.

Discord uses ordinary workspaces. `desktop/caelestia/home.nix` excludes its class from
upstream communication routing and disables its entry in the declarative
`caelestia/cli.json`: Super+D must neither launch nor move Discord into the
overlay. Other communication clients and special workspace controls retain
upstream behavior. Move an existing overlay window to a numeric workspace once;
changing the startup rule does not relocate already-open windows.

Kando on metal uses a private config root. Only its `config.json` and `menus.json`
are writable baselines; every service start also reasserts them, including login
and restart. This deliberately differs from Caelestia/VSCodium experiment
preservation: promote Kando edits before restarting it. Chromium caches and other
app-owned state remain untouched. Menu-launched apps regain the normal config
root and use upstream systemd isolation to survive a Kando service restart.
During the Hyprland session, a user service checks both Kando shortcut
registrations every three seconds. If a registration stays missing across two
valid compositor replies and the same Kando process is still running, it
restarts Kando and checks for both shortcuts again. Failed recovery attempts
back off before retrying. See the `kando-shortcut-recovery.service` user journal.
The restricted non-root filter debounces the physical mouse's two side buttons
and emits held F23 (global) / F24 (context) through a separate virtual keyboard.
Mouse movement, ordinary clicks and high-resolution scrolling pass unchanged.
The side buttons no longer send Back/Forward. Menu conditions remain in Kando.

Kando keeps focus only while its menu window is visible; normal Hyprland
focus-follows-mouse remains enabled. Both side-button menus select actions
at the default 100px gesture radius while held; release at the center cancels.
Hover mode enables final actions without a click.

Timewall on metal reads an external HEIC at runtime and owns only its generated
frame cache/session PID state. The asset never enters Git or the Nix store.
Caelestia remains the wallpaper/theme owner: a narrow adapter writes through its
CLI and applies dark mode at session start, independent of frame colours. No
time-based theme changes are scheduled; manual Caelestia changes remain possible
until the next session start.
Missing/broken assets fall back to generated black without repeated restarts;
restore the asset and restart the wallpaper service to resume. Manual Caelestia
changes remain possible; the wallpaper service continues selecting frames on its
own schedule.

On metal, Thunar preferences use managed xfconf keys and its custom actions use
one immutable `Thunar/uca.xml`; bookmarks, history and session state stay app-owned.
Caelestia remains the sole palette/CSS generator. Its GTK theme name follows the
mode, and Thunar watches the generated GTK3 CSS directory to replace a validated
application-scoped provider. Invalid updates retain the last good palette.
GTK's original user provider remains loaded, so removing CSS rules can require
one Thunar restart. The watcher needs the GTK3 config directory at startup.
Generic plugins/GVfs/thumbnails belong to the NixOS Thunar module, not Caelestia.
Thunar’s Create Archive action opens Engrampa and defaults to `.7z`. A password
enables AES-256 encryption, and “Encrypt the file list” also hides filenames.
Leave the password empty for an unencrypted archive or select ZIP explicitly.

## Protected state and extension rules

Never blanket-overwrite Firefox or Codex profiles, cookies, history, bookmarks,
logins, certificates, extension storage, application databases, credentials,
KeePass databases/keys/pairings, Obsidian vaults, workspace/repository lists,
session state, documents, or caches as configuration.

Adopt another writable baseline only when interactive edits are useful and the
settings file or selected keys can be separated from user state. Define which
activation reasserts it, initialization and symlink migration, permissions,
reload behavior, rollback limits, and semantic change review. Keep sensitive
policy settings declarative. Reuse the existing narrow JSON writer when those
same file-level semantics apply; avoid a blanket profile framework or sweeping
application state into the baseline registry.

Caelestia shell process ownership belongs to its upstream user service on
`hyprland-session.target`; package changes restart it to keep IPC and the
running configuration path aligned.


## WoW Retail profile

The [WoW module](../modules/apps/games/wow/README.md) reuses the JSON baseline
writer for `~/.config/instawow/profiles/phoenix-retail/config.json` on Home Manager
activation. It migrates the former store symlink to a writable profile because
native OAuth configuration rewrites that file. Only the profile name and AddOns
path are declarative; global credentials and SQLite package state remain private
app-owned state. The package-update timer never reapplies in-game settings/WTF.
