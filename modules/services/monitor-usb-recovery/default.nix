{ pkgs, lib, ... }:

let
  # Metal-specific identity of the LG ULTRAGEAR+ (DP-2) USB path; see README.
  controller = "0000:10:00.3";
  hubVendor = "0bda";
  hubProduct = "5411";
  superSpeedHubProduct = "0411";

  sleepTargets = [
    "suspend.target"
    "hibernate.target"
    "hybrid-sleep.target"
    "suspend-then-hibernate.target"
  ];
  recover = pkgs.writeShellScript "phoenix-monitor-usb-recover" (
    builtins.replaceStrings
      [ "@RECOVER_PATH@" "@CONTROLLER@" "@HUB_ID@" ]
      [
        (lib.makeBinPath [ pkgs.coreutils ])
        controller
        "${hubVendor}:${hubProduct}"
      ]
      (builtins.readFile ./recover.sh)
  );
in
{
  systemd.services."phoenix-monitor-usb-recover@" = {
    # Manual entry point: `systemctl start phoenix-monitor-usb-recover@auto`
    # (reset only if the hub is missing) or `@force` (reset regardless).
    description = "Reset the monitor USB hub controller (%i)";
    unitConfig = {
      StartLimitIntervalSec = 600;
      StartLimitBurst = 3;
    };
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${recover} %i";
      PrivateNetwork = true;
      ProtectHome = true;
      NoNewPrivileges = true;
    };
  };

  # Removal: wait 20 s, then reset only if the hub is still missing.
  systemd.services.phoenix-monitor-usb-recover-removed = {
    description = "Recover the monitor USB hub after it disappears";
    unitConfig = {
      StartLimitIntervalSec = 600;
      StartLimitBurst = 3;
    };
    serviceConfig = {
      Type = "oneshot";
      ExecStartPre = "${pkgs.coreutils}/bin/sleep 20";
      ExecStart = "${recover} auto";
      PrivateNetwork = true;
      ProtectHome = true;
      NoNewPrivileges = true;
    };
  };

  # Resume: the hub stayed absent across two S3 resumes on 2026-12-20, so
  # resume alone does not reset it.
  systemd.services.phoenix-monitor-usb-recover-resume = {
    description = "Recover the monitor USB hub after resume";
    wantedBy = sleepTargets;
    after = sleepTargets;
    serviceConfig = {
      Type = "oneshot";
      ExecStartPre = "${pkgs.coreutils}/bin/sleep 10";
      ExecStart = "${recover} auto";
      PrivateNetwork = true;
      ProtectHome = true;
      NoNewPrivileges = true;
    };
  };

  services.udev.extraRules = ''
    # Keep both sides of the LG ULTRAGEAR+ hub out of runtime autosuspend.
    ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="${hubVendor}", ATTR{idProduct}=="${hubProduct}|${superSpeedHubProduct}", TEST=="power/control", ATTR{power/control}="on"
    # Start delayed recovery when the hub vanishes from its controller.
    ACTION=="remove", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ENV{PRODUCT}=="${lib.removePrefix "0" hubVendor}/${hubProduct}/*", DEVPATH=="*/${controller}/*", RUN+="${pkgs.systemd}/bin/systemctl --no-block start phoenix-monitor-usb-recover-removed.service"
  '';
}
