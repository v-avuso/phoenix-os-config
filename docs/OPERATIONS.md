# Operations guide

Current operation of the Phoenix workstation: what runs, where changes belong,
everyday commands and recovery. The [README](../README.md) gives the overview
and the [vision](VISION.md) covers future direction.

## Current system

- **Metal:** Hyprland/Caelestia on Wayland, greetd + ReGreet login ([login](../modules/login/README.md)), NVIDIA graphics, and
  CoolerControl with a kernel-backed firmware fan fallback. Plasma is retained
  only on the VM target.
  Wi-Fi power saving is disabled on metal to prioritize connection reliability
  during investigation of recurring WCN7850 stalls; an experimental
  [receive-buffer backport and bounded diagnostic capture](../hosts/metal/wifi/README.md)
  target the held kernel.
  Neither mitigation is a confirmed fix.
  [Game window policy](../home/hyprland/gaming/windows/README.md) keeps classified games tiled;
  direct pointer release until click remains a proposed compositor extension.
- **VM:** historical Plasma/X11 setup, currently untested. Its tracked hardware
  file is a structural placeholder: evaluation can succeed, but deployment
  requires a real generated hardware snapshot.
- **Home Manager:** integrated into NixOS; owns user packages and selected
  settings. Some settings permit live experiments; see
  [configuration and state](CONFIGURATION_STATE.md).
- **Desktop activation:** a [native pre-switch check](../modules/desktop.md) stops
  compositor-changing live activations while Hyprland is running. Build success
  alone does not establish live-session safety; stage those updates for reboot.
- **Security:** inbound firewall, AppArmor, and ClamAV scanning of Downloads.
  OpenSnitch currently allows outbound connections and records them for review;
  it does **not** enforce an outbound allowlist. Audit/auditd are disabled.

## Where changes belong

| Path | Responsibility |
| --- | --- |
| `flake.nix`, `flake.lock` | Host outputs and pinned dependencies; `default` aliases `metal` |
| `config/` | Shared user identity, canonical checkout path, and shared facts |
| `hosts/metal/`, `hosts/vm/` | Host entrypoints, hardware snapshots, host-specific behavior |
| `modules/` | Shared system services and policies |
| `home/` | User packages, desktop integration, and application settings |
| `commands/`, `home/commands.nix` | Packaged executables and user PATH registration |
| [`config/update-patches/`](../config/update-patches/README.md) | Dependency diffs and their retirement conditions |

[Hue edge lighting](../home/hue-lighting/README.md) provides a login-started control
panel with an on-demand sync toggle and linked glow control for the selected source.

The [architecture guide](ARCHITECTURE.md) describes reusable module boundaries
and colocated tests. Keep modules small enough to understand; introduce abstractions
when actual repetition warrants them. Comments and commit bodies preserve local rationale;
there is no exhaustive decision ledger to maintain.

The [agent operating guide](AGENT_SANDBOX.md) describes containment,
launchers and reviewed deployment; [acceptance](AGENT_SANDBOX_ACCEPTANCE.md)
records installation and runtime status separately.

## Everyday commands

Home Manager installs commands on the user's PATH for Bash, Fish, agents,
scripts, and keybinds. `config/user.nix` defines `repoDirectory`; override the
checkout temporarily with `PHOENIX_REPO_ROOT`. `phoenix-target --info` explains
automatic selection from the root filesystem UUID. `PHOENIX_TARGET=metal`,
`metal-4tb` or `vm` can confirm the selection; conflicts and unknown physical
roots stop the command.
Command implementations are packaged with the system generation; rebuilds use
the selected live checkout as their flake source.

