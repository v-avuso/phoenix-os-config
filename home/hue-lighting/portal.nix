# Auto-pick and remember hooks for Hue only. Other apps keep the native consent
# UI. Supply app identity to the existing custom-picker hook (see hue README).
{ portal }:
assert builtins.elem portal.version [ "1.4.1" "1.5.0" ];
portal.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [ ../../config/update-patches/xdg-desktop-portal-hyprland/portal-app-id.patch ];
})
