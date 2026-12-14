{ pkgs, targetGuard, reviewer }:
{
  python = "${pkgs.python3}/bin/python3";
  setpriv = "${pkgs.util-linux}/bin/setpriv";
  nix = "${pkgs.nix}/bin/nix";
  nixStore = "${pkgs.nix}/bin/nix-store";
  nixEnv = "${pkgs.nix}/bin/nix-env";
  systemdRun = "${pkgs.systemd}/bin/systemd-run";
  systemctl = "${pkgs.systemd}/bin/systemctl";
  claude = if reviewer == null then null else "${reviewer}/bin/claude";
  bwrap = "${pkgs.bubblewrap}/bin/bwrap";
  caBundle = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
  targetGuard = "${targetGuard}/bin/phoenix-target";
  activationEnvironmentTools.LOCALE_ARCHIVE = "${pkgs.glibcLocales}/lib/locale/locale-archive";
}
