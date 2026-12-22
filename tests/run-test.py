"""tests/run must report a check that tested nothing as a failure."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

RUNNER = Path(__file__).with_name('run')


class RunnerTests(unittest.TestCase):
    def run_check(self, command):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            subprocess.run(['git', 'init', '-q', directory], check=True)
            (root / 'tests').mkdir()
            (root / 'tests/run').write_bytes(RUNNER.read_bytes())
            (root / 'checks').write_text(f'# comment\n{command}\n')
            return subprocess.run(['bash', 'tests/run'], cwd=root, capture_output=True, text=True,
                                  env={**os.environ, 'PHOENIX_TEST_SHELL': '1'})

    def test_success(self):
        for command in ('true', "printf 'Ran 3 tests\\n\\nOK\\n'"):
            result = self.run_check(command)
            self.assertEqual(0, result.returncode, result)
            self.assertIn('1 checks, 0 failed', result.stdout)

    def test_failure_shows_the_log(self):
        result = self.run_check('echo reason; exit 3')
        self.assertEqual(1, result.returncode)
        self.assertIn('exit 3', result.stdout)
        self.assertIn('| reason', result.stdout)

    def test_checks_without_a_test_fail(self):
        for output in ('«lambda @ /x.nix:1:1»', 'OK (skipped=1)', 'OK (expected failures=1, skipped=2)', 'Ran 0 tests in 0s', 'SKIP proof'):
            with self.subTest(output):
                result = self.run_check(f"echo '{output}'")
                self.assertEqual(1, result.returncode)
                self.assertIn('did not test everything', result.stdout)


if __name__ == '__main__':
    unittest.main()
