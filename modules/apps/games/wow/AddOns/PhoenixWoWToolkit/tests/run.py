"""Standalone checks. No NixOS checkout, third-party downloads or game writes required."""
import argparse
from pathlib import Path
import shutil
import subprocess
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--lua', default=shutil.which('lua'))
parser.add_argument('--opie', help='Installed OPie 8.10.2 source for the optional real-renderer proof')
parser.add_argument('--comparison-source', help='Blizzard TooltipComparisonManager.lua for the optional real-source proof')
parser.add_argument('--dialogue-ui', help='Installed Dialogue UI 1.0.7 source for the optional actual-renderer reuse proof')
parser.add_argument('--aura-source', help='Blizzard_AuraContainer sources for the optional secure aura Lua-contract checks')
args = parser.parse_args()
if not args.lua:
    parser.error('Lua is required: use --lua /path/to/lua')
root = Path(__file__).resolve().parents[1]
subprocess.run([sys.executable, str(root / 'tests/test_forever.py')], check=True)
subprocess.run([args.lua, str(root / 'tests/core.lua'), str(root), 'empty'], check=True)
subprocess.run([args.lua, str(root / 'tests/core.lua'), str(root), 'extensions'], check=True)
subprocess.run([args.lua, str(root / 'tests/core.lua'), str(root)], check=True)
subprocess.run([args.lua, str(root / 'tests/forever-load.lua'), str(root)], check=True)
for fixture in sorted(root.glob('features/*/tests/test.lua')):
    extra = []
    if fixture.parents[1].name == 'opie-visual-delay':
        if not args.opie:
            print('Optional OPie real-source proof not requested (--opie)', flush=True)
            continue
        extra = [args.opie]
    elif fixture.parents[1].name == 'comparison-cleanup' and args.comparison_source:
        extra = [args.comparison_source]
    subprocess.run([args.lua, str(fixture), str(root), *extra], check=True)
for name in ('display', 'lifecycle', 'options'):
    subprocess.run([args.lua, str(root / f'features/combat-tracking/tests/{name}.lua'), str(root)], check=True)
if args.aura_source:
    subprocess.run([args.lua, str(root / 'features/combat-tracking/tests/blizzard.lua'),
                    str(root), args.aura_source], check=True)
for name in ('attachments', 'aura-background'):
    subprocess.run([args.lua, str(root / f'features/universal-item-tooltips/tests/{name}.lua'), str(root)], check=True)
if args.dialogue_ui:
    subprocess.run([args.lua, str(root / 'features/universal-item-tooltips/tests/dialogue-ui.lua'),
                    str(root), args.dialogue_ui, *([args.comparison_source] if args.comparison_source else [])], check=True)
