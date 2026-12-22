{ user, ... }:

let
  git = user.git;
in
{
  home = {
    username = user.name;
    homeDirectory = user.homeDirectory;
    stateVersion = "25.11";
  };

  # Keep standard Compose sequences available to applications loading ~/.XCompose.
  home.file.".XCompose".text = ''
    include "%L"
  '';

  programs.git = {
    enable = true;
    settings = {
      user = {
        inherit (git) name email;
        signingkey = git.signingKey;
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
  xdg.configFile."git/allowed_signers".text = "${git.email} ${git.signingPublicKey}\n";
}
