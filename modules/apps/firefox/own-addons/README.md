# Own Firefox add-ons

## Intentions

Small private WebExtensions written in this repository instead of third-party
add-ons, deployed like any other Phoenix change. See
[add-on trust](../README.md#add-on-trust) for why they load unsigned.

## Add one

1. Create `modules/apps/firefox/own-addons/<name>/` with a `manifest.json` that sets
   `browser_specific_settings.gecko.id` (for example `<name>@phoenix.local`)
   and `version`.
2. Add the directory to `phoenix.firefox.ownAddons` in
   [`../home.nix`](../home.nix). [`build.nix`](build.nix) packages it
   deterministically; the hardened and compat profiles install it and the
   allowlist and integrity check include it.
3. For the icon, reference `phoenix-logo.svg` in the manifest. The build adds
   the shared [`assets/phoenix-logo.svg`](../../../../assets/phoenix-logo.svg);
   do not copy it into the add-on.
4. Deploy through the normal authorized flow.

## Develop

Iterate without deploying in a throwaway profile, using the Developer Edition
binary without Phoenix policies:

```bash
nix run nixpkgs#web-ext -- run --source-dir modules/apps/firefox/own-addons/<name> \
  --firefox "$(nix build --no-link --print-out-paths nixpkgs#firefox-devedition-unwrapped)/bin/firefox-devedition"
```

The deployed browser locks remote debugging, so `web-ext run` cannot attach
to it.

## Add-ons

- [Phoenix Black](phoenix-black/manifest.json): black browser theme.
- [Phoenix Firefox Toolkit](phoenix-toolkit/README.md): small tools in one
  toolbar popup; add new small tools here rather than as new add-ons.
