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

    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.home-manager.follows = "home-manager";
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

    nix-vscode-extensions.url = "github:nix-community/nix-vscode-extensions";

    # ChatGPT Community is deeply and frequently used: follow checked stable
    # upstream payloads for fresh features. It has its own source, rather than
    # being selected from the unstable Nixpkgs package set.
    codex-desktop-linux.url = "github:ilysenko/codex-desktop-linux";

    claude-desktop = {
      url = "github:danielbodart/claude-desktop/8734f83ba3d64be61b74bda0fe00d1df883d8f72";
      # The vendor Electron loads Phoenix's Mesa driver from the host.
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # Independently locked Native/Sandbox sources retain their runtime contracts.
    # Advance stable payloads only after upstream checks and Phoenix review.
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

    # Easy Anti-Cheat v2 boot (Fortnite) on CachyOS's signed kernel; reviewed
    # at this revision. It has no inputs. Advance only after reviewing its diff.
    nixos-eac.url = "github:jaxxen-dev/nixos-eac/2f36e159505932e4e32416b12d16fe67c24f33fd";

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
      mkHost =
        hostPath:
        lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs user; };
          modules = [ hostPath ];
        };
      metal = mkHost ./hosts/metal/configuration.nix;
      metal-4tb = mkHost ./hosts/metal/ssd4tb/configuration.nix;
      vm = mkHost ./hosts/vm/configuration.nix;
    in
    {
      # Keep a stable attribute for version checks; the actual package recipe
      # and its companion/bubblewrap/ripgrep layout come from Nixpkgs.
      packages.${system}.codex-cli = inputs.nixpkgs-unstable.legacyPackages.${system}.codex;
      checks.${system}.phone-backup = import ./modules/services/backup/tests/check.nix {
        host = metal-4tb;
      };
      nixosConfigurations = {
        inherit metal metal-4tb vm;

        default = metal;
      };
    };
}
