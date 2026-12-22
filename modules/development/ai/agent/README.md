# Agent containment and deployment

Lets coding agents work contained, and lets them deploy this system without root.

| Read | For |
| --- | --- |
| [Shared chats](USER_GUIDE.md) | Daily use of the desktop app |
| [Operating guide](../../../../docs/AGENT_SANDBOX.md) | Launchers, boundaries, recovery |
| [Authorization](authorization/README.md) | The gate agents use, its policy and audit |
| [Security review](security-review.md) | Reviewer, approvals, denials and overrides |
| [Policy handovers](policy-transitions.md) | Changing the security policy itself |
| [Open work](BACKLOG.md) and [vision](VISION.md) | What is missing, and where this goes |
| [AGENTS.md](AGENTS.md) | Rules for changing this module |

## Intentions

- Sandboxed GUI and CLI are the everyday defaults, with a working user experience and the
  least authority they need. Containment reduces damage; it promises neither anonymity nor
  perfect isolation.
- Native GUI and CLI stay independent of OpenShell, as the way in for repairs.
- Reuse maintained foundations (Nix-Bwrapper, Flatpak, OpenShell) instead of own sandbox code.
- Chats are shared, with one active GUI at a time. Switching offers to keep the current one or
  to close it gracefully, and never kills work.
- Native credentials stay outside the contained CLI. Share only the data a workflow needs.

## Who owns what

| Responsibility | Owner | Boundary |
| --- | --- | --- |
| Authorization | `authorization/` | Installed decision policy and shared request library |
| Diagnostics | `broker.nix`, `admin.py` | Fixed root socket and Polkit helpers; seven typed operations |
| Deployment and review | `deployment.nix`, `deployment.py`, `security-review.nix` | Immutable source and closure binding, activation, rollback; isolated reviewer and exact approvals |
| Frozen source format | [`source-manifest.py`](source-manifest.md) | Regular files and safe internal links, the same for snapshot, review, transport and store |
| OpenShell runtime | `default.nix`, `image.nix`, `launch.py` | Pinned OpenShell and Podman, workspace and network policy; the worker boundary |
| Sandboxed GUI | `gui.nix`, `gui-*.py` | nix-bwrapper preset and pinned Flatpak manifest; relays into OpenShell. [Diagnosis](gui-diagnostics.md) |
| Shared history | `history-*.py` | [Location, handoff and recovery](history-layout.md) |
| Experimental, off | `identity.nix`, `reservations.nix`, `shutdown-ordering.nix`, disruption guard, explanation | [Identity](identity.md), [reservations](reservations.md), [shutdown](shutdown/README.md), [disruption](disruption.md) |

## How a deployment works

1. The client freezes the Git-visible files of the chosen checkout, including uncommitted
   and new ones. Later edits do not change it.
2. An unprivileged user builds that source. The controller binds source, closure, target and
   the running baseline together.
3. The reviewer reads the difference to the closest approved state. The same source and
   closure are never reviewed twice, on any branch.
4. NixOS checks run before the profile changes. A failed activation rolls back.

- An approval names exact content and the installed policy, never a branch. Activation alone
  creates no trust: without a matching approval it stops with `approved-checkpoint-required`,
  see [recovery](source-manifest.md#one-time-recovery-from-an-older-validator).
- A denial activates nothing and returns a pending decision, which only fresh authentication
  can overrule. An approval survives a failed activation.
- People keep `nixos-rebuild --sudo` through the `phoenix-*` commands. Agents use
  [`phoenix-authorize`](authorization/README.md#command-interface), which never falls back to it.
- Limits are in [transport.json](transport.json), shared by clients, controller and updater:
  8 MiB of files, 32 MiB as JSON. The AI input has its own limit of 256 KiB.

## Contained clients

- **Mounted folders:** `phoenix.agent.workspaces`, by default the code and Projects folders
  and `~/.codex/worktrees`. An explicit list replaces the defaults. Folders must exist, and a
  linked worktree also needs its common Git directory below one of them.
- **Replacing a sandbox:** clients hold an instance lock while they run. A launch that needs
  another revision waits for exclusive use, or fails as busy. Old launchers and manual
  OpenShell clients do not take part, so the first adoption needs all of them closed.
- **Executable identity:** network policies name the real Codex executable, not its wrapper. A
  build check compares it with `/proc/<pid>/exe`.
- **Time zone:** image and GUI follow `time.timeZone`.

## Backend choice

The desktop reaches OpenShell through its SSH proxy, with adapters for account and routing.
[Codex Remote SSH](https://learn.chatgpt.com/docs/remote-connections) and
[NVIDIA's app-server example](https://github.com/NVIDIA/OpenShell/blob/v0.1.2/examples/codex-app-server/README.md)
are maintained alternatives, but selecting a remote host there does not prevent local
execution, and login, history and lifecycle would need the same work again. Reconsider when a
repair here needs much new code, and prove login, a real task, chat continuation and an
outage in isolation first.
