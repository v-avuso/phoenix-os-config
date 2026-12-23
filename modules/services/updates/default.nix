{ config, inputs, lib, pkgs, user, ... }:

let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.services.phoenixUpdates;
  policy = builtins.fromJSON (builtins.readFile ../../../config/updates.json);
  system = pkgs.stdenv.hostPlatform.system;
  runtimePath = lib.makeBinPath [ pkgs.nix pkgs.git pkgs.coreutils pkgs.bash ];
  ordinaryHolds = lib.filterAttrs (name: _: !(builtins.elem name [ "firefox" "codex-cli" "codex-desktop" ])) policy.holds;
  heldPkgs = hold: import (builtins.getFlake "github:NixOS/nixpkgs/${hold.pin}") {
    inherit system;
    config = lib.filterAttrs (name: value: name != "rewriteURL" || value != null) pkgs.config;
  };
  # The firefox hold/source keys cover the edition selected in the user's
  # Firefox module; a hold's resumeAtVersion still compares release versions.
  firefoxEdition = config.home-manager.users.${user.name}.phoenix.firefox.edition;
  firefoxAttr = if firefoxEdition == "devedition" then "firefox-devedition" else "firefox";
  firefoxHold = policy.holds.firefox or null;
  heldFirefox = if firefoxHold == null then null else
    (import (builtins.getFlake "github:NixOS/nixpkgs/${firefoxHold.pin}") {
      inherit system;
      config = lib.filterAttrs (name: value: name != "rewriteURL" || value != null) pkgs.config;
    }).${firefoxAttr};
  fixes = policy.patches or {};
  applyFix = name: package: if !(builtins.hasAttr name fixes) then package else
    package.overrideAttrs (old: { patches = (old.patches or []) ++
      map (path: ../../../. + "/${path}") fixes.${name}.patchFiles; });
  ordinaryFixes = lib.filterAttrs (name: _: !(builtins.elem name [ "firefox" "codex-cli" "codex-desktop" ])) fixes;
  firefoxBase = if firefoxHold != null then heldFirefox else
    if policy.packageSources.firefox == "nixpkgs" then pkgs.${firefoxAttr}
    else inputs.nixpkgs-unstable.legacyPackages.${system}.${firefoxAttr};

  # What each add-on source supplies, so the runner can build it on its own.
  home = config.home-manager.users.${user.name}.programs;
  addonPackages = {
    firefox-addons = lib.concatMap (profile: profile.extensions.packages) (lib.attrValues home.firefox.profiles);
    nix-vscode-extensions = lib.concatMap (profile: profile.extensions) (lib.attrValues home.vscodium.profiles);
  };

  runnerConfig = pkgs.writeText "phoenix-updates-runner.json" (builtins.toJSON {
    authorizationLibrary = toString config.system.build.phoenixAuthorizationLibrary;
    authorizationPolicy = toString config.system.build.phoenixAuthorizationPolicy;
    repo = user.repoDirectory;
    inherit (cfg) sourceBranch cleanupBranches;
    reviewCommittedChanges = config.services.phoenixDeployment.securityReview.enable;
    state = "/var/lib/phoenix-updates";
    policyFile = "config/updates.json";
    addonSources = lib.optionals cfg.addons (lib.attrNames addonPackages);
    addonPackages = "nixosConfigurations.${config.networking.hostName}.config.system.build.phoenixAddons";
    notifySend = "${pkgs.libnotify}/bin/notify-send";
    candidateScript = toString (pkgs.replaceVars ./candidate.py {
      deploymentTransportPolicy = toString config.system.build.phoenixDeploymentTransportPolicy;
      sourceManifestLibrary = toString config.system.build.phoenixSourceManifestLibrary;
    });
    git = "${pkgs.git}/bin/git";
    nix = "${pkgs.nix}/bin/nix";
    python = "${pkgs.python3}/bin/python3";
    path = runtimePath;
    caBundle = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
    nixHome = "/var/lib/phoenix-updates/nix-home";
    controllerSocket = "/run/phoenix-deploy/control.sock";
    target = config.phoenix.target;
    targetGuard = "${config.system.build.phoenixTarget}/bin/phoenix-target";
    baseline = "/etc/phoenix-agent/activated-source";
    systemProfile = "/nix/var/nix/profiles/system";
    signing = if cfg.signCommits then {
      inherit (user.git) name email;
      key = user.git.signingKey;
      program = "${pkgs.openssh}/bin/ssh-keygen";
    } else null;
  });

  runner = pkgs.writeText "phoenix-update-runner.py" (builtins.readFile ./runner.py);
  userUid = config.users.users.${user.name}.uid;
