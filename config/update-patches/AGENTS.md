# Dependency patches

## Intentions

Keep local diffs discoverable and retire them when their purpose is met upstream
or the local behavior is deliberately removed.

- Keep checked-in dependency diffs here and keep application and test wiring
  with the owning component. Record the reason, provenance, wiring and removal
  evidence in the [catalog](README.md).
- The [update policy](../../docs/UPDATES.md#central-exceptions) accepts only
  direct child patch files. Set an expiry threshold only after verifying the fix
  in the exact source the updater observes. Record a manual removal condition for
  other patches.
- On retirement, update the wiring and catalog, remove the unused diff and run
  the affected workflow checks. Routine expiry leaves patch files for manual
  cleanup.
