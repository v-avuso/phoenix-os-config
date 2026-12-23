#!/usr/bin/env python3
"""Protected controller: no caller verdict, command, environment or closure input.

The desktop UID is caller identity, not application identity. The bounded source
manifest bridges the worker's isolated Nix store; it is never privileged policy.
"""
import argparse
import contextlib
import hashlib
import fcntl
import importlib.util
import json
import os
from pathlib import Path
import pwd
import re
import secrets
import shutil
import signal
import socket
import stat
import subprocess
import struct
import sys
import tempfile

AUTHORIZATION_PATH = "@authorizationLibrary@"
_auth_spec = importlib.util.spec_from_file_location('phoenix_authorization', AUTHORIZATION_PATH if AUTHORIZATION_PATH.startswith('/') else Path(__file__).parent / 'authorization/request.py')
authorization = importlib.util.module_from_spec(_auth_spec)
_auth_spec.loader.exec_module(authorization)

SOURCE_MANIFEST_PATH = "@sourceManifestLibrary@"
_source_spec = importlib.util.spec_from_file_location('phoenix_source_manifest', SOURCE_MANIFEST_PATH if SOURCE_MANIFEST_PATH.startswith('/') else Path(__file__).with_name('source-manifest.py'))
source_manifest = importlib.util.module_from_spec(_source_spec)
_source_spec.loader.exec_module(source_manifest)

# Nix substitutes an immutable policy path; repository fixtures use the source file.
TRANSPORT_PATH = "@deploymentTransportPolicy@"
TRANSPORT = json.loads((Path(TRANSPORT_PATH) if TRANSPORT_PATH.startswith("/") else Path(__file__).with_name("transport.json")).read_text())
LIMIT = TRANSPORT["wireBytes"]
SOURCE_LIMIT = TRANSPORT["sourceBytes"]
class DeploymentFailure(ValueError):
    def __init__(self, stage, code):
        self.stage, self.code = stage, code
        super().__init__(stage + ': ' + code)


def policy_check(update, operation, callback, *args):
    """Retain actionable policy failures, never arbitrary exception text or stderr."""
    try:
        return callback(*args)
    except DeploymentFailure:
        raise
    except Exception as error:
        if isinstance(error, update.PolicyError):
            code, summary = error.code, error.summary
        else:
            category = ('timeout' if isinstance(error, (TimeoutError, subprocess.TimeoutExpired)) else
                        'invalid-json' if isinstance(error, json.JSONDecodeError) else
                        'io-failed' if isinstance(error, OSError) else 'command-or-validation-failed')
            code, summary = category, 'Check failed without native output; inspect publisher availability and metadata'
        failure = DeploymentFailure('routine-policy', code)
        failure.summary = (operation + ': ' + summary)[:1000]
        raise failure from None


class DeploymentDenied(DeploymentFailure):
    def __init__(self, summary):
        super().__init__('review', 'model-denied')
        self.summary = summary[:1000]
        self.affected_nodes = []
        self.pending_nonce = None


FIELDS = {'files', 'modes', 'commit', 'target', 'action', 'reason'}


def request_valid(request, target, reservations=False):
    if not isinstance(request, dict):
        raise ValueError('unsupported request fields')
    expected = FIELDS | ({'preflightId'} if 'preflightId' in request else set()) | ({'task'} if 'task' in request else set()) | ({'reservation'} if reservations and request.get('action') != 'update' else set()) | ({'branch'} if 'branch' in request else set()) | ({'expectedBase', 'expectedProfile'} if request.get('action') in {'boot', 'update'} else set())
    if 'updateBase' in request:
        if request.get('action') != 'update':
            raise ValueError('update source selector requires update action')
        store_path(request['updateBase'], 'source')
        expected |= {'updateBase'}
    if 'reviewUpdate' in request:
        if request.get('action') != 'update' or request['reviewUpdate'] is not True or 'updateBase' in request:
            raise ValueError('reviewed update cannot select a routine update baseline')
        expected |= {'reviewUpdate'}
    if 'progress' in request:
        if request.get('action') != 'update' or request['progress'] is not True:
            raise ValueError('unsupported progress request')
        expected |= {'progress'}
    if set(request) != expected:
        raise ValueError('unsupported request fields')
    if request['action'] not in {'test', 'switch', 'boot', 'update'} or request['target'] != target:
        raise ValueError('unsupported action/target')
    authorization.correlation(request.get('preflightId'))
    authorization.text(request['reason'], 300, 'nonsecret reason')
    authorization.text(request.get('task', 'phoenix-deployment'), 100, 'task')
    if not isinstance(request['commit'], str) or not re.fullmatch('[0-9a-f]{40,64}', request['commit']):
        raise ValueError('invalid informational commit')
    if request['action'] in {'boot', 'update'}:
        store_path(request['expectedBase'], 'source')
        store_path(request['expectedProfile'], 'closure')
    if 'branch' in request and (not isinstance(request['branch'], str) or not re.fullmatch(r'[A-Za-z0-9._/+@-]{1,200}', request['branch'])):
        raise ValueError('invalid branch index hint')
    files, modes = request['files'], request['modes']
    if not isinstance(files, dict) or not isinstance(modes, dict) or set(files) != set(modes):
        raise ValueError('invalid source manifest')
    if not {'flake.nix', 'flake.lock'} <= set(files) or len(files) > 2000:
        raise ValueError('invalid flake manifest')
    total = 0
    for name, content in files.items():
        if not isinstance(name, str) or not name or any(c in name for c in '\n\r\0'):
            raise ValueError('invalid source name')
        path = Path(name)
        if path.is_absolute() or any(p in {'.', '..', '.git'} for p in name.split('/')) or str(path) != name:
            raise ValueError('unsafe source name')
        if not isinstance(content, str) or modes[name] not in {'100644', '100755', '120000'}:
            raise ValueError('unsupported source type')
        total += len(content.encode())
    if any(str(parent) in files for name in files for parent in Path(name).parents if str(parent) != '.'):
        raise ValueError('file/directory prefix collision')
    if total > SOURCE_LIMIT:
        raise DeploymentFailure('source-transport', 'source-capacity-exceeded')
    source_manifest.validate(files, modes)


def store_path(value, kind):
    pattern = r'/nix/store/[a-z0-9]{32}-' + (r'source' if kind == 'source' else r'nixos-system-[A-Za-z0-9._+-]+')
    if not re.fullmatch(pattern, value) or Path(value).resolve(strict=True) != Path(value):
        raise ValueError('invalid immutable ' + kind)
    info = Path(value).stat()
    if info.st_uid != 0 or info.st_mode & 0o022:
        raise ValueError('untrusted store owner/mode')
    return value


def store_file(path):
    resolved = path.resolve(strict=True)
    if not re.fullmatch(r'/nix/store/[a-z0-9]{32}-[^/]+(?:/[^/]+)*', str(resolved)):
        raise ValueError('metadata escapes immutable store')
    info = resolved.stat()
    if not stat.S_ISREG(info.st_mode) or info.st_uid != 0 or info.st_mode & 0o022:
        raise ValueError('untrusted store metadata owner/mode')
    return resolved


def successor_config(config, closure):
    try:
        return load_security(config).closure_config(closure)
    except (ValueError, OSError, KeyError):
        raise DeploymentFailure('closure-binding', 'successor-controller-binding-invalid') from None


def require_policy_continuity(config, closure, *, validated_update=False, verify_tools=None, vouch=None):
    if not config.get('modelReviewEnabled', True) or not config.get('securityReviewState'):
        return
    security = load_security(config)
    if vouch is not None:
        # Only a root-published operator vouch for this exact closure and the
        # still-installed authority/toolchain replaces the transition gate.
        try:
            security.vouched(config, closure, vouch, store_path)
        except (ValueError, OSError, KeyError):
            raise DeploymentFailure('closure-binding', 'vouch-binding-invalid') from None
        return
    before = security.policy_digest(config)
    successor = successor_config(config, closure)
    after = security.policy_digest(successor)
    if before != after:
        failure = DeploymentFailure('closure-binding', 'policy-transition-required')
        failure.summary = ('Security administrator approval required for review-policy handover; '
                           'installed=' + before + ' successor=' + after +
                           '. Prepare the exact bound transition report; ordinary review cannot authorize it.')
        raise failure
    if (security.identity_version(config) == 2 and
            security.toolchain_digest(config) != security.toolchain_digest(successor) and not validated_update):
        # An exact root-owned receipt may already approve a staged distribution
        # successor. A matching policy alone never authorizes a new toolchain.
        source = str((Path(closure) / 'etc/phoenix-agent/activated-source').resolve(strict=True))
        try:
            security.approved_predecessor(config, dict(source=source, closure=closure), store_path)
        except security.ApprovalBaselineRequired:
            try:
                security.distributed_toolchain(config, security.toolchain_digest(successor), store_path)
            except security.ApprovalBaselineRequired:
                if verify_tools is None:
                    raise DeploymentFailure('closure-binding', 'toolchain-transition-required') from None
                return verify_tools(successor)


def load_routine_update(config):
    spec = importlib.util.spec_from_file_location('routine_update', config['routineUpdateScript'])
    update = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(update)
    return update


def verify_distribution_toolchain(config, files, successor, run_builder):
    """Prove exact tool paths without evaluating any candidate configuration."""
    update = load_routine_update(config)
    stable_ref, locked = update.stable_toolchain_node(files)
    recipe = store_file(Path(config['toolchainProjection']))
    if hashlib.sha256(recipe.read_bytes()).hexdigest() != update.TOOLCHAIN_PROJECTION_HASH:
        raise ValueError('toolchain recipe differs from the installed controller binding')
    reference = frozen_github_reference('NixOS', 'nixpkgs', stable_ref)
    metadata = publisher_source(run_builder([*PUBLISHER_FETCH, reference]))
    if any(metadata['locked'].get(key) != locked[key] for key in ('type', 'owner', 'repo', 'rev', 'narHash')):
        raise ValueError('stable toolchain lock differs from publisher head')
    publisher = store_path(metadata['path'], 'source')
    expected = json.loads(run_builder(['eval', '--offline', '--json', '--option',
                                      'allow-import-from-derivation', 'false', '--file', str(recipe), 'tools',
                                      '--argstr', 'nixpkgs', publisher, '--argstr', 'system', config['system'],
                                      '--argstr', 'target', config['target']]))
    if expected != load_security(config).toolchain_fields(successor):
        raise ValueError('candidate tools differ from the installed recipe')
    return locked['rev']


def verify_reviewed_tools(config, files, baseline, old, successor, run_builder):
    security = load_security(config)
    runtime = str(Path('/run/current-system').resolve(strict=True))
    predecessor = dict(source=baseline, closure=runtime)
    try:
        # A manually activated source alone cannot authorize a new toolchain.
        security.approved_predecessor(config, predecessor, store_path)
        stable_ref = load_routine_update(config).stable_toolchain_node
        candidate_ref, _ = stable_ref(files)
        installed_ref, _ = stable_ref(old)
        if candidate_ref < installed_ref:
            raise ValueError('older stable release needs administrator review')
        revision = verify_distribution_toolchain(config, files, successor, run_builder)
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        failure = DeploymentFailure('closure-binding', 'toolchain-transition-required')
        failure.summary = 'Could not verify the exact tools from the approved stable Nixpkgs release.'
        raise failure from None
    print(json.dumps(dict(event='distribution-tools-verified', revision=revision,
                          predecessor=runtime, target=config['target'])), flush=True)
    return predecessor


def activation_environment(config):
    fixed, tools = config['activationEnvironment'], config.get('activationEnvironmentTools', {})
    if set(fixed) & set(tools):
        raise ValueError('activation-environment-overlap')
    return dict(fixed, **tools)


