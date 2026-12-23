"""Which version starts next, with fakes for Nix, Anthropic's index and the start test."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / 'versions.sh'
FAKES = {
    # nix-store --realise PATH --add-root LINK
    'nix-store': 'ln -sfn "$2" "$4"',
    # Prints the build result named after the version in the packaging.
    'nix': '''[ ! -e "$FAKE/no-build" ] || exit 1
while [ "$1" != packaging ]; do shift; done
out="$FAKE/store/x-claude-desktop-$(cat "$2/sources.json")"; mkdir -p "$out"; echo "$out"''',
    'jq': 'cat "$3"',
}


class VersionTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root)
        self.state = self.root / 'state'
        self.state.mkdir()
        (self.root / 'bin').mkdir()
        for name, body in FAKES.items():
            fake = self.root / 'bin' / name
            fake.write_text('#!/bin/sh\n' + body + '\n')
            fake.chmod(0o755)
        scripts = self.root / 'packaging/scripts'
        scripts.mkdir(parents=True)
        (scripts / 'update.sh').write_text('[ ! -e "$FAKE/bad-signature" ] || exit 1\n'
                                           'cp "$FAKE/latest" "$(dirname "$0")/../sources.json"\n')
        (self.root / 'start.sh').write_text('[ ! -e "$FAKE/no-start" ]\n')
        self.declared = self.root / 'store/x-claude-desktop-1.9.0'
        self.declared.mkdir(parents=True)
        self.publish('1.9.0')

    def publish(self, version):
        (self.root / 'latest').write_text(version)

    def run_script(self, action, status=0):
        result = subprocess.run(['bash', SCRIPT, action], capture_output=True, text=True, env={
            'PATH': f'{self.root}/bin:{os.environ["PATH"]}', 'FAKE': str(self.root), 'STATE': str(self.state),
            'DECLARED': str(self.declared), 'PACKAGING': str(self.root / 'packaging'), 'NIXPKGS': '{}',
            'BUILD': 'build.nix', 'START_TEST': str(self.root / 'start.sh')})
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        return result.stdout

    def link(self, name):
        path = self.state / name
        return os.path.realpath(path).rsplit('-', 1)[1] if path.exists() else None

    def update_to(self, version):
        self.publish(version)
        self.run_script('update')
        self.assertEqual(self.link('current'), version)

    def test_same_or_older_version_changes_nothing(self):
        for version in ('1.9.0', '1.8.9'):
            self.publish(version)
            self.run_script('update')
            self.assertIsNone(self.link('current'))

    def test_update_keeps_the_version_before(self):
        self.update_to('1.10.0')  # Newer than 1.9.0 as a version, not as text.
        self.assertEqual(self.link('previous'), '1.9.0')
        self.update_to('1.11.0')
        self.assertEqual(self.link('previous'), '1.10.0')

    def test_bad_versions_are_skipped_with_one_notice_a_week(self):
        for problem in ('bad-signature', 'no-build', 'no-start'):
            with self.subTest(problem):
                self.publish('2.0.0')
                (self.root / problem).touch()
                self.run_script('update', status=1)
                self.run_script('update')
                self.assertIsNone(self.link('current'))
                week_ago = time.time() - 7 * 86400 - 60
                os.utime(self.state / 'failed', (week_ago, week_ago))
                self.run_script('update', status=1)
                self.run_script('update')
                (self.root / problem).unlink()
                (self.state / 'failed').unlink()

    def test_another_bad_version_gives_another_notice(self):
        (self.root / 'no-start').touch()
        for version in ('2.0.0', '2.0.1'):
            self.publish(version)
            self.run_script('update', status=1)

    def test_a_skipped_version_is_retried(self):
        self.publish('2.0.0')
        (self.root / 'no-start').touch()
        self.run_script('update', status=1)
        (self.root / 'no-start').unlink()
        self.update_to('2.0.0')
        self.assertFalse((self.state / 'failed').exists())

    def test_rollback_holds_the_broken_version_until_a_newer_one(self):
        self.update_to('2.0.0')
        self.run_script('rollback')
        self.assertEqual(self.link('current'), '1.9.0')
        self.run_script('update')
        self.assertEqual(self.link('current'), '1.9.0')
        self.run_script('rollback')  # A second time must not bring the broken one back.
        self.assertEqual(self.link('current'), '1.9.0')
        self.update_to('2.0.1')
        self.assertEqual(self.link('previous'), '1.9.0')
        self.run_script('rollback')
        self.assertEqual(self.link('current'), '1.9.0')

    def test_undo_returns_to_the_held_version(self):
        self.update_to('2.0.0')
        self.run_script('rollback')
        self.run_script('undo')
        self.assertEqual(self.link('current'), '2.0.0')
        self.run_script('undo', status=1)
        self.run_script('rollback')
        self.assertEqual(self.link('current'), '1.9.0')

    def test_without_an_earlier_version_rollback_says_so(self):
        self.run_script('rollback', status=1)
        self.assertFalse((self.state / 'held').exists())


if __name__ == '__main__':
    unittest.main()
