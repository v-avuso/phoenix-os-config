"""The module contract from docs/ARCHITECTURE.md, checked for every tracked file."""
import os
from pathlib import Path
import re
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
FILES = subprocess.run(['git', 'ls-files', '--cached', '--others', '--exclude-standard'], cwd=ROOT,
                       check=True, capture_output=True, text=True).stdout.split('\n')[:-1]
FILES = [name for name in FILES if (ROOT / name).exists()]
TRACKED = set(subprocess.run(['git', 'ls-files'], cwd=ROOT, check=True, capture_output=True,
                             text=True).stdout.split('\n'))

# Folders whose children are modules. The agent has its own reviewed structure.
COLLECTIONS = ['desktop', 'hardware', 'modules', 'modules/apps', 'modules/apps/games',
               'modules/development', 'modules/services']
OWN_RULES = 'modules/development/ai/'
# Known exceptions: module -> the path outside that it may read, and why.
ALLOWED = {
    'modules/apps/codex-desktop-linux': {
        'config/updates.json',        # held version
        'modules/development/ai',     # shares its state with the sandboxed edition
    },
    'modules/services/updates': {'config/updates.json', '.'},  # patches named in updates.json
    'desktop/hyprland': {'config/updates.json'},               # held compositor version
    'modules/target': {'commands/target.nix'},                 # same script as on the command line
    'modules/apps/firefox': {'assets/phoenix-logo.svg'},
}

# Options of another module that a module may use: (module, option) -> why.
SHARED_OPTIONS = {
    ('*', 'mutableSettings'): 'a service made for all modules',
    ('desktop/firefox-window-identity', 'firefox'): 'exists to connect Firefox with session restore',
    ('desktop/firefox-window-identity', 'hyprPersist'): 'see above',
    ('modules/apps/default-apps', 'firefox'): 'the default browser',
    ('modules/apps/codex-desktop-linux', 'agent'): 'opens the sandboxed edition',
    ('modules/services/updates', 'authorization'): 'part of the reviewed deployment path',
    ('modules/services/updates', 'target'): 'part of the reviewed deployment path',
    ('modules/services/updates', 'firefox'): 'selects the Firefox package',
}


def module_of(name):
    owners = [c for c in COLLECTIONS if name.startswith(c + '/')]
    if not owners:
        return None
    owner = max(owners, key=len)
    rest = name[len(owner) + 1:].split('/')
    return f'{owner}/{rest[0]}' if len(rest) > 1 else None


