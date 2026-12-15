{ user, ... }:

let
  # Dedicated passphrase-free SSH key that only signs commits and tags, so
  # signing needs no YubiKey touch or prompt (native agent commits included).
  # The private key is local state; see docs/OPERATIONS.md for rotation.
  gitEmail = "12031173+v-avuso@users.noreply.github.com";
  gitSigningKey = "${user.homeDirectory}/.ssh/id_ed25519_git_signing.pub";
  gitSigningPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPe5kmUDtA1d52lP7xgq+sfqlw5MG3wkc2PqgLw4EGJc";
in
{
  imports = [
    ./commands.nix
    ./firefox
    ./input.nix
    ./mimeapps.nix
    ./plasma.nix
    ./security
    ./vscodium.nix
  ];

  home = {
    username = user.name;
    homeDirectory = user.homeDirectory;
    stateVersion = "25.11";
  };

  programs.git = {
    enable = true;
    settings = {
      user = {
        name = "V";
        email = gitEmail;
        signingkey = gitSigningKey;
      };

      gpg = {
        format = "ssh";
        ssh.allowedSignersFile = "${user.homeDirectory}/.config/git/allowed_signers";
      };
      commit.gpgsign = true;
      tag.gpgsign = true;

      credential = {
        helper = "manager";
        credentialStore = "secretservice";
        gitHubAuthModes = "browser";
      };
    };
  };

  # Lets `git log --show-signature` and `git verify-commit/tag` trust the key.
  xdg.configFile."git/allowed_signers".text = "${gitEmail} ${gitSigningPublicKey}\n";
}