Human `phoenix-test`/`phoenix-switch`/`phoenix-boot` use `nixos-rebuild --sudo`,
retaining terminal sudo/fingerprint authentication and rebuild progress. Agents
use the separate [reasoned broker interface](../modules/development/ai/agent/authorization/README.md#command-interface)
for immutable authenticated deployment. Broker review/reservations do not govern
an administrator's direct sudo route.

| Command | Effect |
| --- | --- |
| `phoenix-dry-build` | Evaluate the build plan without building or activating |
| `phoenix-build` | Build the system without activation |
| `phoenix-gc` | Apply the generation retention rule, then collect unreachable Nix store paths |
| `phoenix-test` | Build and activate now; leave the next-boot generation unchanged |
| `phoenix-switch` | Build, activate now, and select the generation for next boot |
| `phoenix-switch --trust-active` | Switch, show commit and changed files, then on `y` trust the running system for security review with the same sudo authentication |
| `phoenix-boot` | Build and select the generation for next boot; leave the running system unchanged |
| `insomnia` | Inhibit sleep until interrupted |
| `phoenix-logout` | Leave the supported active desktop session |

`phoenix-rebuild <action>` is the dispatcher. For example:

```sh
PHOENIX_TARGET=metal phoenix-build
phoenix-rebuild --print switch
```

The same cleanup runs automatically every Sunday at 21:00 Europe/Berlin through
the upstream `nix-gc` timer ([module](../modules/services/nix-gc/README.md)). The timer is
persistent, so a run missed while powered off happens at the next boot. Run
`phoenix-gc` for an immediate cleanup: it starts the same service with interactive
`sudo`. Both keep all generations from the last 14 days, at least the newest 10,
and the last known-booted ones. A desktop notification appears if storage stays
large afterwards.

`test` changes the live system; it is not an evaluation check. Activation needs
authorization and interactive authentication where required. Agent workflow and
privilege rules are in [AGENTS.md](../AGENTS.md).

## Hardware and recovery

Hardware snapshots are intentionally tracked. After reinstalling or changing
storage, generate a snapshot for that installation, review filesystem UUIDs,
boot devices, encryption and swap, then include it in Git. Temporary USB,
bind, network, and VM shared-folder mounts must not accidentally become boot
requirements. Helpers do not bootstrap missing hardware files.

See the [recovery runbook](RECOVERY_RUNBOOK.md) for generation rollback,
fresh installation, and private-state restoration. A NixOS rollback restores
system configuration; it does not restore documents, databases, credentials,
or all mutable settings.

The prepared [4 TB SSD migration](../hosts/metal/storage-migration/README.md) retains
`metal`/`default` for rollback and adds `metal-4tb`. Its QUICKSTART uses one portable
live-USB launcher, with separate restore/install approvals. Root UUID guards bind
commands, updater and agent deployment to the correct installed target.
Updates and Syncthing remain held on the migration target
until their documented acceptance checks pass.

## Git commit signing

Home Manager signs every commit and tag with the dedicated SSH key
`~/.ssh/id_ed25519_git_signing` (no passphrase, signing only, never a GitHub
authentication key), so humans and native agents sign without prompts or a
YubiKey. Its public key is a GitHub *Signing Key* and is trusted locally via
`~/.config/git/allowed_signers`. The private key is unencrypted local state:
anyone running as the user can sign. If it leaks or is lost, remove it from
GitHub, generate a new key with
`ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519_git_signing`, update the
public key in [home/default.nix](../home/default.nix) and add it to GitHub.
Commits made by the contained `phoenix-agent` user are not signed by this key.
The signed `trust-baseline-2026-12-15` tag vouches for the unsigned history before it.

[Media viewers](../modules/apps/README.md): local audio/video in mpv and images in swayimg.

## Operational guides

- [Automatic updates](UPDATES.md): scheduled checks, source selection,
  conditional holds, safe Git integration and next-boot staging.
- [Dependency patches](../config/update-patches/README.md) records each local diff,
  why it exists and what would allow its removal.
- [Rustic backups](../modules/services/backup/README.md): local snapshots, retention,
  integrity checks, and recovery.
- [Fan control](FAN_CONTROL.md): safety ownership, hardware discovery,
  reconciliation, and fallback checks.
- [YubiKey PAM](YUBIKEY_PAM.md): enrollment, local authentication, and
  password fallback.
- [Configuration and state](CONFIGURATION_STATE.md): declarative baselines,
  live experiments, and settings persistence.
- [Cryptography audit](CRYPTOGRAPHY_AUDIT.md): observed algorithms,
  configuration owners, and recheck points for future migrations.
- [Media workflow](../modules/apps/media/MEDIA_WORKFLOW.md): fallback-tagged yt-dlp downloads,
  conservative AcoustID/MusicBrainz matching, and Picard review.
- [Validation](VALIDATION.md): build checks and one combined manual
  acceptance pass after authorized activation.

OpenSnitch observation is deliberately permissive to avoid repeated connection
prompts. Review local events with
`journalctl -t opensnitchd --since '30 days ago' --all -o json`. Journald's
`MESSAGE` may be a byte array; JSON output preserves its bytes for CLI analysis.
Logs contain private process/network information. Retention is capped at
30 days and 1 GB,
so volume can shorten the available history. Review traffic and test essential
workflows before designing enforcement rules.

Media commands (`dlm`, `dlv`) and their codec, staging and metadata policies are
documented in [Media workflow](../modules/apps/media/MEDIA_WORKFLOW.md). Video defaults to AV1/Opus
WebM with selective stream copying and NVIDIA encoding; unsuccessful optimization
retains the validated source. `--original` bypasses conversion.
