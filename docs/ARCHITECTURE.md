# Module boundaries

Modules own their implementation, tests, fixtures, documentation and local
guidance. Prefer an import plus minimal configuration so a module can be shared
or extracted without collecting scattered support files. Explicit dependencies
on other modules and host wiring remain visible.

One or two related files may remain flat. Normally group three or more files,
including tests, under a named feature directory; use concise filenames such as
`default.nix`, `helper.py` and `tests/`. A cohesive module may keep tests at module
level rather than create a directory for every implementation file. Encapsulate
when effort is low; avoid speculative abstractions or promising standalone reuse
where application or host dependencies remain.

`home/` owns user integration; `modules/` owns system policy and services;
`home/integrations/` owns couplings between two user modules, such as
[Firefox window identity](../home/integrations/firefox-window-identity/README.md),
so each side exposes only plain options;
`commands/` owns packaged command implementations. Their tests live with those
owners. Shared integration fixtures live at the nearest common owner, such as
`modules/tests/`; the root [test index](../tests/README.md) contains commands and
verification limits. Root documentation covers cross-module operation.

`assets/phoenix-logo.svg` is the single shared logo for Phoenix tools and docs;
reference or package it from there instead of copying it.

Checked-in dependency diffs live in the [patch catalog](../config/update-patches/README.md).
Component modules own their application order, version selection and fixtures.
[Kando](../home/kando/README.md) owns package integration and menu selection
fixtures. The [mouse adapter](../modules/input/mouse-side-button-debounce/README.md)
owns system input handling and its synthetic tests.

Hyprland-specific gaming behavior belongs under
[`home/hyprland/gaming/windows/`](../home/hyprland/gaming/windows/README.md).
Its pure window-metadata classifier is shared by tiling actions and Kando routing.
Kando's parent module owns reusable settings, menus, packaging and persistence;
[`home/kando/hyprland/`](../home/kando/hyprland/README.md) owns its concrete desktop
commands, bindings, session target, window rules and compositor tests. Caelestia
composes them without changing the public configuration options.
