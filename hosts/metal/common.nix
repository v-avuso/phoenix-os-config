{
  imports = [
    ./facts.nix
    ./metal.nix
    ../../desktop
    ../../modules
  ];

  phoenix.agent.wakeupDevices = [ "0000:10:00.4" ];
  networking.hostName = "phoenix";
}
