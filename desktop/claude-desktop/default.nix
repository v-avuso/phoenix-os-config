{
  config,
  inputs,
  lib,
  pkgs,
  user,
  ...
}:

let
  runtimePkgs = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  app = inputs.claude-desktop.packages.${pkgs.stdenv.hostPlatform.system}.claude-desktop.override {
    withGnomeSearchProvider = false;
  };
  inherit (config.phoenix.claudeDesktop) browser;
  desktopFile = "com.anthropic.Claude.desktop";
  launcher = pkgs.writeShellScript "claude-desktop-launch" ''
    # Desktop Code downloads its own generic Linux executable. Supply its ELF
    # interpreter privately while retaining the native session and user PATH.
    interpreter="$(${lib.getExe' pkgs.coreutils "readlink"} -e /lib64/ld-linux-x86-64.so.2)"
    if [ -z "$interpreter" ]; then
      echo "Claude Desktop: cannot resolve the host ELF interpreter" >&2
      exit 1
    fi
    export NIXOS_OZONE_WL=1
    # Claude narrows PATH before xdg-open runs. Firefox lives in Home Manager.
    ${lib.optionalString (browser != null) "export BROWSER=${lib.getExe browser}"}
    exec ${lib.getExe pkgs.bubblewrap} \
      --bind / / --dev-bind /dev /dev \
      --ro-bind ${runtimePkgs.stdenv.cc.bintools.dynamicLinker} "$interpreter" \
      -- ${lib.getExe app} --password-store=gnome-libsecret "$@"
  '';
  desktop = pkgs.symlinkJoin {
    name = "claude-desktop-${app.version}";
    paths = [ app ];
    postBuild = ''
      rm "$out/bin/claude-desktop" "$out/share/applications/${desktopFile}"
      ln -s ${launcher} "$out/bin/claude-desktop"
      substitute ${app}/share/applications/${desktopFile} "$out/share/applications/${desktopFile}" \
        --replace-fail ${lib.getExe app} "$out/bin/claude-desktop"
    '';
    inherit (app) meta;
  };
in
{
  options.phoenix.claudeDesktop.browser = lib.mkOption {
    type = lib.types.nullOr lib.types.package;
    default = null;
    description = "Browser that opens links from Claude; null leaves the choice to xdg-open.";
  };

  imports = [ inputs.claude-desktop.nixosModules.default ];

  config = {
    nixpkgs.config.allowUnfreePackages = [ "claude-desktop" ];

    programs.claude-desktop = {
      enable = true;
      package = desktop;
      cowork = {
        enable = true;
        users = [ user.name ];
      };
    };

    home-manager.users.${user.name}.xdg.mimeApps = {
      defaultApplications."x-scheme-handler/claude" = [ desktopFile ];
      associations.added."x-scheme-handler/claude" = [ desktopFile ];
    };
  };
}
