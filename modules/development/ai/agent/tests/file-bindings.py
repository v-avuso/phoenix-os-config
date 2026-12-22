"""Real Nix packaging regression; no activation, auth, services or model use.
Freezes only Git-visible source with the existing deployment snapshot helper.
Run: python3 -B modules/development/ai/agent/tests/file-bindings.py
"""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[5]
spec = importlib.util.spec_from_file_location('review', ROOT / 'modules/development/ai/agent/deploy-review.py')
review = importlib.util.module_from_spec(spec)
spec.loader.exec_module(review)


def run(argv):
    return subprocess.check_output(argv, text=True, timeout=180).strip()


with tempfile.TemporaryDirectory(prefix='phoenix-file-bindings-') as temporary:
    root = Path(temporary)
    first = root / 'first' / 'source'
    first.mkdir(parents=True)
    review.snapshot(dict(git=shutil.which('git'), repo=str(ROOT)), first)
    sources = [first]
    for name in ('docs-only', 'changed-files'):
        target = root / name / 'source'
        shutil.copytree(first, target)
        sources.append(target)
    with (sources[1] / 'README.md').open('a') as stream:
        stream.write('\n<!-- unrelated file-binding regression -->\n')
    for name in ('review-policy.md', 'launch.py', 'history-runtime.py'):
        with (sources[2] / 'modules/development/ai/agent' / name).open('a') as stream:
            stream.write('\n# File-binding sensitivity fixture\n')
    for source in sources:
        for directory, _, _ in os.walk(source):
            Path(directory).chmod(0o755)
    stores = [run(['nix', '--offline', 'store', 'add-path', str(source)]) for source in sources]
    # Read actual generated configurations. IFD realizes only their small JSON
    # derivations; no system/desktop/image build is requested.
    expression = '''let
      paths = builtins.fromJSON %s;
      inspect = path: let
        flake = builtins.getFlake path;
        evaluated = flake.nixosConfigurations.phoenix.extendModules {
          modules = [ ({ phoenixAgentLauncherConfig, phoenixAgentHistoryConfig, ... }: {
            system.build.fileBindingFixture = {
              launcher = phoenixAgentLauncherConfig;
              history = phoenixAgentHistoryConfig;
            };
          }) ];
        };
        cfg = evaluated.config;
        exported = cfg.system.build.fileBindingFixture;
        readConfig = path: builtins.fromJSON (builtins.unsafeDiscardStringContext (builtins.readFile path));
        launcher = builtins.fromJSON (builtins.unsafeDiscardStringContext exported.launcher.text);
        history = readConfig exported.history;
        parts = flake.inputs.nixpkgs.lib.splitString " " cfg.systemd.services.phoenix-deploy.serviceConfig.ExecStart;
        deploymentPath = builtins.elemAt parts 3;
        deployment = readConfig deploymentPath;
      in {
        policy = deployment.policy;
        launch = history.transportHelper;
        history = builtins.elemAt launcher.historyCommand 2;
        launcherJSON = toString exported.launcher;
        launcherReferences = builtins.attrNames (builtins.getContext exported.launcher.text);
        historyJSON = toString exported.history;
        deploymentJSON = deploymentPath;
      };
    in map inspect paths''' % json.dumps(json.dumps(stores))
    result = json.loads(run(['nix', 'eval', '--offline', '--impure', '--json', '--expr', expression]))
    assert result[0] == result[1], 'unrelated Markdown changed packaged file/config identities'
    for field in ('policy', 'launch', 'history', 'launcherJSON', 'historyJSON'):
        assert result[0][field] != result[2][field], 'real file change did not affect ' + field
    for field in ('policy', 'launch', 'history'):
        assert '/nix/store/' in result[0][field]
        assert not any(store in result[0][field] for store in stores), 'whole-source prefix retained'
    assert result[0]['history'] in result[0]['launcherReferences'], 'launcher does not retain history'
    for config, helper in (('deploymentJSON', 'policy'), ('historyJSON', 'launch')):
        references = run(['nix-store', '--query', '--references', result[0][config]]).splitlines()
        assert result[0][helper] in references, f'{config} does not retain {helper}'
    print(json.dumps(dict(passed=True, relocatedSources=3, unchangedMarkdownBindings=True,
                         actualFileSensitivity=True, fields=sorted(result[0]), activation=False)))