def active_provenance(closure, source, target):
    path = Path(closure) / 'etc/phoenix-agent/active-provenance.json'
    try:
        resolved = store_file(path)
        with resolved.open('rb') as stream:
            data = stream.read(4097)
    except FileNotFoundError:
        raise DeploymentFailure('baseline', 'baseline-provenance-missing') from None
    except Exception:
        raise DeploymentFailure('baseline', 'baseline-provenance-invalid') from None
    try:
        def unique(pairs):
            result = {}
            for key, value in pairs:
                if key in result:
                    raise ValueError('duplicate field')
                result[key] = value
            return result
        if len(data) > 4096:
            raise ValueError('oversized provenance')
        value = json.loads(data, object_pairs_hook=unique)
        if not isinstance(value, dict) or set(value) != {'version', 'target', 'source'} or type(value['version']) is not int or value['version'] != 1 or not isinstance(value['target'], str) or not isinstance(value['source'], str) or value['source'] != source:
            raise ValueError('invalid provenance')
    except Exception:
        raise DeploymentFailure('baseline', 'baseline-provenance-invalid') from None
    if value['target'] != target:
        raise DeploymentFailure('baseline', 'baseline-target-mismatch')
    return value


def activation_executable(closure):
    executable = (Path(closure) / 'bin/switch-to-configuration').resolve(strict=True)
    if not str(executable).startswith('/nix/store/'):
        raise ValueError('activation executable escapes immutable store')
    info = executable.stat()
    if not stat.S_ISREG(info.st_mode) or info.st_uid != 0 or info.st_mode & 0o022 or not info.st_mode & 0o111:
        raise ValueError('untrusted activation executable')
    return str(executable)


def frozen_github_reference(owner, repo, branch=None, directory=None):
    """Address the declared GitHub branch, including GitHub's default branch."""
    from urllib.parse import quote
    reference = 'github:%s/%s' % (owner, repo)
    if branch is not None:
        reference += '/' + quote(branch, safe='')
    if directory:
        reference += '?dir=' + quote(directory, safe='/')
    return reference


PUBLISHER_FETCH = ['flake', 'prefetch', '--json', '--no-write-lock-file']


def publisher_source(output):
    """Normalize `nix flake prefetch --json` into locked metadata and a realized path.

    `nix flake metadata` may resolve a GitHub input into Nix's Git cache without
    copying it into the store (observed with Nix 2.35), so its `path` can be
    absent. Prefetch always realizes the store path; its `hash` is the narHash.
    """
    data = json.loads(output)
    locked = dict(data['locked'])
    locked['narHash'] = data['hash']
    return dict(locked=locked, path=data['storePath'])


def verify_runtime_target(config):
    guard = config.get('targetGuard')
    if guard is None and not str(Path(__file__).resolve()).startswith('/nix/store/'):
        return  # Repository-only synthetic fixtures; installed configs must bind a guard.
    if not isinstance(guard, str) or not guard.startswith('/nix/store/'):
        raise DeploymentFailure('baseline', 'baseline-policy-mismatch')
    try:
        subprocess.run([guard, '--require', config['target']], check=True, timeout=10,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env={'PATH': os.defpath})
    except (OSError, subprocess.SubprocessError):
        raise DeploymentFailure('baseline', 'baseline-policy-mismatch') from None


def activate(config, closure, action, run):
    verify_runtime_target(config)
    activation_action = 'boot' if action == 'update' else action
    command = [closure + '/bin/switch-to-configuration', activation_action]
    if action in {'test', 'switch'}:
        # Run native checks before profile changes and before entering rollback:
        # rejection must not trigger a second, potentially disruptive activation.
        run([closure + '/bin/switch-to-configuration', 'check'], timeout=60,
            env=activation_environment(config))
    if action == 'test':
        previous = str(Path('/run/current-system').resolve(strict=True))
        try:
            run(command, timeout=600, env=activation_environment(config))
        except Exception:
            try:
                run([previous + '/bin/switch-to-configuration', 'test'], timeout=600,
                    env=activation_environment(config))
            except Exception:
                raise DeploymentFailure('activation', 'rollback-incomplete') from None
            raise
        return
    profile = '/nix/var/nix/profiles/system'
    previous = str(Path(profile).resolve(strict=True))
    previous_runtime = str(Path('/run/current-system').resolve(strict=True))
    try:
        run([config['nixEnv'], '--profile', profile, '--set', closure], timeout=60)
        run(command, timeout=600, env=activation_environment(config))
    except Exception:
        # Profile update can time out after changing the symlink. Recovery
        # therefore also covers that operation, and attempts every restore step.
        failures = []
        recovery = [
            ([config['nixEnv'], '--profile', profile, '--set', previous], 60, None),
            ([previous + '/bin/switch-to-configuration', 'boot'], 600, activation_environment(config)),
        ]
        # Boot staging never touched the running system or mutable desktop
        # baselines, including on failure. Do not turn rollback into activation.
        if action == 'switch':
            recovery.append(([previous_runtime + '/bin/switch-to-configuration', 'test'],
                             600, activation_environment(config)))
        for argv, timeout, env in recovery:
            try:
                run(argv, timeout=timeout, **({'env': env} if env is not None else {}))
            except Exception:
                failures.append(argv[0])
        if failures:
            raise DeploymentFailure('activation', 'rollback-incomplete') from None
        raise



def load_review(config):
    spec = importlib.util.spec_from_file_location('review', config['reviewScript'])
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def as_user(config, user, argv, run, **kwargs):
    account = pwd.getpwnam(user)
    return run([config['setpriv'], '--reuid', str(account.pw_uid), '--regid', str(account.pw_gid),
                '--clear-groups', '--no-new-privs', *argv], **kwargs)


# What Nix downloaded for the evaluation, without results of evaluation or build.
FETCHES = re.compile(r'fetcher-cache-v\d+\.sqlite|(git|tarball-cache-)v\d+')
FETCH_LIMIT = 1 << 30


def fetch_cache(config):
    """Downloads of approved deployments: root's own, used and replaced only as a copy."""
    return Path(config['work']).parent / 'fetch-cache'


def copy_fetches(source, target):
    target.mkdir(mode=0o700, parents=True)
    size = 0
    try:
        for entry in source.iterdir():
            if not FETCHES.fullmatch(entry.name):
                continue
            for path in (entry, *entry.rglob('*')):
                status, copy = path.lstat(), target / path.relative_to(source)
                if stat.S_ISDIR(status.st_mode):
                    copy.mkdir(mode=0o700)
                elif stat.S_ISREG(status.st_mode):
                    size += status.st_size
                    if size > FETCH_LIMIT:
                        raise ValueError('fetch cache is too large')
                    shutil.copyfile(path, copy)
                else:
                    raise ValueError('fetch cache contains a special file')
    except (OSError, ValueError):
        shutil.rmtree(target, ignore_errors=True)  # Never use a part of it.
        raise


def lend_fetches(config, home, lock):
    """Give the build its own copy, before the builder may write to its home.

    Return whether the kept inputs were already verified for exactly this lock.
    """
    kept = fetch_cache(config)
    try:
        copy_fetches(kept, home / '.cache/nix')
        return (kept / 'flake.lock').read_text() == lock
    except (OSError, ValueError):
        return False  # Download everything.


def keep_fetches(config, home, fresh, lock):
    """Keep the downloads of a deployment that the security reviewer has just approved."""
    shutil.rmtree(fetch_cache(config), ignore_errors=True)
    with contextlib.suppress(OSError, ValueError):  # Without them the next build starts empty.
        copy_fetches(home / '.cache/nix', fresh)
        (fresh / 'flake.lock').write_text(lock)
        fresh.rename(fetch_cache(config))


DERIVATION = re.compile(r'Derive\(\[(.*?)\],\[(.*?)\],\[', re.S)
DERIVATION_OUTPUT = re.compile(r'\("([^"]*)","([^"]*)","([^"]*)","([^"]*)"\)')
DERIVATION_INPUT = re.compile(r'\("([^"]+)",\[')


def read_derivations(root, pending):
    """Read the graph below the given .drv paths: path -> (outputs, inputs, fixed)."""
    graph, pending = {}, list(pending)
    while pending:
        path = pending.pop()
        if path in graph:
            continue
        text = Path(str(root) + path).read_text(encoding='utf-8', errors='replace')
        header = DERIVATION.match(text)
        outputs = DERIVATION_OUTPUT.findall(header[1]) if header else []
        if not outputs:
            raise ValueError('unsupported derivation format')
        inputs = DERIVATION_INPUT.findall(header[2])
        graph[path] = ({output[1] for output in outputs}, inputs, any(output[2] for output in outputs))
        pending.extend(inputs)
    return graph


def verify_downloads(config, evaluation, store_url, closure, approved_closure, review, run_nix):
    """Prove that every new fixed-output source has the declared content at its address.

    Sources of the approved system and results of the binary cache are not fetched again.
    """
    names = set(os.listdir(evaluation / 'nix/store'))
    graph = read_derivations(evaluation, ['/nix/store/' + name for name in names if name.endswith('.drv')])
    # Import from derivation: these outputs were already needed for the evaluation.
    imported = {path for path, (outputs, _, _) in graph.items()
                if any(Path(output).name in names for output in outputs if output)}
    roots = set(graph) - {name for _, inputs, _ in graph.values() for name in inputs}
    wanted = roots | {name for path in imported for name in graph[path][1]}
    plan = []
    run_nix(['build', '--dry-run', '--no-link', '--store', store_url, *(path + '^*' for path in sorted(wanted))],
            progress=lambda text: None if text == review.BUILD_HEARTBEAT else plan.append(text))
    local = set(re.findall(r'^\s+(/nix/store/\S+\.drv)\s*$', ''.join(plan), re.M))
    if not local <= set(graph) or not any(closure in graph[path][0] for path in local):
        raise ValueError('build plan does not belong to the evaluated system')
    known = set()
    if approved_closure is not None:
        deriver = review.run([config['nixStore'], '--query', '--deriver', approved_closure]).decode().strip()
        try:
            known = {output for outputs, _, fixed in read_derivations('', [deriver]).values() if fixed
                     for output in outputs}
        except OSError:
            pass  # Without the approved build recipe every source counts as new.
    changed = sorted(path for path in local | imported if graph[path][2] and not graph[path][0] <= known)
    if not changed:
        return
    try:
        run_nix(['copy', '--derivation', '--from', store_url, *changed])
        targets = [path + '^*' for path in changed]
        run_nix(['build', '--no-link', *targets])
        run_nix(['build', '--no-link', '--rebuild', *targets])
    except review.BuildError:
        shown = [Path(path).name.split('-', 1)[-1].removesuffix('.drv') for path in changed]
        error = ValueError('new download could not be verified')
        error.summary = 'One of these downloads could not be verified: ' + ', '.join(shown[:6]) + (
            ' and %d more' % (len(shown) - 6) if len(shown) > 6 else '')
        raise error from None


def verify_lock(files, source, store_url, review, run_nix):
    """Require that Nix evaluates exactly the frozen lock, not one completed in memory."""
    used = json.loads(run_nix(['flake', 'metadata', '--json', '--eval-store', store_url,
                               *review.LOCKED, 'path:' + source]))
    if used['locks'] != json.loads(files['flake.lock']):
        raise DeploymentFailure('build', 'lock-file-outdated')
    # Nix takes the content of one input for another with the same hash.
    revisions = {}
    for node in used['locks'].get('nodes', {}).values():
        locked = node.get('locked', {})
        identity = locked.get('type'), locked.get('rev', locked.get('url'))
        if revisions.setdefault(locked.get('narHash'), identity) != identity:
            raise DeploymentFailure('build', 'input-hash-mismatch')


def fetch_inputs(source, store_url, review, run_nix):
    """Fetch every input and compare it with the lock, before the evaluation.

    Nix takes any store path with the locked hash for the input, and the evaluation can
    add one. Until then only Nix itself writes to the evaluation store.
    """
    run_nix(['flake', 'archive', '--store', store_url, *review.LOCKED,
             '--option', 'accept-flake-config', 'false', 'path:' + source])


