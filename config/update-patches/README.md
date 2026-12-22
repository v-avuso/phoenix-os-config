# Dependency patches

A patch lives with the module that applies it, in `<module>/patches/`. The
`README.md` next to it says why the patch exists, where it comes from and what
allows its removal; `tests/run tests` fails when an entry is missing. List all
patches with `git ls-files '*.patch'`.

This folder holds only patches without a module of their own:

- **Quick fixes:** a file placed directly here can be applied to any package
  through [`config/updates.json`](../../modules/services/updates/README.md#holds-and-temporary-fixes),
  without editing a module. The updater drops the entry once a fixed version is
  out; the file is removed by hand afterwards.
- **OpenShell:** the patches below.

## OpenShell shutdown candidates

[The candidate package recipe](../../modules/development/ai/agent/shutdown/packages.nix)
applies all three patches to OpenShell 0.1.2 at `6648bd0` for the
opt-in shutdown ordering feature. Provenance is `08d7c870` and the
[shutdown validation receipts](../../modules/development/ai/agent/tests/shutdown-cancellation/README.md).

- [supervisor.patch](openshell/supervisor.patch) delivers explicit administrative
  cancellation to an attached client with bounded writer drain. This path
  skips the durable report RPC. Remove once a matched upstream supervisor
  delivers the expected terminal cancellation and completes stop within
  the ten-second acceptance limit.
- [runtime-classification.patch](openshell/runtime-classification.patch)
  distinguishes a successful administrative stop from an expired
  recovery failure. Remove once the matched upstream runtime proves both
  outcomes and preserves the original classification across stop retries
  and competing shutdown owners.
- [log-drain.patch](openshell/log-drain.patch) drains the accepted log tail and
  waits for the gateway RPC acknowledgement within a fixed budget. Remove
  once official matched binaries deliver the tail and acknowledgement on
  ordinary and ordered shutdown and handle peer loss with bounded local cleanup
  and an accurate unacknowledged result.
