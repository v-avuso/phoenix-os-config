{ inputs, pkgs, user, ... }:
{
  imports = [ inputs.home-manager.nixosModules.home-manager ];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup-20260930";
    # Preserve existing backup files, choosing a numbered suffix when the
    # configured backup name is already occupied.
    backupCommand = pkgs.writeShellScript "phoenix-home-manager-backup" ''
      target="$1"
      extension="''${HOME_MANAGER_BACKUP_EXT:-backup}"
      backup="$target.$extension"
      suffix=1
      while [ -e "$backup" ] || [ -L "$backup" ]; do
        backup="$target.$extension.$suffix"
        suffix=$((suffix + 1))
      done
      exec ${pkgs.coreutils}/bin/mv -- "$target" "$backup"
    '';
    extraSpecialArgs = {
      inherit inputs user;
    };
    sharedModules = [
      inputs.arkenfox-nixos.hmModules.arkenfox
    ];
  };
}
