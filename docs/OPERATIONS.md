# Operations

How to run the system day to day. If it does not start, go to the
[recovery runbook](RECOVERY_RUNBOOK.md).

## Commands

| Command | What happens |
| --- | --- |
| `phoenix-dry-build` | Shows what would be built |
| `phoenix-build` | Builds, changes nothing |
| `phoenix-test` | Builds and uses it now; a reboot returns to the previous state |
| `phoenix-switch` | Builds, uses it now and from the next boot on |
| `phoenix-boot` | Builds, uses it from the next boot on |
| `phoenix-update` | Runs the [automatic update](../modules/services/updates/README.md) now |
| `phoenix-gc` | Removes [old generations](../modules/services/nix-gc/README.md) now instead of on Sunday |
| `phoenix-logout` | Leaves the desktop session cleanly |
| `insomnia` | Keeps the computer awake until interrupted |
| `commands/phoenix-new-host NAME` | Adds the computer it runs on |
| `commands/phoenix-push` | Pushes Phoenix and all published modules |

- `phoenix-switch --trust-active` also marks the running system as the reviewed
  starting point for the next security review, after showing you the changes.
- `phoenix-rebuild --print switch` shows the command without running it.
- The commands work on the checkout named in [`config/user.nix`](../config/user.nix);
  `PHOENIX_REPO_ROOT` points them to another one. They stop if the checkout does not
  describe this computer; `phoenix-target --info` shows how it was recognized.
- They ask for `sudo` with fingerprint or password. Agents use the
  [broker](../modules/development/ai/agent/authorization/README.md) instead.

## Changing settings

| Kind | How it behaves | Examples |
| --- | --- | --- |
| Declared | Change it here; the app cannot | Services, shell, Hyprland |
| [Mutable settings](../modules/mutable-settings/README.md) | Change it in the app; `test` and `switch` restore the declared version | Caelestia, VSCodium, Kando |
| App data | Never touched by Phoenix | Browser profiles, databases, logins, documents |

Before `test` or `switch`, copy experiments you want to keep into the module.
Never manage a file that mixes settings with passwords, history or sessions.

## After a larger desktop change

Tests cannot see the screen. After changes to graphics, login or the desktop:

1. Reboot. Log in with the fingerprint, and once with the password.
2. Look at all monitors, the bar, sound and the network.
3. Suspend and wake up. Lock and unlock.
4. Check that an old generation is still in the boot menu before you remove anything.

`phoenix-test` and `phoenix-switch` refuse to replace Hyprland while it is running;
use `phoenix-boot` and reboot. See [desktop safety](../modules/desktop-base/README.md).

## Security at a glance

- **On:** inbound firewall, AppArmor, ClamAV for downloads, encrypted disks, and
  [fingerprint or password](../modules/security/YUBIKEY_PAM.md) for every privileged action.
- **Prepared:** [Secure Boot](../hosts/phoenix/secure-boot.md) with automatic unlocking
  of the disks. It works once its keys are enrolled in the firmware; `bootctl status`
  shows the state.
- **Observing only:** OpenSnitch records outgoing connections and blocks nothing. Read
  them with `journalctl -t opensnitch --since '30 days ago' --all -o json`. They
  contain private information and are kept for at most 30 days. There is no window,
  because the root daemon would accept orders from it.
- **Agents:** what they may do is described in [agent containment](AGENT_SANDBOX.md).

## Signed commits

Commits are signed with an SSH key that is used for nothing else,
`~/.ssh/id_ed25519_git_signing`. It has no passphrase, so agents can sign too, and so
could anyone who runs programs as you. If it is lost or leaked: remove it on GitHub,
run `ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519_git_signing`, put the public key
into [`config/user.nix`](../config/user.nix) and add it to GitHub as a signing key.
The signed tag `trust-baseline-2026-12-15` vouches for the unsigned commits before it.
