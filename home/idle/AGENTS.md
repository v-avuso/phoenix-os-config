# Idle command integration

When changing IPC wrappers, verify the complete pinned CLI argument route:
`caelestia shell` adds `ipc call` itself. Check output or a captured route;
an invalid IPC target can still return exit status zero.

Keep manual activation independent of inactivity. The one-second grace gates
wake input after the overlay appears. Verify the native Wayland transition on
every output, including cursor hiding and wake after residual pointer motion.

An overlay's Qt cursor shape alone can leave the compositor cursor visible.
Verify compositor suppression and restoration with the actual mapped layers,
including the last layer closing after shell exit or config reload.

Caelestia IPC selects the package configuration path. After shell package
changes, verify the running instance uses the new path; use the upstream
user service to update runtime ownership, not only a successful activation.

Read `WlSessionLock.locked` live when acting on it. Quickshell 0.3.1 notifies
lock start but not unlock, so bindings and change handlers miss the unlock.
Test blanking after a lock and unlock cycle, not only on a fresh shell.
