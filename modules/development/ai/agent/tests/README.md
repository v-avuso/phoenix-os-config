# On-demand trials

`tests/run modules/development/ai/agent` runs the fast fixtures listed in
[`checks`](../checks). They replace the OS, store, build and model with stand-ins. The
trials here need a VM, root or a paid model call, so nothing runs them by itself.

Build each from an exact commit, never from `path:.`:

```nix
let f = builtins.getFlake "git+file:///ABSOLUTE/CHECKOUT?rev=COMMIT";
in import (f.outPath + "/modules/development/ai/agent/tests/NAME.nix") { … }
```

Preview with `--dry-run` first and stop at unexpected downloads or rebuilds. Evidence is
written to the build output; name the commit, not the store path, when you cite a result.
Garbage collection removes the paths.

## Patches against the real desktop app

`python3 -B agent-gui-control-patch.py --source BUILD` patches a copy of an extracted `.vite/build`
folder of the app and proves that nothing but the menu identifier changed.

## Virtual machines

| Factory | Argument | What it proves |
| --- | --- | --- |
| `deployment-peer.nix` | `pkgs` | The socket admits only the configured users; a denied or failed review never reaches activation |
| `activation-runtime.nix` | `pkgs` | Real activation, and rollback after a failing one, with the boot profile unchanged |
| `reservation-lifetime.nix` | `pkgs` | [Reservations](../reservations.md) and [disruption inspection](../disruption.md) survive a killed client and exclude competitors |
| `identity-peer.nix`, `identity-openshell.nix` | `pkgs`; the second also takes images | [Protected identity](../identity.md) |
| `shutdown-openshell.nix` | `pkgs` and images | [Shutdown](../shutdown/README.md) |

Nix realization, reviewer, model or authentication are stand-ins in these. None proves a
real dialog, a model's judgment or compatibility with this computer.

## Real reviewer, without deployment

`agent-review-live.py` runs the production adapter as the user `phoenix-deploy-review` with
its protected login. It reviews one comment-only change, then checks that the same source and
closure on another branch need no second review. At most two model calls. It uses only
`/var/lib/phoenix-deploy-review`; a missing login fails, and nobody signs in for a trial.

1. `python3 -I tests/agent-review-live.py --dry-run`
2. Write a public JSON file into the store with exactly these fields: `claude`, `bwrap`,
   `caBundle`, `reviewHome`, `model`, `effort`, `maxTurns`, `maxBudgetUsd`. Take `claude` from
   `callPackage ./reviewer-claude.nix {}` of the locked package set.
3. With the operator's agreement to the model call and the dialog:

   ```sh
   pkexec /nix/store/UTIL-LINUX/bin/setpriv \
     --reuid=phoenix-deploy-review --regid=phoenix-deploy-review --init-groups --reset-env \
     /nix/store/PYTHON/bin/python3 -I /nix/store/SOURCE/modules/development/ai/agent/tests/agent-review-live.py \
     --allow-paid-review --config /nix/store/PUBLIC-CONFIG.json
   ```

It first runs the offline case as the same user and stops there on failure, before any model
call. Stop at the first failure and never retry automatically.

## Real root, without activation

`review-checkpoint.nix { flake = f; }` packages commands without arguments. Run the matching
`-dry-run` first, then the exact store path under `timeout 120 pkexec` (180 for integration).

| Command | What it does |
| --- | --- |
| `phoenix-review-checkpoint-trial` | Trusts the running system in a private cache. No AI, no build |
| `phoenix-review-integration-trial` | Real build user, reviewer and root checkpoint for a one-comment change, one model call. Prebuild with `phoenix-review-integration-prebuild-plan` |
| `phoenix-review-pending-trial` | Approves one synthetic pending request; wrong operator and replay must fail. No AI |

They take the real deployment lock without waiting, keep their state in one private
folder and remove it. Activation is only recorded. Audit entries of a trial appear in the
normal journal under its PID; they are not production approvals.

Agree with the operator which dialog to approve or cancel before it appears. Labels in the
chat alone once led to the wrong one being approved.
