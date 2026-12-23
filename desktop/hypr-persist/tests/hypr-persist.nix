# Run: nix build --impure --file desktop/hypr-persist/tests/hypr-persist.nix --no-link
# Builds the package (including upstream/mock IPC tests) and checks declarations;
# does not run its daemon, install state, or alter user services.
# Stage task files before evaluating: use the Git source, excluding ignored data.
let
  flake = builtins.getFlake ("git+file://" + toString ../../..);
  pkgs = flake.inputs.nixpkgs.legacyPackages.x86_64-linux;
  user = import ../../../config/user.nix { inherit (pkgs) lib; };
  host = flake.nixosConfigurations.phoenix.config.home-manager.users.${user.name};
  unit = host.systemd.user.services.hypr-persist;
  package = builtins.head (
    builtins.filter (p: (p.pname or "") == "hypr-persist") host.home.packages
  );
  configPath = builtins.elemAt (pkgs.lib.splitString " --config " (builtins.head unit.Service.ExecStart)) 1;
  logout = pkgs.lib.findFirst (p: (p.name or "") == "phoenix-logout") null host.home.packages;
  baseline = host.xdg.dataFile."caelestia/shell.json.nix-baseline".source;
in
assert unit.Unit.PartOf == [ "hyprland-session.target" ];
assert unit.Unit.BindsTo == [ "hyprland-session.target" ];
assert unit.Unit.After == [ "hyprland-session.target" ];
assert unit.Unit.ConditionEnvironment == "HYPRLAND_INSTANCE_SIGNATURE";
assert unit.Install.WantedBy == [ "hyprland-session.target" ];
assert unit.Service.UMask == "0077";
assert unit.Service.Restart == "no";
assert unit.Service.TimeoutStopSec == 30;
assert !(unit.Service ? ExecStop);
assert pkgs.lib.hasInfix "/bin/install -d -m 0700 " unit.Service.ExecStartPre;
assert package.doCheck;
pkgs.runCommand "phoenix-hypr-persist-check" { nativeBuildInputs = [ pkgs.python3 ]; } ''
    ${package}/bin/hypr-persist --help > /dev/null
    python3 - ${configPath} ${baseline} ${logout}/bin/phoenix-logout <<'PY'
  import json, pathlib, re, sys, tomllib
  settings = tomllib.loads(pathlib.Path(sys.argv[1]).read_text())
  assert settings['general'] == {
      'save_interval': 120,
      'session_dir': '${host.xdg.stateHome}/phoenix-hypr-persist',
      'restore_on_start': True,
      'per_window_launch': True,
      'restore_geometry': True,
      'restore_layout': True,
  }
  assert settings['overrides'] == {
      'codex-desktop': '/run/current-system/sw/bin/codex-desktop',
      'codex-desktop-sandboxed': '/run/current-system/sw/bin/codex-desktop-sandboxed',
      # The launcher entries of these open an overlay instead of the app.
      'discord': 'Discord',
      'psysonic': 'psysonic',
      'md.obsidian.Obsidian': 'obsidian',
  }
  assert settings['rules']['splash_supersede'] == ['discord']
  assert set(settings['rules']['identity']) == {'firefox', 'firefox-devedition', 'md.obsidian.Obsidian'}
  vault = re.compile(settings['rules']['identity']['md.obsidian.Obsidian'])
  assert vault.match('a - b - my-vault - Obsidian 1.15.1')[1] == 'my-vault'
  assert settings['rules']['identity']['firefox-devedition'] == settings['rules']['identity']['firefox']
  # The Rust regex must match what window-identity.js writes: U+2063, the ID
  # in binary as U+200B/U+200C, U+2063. Python spells \x{HHHH} as \uHHHH.
  identity = re.compile(re.sub(r'\\x\{([0-9a-f]{4})\}', r'\\u\1', settings['rules']['identity']['firefox']))
  for window_id in (1, 2, 5, 12):
      bits = format(window_id, 'b').translate({48: '\u200b', 49: '\u200c'})
      token = f'\u2063{bits}\u2063'
      assert identity.match(token + 'Inbox — Mozilla Firefox')[0] == token, window_id
  assert not identity.match('Inbox — Mozilla Firefox')
  exclusions = [re.compile(x) for x in settings['rules']['exclude']]
  for app in ('codex-desktop', 'codex-desktop-sandboxed', 'firefox', 'firefox-devedition', 'org.mozilla.firefox'):
      assert not any(x.search(app) for x in exclusions), app
  for helper in ('hyprpicker', 'quickshell', 'xdg-desktop-portal-gtk', 'org.kde.polkit-kde-authentication-agent-1'):
      assert any(x.search(helper) for x in exclusions), helper
  baseline = json.loads(pathlib.Path(sys.argv[2]).read_text())
  logout = baseline['session']['commands']['logout']
  assert logout[1] == 'dispatch'
  script_path = re.fullmatch(r"hl\.dsp\.exec_cmd\('([^']+)'\)", logout[2])[1]
  script = pathlib.Path(script_path).read_text()
  assert script.index('systemctl --user stop hypr-persist.service') < script.index('exec ')
  assert 'hyprshutdown --vt 1' in script
  assert '|| exit $?' in script
  assert script.count('hypr-persist') == 1
  # The command saves the session exactly like the panel.
  assert script_path in pathlib.Path(sys.argv[3]).read_text()
  # Reboot and power-off save while the compositor still answers queries.
  for name, action in (('reboot', 'reboot'), ('shutdown', 'poweroff')):
      command = baseline['session']['commands'][name]
      assert len(command) == 1, command
      power = pathlib.Path(command[0]).read_text()
      assert power.index('systemctl --user stop hypr-persist.service || true') < power.index(f'systemctl {action}')
  print('hypr-persist declarations, exclusions, containment and logout ordering passed')
  PY
    touch "$out"
''
