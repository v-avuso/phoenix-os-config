{ config, lib, pkgs, ... }:

# Low-friction desktop login for the Hyprland host: greetd + ReGreet with
# YubiKey Bio first, plus GNOME Keyring unlock from a TPM-sealed user
# credential. See ./README.md for the flow, enrollment, and trade-offs.
let
  credentialName = "phoenix-keyring";
  credentialPath = "%h/.local/state/phoenix/keyring.cred";

  unlockPython = pkgs.python3.withPackages (ps: [ ps.jeepney ]);
  keyringUnlock = pkgs.writeShellScript "phoenix-keyring-unlock" ''
    exec ${unlockPython}/bin/python3 -I ${./keyring-unlock.py} "$@"
  '';

  enroll = pkgs.writeShellApplication {
    name = "phoenix-keyring-enroll";
    runtimeInputs = [ pkgs.systemd pkgs.coreutils ];
    text = ''
      # Seal the GNOME Keyring password as a TPM-bound credential that only
      # this user can decrypt on this machine. The password goes over stdin
      # only; it never reaches argv, the environment, or a plaintext file.
      state_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/phoenix"
      credential="$state_dir/keyring.cred"

      read -rsp "Current GNOME Keyring (login) password: " password
      echo
      if [ -z "$password" ]; then
        echo "No password entered; nothing changed." >&2
        exit 1
      fi

      # Verify before saving: lock the login collection, then unlock it with
      # the entered password. A wrong password leaves it locked, and the
      # normal prompt still works.
      if ! printf '%s' "$password" | ${keyringUnlock} --verify login; then
        echo "That password did not unlock the login keyring; nothing saved." >&2
        exit 1
      fi

      install -d -m 700 "$state_dir"
      umask 077
      # No PCR binding: Secure Boot enrollment changes PCR 7, which would
      # otherwise invalidate the credential. The host key, TPM, and user
      # scope still bind it to this machine and this user.
      printf '%s' "$password" | systemd-creds --user encrypt \
        --with-key=host+tpm2 --tpm2-pcrs= --name=${credentialName} - "$credential"
      unset password

      systemctl --user start phoenix-keyring-unlock.service || true
      echo "Saved. Future logins unlock the keyring automatically."
      echo "If another collection still prompts, tick its \"unlock whenever I'm logged in\" option once."
    '';
  };
in
lib.mkIf config.programs.hyprland.enable {
  # greetd runs PAM through the `login` substack, so the YubiKey Bio rule
  # (pam_u2f, sufficient, userverification) runs as soon as the remembered
  # user is selected; an absent key or failed match falls through to the
  # Unix password.
  services.displayManager.regreet = {
    enable = true;
    # One output only: SDDM drew on all three monitors.
    cageArgs = [ "-s" "-d" "-m" "last" ];
    settings = {
      GTK.application_prefer_dark_theme = true;
      appearance.greeting_msg = "Welcome back";
    };
    font = {
      name = "Cantarell";
      size = 14;
    };
  };

  environment.systemPackages = lib.mkIf config.services.gnome.gnome-keyring.enable [ enroll ];

  # pam_gnome_keyring can only unlock with a typed password, which a Bio
  # login never provides. Unlock from the sealed credential instead. The
  # credential decrypts only for this user on this machine; anything running
  # as the user can read the unlocked keyring anyway (accepted trade-off).
  systemd.user.services.phoenix-keyring-unlock = lib.mkIf config.services.gnome.gnome-keyring.enable {
    description = "Unlock GNOME Keyring from the TPM-sealed login credential";
    wantedBy = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    partOf = [ "graphical-session.target" ];
    unitConfig.ConditionPathExists = credentialPath;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "phoenix-keyring-unlock-session" ''
        set -o pipefail
        ${pkgs.systemd}/bin/systemd-creds --user decrypt \
          --name=${credentialName} "$HOME/.local/state/phoenix/keyring.cred" - \
          | ${keyringUnlock} --all
      '';
    };
  };
}
