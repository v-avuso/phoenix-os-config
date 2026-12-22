# A failing system service reaches the session bus of the desktop user, from the real sandbox.
let
  flake = builtins.getFlake "git+file://${toString ../../../..}";
  pkgs = flake.inputs.nixpkgs.legacyPackages.x86_64-linux;
  user.name = "v";
  # notify-send needs a notification server; this one prints what it receives.
  server = pkgs.writers.writePython3 "notification-server" { libraries = [ pkgs.python3Packages.dbus-fast ]; doCheck = false; } ''
    import asyncio
    from dbus_fast.aio import MessageBus
    from dbus_fast.service import ServiceInterface, dbus_method

    class Notifications(ServiceInterface):
        @dbus_method()
        def GetServerInformation(self) -> 'ssss':
            return ['test', 'test', '1', '1.2']

        @dbus_method()
        def GetCapabilities(self) -> 'as':
            return ['body']

        @dbus_method()
        def Notify(self, app: 's', replaces: 'u', icon: 's', summary: 's', body: 's',
                   actions: 'as', hints: 'a{sv}', timeout: 'i') -> 'u':
            print(f'{app}: {summary}: {body}', flush=True)
            return 1

    async def main():
        bus = await MessageBus().connect()
        bus.export('/org/freedesktop/Notifications', Notifications('org.freedesktop.Notifications'))
        await bus.request_name('org.freedesktop.Notifications')
        print('ready', flush=True)
        await asyncio.get_running_loop().create_future()

    asyncio.run(main())
  '';
in
pkgs.testers.runNixOSTest {
  name = "phoenix-desktop-notice";
  globalTimeout = 150;
  node.specialArgs = { inherit user; };
  nodes.machine = { config, ... }: {
    imports = [ ../default.nix ];
    users.users.v = { isNormalUser = true; uid = 1000; linger = true; };
    phoenix.desktopNotice.failures.fixture = "The fixture's job failed";
    systemd.services.fixture.serviceConfig = { Type = "oneshot"; ExecStart = "${pkgs.coreutils}/bin/false"; };
    # What a notice can see besides the bus.
    systemd.services.probe.serviceConfig = config.phoenix.desktopNotice.serviceConfig // {
      ExecStart = "${pkgs.findutils}/bin/find /home /run/user -mindepth 1";
    };
    systemd.user.services.notifications = {
      wantedBy = [ "default.target" ];
      serviceConfig.ExecStart = server;
    };
  };
  testScript = ''
    machine.wait_for_unit("user@1000.service")
    machine.wait_until_succeeds("journalctl _SYSTEMD_USER_UNIT=notifications.service | grep -F ready", timeout=30)
    machine.succeed("touch /home/v/secret /run/user/1000/secret")
    machine.fail("systemctl start fixture.service")
    notice = "Phoenix: The fixture's job failed: See journalctl -u fixture"
    machine.wait_until_succeeds(f'journalctl _SYSTEMD_USER_UNIT=notifications.service | grep -F "{notice}"', timeout=30)
    machine.succeed("systemctl start probe.service")
    seen = machine.succeed("journalctl -o cat _SYSTEMD_UNIT=probe.service")
    assert "/run/user/1000/bus" in seen and "secret" not in seen, seen
  '';
}
