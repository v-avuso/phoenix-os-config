{ pkgs, ... }:

let
  sleepTargets = [
    "suspend.target"
    "hibernate.target"
    "hybrid-sleep.target"
    "suspend-then-hibernate.target"
  ];
  probe = pkgs.writeShellScript "phoenix-yubikey-resume-probe" (
    builtins.replaceStrings
      [ "@PROBE_PATH@" ]
      [ (pkgs.lib.makeBinPath [ pkgs.coreutils pkgs.gnugrep pkgs.libfido2 ]) ]
      (builtins.readFile ./yubikey-resume-probe.sh)
  );
in
{
  # The YubiKey Bio (1050:0402, behind the monitor's USB hub) is reported to
  # stay unusable after resume until replugged. Kernel logs from 2026-12-10 to
  # 2026-12-15 show it neither disconnecting nor re-enumerating across S3, so
  # the failure, if any, is invisible there. This one-shot diagnostic records
  # enumeration, power state and a touch-free CTAPHID probe ~3 s after each
  # resume (journalctl -u phoenix-yubikey-resume-probe). Remove it once the
  # cause is identified or the symptom is confirmed gone.
  systemd.services.phoenix-yubikey-resume-probe = {
    description = "Log YubiKey state after resume";
    wantedBy = sleepTargets;
    after = sleepTargets;
    serviceConfig = {
      Type = "oneshot";
      ExecStartPre = "${pkgs.coreutils}/bin/sleep 3";
      ExecStart = probe;
      PrivateNetwork = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      NoNewPrivileges = true;
    };
  };
}
