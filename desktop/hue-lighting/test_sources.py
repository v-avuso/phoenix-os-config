import importlib.util
import io
import json
import os
import sys
import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch
import sources

spec = importlib.util.spec_from_file_location('picker', Path(__file__).with_name('portal-picker.py'))
picker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(picker)

UNIT = 'app-org.phoenix.HueSync-abc.scope'


def screen(name, x, **extra):
    return {'name': name, 'x': x, 'y': 0, 'mirrorOf': 'none', 'disabled': False, **extra}


def grant(mode='auto', unit=UNIT, expires=200):
    return {'mode': mode, 'unit': unit, 'expires': expires}


class AutoPick(unittest.TestCase):
    def test_layout_rules(self):
        three = [screen('DP-3', 5120), screen('DP-1', 0), screen('HDMI-A-1', 2560)]
        self.assertEqual(sources.auto_output([screen('DP-1', 0)]), 'DP-1')
        self.assertEqual(sources.auto_output(three), 'HDMI-A-1', 'middle by x, not list order')
        self.assertIsNone(sources.auto_output(three[:2]), 'one stream cannot span two outputs')
        self.assertIsNone(sources.auto_output(three + [screen('DP-4', 7680)]))
        self.assertIsNone(sources.auto_output([]))
        self.assertEqual(sources.auto_output([screen('DP-1', 0), screen('DP-2', 0, mirrorOf='DP-1')]), 'DP-1')

    def test_forged_app_id_needs_the_controllers_live_grant(self):
        layout = lambda: [screen('DP-1', 0)]
        pick = lambda app, g, units=(UNIT,), now=100: sources.auto_pick(app, g, list(units), layout, now)
        self.assertEqual(pick(sources.APP_ID, grant()), 'DP-1')
        for case, result in {
            'other app': pick('org.other.App', grant()),
            'no grant': pick(sources.APP_ID, None),
            'manual': pick(sources.APP_ID, grant('manual')),
            'expired': pick(sources.APP_ID, grant(), now=201),
            'other scope': pick(sources.APP_ID, grant(), units=['app-org.phoenix.HueSync-forged.scope']),
            'second claimant': pick(sources.APP_ID, grant(), units=[UNIT, 'app-org.phoenix.HueSync-forged.scope']),
        }.items():
            self.assertIsNone(result, case)

    def run_picker(self, identity, stored_grant):
        with tempfile.TemporaryDirectory() as home:
            path = Path(home, sources.GRANT)
            if stored_grant is not None:
                path.parent.mkdir(parents=True)
                path.write_text(json.dumps(stored_grant))
            out = io.StringIO()
            with patch.dict(os.environ, XDPH_APP_ID=identity), \
                    patch.object(picker.Path, 'home', return_value=Path(home)), \
                    patch.object(picker, 'monitors', return_value=[screen('DP-1', 0)]), \
                    patch.object(picker, 'hue_units', return_value=[UNIT]), \
                    patch.object(picker.time, 'time', return_value=100), \
                    patch.object(sys, 'argv', ['picker', '--picker', '/fixed/native', '--test-argument']), \
                    patch.object(sys, 'stdout', out), \
                    patch.object(picker.os, 'execv') as execute:
                picker.main()
            if identity == sources.APP_ID:
                self.assertFalse(path.exists(), 'grant is one-shot')
            return out.getvalue(), execute

    def test_hue_start_auto_picks_without_token(self):
        out, execute = self.run_picker(sources.APP_ID, grant())
        self.assertEqual(out, '[SELECTION]/screen:DP-1\n')
        execute.assert_not_called()

    def test_everything_else_gets_native_picker(self):
        for identity, stored, expected in [(sources.APP_ID, grant('manual'), ['--test-argument', '--allow-token']),
                                           (sources.APP_ID, None, ['--test-argument', '--allow-token']),
                                           ('org.other.App', grant(), ['--test-argument']),
                                           ('', None, ['--test-argument'])]:
            with self.subTest(identity=identity, stored=stored):
                out, execute = self.run_picker(identity, stored)
                self.assertEqual(out, '')
                execute.assert_called_once_with('/fixed/native', ['/fixed/native', *expected])

    def test_unreadable_state_falls_back_to_native_picker(self):
        with patch.object(picker, 'take_grant', return_value=grant()), \
                patch.object(picker, 'hue_units', side_effect=OSError):
            self.assertIsNone(picker.automatic(sources.APP_ID, 'systemctl'))

    def test_existing_remember_flag_is_preserved_without_duplication(self):
        self.assertEqual(sources.picker_arguments(sources.APP_ID, ['--allow-token']), ['--allow-token'])
        self.assertEqual(sources.picker_arguments('', ['--allow-token']), ['--allow-token'])


if __name__ == '__main__':
    unittest.main()
