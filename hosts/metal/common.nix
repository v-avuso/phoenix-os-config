{
  imports = [
    ./metal.nix
    ../../hardware/audio
    ../../desktop
    ../../modules
    ../../modules/apps/claude-desktop.nix
  ];

  phoenix.agent.wakeupDevices = [ "0000:10:00.4" ];
  networking.hostName = "phoenix";
}