def verify_sources(config, security, request, source, closure, evaluation, store_url, review, run_nix):
    """Prove where new inputs and downloads come from, before any approval."""
    states = security.approved_states(config, request['target'], store_path)
    if any(state['source'] == source and state['closure'] == closure for state in states):
        return
    update = load_routine_update(config)
    code, summary = 'input-origin-unverified', 'The origin of the locked inputs could not be verified.'
    try:
        update.verify_origins(request['files'], [review.baseline_files(Path(state['source'])) for state in states])
        code, summary = 'download-unverified', 'The new downloads could not be verified.'
        verify_downloads(config, evaluation, store_url, closure, states[0]['closure'] if states else None,
                         review, run_nix)
    except Exception as error:
        failure = DeploymentFailure('sources', code)
        failure.summary = getattr(error, 'summary', '') or summary
        raise failure from None


def load_security(config):
    spec = importlib.util.spec_from_file_location('security_review', config['securityReviewScript'])
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def operator_uid(config):
    # Legacy immutable configurations used one UID for both responsibilities.
    uid = config.get('operatorUid', config.get('clientUid'))
    if type(uid) is not int or uid < 0:
        raise ValueError('invalid operator UID')
    return uid


@contextlib.contextmanager
def activation_guard(config):
    # Constant across generations, resource mappings and the reservation switch.
    # Separate from the controller's long build/review serialization lock.
    path = Path(config.get('activationLock', '/var/lib/phoenix-deploy/activation.lock'))
    parent = path.parent.lstat()
    if not stat.S_ISDIR(parent.st_mode) or parent.st_uid != 0 or parent.st_mode & 0o022:
        raise DeploymentFailure('activation', 'unsafe-execution-guard')
    fd = os.open(path, os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != 0 or stat.S_IMODE(info.st_mode) != 0o600 or info.st_nlink != 1:
            raise DeploymentFailure('activation', 'unsafe-execution-guard')
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise DeploymentFailure('activation', 'mutation-still-running') from None
        yield fd
    finally:
        os.close(fd)  # Do not unlock a child's inherited description.


def reservation_manager(config):
    settings = config['reservations']
    spec = importlib.util.spec_from_file_location('reservation_adapter', settings['adapter'])
    adapter = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(adapter)
    return adapter.Management(settings)


def reservation_identity(config, value, uid, command):
    if not isinstance(value, dict) or set(value) != {'generation', 'capability'} or type(value['generation']) is not int or value['generation'] < 1 or not isinstance(value['capability'], str) or not re.fullmatch('[a-f0-9]{64}', value['capability']):
        raise DeploymentFailure('reservation', 'invalid-capability')
    manager = reservation_manager(config)
    # A non-mutating validation uses the same independent gate as activation.
    with manager.engine.operation(uid, command=command, **value):
        pass
    return manager


def process(config, request, uid, pid, operator=False):
    state = {'stage': 'request'}
    auth_result = None
    named = None
    try:
        request_valid(request, config['target'], bool(config.get('reservations')))
        verify_runtime_target(config)
        named = authorization.named('deployment.' + request['action'], {'target': request['target']}, request.get('task', 'phoenix-updater' if request['action'] == 'update' else 'phoenix-deployment'), request['reason'])
        # Revalidate the installed decision on every entrance, including legacy requests.
        installed = authorization.policy(config)
        decision = authorization.validate(named, installed)
        if decision == 'human' and (not operator or os.geteuid() != 0 or uid != operator_uid(config)):
            authorization.preflight(named, installed, uid, pid)
            raise DeploymentFailure('authentication', 'operator-authentication-required')
        auth_result = authorization.require(named, installed, uid, pid, operator, request.get('preflightId'))
        if not config.get('modelReviewEnabled', True) and request['action'] != 'update':
            if not operator or os.geteuid() != 0 or uid != operator_uid(config):
                raise DeploymentFailure('authentication', 'operator-authentication-required')
        if config.get('reservations') and request['action'] != 'update':
            reservation_identity(config, request['reservation'], uid, 'deployment.' + request['action'])
        if config.get('work'):
            with (Path(config['work']).parent / 'deployment.lock').open('a') as lock:
                fcntl.flock(lock, fcntl.LOCK_EX)
                result = process_inner(config, request, uid, pid, state)
        else:
            result = process_inner(config, request, uid, pid, state)
        authorization.audit('completed', auth_result['id'], uid, pid, named, auth_result['decision'])
        return result
    except DeploymentFailure:
        if auth_result:
            authorization.audit('failed', auth_result['id'], uid, pid, named, auth_result['decision'], category='deployment-failed')
        else:
            authorization.audit('rejected', secrets.token_hex(16), uid, pid, category='invalid-or-denied')
        raise
    except Exception as error:
        if auth_result:
            authorization.audit('failed', auth_result['id'], uid, pid, named, auth_result['decision'], category='deployment-failed')
        else:
            authorization.audit('rejected', secrets.token_hex(16), uid, pid, category='invalid-or-denied')
        # Static stage/type classifications only; never relay native stderr,
        # source strings, credentials or model-written summary as diagnostics.
        code = ('timeout' if isinstance(error, TimeoutError) else
                'invalid-json' if isinstance(error, json.JSONDecodeError) else
                'io-failed' if isinstance(error, OSError) else 'rejected-or-failed')
        raise DeploymentFailure(state['stage'], code) from None


def process_inner(config, request, uid, pid, state):
    request_valid(request, config['target'], bool(config.get('reservations')))
    reviewed_update = request.get('reviewUpdate', False)
    if reviewed_update and not (config.get('modelReviewEnabled', False) and config.get('securityReviewState')):
        raise DeploymentFailure('review', 'security-approval-required')
    routine_update = request['action'] == 'update' and not reviewed_update
    review_required = not routine_update and config.get('modelReviewEnabled', True)
    progress = config.get('_updateProgress', lambda _text: None)
    if request['action'] == 'update':
        progress('Phoenix update: Freezing candidate for security review\n' if reviewed_update else
                 'Phoenix update: Validating immutable source and publisher policy\n')
    state['stage'] = 'freeze'
    review = load_review(config)
    reason_hash = hashlib.sha256(request['reason'].strip().encode()).hexdigest()
    print(json.dumps(dict(event='requested', uid=uid, pid=pid, action=request['action'],
                          target=request['target'], reason_sha256=reason_hash)), flush=True)
    if os.geteuid() == 0:  # The caller holds the deployment lock, so none of these is in use.
        for abandoned in Path('/dev/shm').glob('phoenix-evaluation-*'):
            if abandoned.lstat().st_uid == 0:
                shutil.rmtree(abandoned, ignore_errors=True)
    # The evaluation store is 400,000 small files for one use; in memory they cost no disk time.
    with tempfile.TemporaryDirectory(prefix='request-', dir=config['work']) as directory, \
         tempfile.TemporaryDirectory(prefix='phoenix-evaluation-', dir='/dev/shm') as memory:
        temporary = Path(directory)
        temporary.chmod(0o755)
        source = temporary / 'source'
        source.mkdir(mode=0o755)
        source_manifest.materialize(source, request['files'], request['modes'])
        build_home = temporary / 'build'
        build_home.mkdir(mode=0o700)
        account = pwd.getpwnam(config['builderUser'])
        verified = not routine_update and lend_fetches(config, build_home, request['files']['flake.lock'])
        for path in (build_home, *build_home.rglob('*')):
            os.chown(path, account.pw_uid, account.pw_gid)
        env = {'HOME': str(build_home), 'PATH': '/nonexistent',
               'NIX_CONFIG': 'accept-flake-config = false\n'}
        source_store = as_user(config, config['builderUser'], [config['nix'], 'store', 'add-path', str(source)],
                               review.run, env=env).decode().strip()
        store_path(source_store, 'source')
        review.run([config['nixStore'], '--add-root', str(temporary / 'source-root'),
                    '--indirect', '--realise', source_store])
        if review.baseline_files(Path(source_store)) != request['files'] or review.source_modes(Path(source_store), request['files']) != request['modes']:
            raise ValueError('stored source differs from request')
        state['stage'] = 'baseline'
        baseline = str(Path(config['baseline']).resolve(strict=True))
        profile = str(Path('/nix/var/nix/profiles/system').resolve(strict=True))
        if request['action'] in {'boot', 'update'} and (request['expectedBase'] != baseline or request['expectedProfile'] != profile):
            raise ValueError('update baseline/profile changed before review')
        store_path(baseline, 'source')
        old = review.baseline_files(Path(baseline))
        store_path(profile, 'closure')
        profile_source = str((Path(profile) / 'etc/phoenix-agent/activated-source').resolve(strict=True))
        store_path(profile_source, 'source')
        if routine_update:
            state['stage'] = 'routine-policy'
            update = load_routine_update(config)

            def policy_run(argv, **kwargs):
                try:
                    return review.run(argv, **kwargs)
                except review.CommandError as error:
                    raise update.PolicyError('publisher lookup command failed', str(error)) from None

            def evaluate_package(alias, revision, attribute, system):
                del alias  # The lock validator has already bound the selected root alias.
                ref = 'github:NixOS/nixpkgs/%s#legacyPackages.%s.%s.version' % (revision, system, attribute)
                return policy_check(update, 'package-version ' + attribute + ' revision=' + revision,
                    lambda: as_user(config, config['builderUser'], [config['nix'], 'eval', '--raw',
                    '--no-write-lock-file', ref], policy_run, env=env, timeout=900).decode().strip())

            def verify_current_source(alias, node):
                original, locked = node.get('original', {}), node.get('locked', {})
                if alias is not None:
                    branches = {
                        'nixpkgs': original.get('ref'),
                        'nixpkgs-unstable': 'nixos-unstable',
                        'codex-desktop-linux': 'main',
                        'codex-desktop-sandbox': 'main',
                    }
                    branch = branches[alias]
                else:
                    if original.get('type') != 'github':
                        raise update.PolicyError('changed dependency source type requires manual review')
                    branch = original.get('rev') or original.get('ref')
                owner, repo = original.get('owner'), original.get('repo')
                if (original.get('type') != 'github' or not isinstance(owner, str) or
                        not isinstance(repo, str) or (branch is not None and not isinstance(branch, str)) or
                        not re.fullmatch(r'[A-Za-z0-9_.-]+', owner) or
                        not re.fullmatch(r'[A-Za-z0-9_.-]+', repo) or
                        (branch is not None and not re.fullmatch(r'[A-Za-z0-9_./-]+', branch))):
                    raise update.PolicyError('changed input has no supported frozen GitHub source')
                reference = frozen_github_reference(owner, repo, branch, original.get('dir'))
                metadata = policy_check(update, 'publisher-head ' + str(alias) + ' revision=' + locked['rev'], lambda: publisher_source(as_user(config, config['builderUser'],
                    [config['nix'], *PUBLISHER_FETCH, reference],
                    policy_run, env=env, timeout=600)))
                exact = metadata.get('locked', {})
                if any(exact.get(key) != locked.get(key) for key in ('owner', 'repo', 'rev', 'narHash')):
                    raise update.PolicyError('candidate input is not the current declared publisher head', 'input=%s candidate=%s observed=%s; prepare a fresh candidate' % (alias, locked.get('rev'), exact.get('rev')))
                store_path(metadata['path'], 'source')
                if alias in {'codex-desktop-linux', 'codex-desktop-sandbox'}:
                    policy_check(update, 'community-payload revision=' + locked['rev'], update.validate_community_payload, metadata['path'])
                    policy_check(update, 'community-checks revision=' + locked['rev'], update.validate_community_checks, locked['rev'])

            def desktop_package_version(candidate_lock):
                node = update._node(candidate_lock, 'codex-desktop-linux')
                locked = node['locked']
                reference = 'github:%s/%s/%s?narHash=%s' % (
                    locked['owner'], locked['repo'], locked['rev'], locked['narHash'])
                metadata = publisher_source(as_user(config, config['builderUser'],
                    [config['nix'], *PUBLISHER_FETCH, reference],
                    policy_run, env=env, timeout=600))
                exact = metadata.get('locked', {})
                if any(exact.get(key) != locked.get(key) for key in ('owner', 'repo', 'rev', 'narHash')):
                    raise update.PolicyError('community version source differs from candidate lock')
                store_path(metadata['path'], 'source')
                payload = json.loads((Path(metadata['path']) / 'nix/upstream-linux-packages.json').read_text())
                version = payload.get('version') if isinstance(payload, dict) else None
                if not isinstance(version, str) or not update.VERSION.fullmatch(version):
                    raise update.PolicyError('community source has no stable version')
                return version

            def compare_versions(left, right):
                if not update.VERSION.fullmatch(left) or not update.VERSION.fullmatch(right):
                    raise update.PolicyError('invalid stable version comparison')
                a, b = [int(part) for part in left.split('.')], [int(part) for part in right.split('.')]
                width = max(len(a), len(b))
                a.extend([0] * (width - len(a)))
                b.extend([0] * (width - len(b)))
                return (a > b) - (a < b)

            # Match the runner's exact source choice: test deployments can advance
            # runtime beyond next boot. Legacy clients retain the staged baseline.
            update_base = request.get('updateBase', profile_source)
            if update_base not in {baseline, profile_source}:
                raise DeploymentFailure('baseline', 'update-base-not-installed')
            previous_dependencies = review.baseline_files(Path(update_base))
            previous_modes = review.source_modes(Path(update_base), previous_dependencies)
            print(json.dumps(dict(event='update-base', source=update_base, runtime=baseline, profileSource=profile_source)), flush=True)
            policy_check(update, 'source-policy', update.validate_source, previous_dependencies, previous_modes, request['files'], request['modes'],
                                   config['system'], compare_versions, evaluate_package, desktop_package_version,
                                   verify_current_source)
        update_security = None
        update_predecessor = None
        update_installed_base = None
        if (routine_update and config.get('modelReviewEnabled', True)
                and config.get('securityReviewState')):
            candidate_security = load_security(config)
            if candidate_security.identity_version(config) == 2:
                update_security = candidate_security
                # Source validation authorizes distributor changes even after a
                # manual deployment. Installation alone cannot confer approval
                # on that deployment's outstanding custom changes.
                predecessor_closure = (profile if update_base == profile_source else
                                       str(Path('/run/current-system').resolve(strict=True)))
                update_installed_base = dict(source=update_base, closure=predecessor_closure)
                try:
                    update_security.approved_predecessor(config, update_installed_base, store_path)
                except update_security.ApprovalBaselineRequired:
                    pass  # Preserve the existing review baseline; publish no approval.
                else:
                    update_predecessor = update_installed_base
        state['stage'] = 'build'
        print(json.dumps(dict(event='building', uid=uid, pid=pid, source=source_store)), flush=True)
        if request['action'] == 'update':
            progress('Phoenix update: Building updated system\n')

        # Nix calls git for inputs of type git. The result is compared with the lock.
        build_env = dict(env, PATH=config.get('activationEnvironment', {}).get('PATH', env['PATH']))

        def run_nix(arguments, **kwargs):
            return as_user(config, config['builderUser'], [config['nix'], *arguments],
                           review.run_build, env=build_env, timeout=3600, **kwargs)

        # The evaluation gets a store of its own, because everyone can add content to the
        # shared one. The routine update has already asked its publishers.
        evaluation = Path(memory) / 'evaluation'
        store_url = 'local?root=' + str(evaluation) + '&require-sigs=false'
        if not routine_update:
            Path(memory).chmod(0o755)
            evaluation.mkdir(mode=0o700)
            os.chown(evaluation, account.pw_uid, account.pw_gid)
        try:
            if not routine_update:
                verify_lock(request['files'], source_store, store_url, review, run_nix)
                if not verified:
                    fetch_inputs(source_store, store_url, review, run_nix)
            closure = run_nix(['build', '--no-link', '--print-out-paths',
                               *([] if routine_update else ['--eval-store', store_url]),
                               *review.LOCKED, '--option', 'accept-flake-config', 'false',
                               'path:' + source_store + '#nixosConfigurations.' + request['target'] + '.config.system.build.toplevel'],
                              progress=progress).decode().strip()
        except review.BuildError as error:
            shutil.rmtree(fetch_cache(config), ignore_errors=True)  # In case it is damaged.
            failure = DeploymentFailure('build', error.code)
            if request['action'] == 'update':
                failure.diagnostics = error.diagnostics
            raise failure from None
        state['stage'] = 'closure-binding'
        store_path(closure, 'closure')
        activation_executable(closure)
        review.run([config['nixStore'], '--add-root', str(temporary / 'closure-root'),
                    '--indirect', '--realise', closure])
        if str((Path(closure) / 'etc/phoenix-agent/activated-source').resolve(strict=True)) != source_store:
            raise ValueError('closure does not record exact reviewed source')
        verify_tools = None
        if review_required and config.get('toolchainProjection') and config.get('securityReviewState'):
            def verify_tools(successor):
                def run_builder(arguments):
                    return as_user(config, config['builderUser'], [config['nix'], *arguments],
                                   review.run, env=env, timeout=120)
                return verify_reviewed_tools(config, request['files'], baseline, old, successor, run_builder)
        binding = {key: request[key] for key in ('commit', 'target', 'action', 'reason')}
        if config.get('reservations') and request['action'] != 'update':
            binding.update(reservation=request['reservation'], reservationUid=uid)
        binding.update(source=source_store, base=baseline, profile=profile,
                       profileSource=profile_source, closure=closure, nonce=secrets.token_hex(32))
        security = load_security(config) if review_required and config.get('securityReviewState') else None
        branch = request.get('branch', 'detached-' + request['commit'])

        def with_pending(failure, summary, **metadata):
            """Retain the exact rejected candidate, so that only the operator can vouch for it."""
            if security:
                failure.pending_nonce = security.pending(
                    config, {key: value for key, value in binding.items() if key != 'reservation'}, uid,
                    branch, failure.code, summary, review.run)
                failure.pending_metadata = dict(pending_metadata(binding), **metadata)
            return failure

        def with_vouchable(failure, summary, **metadata):
            if request['action'] in {'test', 'switch', 'boot'}:
                try:
                    return with_pending(failure, summary, **metadata)
                except (ValueError, OSError, KeyError):
                    failure.pending_nonce = None  # The failure itself stays authoritative.
            return failure

        if security:
            state['stage'] = 'sources'
            try:
                verify_sources(config, security, request, source_store, closure, evaluation, store_url, review, run_nix)
            except DeploymentFailure as failure:
                raise with_vouchable(failure, failure.summary, pendingKind='sources') from None
            state['stage'] = 'closure-binding'
        try:
            toolchain_predecessor = require_policy_continuity(
                config, closure, validated_update=update_security is not None, verify_tools=verify_tools)
        except DeploymentFailure as failure:
            if failure.code in TRANSITION_CODES:
                raise with_vouchable(failure, getattr(failure, 'summary', '') or 'Security authority transition required.',
                                     pendingKind='transition')
            raise
        if toolchain_predecessor is not None:
            binding['toolchainPredecessor'] = toolchain_predecessor
        if update_predecessor is not None:
            binding['updatePredecessor'] = update_predecessor
        elif update_installed_base is not None:
            binding['updateInstalledBase'] = update_installed_base
        checkpoint, context_base, context_old = False, baseline, old
        if security:
            try:
                checkpoint, context_base, context_old = security.choose_checkpoint(
                    config, request['target'], source_store, closure, branch, baseline, request['files'], review, store_path)
            except security.ApprovalBaselineRequired:
                raise DeploymentFailure('baseline', 'approved-checkpoint-required') from None
        if review_required and not checkpoint:
            if reviewed_update:
                progress('Phoenix update: Reviewing committed configuration and update candidate\n')
            binding['reviewBase'] = context_base
            work = temporary / 'review'
            work.mkdir(mode=0o700)
            reviewer = pwd.getpwnam(config['reviewerUser'])
            os.chown(work, reviewer.pw_uid, reviewer.pw_gid)
            review_binding = {key: value for key, value in binding.items() if key not in {'reservation', 'reservationUid', 'toolchainPredecessor'}}
            payload = {'binding': review_binding, 'files': request['files'], 'baseline': context_old,
                       'diff': review.source_diff(context_old, request['files'],
                                review.source_modes(Path(context_base), context_old), request['modes'])}
            state['stage'] = 'review'
            print(json.dumps(dict(event='reviewing', uid=uid, pid=pid, source=source_store, closure=closure,
                                  diffBytes=len(payload['diff'].encode()), controllerInvocationLimit=2,
                                  contextByteLimit=64 * 1024)), flush=True)
            try:
                output = as_user(config, config['reviewerUser'], [config['python'], '-I', config['controller'],
                                 config['configPath'], 'worker', str(work)], review.run,
                                 data=json.dumps(payload).encode(), timeout=1400,
                                 env={'HOME': config['reviewHome'], 'PATH': '/nonexistent'})
                state['stage'] = 'verdict'
                result = json.loads(output)
                if not isinstance(result, dict) or result.get('status') not in {'verdict', 'error'}:
                    raise DeploymentFailure('verdict', 'worker-envelope-invalid')
                if result['status'] == 'error':
                    code = result.get('code')
                    if code not in review.REVIEW_CODES:
                        code = 'worker-envelope-invalid'
                    raise DeploymentFailure('review', code)
                if set(result) != {'status', 'verdict'}:
                    raise DeploymentFailure('verdict', 'worker-envelope-invalid')
                review.validate_verdict(result.get('verdict'), review_binding)
            except review.ReviewDenied as error:
                raise with_pending(DeploymentDenied(error.verdict['summary']), error.verdict['summary'][:1000]) from None
            except review.ReviewVerdictError as error:
                raise with_pending(DeploymentFailure('verdict', error.code),
                                   'Security review did not complete (' + error.code + ').') from None
            except DeploymentFailure as error:
                raise with_pending(error, 'Security review did not complete (' + error.code + ').')
            except Exception:
                raise with_pending(DeploymentFailure('review', 'reviewer-invocation-failed'),
                                   'Security review could not complete.') from None
        if security:
            # A checkpoint represents approved source; activated baseline is separate.
            def recheck_approval():
                recheck_bound(config, binding)
                if toolchain_predecessor is not None:
                    security.approved_predecessor(config, toolchain_predecessor, store_path)
            security.approve(config, binding, branch, review.run, before_publish=recheck_approval)
            if not checkpoint:
                keep_fetches(config, build_home, temporary / 'fetches', request['files']['flake.lock'])
        if update_predecessor is not None:
            update_security.approve_update(config, binding, update_predecessor, branch, review.run, store_path,
                                          before_publish=lambda: recheck_bound(config, binding))
        elif update_installed_base is not None:
            update_security.record_update_tools(config, binding, update_installed_base, review.run, store_path,
                                               before_publish=lambda: recheck_bound(config, binding))
        return activate_bound(config, binding, temporary, review, state, uid, pid)


def recheck_bound(config, binding):
    if str(Path(config['baseline']).resolve(strict=True)) != binding['base']:
        raise ValueError('activated baseline changed during review')
    if str(Path('/nix/var/nix/profiles/system').resolve(strict=True)) != binding['profile']:
        raise ValueError('boot profile changed during review')
    if str((Path(binding['profile']) / 'etc/phoenix-agent/activated-source').resolve(strict=True)) != binding['profileSource']:
        raise ValueError('approved profile source changed during review')
    if 'toolchainPredecessor' in binding:
        predecessor = binding['toolchainPredecessor']
        runtime = str(Path('/run/current-system').resolve(strict=True))
        if predecessor != dict(source=binding['base'], closure=runtime):
            raise ValueError('toolchain-predecessor-no-longer-installed')
    for field in ('updateInstalledBase', 'updatePredecessor'):
        if field not in binding:
            continue
        predecessor = binding[field]
        installed = {(binding['profileSource'], binding['profile']),
                     (binding['base'], str(Path('/run/current-system').resolve(strict=True)))}
        if (predecessor['source'], predecessor['closure']) not in installed:
            raise ValueError('update-predecessor-no-longer-installed')
    if 'updatePredecessor' in binding:
        load_security(config).approved_predecessor(config, binding['updatePredecessor'], store_path)


def guarded_child(argv, *, timeout, guard_fd, **kwargs):
    with subprocess.Popen(argv, pass_fds=(guard_fd,), start_new_session=True,
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, **kwargs) as child:
        try:
            status = child.wait(timeout=timeout)
            if status:
                raise subprocess.CalledProcessError(status, argv)
        except BaseException:
            try:
                os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            child.wait()
            raise


def disruption_security_recheck(config, binding):
    if not config.get('modelReviewEnabled', True):
        return
    security = load_security(config)
    current = security.policy_digest(config)
    if binding.get('disruptionSecurityPolicy') != current:
        raise DeploymentFailure('disruption', 'security-policy-changed')
    if security.identity_version(config) == 2 and binding.get('disruptionSecurityToolchain') != security.toolchain_digest(config):
        raise DeploymentFailure('disruption', 'security-toolchain-changed')
    for _, record in security.records(config, 'approved'):
        if record.get('policy') == current and all(record.get(key) == binding[key] for key in ('source', 'closure', 'target')):
            security.validate_transition(config, record, store_path)
    approved = any(record.get('policy') == current and all(record.get(key) == binding[key] for key in ('source', 'closure', 'target'))
                   for _, record in security.records(config, 'approved'))
    outstanding = any(record.get('policy') == current and all(record.get(key) == binding[key] for key in ('source', 'closure', 'target'))
                      for _, record in security.records(config, 'pending'))
    if not approved or outstanding:
        raise DeploymentFailure('disruption', 'security-approval-required')


def load_disruption(config):
    spec = importlib.util.spec_from_file_location('phoenix_disruption', config['disruptionScript'])
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def disruption_check(config, binding, review=None, uid=None, pending=False):
    if not config.get('disruptionGuard', {}).get('enable') or binding['action'] not in {'test', 'switch'}:
        return
    module = load_disruption(config)
    runtime = str(Path('/run/current-system').resolve(strict=True))
    proof = module.probe(config, runtime, binding['closure'])
    approved = binding.get('disruptionApproval')
    if approved is not None:
        disruption_security_recheck(config, binding)
        if approved != proof['digest']:
            raise DeploymentFailure('disruption', 'approval-state-changed')
        return
    if proof['findings']:
        error = DeploymentFailure('disruption', 'inspection-required')
        if pending:
            record = dict(binding, disruptionProof=proof, disruptionUid=uid)
            if config.get('modelReviewEnabled', True):
                security = load_security(config)
                record['disruptionSecurityPolicy'] = security.policy_digest(config)
                if security.identity_version(config) == 2:
                    record['disruptionSecurityToolchain'] = security.toolchain_digest(config)
            record.pop('reservation', None)
            state = module.state_directory(config)
            if len(list(state.glob('*.json'))) >= 32:
                raise DeploymentFailure('disruption', 'pending-capacity')
            module.write_record(state / (binding['nonce'] + '.json'), record)
            for name in ('source', 'closure'):
                review.run([config['nixStore'], '--add-root', str(state / (binding['nonce'] + '.' + name)),
                            '--indirect', '--realise', binding[name]])
            display = dict(pending_metadata(binding), pendingClosureFingerprint=Path(binding['closure']).name,
                           findings=proof['findings'], proofLimit='unit-artifacts-only')
            module.write_record(Path(config['disruptionInfo']) / (binding['nonce'] + '.disruption.json'), display, public=True)
            error.pending_nonce = binding['nonce']
            error.pending_metadata = dict(display, pendingKind='disruption')
        raise error


def disruption_override(config, nonce, uid, pid, reservation=None):
    if os.geteuid() != 0 or uid != operator_uid(config) or not config.get('disruptionGuard', {}).get('enable'):
        raise ValueError('disruption override requires authenticated installed operator helper')
    if not re.fullmatch('[a-f0-9]{64}', nonce or ''):
        raise ValueError('invalid disruption nonce')
    with (Path(config['work']).parent / 'deployment.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        module, review = load_disruption(config), load_review(config)
        state = module.state_directory(config)
        binding = module.read_record(state / (nonce + '.json'))
        if binding.get('nonce') != nonce or binding.get('target') != config['target'] or binding.get('action') not in {'test', 'switch'}:
            raise DeploymentFailure('disruption', 'pending-binding-invalid')
        if binding.get('disruptionUid') not in {config['clientUid'], operator_uid(config)}:
            raise DeploymentFailure('disruption', 'pending-caller-invalid')
        recheck_bound(config, binding)
        for key, kind in [('source', 'source'), ('closure', 'closure')]:
            store_path(binding[key], kind)
        if str((Path(binding['closure']) / 'etc/phoenix-agent/activated-source').resolve(strict=True)) != binding['source']:
            raise DeploymentFailure('disruption', 'source-mismatch')
        disruption_security_recheck(config, binding)
        current = module.probe(config, str(Path('/run/current-system').resolve(strict=True)), binding['closure'])
        if current != binding['disruptionProof']:
            raise DeploymentFailure('disruption', 'pending-state-changed')
        if config.get('reservations'):
            reservation_identity(config, reservation, uid, 'deployment.override')
            binding.update(reservation=reservation, reservationUid=uid)
        elif reservation is not None:
            raise ValueError('unused reservation')
        binding['disruptionApproval'] = current['digest']
        # Consume before dispatch: failed activation never leaves reusable authority.
        (state / (nonce + '.json')).unlink()
        (Path(config['disruptionInfo']) / (nonce + '.disruption.json')).unlink(missing_ok=True)
        try:
            with tempfile.TemporaryDirectory(prefix='disruption-', dir=config['work']) as directory:
                return dict(activate_bound(config, binding, Path(directory), review, {}, uid, pid), disruptionOverride=True)
        finally:
            for name in ('source', 'closure'):
                (state / (nonce + '.' + name)).unlink(missing_ok=True)


def activate_bound(config, binding, temporary, review, state, uid, pid):
    baseline, profile, profile_source, source_store, closure = (binding[key] for key in
        ('base', 'profile', 'profileSource', 'source', 'closure'))
    state['stage'] = 'baseline-recheck'
    if binding['action'] == 'update':
        config.get('_updateProgress', lambda _text: None)('Phoenix update: Rechecking baseline and staging next boot\n')
    recheck_bound(config, binding)
    disruption_check(config, binding, review, uid, pending=True)
    print(json.dumps(dict(event='approved', uid=uid, pid=pid, source=source_store,
                          closure=closure, action=binding['action'], target=binding['target'])), flush=True)
    # Upstream transient service owns activation even if the new system
    # explicitly changes/removes this controller. No shell or caller unit name.
    state['stage'] = 'activation'
    # A temporary-tested prior runtime may have no profile generation. Keep
    # it alive after candidate activation moves the current-system GC root.
    previous_runtime = str(Path('/run/current-system').resolve(strict=True))
    store_path(previous_runtime, 'closure')
    review.run([config['nixStore'], '--add-root', str(temporary / 'rollback-runtime-root'),
                '--indirect', '--realise', previous_runtime])
    if config.get('reservations') or config.get('disruptionGuard', {}).get('enable'):
        # This spool survives controller death; only the actual service removes it.
        spool = Path(config['activationSpool'])
        if len(list(spool.glob('*.json'))) >= 64:
            raise DeploymentFailure('activation', 'spool-recovery-required')
        manager = reservation_manager(config) if config.get('reservations') else None
        routine = binding['action'] == 'update' and manager is not None
        if routine:
            ticket = manager.engine.acquire(0, 'routine-update', 'deployment.update', manager.engine.baseline())
            value = {key: ticket[key] for key in ('generation', 'capability')}
            if ticket['state'] != 'owned':
                manager.engine.cancel(0, **value)
                raise DeploymentFailure('reservation', 'routine-resource-busy')
            binding = dict(binding, reservation=value, reservationUid=0, routineReservation=True)
        if manager is not None:
            reservation_identity(config, binding['reservation'], binding['reservationUid'],
                                 'deployment.' + binding['action'])
        envelope = spool / (binding['nonce'] + '.json')
        fd = os.open(envelope, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, 'w') as stream:
            json.dump(binding, stream)
            stream.flush()
            os.fsync(stream.fileno())
        # GC roots belong to the durable envelope, not the dying request context.
        for name, target in [('source', source_store), ('closure', closure), ('runtime', previous_runtime)]:
            review.run([config['nixStore'], '--add-root', str(spool / (binding['nonce'] + '.' + name)),
                        '--indirect', '--realise', target])
        review.run([config['systemdRun'], '--quiet', '--wait', '--collect',
                    '--service-type=exec', '--property=RuntimeMaxSec=2100', '--property=TimeoutStopSec=15s',
                    '--unit=phoenix-deploy-activation-' + binding['nonce'],
                    config['python'], '-I', config['controller'], config['configPath'],
                    'activate-reserved', binding['nonce']], timeout=2200)
    else:
        review.run([config['systemdRun'], '--quiet', '--wait', '--collect',
                    '--service-type=exec', '--property=RuntimeMaxSec=2100', '--property=TimeoutStopSec=15s',
                    '--unit=phoenix-deploy-activation-' + binding['nonce'],
                    config['python'], '-I', config['controller'], config['configPath'],
                    'activate', closure, binding['action'], '--expected-base', baseline,
                    '--expected-source', source_store, '--expected-profile', profile,
                    *(['--vouch', binding['operatorVouch']] if binding.get('operatorVouch') else [])], timeout=2200)

    return dict(ok=True, source=source_store, closure=closure, action=binding['action'])


def activate_reserved(config, nonce):
    if os.geteuid() != 0 or not re.fullmatch('[a-f0-9]{64}', nonce or ''):
        raise ValueError('reserved activation requires fixed root entry point')
    spool = Path(config['activationSpool'])
    info = spool.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != 0 or info.st_mode & 0o077:
        raise ValueError('unsafe activation spool')
    path = spool / (nonce + '.json')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    with os.fdopen(fd) as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_uid != 0 or stat.S_IMODE(info.st_mode) != 0o600 or info.st_nlink != 1 or info.st_size > 16384:
            raise ValueError('unsafe activation envelope')
        binding = json.load(stream)
    if binding['nonce'] != nonce or binding['target'] != config['target'] or binding['action'] not in {'test', 'switch', 'boot', 'update'}:
        raise ValueError('invalid activation envelope')
    manager = reservation_manager(config) if config.get('reservations') else None
    value = binding.get('reservation')
    operation_context = manager.engine.operation(binding['reservationUid'], command='deployment.' + binding['action'], **value) if manager else contextlib.nullcontext()
    try:
        with activation_guard(config) as guard_fd, operation_context as operation:
            recheck_bound(config, binding)
            store_path(binding['closure'], 'closure')
            store_path(binding['source'], 'source')
            activation_executable(binding['closure'])
            if str((Path(binding['closure']) / 'etc/phoenix-agent/activated-source').resolve(strict=True)) != binding['source']:
                raise DeploymentFailure('activation', 'source-mismatch')
            require_policy_continuity(config, binding['closure'], vouch=binding.get('operatorVouch'))
            disruption_check(config, binding)
            # Foreground children inherit the gate; systemd owns this helper's lifetime.
            def run(argv, *, timeout, **kwargs):
                if operation:
                    operation.run_child(argv, timeout=timeout, guard_fds=(guard_fd,), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, **kwargs)
                else:
                    guarded_child(argv, timeout=timeout, guard_fd=guard_fd, **kwargs)
                return b''
            activate(config, binding['closure'], binding['action'], run)
            try:
                if operation:
                    operation.advance_baseline()
            except (manager.module.Rejected if manager else ValueError):
                print(json.dumps({'event': 'activated-reservation-ended', 'generation': value['generation']}), flush=True)
    finally:
        if binding.get('routineReservation'):
            try:
                manager.engine.release(0, **value)
            except (manager.module.Rejected if manager else ValueError):
                pass
        path.unlink(missing_ok=True)
        for name in ('source', 'closure', 'runtime'):
            (spool / (nonce + '.' + name)).unlink(missing_ok=True)


def worker(config, directory):
    review = load_review(config)
    payload = json.load(sys.stdin)
    temporary = Path(directory)
    try:
        verdict = review.review(config, payload['binding'], payload['files'], payload['diff'], temporary,
                                payload.get('baseline', {}))
        result = dict(status='verdict', verdict=verdict)
    except review.ReviewDenied as error:
        result = dict(status='verdict', verdict=error.verdict)
    except review.ReviewVerdictError as error:
        result = dict(status='error', code=error.code)
    except Exception:
        result = dict(status='error', code='reviewer-invocation-failed')
    print(json.dumps(result))


def override(config, nonce, uid, pid, reservation=None):
    if os.geteuid() != 0 or not config.get('modelReviewEnabled', True) or uid != operator_uid(config):
        raise ValueError('security override requires authenticated root and enabled review')
    with (Path(config['work']).parent / 'deployment.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        security, review = load_security(config), load_review(config)
        binding = security.load_pending(config, nonce, config['clientUid'], store_path)
        if config.get('reservations'):
            reservation_identity(config, reservation, uid, 'deployment.override')
            binding = dict(binding, reservation=reservation, reservationUid=uid)
        elif reservation is not None:
            raise ValueError('unused reservation is not accepted')
        activation_executable(binding['closure'])
        if str((Path(binding['closure']) / 'etc/phoenix-agent/activated-source').resolve(strict=True)) != binding['source']:
            raise DeploymentFailure('override', 'source-mismatch')
        recheck_bound(config, binding)
        require_policy_continuity(config, binding['closure'])
        # Authentication approves this exact frozen source/closure independently
        # of activation success. Preserve that approval if activation later fails.
        security.approve(config, binding, binding['branch'], review.run)
        security.consume_pending(config, nonce)
        with tempfile.TemporaryDirectory(prefix='override-', dir=config['work']) as directory:
            result = activate_bound(config, binding, Path(directory), review, {}, uid, pid)
            return dict(result, securityOverride=True)


def trust_active(config, uid, pid):
    """Fresh native authentication trusts only the actual immutable runtime state."""
    if os.geteuid() != 0 or not config.get('modelReviewEnabled', False) or uid != operator_uid(config):
        raise DeploymentFailure('baseline', 'baseline-authentication-required')
    installed = authorization.policy(config)
    if not installed['securityReviewEnabled'] or installed['operatorUid'] != uid or installed['target'] != config['target']:
        raise DeploymentFailure('baseline', 'baseline-policy-mismatch')
    named = authorization.named('security-review.trust-active', {}, 'review-baseline',
                                'Explicitly trust the current active code for security review testing')
    identifier = secrets.token_hex(16)
    authorization.audit('requested', identifier, uid, pid, named, 'human')
    try:
        with (Path(config['work']).parent / 'deployment.lock').open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            with activation_guard(config):
                security, review = load_security(config), load_review(config)
                closure = str(Path('/run/current-system').resolve(strict=True))
                source = str((Path(closure) / 'etc/phoenix-agent/activated-source').resolve(strict=True))
                baseline = str(Path(config['baseline']).resolve(strict=True))
                profile = str(Path('/nix/var/nix/profiles/system').resolve(strict=True))
                profile_source = str((Path(profile) / 'etc/phoenix-agent/activated-source').resolve(strict=True))
                for value, kind in ((closure, 'closure'), (source, 'source'), (baseline, 'source'), (profile, 'closure'), (profile_source, 'source')):
                    store_path(value, kind)
                activation_executable(closure)
                if baseline != source:
                    raise DeploymentFailure('baseline', 'baseline-runtime-mismatch')
                policy = security.policy_digest(config)
                provenance = active_provenance(closure, source, config['target'])
                def recheck():
                    current = (str(Path('/run/current-system').resolve(strict=True)),
                               str((Path(closure) / 'etc/phoenix-agent/activated-source').resolve(strict=True)),
                               str(Path(config['baseline']).resolve(strict=True)),
                               str(Path('/nix/var/nix/profiles/system').resolve(strict=True)))
                    if current != (closure, source, baseline, profile) or security.policy_digest(config) != policy or active_provenance(closure, source, config['target']) != provenance:
                        raise DeploymentFailure('baseline', 'baseline-state-changed')
                recheck()
                security.approve(config, dict(source=source, closure=closure, target=config['target']),
                                 'trusted-active-runtime', review.run, before_publish=recheck)
        authorization.audit('completed', identifier, uid, pid, named, 'human')
        return dict(ok=True, trustedActive=True, source=source, closure=closure, target=config['target'])
    except DeploymentFailure:
        authorization.audit('failed', identifier, uid, pid, named, 'human', category='baseline-verification-failed')
        raise
    except Exception:
        authorization.audit('failed', identifier, uid, pid, named, 'human', category='baseline-verification-failed')
        raise DeploymentFailure('baseline', 'baseline-verification-failed') from None


TRANSITION_CODES = frozenset({'policy-transition-required', 'toolchain-transition-required'})
VOUCH_ACTION = 'org.phoenix.security-review.vouch'
# Long enough to read the dialog; the deployment lock is held meanwhile.
VOUCH_TIMEOUT = 240
VOUCH_REQUEST_FIELDS = {'nonce', 'task', 'reason', 'reservation'}


def system_tool(config, name):
    # loginctl/busctl ship in the same immutable systemd package as systemctl.
    return str(Path(config['systemctl']).with_name(name))


def operator_session(config):
    """Return the operator's local, active, unlocked graphical logind session."""
    uid = operator_uid(config)
    def show(*argv):
        output = subprocess.run([system_tool(config, 'loginctl'), *argv], capture_output=True, timeout=10,
                                check=True, env={'PATH': '/nonexistent'}).stdout.decode()
        return dict(line.split('=', 1) for line in output.splitlines() if '=' in line)
    try:
        session = show('show-user', str(uid), '--property=Display').get('Display', '')
        if not re.fullmatch(r'[A-Za-z0-9]{1,32}', session):
            raise ValueError('no display session')
        props = show('show-session', session, '--property=User', '--property=Active', '--property=Remote',
                     '--property=LockedHint', '--property=Type', '--property=Class')
    except (ValueError, OSError, subprocess.SubprocessError):
        raise DeploymentFailure('override', 'operator-session-unavailable') from None
    if (props.get('User') != str(uid) or props.get('Active') != 'yes' or props.get('Remote') != 'no'
            or props.get('Class') != 'user' or props.get('Type') not in {'wayland', 'x11'}):
        raise DeploymentFailure('override', 'operator-session-unavailable')
    if props.get('LockedHint') != 'no':
        raise DeploymentFailure('override', 'operator-session-locked')
    return session


def operator_subject(config):
    """Pin the operator's systemd user manager as the polkit unix-process subject.

    polkitd 128's JavaScript rules backend asserts on unix-session subjects
    (push_subject: g_assert_not_reached), crashing polkitd. A process subject
    owned by the operator and outside any session resolves, through polkit's
    owner-display-session fallback, to the same graphical session checked by
    operator_session. The manager is not agent-controlled; pid, start time
    and owner bind it against PID reuse.
    """
    uid = operator_uid(config)
    try:
        pid = subprocess.run([config['systemctl'], 'show', 'user@%d.service' % uid, '--property=MainPID', '--value'],
                             capture_output=True, timeout=10, check=True,
                             env={'PATH': '/nonexistent'}).stdout.decode().strip()
        if not re.fullmatch(r'[1-9][0-9]{0,9}', pid):
            raise ValueError('no user manager')
        stat_text = Path('/proc', pid, 'stat').read_text()
        start = stat_text.rsplit(')', 1)[1].split()[19]
        owner = os.stat(Path('/proc', pid)).st_uid
    except (ValueError, OSError, IndexError, subprocess.SubprocessError):
        raise DeploymentFailure('override', 'operator-session-unavailable') from None
    if owner != uid or not re.fullmatch(r'[0-9]{1,20}', start):
        raise DeploymentFailure('override', 'operator-session-unavailable')
    return pid, start, uid


def polkit_authorize(config, subject, details, nonce):
    """Ask polkitd, as root, to authenticate the operator in their own session.

    The caller never executes pkexec: the agent may run with no_new_privs and
    supplies only the protected nonce. auth_admin (never _keep) makes every
    vouch a fresh authentication; dismissal, failure and timeout all deny.
    """
    busctl = system_tool(config, 'busctl')
    authority = ['org.freedesktop.PolicyKit1', '/org/freedesktop/PolicyKit1/Authority',
                 'org.freedesktop.PolicyKit1.Authority']
    cancel = 'phoenix-vouch-' + nonce[:32]
    flat = [item for pair in details for item in pair]
    argv = [busctl, '--system', '--json=short', '--timeout=' + str(VOUCH_TIMEOUT), 'call', *authority,
            'CheckAuthorization', '(sa{sv})sa{ss}us', 'unix-process', '3', 'pid', 'u', subject[0],
            'start-time', 't', subject[1], 'uid', 'i', str(subject[2]),
            VOUCH_ACTION, str(len(details)), *flat, '1', cancel]
    try:
        completed = subprocess.run(argv, capture_output=True, timeout=VOUCH_TIMEOUT + 15, check=False,
                                   env={'PATH': '/nonexistent'})
    except (OSError, subprocess.SubprocessError):
        completed = None
    if completed is None or completed.returncode != 0:
        # Close any dialog still waiting; it must not approve after we stopped listening.
        try:
            subprocess.run([busctl, '--system', 'call', *authority, 'CancelCheckAuthorization', 's', cancel],
                           capture_output=True, timeout=10, check=False, env={'PATH': '/nonexistent'})
        except (OSError, subprocess.SubprocessError):
            pass
        raise DeploymentFailure('override', 'operator-approval-unavailable')
    try:
        value = json.loads(completed.stdout)['data'][0]
        authorized = value[0]
    except (ValueError, KeyError, IndexError, TypeError):
        raise DeploymentFailure('override', 'operator-approval-unavailable') from None
    return authorized is True


def changed_paths(review, base, source, limit=6):
    """Bounded display of paths whose content or mode differ from the approved base."""
    before, after = review.baseline_files(Path(base)), review.baseline_files(Path(source))
    before_modes, after_modes = review.source_modes(Path(base), before), review.source_modes(Path(source), after)
    names = sorted(name for name in set(before) | set(after)
                   if before.get(name) != after.get(name) or before_modes.get(name) != after_modes.get(name))
    shown = [name if re.fullmatch(r'[A-Za-z0-9._/@+-]{1,120}', name) else '(unprintable path)'
             for name in names[:limit]]
    text = ', '.join(shown) or 'no file changes'
    return text + (' (+%d more)' % (len(names) - limit) if len(names) > limit else '')


def vouch_details(config, binding, code, task, installed_policy, successor_policy, files):
    """Fixed-format dialog fields; only validated identifiers, never caller prose."""
    closure_name = Path(binding['closure']).name
    return [
        ('files', files),
        ('code', code),
        ('action', binding['action']),
        ('target', binding['target']),
        ('source', Path(binding['source']).name.split('-', 1)[0]),
        ('closure', closure_name.split('-', 1)[0][:12] + '-' + closure_name.split('-', 1)[-1][:60]),
        ('policy', 'unchanged' if installed_policy == successor_policy else
                   'CHANGES ' + installed_policy[:12] + ' -> ' + successor_policy[:12]),
        ('task', task),
    ]


def security_vouch(config, request, uid, pid):
    """One graphical operator authentication activates and vouches for a denied candidate.

    Agents reach this only through the socket with a protected pending nonce.
    The root controller validates the exact pending source/closure/policy, asks
    polkitd to authenticate the operator in their active local session, rechecks
    every binding, publishes an operator-vouched checkpoint and activates it.
    """
    installed = authorization.policy(config)
    if (os.geteuid() != 0 or not config.get('modelReviewEnabled', False) or not config.get('securityReviewState')
            or not installed['securityReviewEnabled']):
        raise DeploymentFailure('override', 'vouch-unavailable')
    if uid not in {installed['clientUid'], installed['operatorUid']}:
        raise ValueError('caller may not request a vouch')
    if (not isinstance(request, dict) or not {'nonce', 'task', 'reason'} <= set(request) <= VOUCH_REQUEST_FIELDS
            or not isinstance(request['nonce'], str) or not re.fullmatch('[a-f0-9]{64}', request['nonce'])):
        raise ValueError('invalid vouch request')
    reason = authorization.text(request['reason'], 300, 'nonsecret reason')
    task = authorization.text(request['task'], 100, 'task')
    if not re.fullmatch(r'[A-Za-z0-9._:/+-]{1,64}', task):
        raise ValueError('invalid task')
    nonce = request['nonce']
    named = authorization.named('security-review.vouch', {'target': config['target']}, task, reason)
    identifier = secrets.token_hex(16)
    authorization.audit('requested', identifier, uid, pid, named, 'human')
    try:
        with (Path(config['work']).parent / 'deployment.lock').open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            security, review = load_security(config), load_review(config)
            try:
                binding = security.load_pending(config, nonce, config['clientUid'], store_path)
            except (ValueError, OSError, KeyError):
                raise DeploymentFailure('override', 'pending-binding-invalid') from None
            if config.get('reservations'):
                reservation_identity(config, request.get('reservation'), uid, 'deployment.override')
                binding = dict(binding, reservation=request['reservation'], reservationUid=uid)
            elif 'reservation' in request:
                raise ValueError('unused reservation is not accepted')
            code = binding.get('code') if isinstance(binding.get('code'), str) else 'unknown'
            installed_policy = security.policy_digest(config)
            def successor_identity():
                successor = successor_config(config, binding['closure']) if security.identity_version(config) == 2 else config
                return security.policy_digest(successor), security.toolchain_digest(successor) if security.identity_version(config) == 2 else None
            def recheck():
                activation_executable(binding['closure'])
                if str((Path(binding['closure']) / 'etc/phoenix-agent/activated-source').resolve(strict=True)) != binding['source']:
                    raise DeploymentFailure('override', 'source-mismatch')
                recheck_bound(config, binding)
                if security.policy_digest(config) != installed_policy:
                    raise DeploymentFailure('override', 'pending-state-changed')
            recheck()
            expected = successor_identity()
            details = vouch_details(config, binding, code if re.fullmatch(r'[a-z0-9-]{1,64}', code) else 'unknown',
                                    task, installed_policy, expected[0],
                                    changed_paths(review, binding.get('reviewBase', binding['base']), binding['source']))
            session = operator_session(config)
            print(json.dumps(dict(event='vouch-requested', uid=uid, pid=pid, source=binding['source'],
                                  closure=binding['closure'], code=code, session=session)), flush=True)
            approved = polkit_authorize(config, operator_subject(config), details, nonce)
            if not approved:
                # One prompt per frozen candidate: a dismissal cannot be replayed into another popup.
                security.consume_pending(config, nonce)
                raise DeploymentFailure('override', 'operator-declined')
            def recheck_publish():
                recheck()
                if successor_identity() != expected:
                    raise DeploymentFailure('override', 'pending-state-changed')
            vouch = security.vouch(config, binding, review.run, uid=installed['operatorUid'], code=code,
                                   before_publish=recheck_publish)
            # Consume before dispatch: a failed activation leaves no reusable pending authority.
            security.consume_pending(config, nonce)
            binding = dict(binding, operatorVouch=vouch)
            with tempfile.TemporaryDirectory(prefix='vouch-', dir=config['work']) as directory:
                result = activate_bound(config, binding, Path(directory), review, {}, uid, pid)
        authorization.audit('completed', identifier, uid, pid, named, 'human')
        return dict(result, securityOverride=True, operatorVouched=True,
                    policyTransition=expected[0] != installed_policy)
    except DeploymentFailure as error:
        authorization.audit('failed', identifier, uid, pid, named, 'human', category=error.code)
        raise
    except Exception:
        authorization.audit('failed', identifier, uid, pid, named, 'human', category='vouch-failed')
        raise DeploymentFailure('override', 'vouch-failed') from None


def pending_metadata(binding):
    # A source NAR identity is sufficient for display; never source text/reason.
    return dict(pendingSourceFingerprint=Path(binding['source']).name.split('-', 1)[0],
                pendingAction=binding['action'], pendingTarget=binding['target'])


def command_module(config):
    spec = importlib.util.spec_from_file_location('phoenix_commands', config['commandLibrary'])
    module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
    return module


def command_process(config, request, uid, operator=False, critical=False, pid=None):
    module = command_module(config)
    identifier=secrets.token_hex(16); metadata=None; decision='denied'
    pid=os.getpid() if pid is None else pid
    def audit_command(event,value,category):
        nonlocal metadata,decision
        # Callback occurs only after the full exact request/entry/UID is validated.
        metadata=dict(operation='command.'+request['operation'],arguments={},task=request['task'],reason=request['reason'])
        decision=value
        authorization.audit('command-'+event,identifier,uid,pid,metadata,value,category=category)
    def review_command(entry, binding):
        review = load_review(config)
        with tempfile.TemporaryDirectory(prefix='command-', dir=config['work']) as directory:
            parent = Path(directory); parent.chmod(0o711)
            work = parent/'review'; work.mkdir(mode=0o700)
            reviewer = pwd.getpwnam(config['reviewerUser'])
            os.chown(work, reviewer.pw_uid, reviewer.pw_gid)
            definition = json.dumps({'definition':entry,'binding':binding,
                'limits':'Exact program bytes and argv; executable source/dependency closure not audited.'}, sort_keys=True)
            payload = {'binding':binding,'files':{'definition.json':definition},
                       'diff':'Installed exact-command definition follows: '+definition}
            output = as_user(config, config['reviewerUser'], [config['python'],'-I',config['controller'],
                config['configPath'],'command-worker',str(work)], review.run,
                data=json.dumps(payload).encode(), timeout=300,
                env={'HOME':config['reviewHome'],'PATH':'/nonexistent'})
            result = json.loads(output)
            if isinstance(result,dict) and set(result) == {'status','code'} and result['status']=='error':
                allowed = {'review-timeout','review-limit-exceeded','review-authentication-missing','review-authentication-failed',
                    'review-rate-limit-suspected','review-model-unavailable-suspected','review-transport-failed-suspected',
                    'review-cli-incompatible-suspected','review-output-limit','schema-invalid','binding-mismatch',
                    'context-compacted','review-context-oversized','context-request-invalid','context-request-oversized'}
                code = result['code']
                raise module.Rejected('command-'+code if code in allowed else 'command-review-error')
            if not isinstance(result,dict) or set(result) != {'status','verdict'} or result['status'] != 'verdict':
                raise module.Rejected('command-review-error')
            # Independent root validation; routing or worker status is not approval.
            module.validate_verdict(result['verdict'],binding)
            return result['verdict']
    try:
        result = module.process(config,request,uid,operator=operator,critical=critical,reviewer=review_command,audit=audit_command)
    except (module.Rejected,ValueError,OSError) as error:
        result = dict(ok=False,stage='command',code=error.code if isinstance(error,module.Rejected) else 'command-invalid-or-denied')
        if getattr(error,'summary',None): result['summary']=error.summary
    authorization.audit('command-result',identifier,uid,pid,metadata,decision,category=result['code'])
    return result


def review_explanation(config, selector, uid):
    """Read advisory pending text only; never approve, consume, build or activate."""
    if (uid not in {config['clientUid'], operator_uid(config)}
            or not config.get('modelReviewEnabled', False)
            or not config.get('securityReviewState')):
        raise ValueError('pending explanation unavailable')
    if not isinstance(selector, str) or (selector != 'latest' and not re.fullmatch('[a-f0-9]{64}', selector)):
        raise ValueError('invalid pending selector')
    with (Path(config['work']).parent / 'deployment.lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        security = load_security(config)
        candidates = [record for _, record in security.records(config, 'pending')
                      if record.get('uid') == config['clientUid']
                      and record.get('target') == config['target']
                      and record.get('action') in {'test', 'switch', 'boot'}
                      and isinstance(record.get('nonce'), str)
                      and re.fullmatch('[a-f0-9]{64}', record['nonce'])
                      and (selector == 'latest' or record['nonce'] == selector)]
        if not candidates:
            raise ValueError('pending explanation unavailable')
        record = max(candidates, key=lambda item: item.get('timestamp', 0))
        code = record.get('code')
        review = load_review(config)
        if not isinstance(code, str) or code not in review.FAILURE_CODES:
            code = 'invalid-or-denied'
        summary = record.get('summary')
        return dict(ok=True, reviewExplanation=dict(
            stage='review', code=code, summary=summary[:1000] if isinstance(summary, str) else '',
            pendingNonce=record['nonce'], pendingAction=record['action'], pendingTarget=record['target'],
            policyCurrent=record.get('policy') == security.policy_digest(config)))


def serve(config):
    if os.getuid() != 0:
        raise ValueError('controller requires installed root service')
    reload_requested = False
    def request_reload(_signal, _frame):
        nonlocal reload_requested
        reload_requested = True
    signal.signal(signal.SIGUSR1, request_reload)
    listener = socket.socket(fileno=3)  # systemd socket activation; no caller path.
    listener.settimeout(1)
    while not reload_requested:
        try:
            connection, _ = listener.accept()
        except socket.timeout:
            continue
        # Reload only after this request's activation and response complete.
        # Restart=always then loads the installed unit's immutable ExecStart.
        uid = pid = -1
        try:
            pid, uid, _ = struct.unpack('3i', connection.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
            if uid not in {config['clientUid'], operator_uid(config), authorization.policy(config)['updaterUid']}:
                raise ValueError('caller UID denied')
            connection.settimeout(10)
            data = bytearray()
            while not data.endswith(b'\n'):
                block = connection.recv(min(65536, LIMIT + 1 - len(data)))
                if not block or len(data) > LIMIT:
                    raise ValueError('incomplete or oversized request')
                data.extend(block)
                if len(data) > LIMIT:
                    raise DeploymentFailure('source-transport', 'wire-capacity-exceeded')
            request = json.loads(data)
            command_request = isinstance(request,dict) and set(request) == {'command'}
            explanation_request = isinstance(request, dict) and set(request) == {'reviewExplanation'}
            if explanation_request:
                if len(data) > 4096:
                    raise ValueError('explanation transport bound')
                result = review_explanation(config, request['reviewExplanation'], uid)
            elif command_request:
                if len(data)>4096: raise ValueError("command transport bound")
                result = command_process(config,request['command'],uid,pid=pid)
            elif isinstance(request, dict) and set(request) == {'securityVouch'}:
                if len(data) > 8192:
                    raise ValueError('vouch transport bound')
                result = security_vouch(config, request['securityVouch'], uid, pid)
            elif isinstance(request, dict) and set(request) == {'authorization'}:
                result = authorization.preflight(request['authorization'], authorization.policy(config), uid, pid)
            else:
                operation = 'deployment.' + request.get('action', '') if isinstance(request, dict) and isinstance(request.get('action'), str) else None
                if not authorization.execution_caller(operation, authorization.policy(config), uid):
                    raise ValueError('caller may not execute this socket operation')
                progress_available = True
                def update_progress(text):
                    nonlocal progress_available
                    if not progress_available:
                        return
                    try:
                        connection.settimeout(.2)
                        connection.sendall(json.dumps(dict(event='progress', text=text)).encode() + b'\n')
                    except OSError:
                        # Do not repeatedly block the builder behind a stopped
                        # reader. A partially sent frame cannot safely be reused.
                        progress_available = False
                        try:
                            connection.shutdown(socket.SHUT_WR)
                        except OSError:
                            pass
                    finally:
                        connection.settimeout(10)
                options = dict(config, _updateProgress=update_progress) if request.get('action') == 'update' and request.get('progress') is True else config
                result = process(options, request, uid, pid)
            if explanation_request:
                # Never journal the advisory explanation or pending request payload.
                print(json.dumps(dict(event='review-explanation-read', uid=uid, pid=pid)), flush=True)
            elif command_request:
                print(json.dumps(dict(event='registered-command',uid=uid,pid=pid,ok=result.get('ok',False),code=result.get('code','command-error'))),flush=True)
            elif 'authorization' in request:
                print(json.dumps(dict(event='preflight', uid=uid, pid=pid, **result)), flush=True)
            else:
                print(json.dumps(dict(event='activated', uid=uid, pid=pid, **result)), flush=True)
        except Exception as error:
            # Avoid attacker strings, model output, task contents or credentials in journal.
            stage = error.stage if isinstance(error, DeploymentFailure) else 'protocol'
            code = error.code if isinstance(error, DeploymentFailure) else 'invalid-or-denied'
            authorization.audit('rejected', secrets.token_hex(16), uid, pid, category='invalid-or-denied')
            summary = getattr(error, 'summary', '') if isinstance(error, DeploymentFailure) and (stage in {'routine-policy', 'sources'} or code in TRANSITION_CODES) else ''
            print(json.dumps(dict(event='failed', uid=uid, pid=pid, stage=stage, code=code, **({'summary': summary} if summary else {}))), flush=True)
            result = dict(ok=False, stage=stage, code=code, error='Deployment failed at ' + stage + ' (' + code + ').')
            if summary:
                result['summary'] = summary
            if isinstance(error, DeploymentFailure) and stage == 'build' and getattr(error, 'diagnostics', None):
                result['diagnostics'] = error.diagnostics[-16384:]
            if getattr(error, 'pending_nonce', None):
                result['pendingNonce'] = error.pending_nonce
                result.update(getattr(error, 'pending_metadata', {}))
            if isinstance(error, DeploymentDenied):
                result['summary'] = error.summary
                result['affectedInputNodes'] = error.affected_nodes
        try:
            connection.sendall(json.dumps(result).encode() + b'\n')
        except OSError:
            pass
        finally:
            connection.close()


# Retained login file written by each reviewer backend's own login command:
# Claude Code subscription OAuth, or the dormant Codex ChatGPT login.
CREDENTIAL_FILES = {'claude': '.credentials.json', 'codex': 'auth.json'}


def credential_file(config):
    return CREDENTIAL_FILES[config['adapter']]


def bootstrap(config):
    if os.getuid() != 0:
        raise ValueError('bootstrap requires graphical Polkit authentication')
    marker = Path(config['migrationMarker'])
    if marker.is_file() and (Path(config['reviewHome']) / credential_file(config)).is_file():
        print('Reviewer authentication already belongs to protected controller; no login repeated.')
        return
    home_fd = os.open(config['loginHome'], os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    migration_lock = None
    try:
        migration_lock = os.open('migration.lock', os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600, dir_fd=home_fd)
        lock_info = os.fstat(migration_lock)
        if not stat.S_ISREG(lock_info.st_mode) or lock_info.st_nlink != 1 or lock_info.st_uid not in {0, operator_uid(config)}:
            raise ValueError('unsafe migration lock')
        os.fchown(migration_lock, operator_uid(config), -1)
        os.fchmod(migration_lock, 0o600)
        fcntl.flock(migration_lock, fcntl.LOCK_EX)
        bootstrap_transfer(config, home_fd)
    finally:
        if migration_lock is not None:
            os.close(migration_lock)
        os.close(home_fd)


def bootstrap_transfer(config, home_fd):
    marker = Path(config['migrationMarker'])
    fd = os.open(credential_file(config), os.O_RDONLY | os.O_NOFOLLOW, dir_fd=home_fd)
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != operator_uid(config) or info.st_nlink != 1 or info.st_size > 65536:
            raise ValueError('invalid retained reviewer authentication')
        data = os.read(fd, 65537)
        json.loads(data)
    finally:
        os.close(fd)
    home = Path(config['reviewHome'])
    home_info = home.lstat()
    account = pwd.getpwnam(config['reviewerUser'])
    if not stat.S_ISDIR(home_info.st_mode) or home_info.st_uid != account.pw_uid or home_info.st_mode & 0o077:
        raise ValueError('unsafe protected reviewer home')
    # Atomic replacement never truncates a pre-existing symlink/hardlink target.
    fd, name = tempfile.mkstemp(prefix='.auth-', dir=home)
    try:
        written = 0
        while written < len(data):
            written += os.write(fd, data[written:])
        os.fsync(fd)
        os.fchown(fd, account.pw_uid, account.pw_gid)
        os.fchmod(fd, 0o600)
        os.close(fd)
        fd = None
        os.replace(name, home / credential_file(config))
    finally:
        if fd is not None:
            os.close(fd)
        if os.path.exists(name):
            os.unlink(name)
    # Re-check the exact opened inode before removing only its legacy name.
    current = os.stat(credential_file(config), dir_fd=home_fd, follow_symlinks=False)
    if (current.st_dev, current.st_ino, current.st_mtime_ns, current.st_size) != (info.st_dev, info.st_ino, info.st_mtime_ns, info.st_size):
        raise ValueError('legacy reviewer state changed during ownership transfer')
    marker_fd = os.open(marker, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644)
    try:
        os.fchmod(marker_fd, 0o644)
        os.write(marker_fd, b'Protected reviewer owns retained authentication.\n')
        os.fsync(marker_fd)
    finally:
        os.close(marker_fd)
    os.unlink(credential_file(config), dir_fd=home_fd)
    print('Protected reviewer authentication transferred; legacy refresh disabled; no credentials emitted.')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('config')
    parser.add_argument('mode', choices=['serve', 'worker', 'bootstrap', 'activate', 'activate-reserved', 'operator', 'override', 'disruption-override', 'trust-active', 'command-operator', 'command-critical', 'command-worker'])
    parser.add_argument('directory', nargs='?')
    parser.add_argument('action', nargs='?', choices=['test', 'switch', 'boot', 'update'])
    parser.add_argument('--expected-base')
    parser.add_argument('--expected-source')
    parser.add_argument('--expected-profile')
    parser.add_argument('--vouch')
    args = parser.parse_args()
    if args.vouch is not None and (args.mode != 'activate' or not re.fullmatch('[a-f0-9]{64}', args.vouch)):
        raise ValueError('vouch identity is an activation-only root binding')
    config = json.loads(Path(args.config).read_text())
    config['configPath'] = args.config
    if args.mode in {'command-operator','command-critical'}:
        # Only the immutable Polkit helper reaches this explicit fresh-auth path.
        try:
            if os.geteuid() != 0 or args.directory is not None or args.action is not None:
                raise ValueError('operator route')
            data = command_module(config).read_request(sys.stdin.fileno())
            envelope = json.loads(data)
            if not isinstance(envelope,dict) or set(envelope) != {'command'}: raise ValueError('envelope')
            result = command_process(config,envelope['command'],int(os.environ.get('PKEXEC_UID','-1')),operator=True,critical=args.mode=='command-critical')
        except Exception:
            result = dict(ok=False,stage='command',code='command-invalid-or-denied')
        print(json.dumps(result))
    elif args.mode == 'command-worker':
        config = dict(config,policy=config['commandReviewPolicy'],reviewTimeout=120)
        worker(config,args.directory)
    elif args.mode == 'trust-active':
        try:
            if args.directory is not None or args.action is not None or args.expected_base or args.expected_source or args.expected_profile:
                raise DeploymentFailure('baseline', 'baseline-arguments-denied')
            result = trust_active(config, int(os.environ.get('PKEXEC_UID', '-1')), os.getpid())
        except (ValueError, OSError) as error:
            authorization.audit('rejected', secrets.token_hex(16), -1, os.getpid(), category='invalid-or-denied')
            stage = error.stage if isinstance(error, DeploymentFailure) else 'baseline'
            code = error.code if isinstance(error, DeploymentFailure) else 'baseline-verification-failed'
            print(json.dumps(dict(ok=False, stage=stage, code=code)))
            raise SystemExit(1)
        print(json.dumps(result))
    elif args.mode in {'override', 'disruption-override'}:
        reservation = None
        if config.get('reservations'):
            data = sys.stdin.buffer.read(4097)
            if len(data) > 4096:
                raise ValueError('override reservation exceeds bound')
            reservation = json.loads(data)
        with contextlib.redirect_stdout(sys.stderr):
            operation = disruption_override if args.mode == 'disruption-override' else override
            result = operation(config, args.directory, int(os.environ.get('PKEXEC_UID', '0')), os.getpid(), reservation)
        print(json.dumps(result))
    elif args.mode == 'operator':
        # This route is entered only via the immutable graphical Polkit command.
        # The ordinary socket never treats disabled model review as approval.
        try:
            if os.geteuid() != 0 or config.get('modelReviewEnabled', True):
                raise DeploymentFailure('authentication', 'operator-authentication-required')
            data = sys.stdin.buffer.read(LIMIT + 1)
            if len(data) > LIMIT:
                raise DeploymentFailure('source-transport', 'wire-capacity-exceeded')
            request = json.loads(data)
            if request.get('action') not in {'test', 'switch', 'boot'}:
                raise ValueError('operator route only accepts manual deployment actions')
            with contextlib.redirect_stdout(sys.stderr):
                result = process(config, request, int(os.environ.get('PKEXEC_UID', '0')), os.getpid(), operator=True)
        except Exception as error:
            authorization.audit('rejected', secrets.token_hex(16), -1, os.getpid(), category='invalid-or-denied')
            stage = error.stage if isinstance(error, DeploymentFailure) else 'protocol'
            code = error.code if isinstance(error, DeploymentFailure) else 'invalid-or-denied'
            result = dict(ok=False, stage=stage, code=code)
            if getattr(error, 'pending_nonce', None):
                result.update(pendingNonce=error.pending_nonce, **getattr(error, 'pending_metadata', {}))
        print(json.dumps(result))
    elif args.mode == 'activate-reserved':
        activate_reserved(config, args.directory)
    elif args.mode == 'activate':
        if os.getuid() != 0 or args.action is None:
            raise ValueError('activation is root-controller only')
        with activation_guard(config) as guard_fd:
            store_path(args.directory, 'closure')
            activation_executable(args.directory)
            if not args.expected_base or not args.expected_source:
                raise DeploymentFailure('activation', 'missing-binding')
            store_path(args.expected_source, 'source')
            if str(Path(config['baseline']).resolve(strict=True)) != args.expected_base:
                raise DeploymentFailure('activation', 'baseline-changed')
            if not args.expected_profile or str(Path('/nix/var/nix/profiles/system').resolve(strict=True)) != args.expected_profile:
                raise DeploymentFailure('activation', 'profile-changed')
            if str((Path(args.directory) / 'etc/phoenix-agent/activated-source').resolve(strict=True)) != args.expected_source:
                raise DeploymentFailure('activation', 'source-mismatch')
            require_policy_continuity(config, args.directory, vouch=args.vouch)
            disruption_check(config, dict(closure=args.directory, action=args.action))
            review = load_review(config)
            activate(config, args.directory, args.action, lambda argv, **kwargs: review.run(argv, pass_fds=(guard_fd,), **kwargs))

    elif args.mode == 'worker':
        worker(config, args.directory)
    elif args.mode == 'bootstrap':
        bootstrap(config)
    else:
        serve(config)


if __name__ == '__main__':
    main()
