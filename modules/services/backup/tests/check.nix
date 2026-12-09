{ host }:
let
  inherit (host) config pkgs;
  source = ../.;
  repository = "${config.services.phoenixBackup.destination}/personal";
  phoneMount = pkgs.lib.findFirst (unit: unit.what == repository) null config.systemd.mounts;
  share = config.services.syncthing.settings.folders.personal-recovery;
in
assert phoneMount != null && phoneMount.where == "/var/lib/phoenix-backup-phone/repository";
assert pkgs.lib.elem "ro" (pkgs.lib.splitString "," phoneMount.options);
assert pkgs.lib.elem "phoenix-backup-initial.service" phoneMount.after;
assert pkgs.lib.elem "var-lib-phoenix\\x2dbackup\\x2dphone-repository.mount"
  config.systemd.services.phoenix-backup-initial.wants;
assert share.type == "sendonly" && share.path == config.services.phoenixBackup.phone.syncPath;
assert share.devices == [ "V-Smartphone" ];
assert !(config.systemd.timers ? phoenix-backup-phone);
pkgs.runCommand "phoenix-phone-backup-tests"
  { nativeBuildInputs = with pkgs; [ python3 rustic syncthing git jq ]; }
  ''
    export HOME="$TMPDIR/home"
    export TZDIR=${pkgs.tzdata}/share/zoneinfo
    export TZ=UTC
    mkdir -p "$HOME"
    # Permission migration exercises setgid in the standalone runner fixture.
    # The Nix build sandbox filters that syscall; run the transport tests here.
    bash ${source}/tests/rustic.sh "$(command -v rustic)"
    python3 -B ${source}/tests/phone-mirror.py "$(command -v rustic)" "$(command -v syncthing)"
    touch "$out"
  ''
