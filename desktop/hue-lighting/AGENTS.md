# Hue source selection

- Hue auto-picks its screen by layout (operator decision, 2026-12-15): one
  monitor → it, three → the middle by x, else the native picker. The scope app
  ID is forgeable, so auto-pick also requires the controller's one-shot grant
  (written just before its own start, 30 s expiry, consumed by the first picker
  call) naming the exact scope, and that scope must be the only Hue scope.
  Never auto-pick on the app ID alone, and never extend auto-pick to windows,
  regions, restore tokens or other apps.
- `Source…` writes a manual grant, so the native picker appears and its choice
  is remembered. Normal starts preserve Huenicorn's restore token. Clear it only
  for that explicit action after stopping its owner.
- Verify portal routing with `tests/portal-runtime.py` on an isolated bus and
  private state. Unrelated apps must still get the native picker. Do not restart
  shared desktop services merely to test changes.
- Panel copy: short sentences, no semicolons or em dashes. Status shows short
  states only. Guidance belongs in the info tips.
