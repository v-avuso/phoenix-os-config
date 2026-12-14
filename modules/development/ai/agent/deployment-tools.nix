{ pkgs, targetGuard, reviewer }:
let
  # The active reviewer's executable fills its own role; `claude` stays a
  # (possibly null) field and `codex` appears only when Codex is active, so the
  # Claude toolchain identity is unchanged by the dormant backend.
  program = if reviewer == null then null else reviewer.meta.mainProgram;
in
{
  python = "${pkgs.python3}/bin/python3";
  setpriv = "${pkgs.util-linux}/bin/setpriv";
  nix = "${pkgs.nix}/bin/nix";
  nixStore = "${pkgs.nix}/bin/nix-store";
  nixEnv = "${pkgs.nix}/bin/nix-env";
  systemdRun = "${pkgs.systemd}/bin/systemd-run";
  systemctl = "${pkgs.systemd}/bin/systemctl";
  claude = if program == "claude" then "${reviewer}/bin/claude" else null;
  bwrap = "${pkgs.bubblewrap}/bin/bwrap";
  caBundle = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
  targetGuard = "${targetGuard}/bin/phoenix-target";
  activationEnvironmentTools.LOCALE_ARCHIVE = "${pkgs.glibcLocales}/lib/locale/locale-archive";
} // pkgs.lib.optionalAttrs (program == "codex") { codex = "${reviewer}/bin/codex"; }
