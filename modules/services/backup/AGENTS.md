# Backup mirroring

- Keep credentials and unrelated repositories outside the read-only Syncthing
  view. Exercise initial sync, daily deltas and interrupted transfer with the
  pinned real programs in disposable directories.
- When asked to reclaim space from the mirrored personal repository, flag the
  transfer-order risk before running `prune`, `forget --prune`, or clearing the
  phone copy. Syncthing can apply deletes before replacement indexes or packs,
  even after a clean pre-prune sync. Keep physical pruning deferred until a
  verified offline restore copy and an authorized cleanup procedure preserve
  recovery throughout the transfer. See [cleanup and reseeding](README.md#deferred-cleanup-and-phone-reseeding).
