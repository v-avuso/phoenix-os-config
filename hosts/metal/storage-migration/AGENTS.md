# Storage migration

- Preserve the source installation, native disk identity checks, and recovery
  throughout migration. Read the [migration runbook](README.md) before touching
  live disks or preparing a recovery run. Its original quickstart records the
  completed migration and requires fresh recovery review before any retry.
- Resolve absolute `/etc` and Nix-store symlinks inside the offline root being
  inspected. Following them from the running host can read the wrong installation.
- Keep cold Btrfs source mounts at `ro,rescue=nologreplay`. Test both emitted mount
  options and native mount validation to preserve the no-write boundary.
- Check cold SQLite state on disposable writable DB/WAL copies. SQLite can require
  SHM creation even with `mode=ro`. Preserve the underlying error and use the
  disposable copy to distinguish access failure from missing or corrupt state.
- Compare native hardware identity fields with only documented padding removed.
  `lsblk --raw` can hex-escape NVMe serial padding. Exercise native and fallback
  representations in preflight checks.
- Before closing a migration, exercise reviewed deployment as well as human
  switching. Complete home omits service-owned reviewer login under
  `/var/lib/phoenix-deploy-review`. Restore it selectively through the installed
  importer. Old checkpoints require matching target, policy, and closure. See
  [reviewer state and frozen approvals](README.md#reviewer-state-and-frozen-approvals).
