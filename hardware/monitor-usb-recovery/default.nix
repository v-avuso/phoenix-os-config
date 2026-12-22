{ config, pkgs, lib, ... }:

let
  inherit (config.phoenix.hardware.monitorUsbRecovery) controller;
  # USB hub built into the LG ULTRAGEAR+.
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
        (lib.makeBinPath [ pkgs.coreutils pkgs.util-linux ])
        controller
        "${hubVendor}:${hubProduct}"
      ]
      (builtins.readFile ./recover.sh)
  );
  hardening = {
    PrivateNetwork = true;
    ProtectHome = true;
    NoNewPrivileges = true;
  };
  # One check unit per trigger; the script serializes them with a lock.
  mkCheck = description: extra: lib.recursiveUpdate {
    inherit description;
    unitConfig = {
      StartLimitIntervalSec = 600;
      StartLimitBurst = 5;
    };
    serviceConfig = hardening // { Type = "oneshot"; };
  } extra;
in
{
  options.phoenix.hardware.monitorUsbRecovery = {
    controller = lib.mkOption {
      type = lib.types.str;
      example = "0000:10:00.3";
      description = "PCI address of the USB controller the monitor is plugged into; see README.";
    };
  };

  config = {
    systemd.services = {
      # Manual: `systemctl start phoenix-monitor-usb-recover@force` resets even
      # while the hub is present (live test of the reset path).
      "phoenix-monitor-usb-recover@" = mkCheck "Reset the monitor USB hub controller (%i)" {
        serviceConfig.ExecStart = "${recover} %i";
      };

      # Removal: reset at once unless the hub returns within 3 s (its own
      # re-enumeration takes ~3 s).
      phoenix-monitor-usb-recover-removed = mkCheck "Recover the monitor USB hub after it disappears" {
        serviceConfig.ExecStart = "${recover} check 3";
      };

      # Last-resort daytime retry, 30 s after a removal, only if still absent.
      phoenix-monitor-usb-recover-fallback = mkCheck "Retry monitor USB hub recovery" {
        serviceConfig = {
          ExecStartPre = "${pkgs.coreutils}/bin/sleep 30";
          ExecStart = "${recover} check 0";
        };
      };

      # Resume: the hub normally survives S3 without re-enumerating; reset if
      # it has not appeared 3 s after wake. Resume alone never resets it.
      phoenix-monitor-usb-recover-resume = mkCheck "Check the monitor USB hub after resume" {
        wantedBy = sleepTargets;
        after = sleepTargets;
        serviceConfig.ExecStart = "${recover} check 3";
      };

      # Boot: allow 10 s for first enumeration, then reset if missing.
      phoenix-monitor-usb-recover-boot = mkCheck "Check the monitor USB hub at boot" {
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-udev-trigger.service" ];
        serviceConfig.ExecStart = "${recover} check 10";
      };
    };

    services.udev.extraRules = ''
      # Keep both sides of the LG ULTRAGEAR+ hub out of runtime autosuspend.
      ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="${hubVendor}", ATTR{idProduct}=="${hubProduct}|${superSpeedHubProduct}", TEST=="power/control", ATTR{power/control}="on"
      # Recover at once when the hub vanishes from its controller, with a delayed retry.
      ACTION=="remove", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ENV{PRODUCT}=="${lib.removePrefix "0" hubVendor}/${hubProduct}/*", DEVPATH=="*/${controller}/*", RUN+="${pkgs.systemd}/bin/systemctl --no-block start phoenix-monitor-usb-recover-removed.service phoenix-monitor-usb-recover-fallback.service"
    '';
  };
}
