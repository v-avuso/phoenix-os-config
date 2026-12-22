# Folders shared with the phone and the tablet.
{ config, lib, ... }:
let
  phoneBackup = config.services.phoenixBackup.phone;
  phone = "V-Smartphone";
  tablet = "V-Tablet";
in
{
  phoenix.sync = {
    devices = {
      ${phone} = "FMR26EN-JWMX4BZ-BMJKBXK-4XNNBIP-6P7GMWI-EOGHAIH-NXBUWKM-NUFV6A2";
      ${tablet} = "6GRGM55-TEQVGTV-FKFESFH-AC3LIWN-NLJDITM-2A5U3VD-SJRYQ7T-GKRH6QL";
    };
    folders = {
      scans = { id = "cvh8w-sqnsh"; devices = [ phone ]; };
      music = { id = "edxdj-scujh"; devices = [ phone ]; };
      media = { id = "kjuh3-ybmkz"; devices = [ phone tablet ]; };
      camera = { id = "cj1t7-e1ozi"; devices = [ phone ]; };
      knowledge = { id = "qw4b9-tsser"; devices = [ tablet ]; };
      personal = { id = "rrjk6-kxuwh"; devices = [ phone tablet ]; };
    };
  };

  services.syncthing.settings.folders = {
    # Backups inside this folder stay on the computer.
    personal = {
      ignorePatterns = [ "/_backups" ];
      versioning = {
        type = "simple";
        params = {
          keep = "3";
          cleanoutDays = "0";
        };
      };
    };
  }
  // lib.optionalAttrs phoneBackup.enable {
    personal-recovery = {
      id = "phoenix-personal-recovery";
      label = "Phoenix personal recovery";
      path = phoneBackup.syncPath;
      type = "sendonly";
      devices = [ phone ];
      ignorePerms = true;
      # A periodic scan also discovers the bind mount after a restart.
      rescanIntervalS = 120;
    };
  };
}
