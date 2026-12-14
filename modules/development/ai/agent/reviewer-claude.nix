{ path, stdenv }:

# Protected Claude Code CLI for deployment review. Import publisher Nixpkgs
# freshly (no host overlays) and allow only this unfree package, so the system
# and the routine-update toolchain projection resolve the identical store path.
# Routine Nixpkgs bumps update it; the review adapter keeps tools disabled.
(import path {
  inherit (stdenv.hostPlatform) system;
  overlays = [ ];
  config.allowUnfreePredicate = package: (package.pname or "") == "claude-code";
}).claude-code
