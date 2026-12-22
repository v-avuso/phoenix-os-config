# Open work

Finished work is in Git. An item here is not a permission to build, enable or activate it.
Optional controls stay off until their real workflow has been accepted.

| Area | State | What is missing |
| --- | --- | --- |
| [Shutdown](shutdown/README.md) | Off. Builds are repeatable, VM and scoped host trials pass | Real sandbox GUI and a full host manager shutdown |
| [Protected identity](identity.md) | Off. Gateway, UID, workspace and broker chain pass in a VM | A deleted sandbox stays listed at the gateway; then the full Codex image, retained login, history, GUI and terminal, migration and return |
| [Reservations](reservations.md) | Off. Ownership, expiry, crash and recovery pass in a VM | Native Polkit, and a real activation and rollback under a reservation |
| [Disruption guard](disruption.md) | Off. Inspection and refusal pass in a VM | A fresh operator exception through the real dialog |
| [Registered commands](authorization/README.md#exact-registered-commands-experimental-off) | Off, no entries. Root, socket and one real review pass | The normal and the critical dialog, approval of the caller boundary, and a real operation worth registering |
| [Explanation before a dialog](authorization/README.md#native-explanation-experimental-default-off) | Off | Trial on the real desktop; it costs one extra click |
| Learned allowlist | Not started | Narrow capabilities, reviewed publication, revocation. A worker must never change live authority directly |
| Direct override with `--security-override` | On. The broker route `phoenix-security-override` is accepted | One accepted run of the direct route, and recovery after a failed activation |
| Module switches | Broker, controller, runtime and GUI have no `enable` | Supported combinations, with native recovery documented. Review off must mean human authentication, never automatic approval |

## Decisions to keep

- `phoenix-authorize --task … --reason … -- COMMAND …` is the only entry for agents. Human
  commands keep `sudo` in the terminal; nothing intercepts `sudo` globally.
- A deployment goes straight to its own review, without a second general AI pass.
- Unknown, unbindable or unsupported requests go to a person. There is no general root shell,
  and no reviewer for one.
- Code quality is not part of the security review.
- For each new operation: fast fixtures, then a disposable VM with real root, socket and
  systemd, then an agreed trial on the host.
