{
  description = "PhoeNix OS configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    # Firefox is deeply and frequently used; newer features/fixes are useful.
    # This input also supplies Hyprland/Caelestia/Timewall dependencies whose
    # compositor interfaces must stay compatible; it is not Firefox-only.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    caelestia-shell = {
      url = "github:caelestia-dots/shell";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
      # One-commit Qt 6.12 MOC compatibility fix; keep the shell's package recipe.
      inputs.quickshell.url = "git+https://git.outfoxxed.me/outfoxxed/quickshell?rev=5d5d49873fe8cf1f99ddfd5006ceb2057c5c9b13";
    };

    caelestia-dots = {
      url = "github:caelestia-dots/caelestia";
      flake = false;
    };

    # Audited non-destructive simple restore; layout reconstruction stays disabled.
    hypr-persist = {
      url = "github:ngamber/hypr-persist/31836057e09b46d8d32645dbb75035f31164dd5f";
      flake = false;
    };

    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    arkenfox-nixos = {
      url = "github:dwarfmaster/arkenfox-nixos";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # ChatGPT Community is deeply and frequently used: follow checked stable
    # upstream payloads for fresh features. It has its own source, rather than
    # being selected from the unstable Nixpkgs package set.
    codex-desktop-linux.url = "github:ilysenko/codex-desktop-linux";

    # Temporary: replace with the official Nix package once Anthropic provides one. Then the
    # update and rollback code in desktop/claude-desktop can shrink or go too.
    claude-desktop = {
      url = "github:danielbodart/claude-desktop/59573270dd8f6e4bf83db7a80c875db8d432851f";
      # The vendor Electron loads Phoenix's Mesa driver from the host.
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # Same source as codex-desktop-linux and updated with it; separate so that the
    # sandboxed app can be held back. flake.lock decides, not the revision below.
    codex-desktop-sandbox = {
      url = "github:ilysenko/codex-desktop-linux/664436c7d0f3f7919a626c25999424f92bf4a044";
      inputs.nixpkgs.follows = "codex-desktop-linux/nixpkgs";
      inputs.flake-utils.follows = "codex-desktop-linux/flake-utils";
    };

    # Upstream GUI containment; the lock pins framework and manifest translation.
    nix-bwrapper = {
      url = "github:Naxdy/nix-bwrapper/d170b06fafc0703fff36ec422a64516594b39bd9";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Stable Psysonic channel; flake.lock pins the release branch revision.
    psysonic.url = "github:Psysonic/psysonic?ref=release";

    # Signed systemd-boot/UKIs for Secure Boot and TPM2 disk unlock.
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    timewall = {
      url = "github:bcyran/timewall/19897aee9fee4f4ebd5cbd37b0fc4e3271cb6480";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
  };

  outputs =
    inputs@{ nixpkgs, ... }:
    let
      system = "x86_64-linux";
      lib = nixpkgs.lib;
      user = import ./config/user.nix { inherit lib; };
      # Every folder in hosts/ is a computer named like the folder.
      hosts = lib.mapAttrs (
        name: _:
        lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs user; };
          modules = [
            (./hosts + "/${name}")
            { networking.hostName = lib.mkDefault name; }
          ];
        }
      ) (lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./hosts));
    in
    {
      # Keep a stable attribute for version checks; the actual package recipe
      # and its companion/bubblewrap/ripgrep layout come from Nixpkgs.
      packages.${system}.codex-cli = inputs.nixpkgs-unstable.legacyPackages.${system}.codex;
      checks.${system}.phone-backup = import ./modules/services/backup/tests/check.nix { host = hosts.phoenix; };
      nixosConfigurations = hosts // {
        # Name of the same computer in the installed deployment policy.
        metal-4tb = hosts.phoenix;
      };
    };
}
