# Run: nix build --impure --file desktop/thunar/tests/thunar-packaging.nix --no-link
# Use tracked Git sources only; never import private ignored checkout notes.
let
  flake = builtins.getFlake ("git+file://" + toString ../../..);
  host = flake.nixosConfigurations.phoenix;
  pkgs = host.pkgs;
  user = import ../../../config/user.nix { inherit (pkgs) lib; };
  home = host.config.home-manager.users.${user.name};
  cliSource = flake.inputs.caelestia-shell.inputs.caelestia-cli.packages.x86_64-linux.default.src;
  expectedPlugins = with pkgs; [
    thunar-archive-plugin
    thunar-volman
    thunar-media-tags-plugin
  ];
in
assert host.config.programs.thunar.enable;
assert host.config.programs.xfconf.enable;
assert host.config.services.gvfs.enable;
assert host.config.services.gvfs.package == pkgs.gvfs;
assert host.config.services.tumbler.enable;
assert pkgs.lib.all (p: builtins.elem p host.config.programs.thunar.plugins) expectedPlugins;
assert builtins.elem pkgs.engrampa host.config.environment.systemPackages;
assert builtins.elem pkgs._7zz host.config.environment.systemPackages;
assert builtins.elem pkgs.zip host.config.environment.systemPackages;
assert builtins.elem pkgs.unzip host.config.environment.systemPackages;
assert home.xfconf.settings.thunar.misc-middle-click-in-tab;
assert !home.xfconf.settings.thunar.last-menubar-visible;
assert home.xdg.mimeApps.defaultApplications."inode/directory" == [ "thunar.desktop" ];
assert home.xdg.mimeApps.defaultApplications."application/zip" == [ "engrampa.desktop" ];
assert home.dconf.settings."org/mate/engrampa/dialogs/batch-add".default-extension == ".7z";
assert pkgs.lib.hasInfix "<submenu>Convert to…</submenu>" home.xdg.configFile."Thunar/uca.xml".text;
assert pkgs.lib.hasInfix "<submenu>Archive</submenu>" home.xdg.configFile."Thunar/uca.xml".text;
assert pkgs.lib.hasInfix "<name>Create ZIP</name>" home.xdg.configFile."Thunar/uca.xml".text;
assert pkgs.lib.any (
  p: toString p == "${flake.outPath}/desktop/thunar/patches/thunar-live-user-css.patch"
) pkgs.thunar-unwrapped.patches;
import ./thunar.nix {
  inherit pkgs;
  caelestiaCliSource = cliSource;
}
