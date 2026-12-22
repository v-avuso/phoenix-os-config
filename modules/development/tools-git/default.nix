{ pkgs, user, ... }:

let
  desktopScale = import ../../../config/desktop-scale.nix;
  sourcegit = pkgs.symlinkJoin {
    name = "sourcegit-phoenix";
    paths = [ pkgs.sourcegit ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/SourceGit" \
        --set AVALONIA_SCREEN_SCALE_FACTORS \
        "HDMI-A-2=${toString desktopScale};DP-1=${toString desktopScale};DP-2=${toString desktopScale}"
    '';
  };
in

{
  environment.systemPackages = with pkgs; [
    # Baseline version-control CLI.
    git

    # Git credential storage/auth helper; GPG support disabled to avoid build issues.
    (git-credential-manager.override { withGpgSupport = false; })

    # Visual Git client for history, staging, diffs, branches.
    sourcegit
  ];

  # SourceGit's own Linux chrome pads every window with a 12px transparent
  # shadow margin, which doubles Hyprland's gaps. Pin only the native-frame key:
  # preference.json also holds app-owned state (repositories, layout), so it is
  # not a whole-file baseline. Takes effect when SourceGit next starts.
  home-manager.users.${user.name} = { lib, ... }: {
    home.activation.sourcegitSystemFrame = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      prefs="''${XDG_CONFIG_HOME:-$HOME/.config}/SourceGit/preference.json"
      if [ -f "$prefs" ]; then
        if [ "$(${pkgs.jq}/bin/jq '.UseSystemWindowFrame' "$prefs")" != true ]; then
          tmp="$(mktemp "$prefs.XXXXXX")"
          if ${pkgs.jq}/bin/jq '.UseSystemWindowFrame = true' "$prefs" > "$tmp"; then
            chmod --reference="$prefs" "$tmp"
            mv -f "$tmp" "$prefs"
          else
            rm -f "$tmp"
            echo "sourcegit: left unreadable $prefs unchanged" >&2
          fi
        fi
      elif [ ! -e "$prefs" ]; then
        mkdir -p "$(dirname "$prefs")"
        printf '{\n  "UseSystemWindowFrame": true\n}\n' > "$prefs"
      fi
    '';
  };
}
