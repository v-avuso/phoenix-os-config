"""Create a host from faked hardware tools in a disposable repository."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / 'phoenix-new-host'
HARDWARE = '{ fileSystems."/".device = "/dev/disk/by-uuid/fixture"; }'


class NewHostTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.repo, self.bin = self.root / 'repo', self.root / 'bin'
        (self.repo / 'commands').mkdir(parents=True)
        (self.repo / 'hosts').mkdir()
        shutil.copy2(SCRIPT, self.repo / 'commands')
        subprocess.run(['git', 'init', '-q', self.repo], check=True)
        self.bin.mkdir()
        self.tool('nixos-generate-config', f"echo '{HARDWARE}'; echo \"$*\" > {self.root}/arguments")
        self.tool('sudo', 'exec "$@"')
        self.tool('hyprctl', 'exit 1')
        self.tool('swapon', 'true')

    def tool(self, name, body):
        path = self.bin / name
        path.write_text(f'#!/bin/sh\n{body}\n')
        path.chmod(0o755)

    def run_script(self, *arguments):
        environment = os.environ | {'PATH': f'{self.bin}:{os.environ["PATH"]}'}
        return subprocess.run([self.repo / 'commands/phoenix-new-host', *arguments],
                              env=environment, capture_output=True, text=True)

    def value(self, path):
        result = subprocess.run(['nix-instantiate', '--eval', '--strict', '--json', path],
                                check=True, capture_output=True, text=True)
        return json.loads(result.stdout)

    def test_generated_hardware_is_enough_and_visible_to_nix(self):
        result = self.run_script('laptop')
        self.assertEqual(result.returncode, 0, result.stderr)
        host = self.repo / 'hosts/laptop'
        self.assertEqual((host / 'hardware-configuration.nix').read_text().strip(), HARDWARE)
        self.assertEqual(self.value(host / 'facts.nix'), {})
        self.assertIn('--monitors > hosts/laptop/facts.nix', result.stdout)
        tracked = subprocess.run(['git', '-C', self.repo, 'ls-files'], capture_output=True, text=True).stdout
        self.assertIn('hosts/laptop/hardware-configuration.nix', tracked)

    def test_monitors_are_ordered_and_the_fastest_is_primary(self):
        monitors = [dict(name='HDMI-A-1', width=3840, height=2160, refreshRate=239.99, x=2400, y=0, scale=1.6),
                    dict(name='DP-1', width=2560, height=1440, refreshRate=59.951, x=0, y=0, scale=1.0)]
        self.tool('hyprctl', f"echo '{json.dumps(monitors)}'")
        self.assertEqual(self.run_script('desk').returncode, 0)
        self.assertIn('./facts.nix', (self.repo / 'hosts/desk/default.nix').read_text())
        self.assertEqual(self.run_script('--monitors').stdout, (self.repo / 'hosts/desk/facts.nix').read_text())
        self.assertEqual(self.value(self.repo / 'hosts/desk/facts.nix')['phoenix']['host']['monitors'], [
            dict(output='DP-1', mode='2560x1440@59.95', position='0x0', scale=1, firstWorkspace=1),
            dict(output='HDMI-A-1', mode='3840x2160@239.99', position='2400x0', scale=1.6,
                 firstWorkspace=6, primary=True)])

    def test_installer_root_is_passed_on(self):
        self.assertEqual(self.run_script('laptop', '--root', '/mnt').returncode, 0)
        self.assertEqual((self.root / 'arguments').read_text().split(),
                         ['--show-hardware-config', '--root', '/mnt'])

    def test_the_running_installer_is_not_described(self):
        for kind in ('tmpfs', 'overlay'):
            self.tool('nixos-generate-config', f'''cat <<'X'
{{ fileSystems."/" =
    {{ device = "none";
      fsType = "{kind}";
    }}; }}
X''')
            result = self.run_script('laptop')
            self.assertEqual(result.returncode, 2)
            self.assertIn('--root /mnt', result.stderr)
        self.assertFalse((self.repo / 'hosts/laptop').exists())

    def test_encrypted_swap_missing_from_the_generated_file_is_reported(self):
        self.tool('swapon', 'echo /dev/dm-1')
        self.tool('lsblk', 'case "$2" in TYPE) echo crypt ;; NAME) echo luks-swap ;; esac')
        self.assertIn('boot.initrd.luks.devices."luks-swap"', self.run_script('laptop').stdout)

    def test_refuses_existing_hosts_bad_names_and_missing_root(self):
        (self.repo / 'hosts/laptop').mkdir()
        self.assertIn('already exists', self.run_script('laptop').stderr)
        self.assertEqual(self.run_script('../evil').returncode, 2)
        self.tool('nixos-generate-config', 'echo "{ }"')
        self.assertIn('no root file system', self.run_script('other').stderr)
        self.assertFalse((self.repo / 'hosts/other').exists())


if __name__ == '__main__':
    unittest.main()