in
{
  options.services.phoenixUpdates = {
    enable = mkEnableOption "deterministic Phoenix update preparation";
    sourceBranch = lib.mkOption { type = lib.types.str; default = "main";
      description = "Committed branch to update; defer when another branch is checked out."; };
    baselineHour = lib.mkOption { type = lib.types.ints.between 0 23; default = 21;
      description = "Local-time update baseline hour."; };
    intervalHours = lib.mkOption { type = lib.types.ints.between 1 24; default = 24;
      description = "Update every N hours from the baseline; must divide 24."; };
    cleanupBranches = lib.mkOption { type = lib.types.bool; default = true;
      description = "Delete completed/discarded updater branches; disable for debugging."; };
    addons = lib.mkOption { type = lib.types.bool; default = false;
      description = "Also update Firefox add-ons and editor extensions. The deployment policy must accept their sources."; };
    signCommits = lib.mkOption { type = lib.types.bool; default = true;
      description = "Sign update commits with the operator SSH signing key (user.git) so GitHub verifies them; the service author stays the commit author."; };
  };

  config = {
    system.build.phoenixUpdateRunnerConfig = runnerConfig;
    system.build.phoenixAddons = lib.mapAttrs (name: packages:
      pkgs.writeText name (lib.concatLines (lib.unique (map toString packages)))) addonPackages;
    assertions = [
      {
        assertion = !cfg.enable || config.systemd.services.phoenix-updates.serviceConfig.User == config.phoenix.authorization.updaterUser;
        message = "Phoenix update service User must match phoenix.authorization.updaterUser; change the declarative owner rather than overriding the generated service identity.";
      }
      { assertion = lib.mod 24 cfg.intervalHours == 0;
        message = "Phoenix update intervalHours must divide 24."; }
      {
        assertion = builtins.elem policy.packageSources.firefox [ "nixpkgs" "nixpkgs-unstable" ];
        message = "updates.json must select Firefox from nixpkgs or nixpkgs-unstable";
      }
      {
        assertion = userUid != null && builtins.match "[0-9]+" (toString userUid) != null;
        message = "Phoenix update notification requires a fixed numeric desktop user UID";
      }
    ];

    # Ordinary holds pin only the named package, allowing the rest of the stable
    # system to advance. Kando preserves its existing exact-version contract.
    nixpkgs.overlays = [ (_final: _previous:
      lib.mapAttrs (name: hold: applyFix name (heldPkgs hold).${name}) ordinaryHolds //
      lib.mapAttrs (name: _: applyFix name _previous.${name})
        (lib.filterAttrs (name: _: !(builtins.hasAttr name ordinaryHolds)) ordinaryFixes)
    ) ];

    # Home Manager adds policies on top; autoconfig fragments come from the
    # user's Firefox module (for example the window identity integration).
    home-manager.users.${user.name}.programs.firefox.package = applyFix "firefox" (
      firefoxBase.override (old: {
        extraPrefsFiles = (old.extraPrefsFiles or [ ])
          # Interpolate so each fragment is copied into the store; the wrapper
          # only stringifies paths.
          ++ map (file: "${file}") config.home-manager.users.${user.name}.phoenix.firefox.autoConfigFiles;
        # Release may open profiles last used by the newer Developer Edition,
        # which keeps switching editions a one-line change.
        allowDowngrade = firefoxEdition == "release";
      })
    );

    phoenix.desktopNotice.failures = mkIf cfg.enable {
      phoenix-updates = "Phoenix update needs attention";
    };

    systemd.tmpfiles.rules = lib.optional cfg.enable
      "d /var/lib/phoenix-updates 0700 ${user.name} users -";
    environment.systemPackages = lib.optional cfg.enable
      (pkgs.writeShellScriptBin "phoenix-update" ''
        exec ${pkgs.python3}/bin/python3 -I ${runner} ${runnerConfig} "$@"
      '');

    systemd.services.phoenix-updates = mkIf cfg.enable {
      description = "Check upstream versions and prepare deterministic Phoenix update candidates";
      path = [ pkgs.nix pkgs.git pkgs.coreutils pkgs.bash ];
      environment = {
        SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
        DBUS_SESSION_BUS_ADDRESS = "unix:path=/run/user/${toString userUid}/bus";
      };
      serviceConfig = {
        Type = "oneshot";
        User = config.phoenix.authorization.updaterUser;
        Group = "users";
        StateDirectory = "phoenix-updates";
        StateDirectoryMode = "0700";
        ExecStart = "${pkgs.python3}/bin/python3 -I ${runner} ${runnerConfig}";
        NoNewPrivileges = true;
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = "read-only";
        ReadWritePaths = [ user.repoDirectory "/var/lib/phoenix-updates" ];
        MemoryMax = "4G";
        CPUQuota = "200%";
        TimeoutStartSec = "2h";
      };
    };

    systemd.timers.phoenix-updates = mkIf cfg.enable {
      description = "Check selected Phoenix application sources on the configured schedule";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "*-*-* ${lib.concatStringsSep "," (map (hour: lib.fixedWidthNumber 2 hour)
          (lib.sort builtins.lessThan (lib.genList (i: lib.mod (cfg.baselineHour + i * cfg.intervalHours) 24) (24 / cfg.intervalHours))))}:00:00";
        Persistent = true;
        RandomizedDelaySec = "0";
        Unit = "phoenix-updates.service";
      };
    };
  };
}
