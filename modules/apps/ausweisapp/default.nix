{ pkgs, user, ... }:

{
  # The app discovers a paired smartphone card reader through UDP broadcast on
  # port 24727. Its eID activation endpoint is localhost-only.
  networking.firewall.allowedUDPPorts = [ 24727 ];

  home-manager.users.${user.name}.home.packages = [
    pkgs.ausweisapp
  ];
}
