# File synchronization between own devices. Hosts declare devices and folders.
{ config, lib, user, ... }:
let
  cfg = config.phoenix.sync;
  root = "${user.homeDirectory}/sync";
in
{
  options.phoenix.sync = {
    devices = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Device names and their Syncthing IDs.";
    };
    folders = lib.mkOption {
      default = { };
      description = "Folders below ~/sync, by name.";
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            id = lib.mkOption {
              type = lib.types.str;
              description = "Folder ID shared by all devices.";
            };
            devices = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              description = "Devices that share the folder.";
            };
          };
        }
      );
    };
  };

  config = lib.mkIf (cfg.folders != { }) {
    services.syncthing = {
      enable = true;
      user = user.name;
      group = "users";
      dataDir = root;
      databaseDir = "${user.homeDirectory}/.local/state/syncthing";
      configDir = "${user.homeDirectory}/.config/syncthing";
      openDefaultPorts = true;
      overrideDevices = true;
      overrideFolders = true;

      settings = {
        devices = lib.mapAttrs (_: id: { inherit id; }) cfg.devices;
        folders = lib.mapAttrs (name: folder: {
          inherit (folder) id devices;
          label = name;
          path = "${root}/${name}";
          type = "sendreceive";
          ignorePatterns = [ ];
        }) cfg.folders;

        options = {
          globalAnnounceEnabled = true;
          localAnnounceEnabled = true;
          relaysEnabled = true;
          natEnabled = true;
        };
      };
    };

    systemd.tmpfiles.rules = map (path: "d ${path} 0750 ${user.name} users - -") (
      [ root ] ++ map (name: "${root}/${name}") (builtins.attrNames cfg.folders)
    );
  };
}
