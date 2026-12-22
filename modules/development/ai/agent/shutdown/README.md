# Clean OpenShell shutdown (off)

At logout or reboot, OpenShell 0.1.2 can hang until systemd kills it after 45 seconds. The
gateway and the Podman scopes it depends on stop at the same moment, so the gateway cannot
finish its cleanup. `phoenix.agent.shutdownOrdering.enable` fixes that in two parts that only
work together:

- **Order:** container scopes stop after the gateway. `conmon` stays with the Podman service;
  resource limits stay on the workload.
- **Patched images:** supervisor and runtime are built from source with
  [three patches](../../../../../config/update-patches/README.md#openshell-shutdown-candidates).
  They cancel attached clients explicitly, tell an intended stop from a failed recovery, and
  deliver the last log lines.

**State:** off. The same stop fell from 45 to 1.5 seconds in a VM, also when the whole user
manager stops, and a real workload on this computer stopped in 1.2 seconds. Before turning it
on, two trials are missing: the real sandbox GUI, and stopping the host's own user manager.
With [protected identity](../identity.md) it is rejected until that combination was tested.

## How it is built

- [`packages.nix`](packages.nix) builds both programs from the pinned release with the locked
  Rust, Zig and vendor inputs. A cold build takes 4 and 2 minutes with two jobs.
- [`images.nix`](images.nix) takes the official images by digest and replaces only the
  program in each. Everything else must stay identical.
- [`backend.py`](backend.py) loads both images before the gateway starts and checks their IDs.
  It never pulls. It must not take `launch.lock`: the launcher already holds it.
- The image manifest is part of the sandbox revision. Turning the option on therefore
  replaces the sandbox, which needs all clients closed.

## Contracts of OpenShell 0.1.2

Check these before you call something a defect.

- **An intended stop skips the exit report on purpose**
  ([PR 3036](https://github.com/NVIDIA/OpenShell/pull/3036) prevents a hang that way). The
  attached client ends with an error that says so, never with success.
- **The gateway log is a memory tail** of 2,000 events. Lines missing after a restart are not
  lost by the shutdown. Delivery is proven by the acknowledged RPC and the live gateway log.
- **The console shows WARN and above,** the pushed log also INFO. A missing INFO line on the
  console proves nothing.
- **Sandboxes are kept** unless created with `--no-keep`. A client that loses its gateway
  therefore tries for 60 seconds and then ends with status 255.
- **Loopback skips the network policy.** To provoke a denial, use a reserved address such as
  `192.0.2.1`.
- **The workload is frozen when the supervisor connection is lost** and continues only at a
  graceful stop. Its last output can then be missing.
- **Known limits:** the summary of denied connections is sent separately and may not arrive.
  Which call hung originally was never found. Versions 0.1.3 and 0.1.4 contain the same code.

Keep the 5 seconds a workload gets, the 45-second fallback and the resource limits. A shorter
timeout hides the problem.

## Testing it

`tests/run modules/development/ai/agent` covers the loader and the generated units. The
[on-demand VMs](../tests/README.md) need images, given as `{ archive, sha256, id }`:

| Test | Use |
| --- | --- |
| `tests/shutdown.nix` | Rootless Podman works in the guest at all; no OpenShell |
| `tests/shutdown-workload.nix` | Builds the small workload image. The full Phoenix image is too slow to create in a cold guest |
| `tests/shutdown-openshell.nix` | The real gateway, supervisor and runtime |

Options of the last one: `stopMode` (ordinary, transaction, manager), `acceptanceScope` (from
`terminal-delivery` to `full`), `negativeCase`, `moduleUnits` for the generated units, and
`probeCreateOnly` when a sandbox does not even start. The script checks which program really
runs, by its hash.

**A normal stop passes when**

- the workload prints its marker for TERM and the final one,
- both containers end with 0, without SIGKILL or out-of-memory,
- the client reports the cancellation, and exactly one log delivery is acknowledged,
- it takes less than 10 seconds, with order and limits in place.

**Also test** a workload that ignores TERM, and a gateway that is gone. Both must end within the
fallback and report the loss honestly. Watch from outside the part you kill: a log query through
a dead gateway proves nothing.

On the host, use one uniquely named sandbox without personal folders, stop only the gateway
and its two exact scopes, and restore the previous system afterwards. Compare against the
effective installed configuration with shared history, not the plain module inputs.
