# Unit frame camera drag

## Intentions

- Problem: a right-button press that starts over a unit frame (for example ElvUI's
  faded player frame) is captured by that frame, so dragging does not turn the camera
  the way it does over empty world space.
- Outcome: right-press and move over any unit frame turns the camera and character
  like world mouselook; a plain right-click still opens the unit menu. On by default
  (Add-on overrides → Blizzard UI).
- Constraints: no changes to secure unit buttons, their click registration or
  attributes, bindings or CVars. Only uses unprotected mouselook APIs.

## Behavior

On `GLOBAL_MOUSE_DOWN` with the right button, the feature checks the top mouse focus
and up to three parents for a secure `unit` attribute, which identifies unit buttons
from ElvUI/oUF, Blizzard and other unit frame add-ons. Blizzard's damage meter (`DamageMeter`, its
session windows from `GetSessionWindow`, and anything up to twelve levels below them)
is also eligible. It records the cursor; once the
cursor moves 6 UI units while the button is held, it calls `MouselookStart()`. Release
(`GLOBAL_MOUSE_UP`, or polling `IsMouseButtonDown` if that event is missed) calls
`MouselookStop()`, but only for a mouselook this feature started. Forbidden frames, the
world frame, other buttons and an already active mouselook are left alone.

ElvUI's fader keeps a hovered frame visible, and a held button keeps the hover. While
turning, the feature switches off only that frame's fader **Hover** rule through
ElvUI's `SetOption` and restores it on release, so the frame follows its other rules
(combat, target, health). It is skipped when hover is the frame's only rule, since an
empty fader shows the frame fully, and left alone if ElvUI reconfigures it mid-drag.

Limits: the camera turns once the threshold is crossed, so the first few pixels of
movement are not applied. Blizzard's own right-drag in the world is the protected
`TurnOrActionStart`, which add-ons cannot call; `MouselookStart` gives the same
turning behavior. Scope is unit frames and the damage meter only: making every mouse-enabled frame
right-draggable would break right-drag in maps, lists and other add-on UIs.

## Acceptance (in game)

- Right-click the player frame without moving: the unit menu opens.
- Right-press on the player frame (faded or visible) and drag: the camera and character
  turn; releasing stops turning and does not open the menu.
- Out of combat at full health, the faded player frame stays hidden while turning;
  in combat it stays visible.
- Same in combat, and over target/party frames.
- Right-drag in the world, and right-clicks on bags and action bars, behave as before.
