{ config, user, ... }:

{
  programs.keepassxc = {
    enable = true;

    settings = {
      General = {
        RememberLastDatabases = true;
        OpenPreviousDatabasesOnStartup = true;
        LastOpenedDatabases = "${user.homeDirectory}/sync/personal/keypass.kdbx";
      };

      Browser = {
        Enabled = true;
        UpdateBinaryPath = false;
      };
    };
  };

  # Open KeePassXC with the desktop session so its unlock dialog is waiting
  # after login. After the first unlock, auto-lock re-unlocks through Polkit
  # quick unlock (YubiKey Bio fingerprint), see modules/security/YUBIKEY_PAM.md.
  systemd.user.services.keepassxc = {
    Unit = {
      Description = "KeePassXC password manager";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${config.programs.keepassxc.package}/bin/keepassxc";
      Restart = "no";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
