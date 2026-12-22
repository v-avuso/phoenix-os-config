# idle

Caelestia display blanking and command-transition fixtures.

`../caelestia/home.nix` consumes these helpers; they are not a standalone module. Tests
and supporting fixtures live in `tests/`; run commands from the repository root using
the [test index](../../tests/README.md).

`blank` maps an overlay on every output at once and fades it to black. For one second,
mouse and keyboard input leave it black. The next movement, click, scroll, or
keypress restores all outputs. `blank off` restores them during the grace period
as well. Restoring fades back out before the overlays unmap. Both fades take
`fadeMs` (250 ms) in `BlankScreen.qml`. Both use `caelestia shell blank ...`.

`blank focus` covers every output except the middle one by position (with three
or more outputs) using the same fade. The middle output keeps keyboard focus and
the cursor. Only a click on a covered output wakes it, after the same grace
period. Its covers use the `phoenix-blank-focus` namespace, which shares the
layer rule but not the compositor cursor hiding. The CLI adds the `ipc call` prefix.

Automatic idle uses the same overlays and wakes the same way, without the grace
period. Only real input wakes: `wakeOn` in `BlankScreen.qml` switches key, move
(pointer travel of 2 px or more, plus scrolling) and click on or off, and keeps
the idle-monitor resume off. That resume also fires when an app takes an idle
inhibitor or starts audio, and compositors resend pointer enter at an unchanged
position when surfaces change, which ended blanks with nobody at the desk. Hyprland skips animations for these layers and redraws their
full area on show and hide. Hyprland suppresses the cursor while a blanking layer
is mapped and restores its previous visibility when the last layer closes.
Outputs retain their signal. The overlay clears if the session locks or the
shell exits, and activation is refused while locked. Activation reads the lock
object live: Quickshell 0.3.1 emits no change when a lock ends, so a `locked`
binding stayed true after the first lock and silently disabled blanking until
the shell restarted.

Caelestia uses its upstream user service on `hyprland-session.target`. Package
changes restart the shell, so IPC addresses the running version rather than a
stale store path. The compositor startup hook starts the target once; it does
not launch an additional unmanaged shell.
