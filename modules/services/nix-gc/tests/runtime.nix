# Real systemd, nix-env and phoenix-gc against a disposable system profile.
let
  flake = builtins.getFlake "git+file://${toString ../../../..}";
  pkgs = flake.inputs.nixpkgs.legacyPackages.x86_64-linux;
  user = { name = "v"; homeDirectory = "/home/v"; };
  commands = import ../../../../commands {
    inherit pkgs;
    user = user // { repoDirectory = "/none"; };
    includeDesktopCommands = false;
  };
in
pkgs.testers.runNixOSTest {
  name = "phoenix-generation-retention";
  globalTimeout = 600;
  node.specialArgs = { inherit user; };
  nodes.machine = { config, lib, ... }: {
    imports = [ ../default.nix ../../desktop-notice ];
    users.users.v = { isNormalUser = true; uid = 1000; };
    environment.systemPackages = [ commands ];
    # Skip only the ten-minute wait; path trigger and recording stay real.
    systemd.services.phoenix-record-boot.serviceConfig.ExecStart =
      lib.mkForce "${config.phoenix.generations.command} record-boot";
  };
  testScript = ''
    machine.wait_for_unit("multi-user.target")
    machine.fail("test -e /var/lib/phoenix-generations/booted")
    machine.succeed("mkdir -p /run/user/1000 && touch /run/user/1000/wayland-1")
    machine.wait_until_succeeds("grep -Fx $(readlink -f /run/booted-system) /var/lib/phoenix-generations/booted", timeout=30)

    # 1 is booted, 2 was booted earlier, 3-20 are old, 21-45 are recent.
    machine.succeed(
        "cd /nix/var/nix/profiles; rm -f system system-*-link;"
        "for n in $(seq 1 45); do mkdir /tmp/s$n; echo $n > /tmp/s$n/id; p=$(nix-store --add /tmp/s$n);"
        "ln -s $p system-$n-link; done;"
        "ln -sfn $(readlink -f /run/booted-system) system-1-link; ln -s system-45-link system;"
        "readlink -f system-2-link >> /var/lib/phoenix-generations/booted;"
        "for n in $(seq 1 20); do touch -h -d '-30 days' system-$n-link; done"
    )
    machine.succeed(
        "mkdir -p /boot/loader/entries /boot/EFI/nixos; touch /boot/EFI/nixos/kept.efi;"
        "echo 'linux /EFI/nixos/gone.efi' > /boot/loader/entries/nixos-generation-1.conf;"
        "echo 'linux /EFI/nixos/kept.efi' > /boot/loader/entries/nixos-generation-2.conf"
    )
    print(machine.succeed("phoenix-gc"))
    entries = machine.succeed("ls /boot/loader/entries").split()
    assert entries == ["nixos-generation-2.conf"], entries
    left = machine.succeed("ls /nix/var/nix/profiles | sed -n 's/^system-\\([0-9]*\\)-link$/\\1/p' | sort -n | xargs").split()
    assert left == [str(n) for n in [1, 2, *range(21, 46)]], left

    # The VM disk is below the free-space threshold, so the check must notify;
    # without a session bus it fails after logging the numbers.
    machine.wait_until_succeeds("journalctl -u phoenix-storage-check | grep -F 'GiB after cleanup'", timeout=30)
  '';
}
