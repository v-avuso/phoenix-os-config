# Desktop activation safety

## Intentions

Keep an existing graphical session usable when its configured packages change.
Build/evaluation success must not be presented as proof of live-session safety.

## Kernel and OS boot trial

The 26.11 trial uses Linux 7.3.7 with the existing ath12k backport. The
`hyprland` hold keeps the accepted 0.56.2 compositor, overview, portal and IPC
package set together. The NVIDIA 595.99.02 driver and matching firmware stay
pinned, with its module rebuilt for 7.3.7.

The previous combined upgrade lost display signal after login and logged an
NVIDIA GSP fault. The trigger remains unconfirmed. Keep the known-good boot entry
and use boot-only staging until a cold login succeeds with all three outputs.
Evaluate Wi-Fi under normal use before treating the kernel change as a remedy.

The held desktop package set applies [Aquamarine PR #498](https://github.com/hyprwm/aquamarine/pull/498)
locally to reject expired framebuffers during monitor restore after suspend.
The guard addresses the compositor crash. Display mode recovery still needs
physical testing. See the [Aquamarine patch entry](../../config/update-patches/README.md#aquamarine)
for the source and hardware checks needed to retire it.

## Live activation checks

`desktop.nix` registers `phoenixDesktop` in NixOS's native `system.preSwitchChecks`.
For `test`, `switch`, and the non-activating `check` action,
`desktop-live-check.py` compares each running Hyprland executable with the resolved
candidate executable. A different build or an inspection error stops activation.
The pinned Nixpkgs compiled wrapper is resolved to its `.Hyprland-wrapped`
executable; detection includes the kernel's truncated `.Hyprland-wrapp` name.
The comparison includes package/dependency changes, not just version numbers.
No running Hyprland, or the exact same executable, permits the operation.

This covers human `phoenix-test`/`phoenix-switch` through nixos-rebuild and the
broker's actual native activation. The broker also invokes the native `check`
action before profile changes and before entering its activation/rollback block:
a rejected preflight must not cause a disruptive rollback activation.
NixOS repeats its native checks when activation is actually attempted.

When blocked, use `phoenix-boot` and reboot when convenient. Boot staging does not
change the current desktop. Logging out/in alone starts the current installed
compositor; it does not apply a configuration that was only staged for next boot.
Do not disable pre-switch checks to work around the rejection.

The check prevents replacing the compositor configuration beneath an older
session. It does not validate all Lua options, predict every service restart,
detect every application crash, or promise safe graphics-driver replacement.
The workspace loader's version/deferred-load guards remain a second safeguard.
The separate experimental protected-unit guard remains disabled; see
[its scope and acceptance limits](../development/ai/agent/disruption.md).

Run `python3 -B modules/desktop-base/tests/desktop-live-check.py`, the desktop-services Nix
fixture, and `modules/development/ai/agent/tests/agent-deployment.py` for the
identity, wiring and preflight/rollback contracts. These are not full desktop or
real activation acceptance; exercise any such trial with the operator idle.