class ArchitectureTests(unittest.TestCase):
    def test_modules_do_not_reach_into_other_folders(self):
        """Values from elsewhere arrive through options, set by the parent folder or the host."""
        for name in FILES:
            module = module_of(name)
            if not module or not name.endswith('.nix') or '/tests/' in name or name.startswith(OWN_RULES):
                continue
            for path in re.findall(r'(?<![\w./])\.\.(?:/[\w.+-]+)+', (ROOT / name).read_text()):
                target = os.path.normpath(os.path.join(os.path.dirname(name), path))
                if (target + '/').startswith(module + '/') or any(
                        target == allowed or target.startswith(allowed + '/') for allowed in ALLOWED.get(module, ())):
                    continue
                self.fail(f'{name} reads {target}. Give {module} an option and set it in the parent '
                          f'folder\'s default.nix or in the host.')

    def test_modules_do_not_use_options_of_other_modules(self):
        sources = {name: re.sub(r'#.*', '', (ROOT / name).read_text()) for name in FILES
                   if name.endswith('.nix') and '/tests/' not in name and module_of(name)}

        def options(pattern, text):
            for option in re.findall(pattern + r'(\w+(?:\.\w+)?)', text):
                yield option if option.startswith('hardware.') else option.split('.')[0]

        owner = {option: module_of(name) for name, text in sources.items()
                 for option in options(r'options\.phoenix\.', text)}
        self.assertIn('kando', owner)
        for name, text in sources.items():
            module = module_of(name)
            if name.startswith(OWN_RULES):
                continue
            for option in options(r'(?<!options\.)\bphoenix\.', text):
                if owner.get(option, module) != module and not {('*', option), (module, option)} & SHARED_OPTIONS.keys():
                    self.fail(f'{name} uses phoenix.{option} of {owner[option]}. Give {module} its own option '
                              f'and set it in the parent folder\'s default.nix or in the host.')

    def test_every_module_folder_is_loaded(self):
        """Both halves are found by name; a folder with neither would silently do nothing."""
        for collection in COLLECTIONS:
            if collection != 'hardware':  # The host names the devices it has.
                loader = (ROOT / collection / 'default.nix').read_text()
                for half in ('default.nix', 'home.nix'):
                    self.assertRegex(loader, rf'discover\.nix "{half}" \./\.', f'{collection} does not load {half}')
            for folder in {module_of(name) for name in FILES if name.endswith('.nix')} - {None}:
                if os.path.dirname(folder) == collection and folder not in COLLECTIONS:
                    self.assertTrue({f'{folder}/default.nix', f'{folder}/home.nix'} & set(FILES),
                                    f'{folder} needs a default.nix or home.nix, or nothing loads it')

    def test_new_modules_are_known_to_git(self):
        for name in FILES:
            if name.startswith(('modules/', 'desktop/', 'hardware/', 'hosts/')) and name.endswith('.nix'):
                self.assertIn(name, TRACKED, f'Nix cannot see {name} until you run: git add {name}')

    def test_every_test_runs_or_is_documented(self):
        """A test that no `checks` file, code or guide of its module names has been forgotten."""
        forgotten = []
        for name in FILES:
            found = re.fullmatch(r'(.+)/tests/(([\w.+-]+)\.(?:py|cjs|js|lua|sh|nix))', name)
            if not found:
                continue
            folder, script, stem = found.groups()
            module = 'modules/development/ai' if name.startswith(OWN_RULES) else module_of(name) or folder
            others = [other for other in FILES if other.startswith(module + '/') and other != name
                      and (other.endswith(('/checks', '.md', '.nix', '.py', '.lua', '.sh', '.cjs')))]
            text = '\n'.join((ROOT / other).read_text() for other in others)
            discovered = script.startswith('test_') and re.search(rf'(?m)^.*unittest discover', text)
            if not (discovered or script in text or f"'{stem}'" in text or f'"{stem}"' in text):
                forgotten.append(name)
        self.assertEqual([], forgotten, 'List them in `checks`, or describe in a guide how to run them by hand.')

    def test_every_patch_is_explained_where_it_lives(self):
        """Its README says why the patch exists and when it can go."""
        for name in FILES:
            if not name.endswith('.patch') or name.startswith(OWN_RULES):
                continue
            folder = Path(name).parent
            guides = [f for f in FILES if f.endswith('.md')
                      and Path(f).parent in (folder, folder.parent, folder.parent.parent)]
            text = '\n'.join((ROOT / guide).read_text() for guide in guides)
            self.assertIn(Path(name).name, text, f'{name} is not described in its module\'s README')
            section = text[text.index(Path(name).name):][:2500]
            self.assertRegex(section, r'(?i)\b(remove|retire|drop|until)\b',
                             f'{name}: say when it can be removed')

    def test_links_between_documents_work(self):
        broken = []
        for name in FILES:
            if not name.endswith('.md'):
                continue
            text = re.sub(r'```.*?```|`[^`\n]*`', '', (ROOT / name).read_text(), flags=re.S)
            links = re.findall(r'\]\(([^)\s]+)\)', text) + re.findall(r'^\[[^\]]+\]:\s*(\S+)', text, re.M)
            for link in links:
                path = link.split('#')[0]
                if not path or re.match(r'[a-z]+:', path):
                    continue
                if not (ROOT / name).parent.joinpath(path).exists():
                    broken.append(f'{name}: {link}')
        self.assertEqual([], broken)

    def test_published_modules_stand_alone(self):
        """Their documents must not link to files that only exist in Phoenix."""
        config = subprocess.run(['git', 'config', '-f', 'config/published-modules', '--get-regexp', r'\.path$'],
                                cwd=ROOT, check=True, capture_output=True, text=True).stdout
        for module in (line.split()[1] for line in config.splitlines()):
            self.assertIn(module + '/README.md', TRACKED)
            self.assertIn('Developed inside', (ROOT / module / 'README.md').read_text())
            for name in FILES:
                if name.startswith(module + '/') and name.endswith('.md'):
                    for link in re.findall(r'\]\((\.\.[^)#\s]*)', (ROOT / name).read_text()):
                        target = os.path.normpath(os.path.join(os.path.dirname(name), link))
                        self.assertTrue(target.startswith(module), f'{name} links to {link} outside the module')

    def test_readme_lists_published_modules(self):
        """A repository is linked exactly when phoenix-push publishes it."""
        listed = dict(re.findall(r'^\| \[([\w-]+)\]\([^)]+\) \|.*\| (.+) \|$', (ROOT / 'README.md').read_text(), re.M))
        config = subprocess.run(['git', 'config', '-f', 'config/published-modules', '--list'], cwd=ROOT,
                                check=True, capture_output=True, text=True).stdout
        modules = dict.fromkeys(re.findall(r'^module\.([^.]+)\.path=', config, re.M), 'not yet')
        for name, url in re.findall(r'^module\.([^.]+)\.url=(.+)$', config, re.M):
            web = re.sub(r'^git@([^:]+):|^ssh://git@([^/]+)/', lambda m: f'https://{m[1] or m[2]}/', url)
            modules[name] = f'[{name}]({web.removesuffix(".git")})'
        self.assertEqual(modules, listed)


if __name__ == '__main__':
    unittest.main()
