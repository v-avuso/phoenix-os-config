{ lib }:

let
  name = "v";
  homeDirectory = "/home/${name}";
  repoDirectory = "${homeDirectory}/repos/code/phoenix-os-config";
in
{
  inherit name;
  inherit homeDirectory;
  downloadsDirectory = "${homeDirectory}/Downloads";
  inherit repoDirectory;
  nixosConfigPath = repoDirectory;
  description = lib.toUpper name;

  # Git identity shared by Home Manager and the update service. The signing key is
  # a dedicated passphrase-free SSH key (local state); see docs/OPERATIONS.md.
  git = {
    name = "V";
    email = "12031173+v-avuso@users.noreply.github.com";
    signingKey = "${homeDirectory}/.ssh/id_ed25519_git_signing.pub";
    signingPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPe5kmUDtA1d52lP7xgq+sfqlw5MG3wkc2PqgLw4EGJc";
  };
}
