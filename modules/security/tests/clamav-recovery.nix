# Run with: nix eval --impure --file modules/security/tests/clamav-recovery.nix
let
  flake = builtins.getFlake ("git+file://" + toString ../../..);
  config = flake.nixosConfigurations.phoenix.config;
  freshclam = config.systemd.services.clamav-freshclam;
  daemon = config.systemd.services.clamav-daemon;
  scanner = config.systemd.services.clamav-clamonacc;
  databases = "/var/lib/clamav/*.c[vl]d";
in
assert config.services.clamav.updater.enable;
# A slow download must not decide whether a deployment succeeds.
assert freshclam.wantedBy == [ ];
assert freshclam.serviceConfig.Restart == "on-failure";
assert freshclam.serviceConfig.RestartSec == "5min";
assert freshclam.unitConfig.StartLimitIntervalSec == "30min";
assert freshclam.unitConfig.StartLimitBurst == 3;
assert config.systemd.timers.clamav-freshclam.timerConfig.OnBootSec == "2min";
assert config.systemd.timers.clamav-freshclam.timerConfig.OnCalendar == "hourly";
# Scanning waits for signatures; the first successful download starts it.
assert daemon.unitConfig.ConditionPathExistsGlob == databases;
assert scanner.unitConfig.ConditionPathExistsGlob == databases;
assert freshclam.unitConfig.OnSuccess == [ "clamav-daemon.service" "clamav-clamonacc.service" ];
assert daemon.wants == [ ];
assert builtins.elem "clamav-freshclam.service" daemon.after;
assert scanner.wants == [ "clamav-daemon.service" ];
assert builtins.elem "clamav-freshclam.service" scanner.after;
true
