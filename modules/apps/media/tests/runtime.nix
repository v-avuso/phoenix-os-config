# The programs that `download` runs with, so no pipeline test has to be skipped.
let
  flake = builtins.getFlake ("git+file://" + toString ../../../..);
  system = "x86_64-linux";
  pkgs = flake.inputs.nixpkgs.legacyPackages.${system};
in
pkgs.buildEnv {
  name = "phoenix-media-test-runtime";
  paths = [
    (pkgs.python3.withPackages (python: [
      python.pyacoustid
      python.mutagen
    ]))
    pkgs.ffmpeg-full
    pkgs.ab-av1
    flake.inputs.nixpkgs-unstable.legacyPackages.${system}.yt-dlp
  ];
}
