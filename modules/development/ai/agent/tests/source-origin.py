"""Where new inputs and downloads come from; no network and no real store."""
import contextlib
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

OWNER = Path(__file__).resolve().parents[1]
def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, OWNER / filename)
    module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
    return module

deploy = load('deploy', 'deployment.py')
review = load('review', 'deploy-review.py')
routine = load('routine', 'routine-update.py')
STORE = '/nix/store/'


def files(**nodes):
    return {'flake.lock': json.dumps(dict(version=7, root='root', nodes=dict(
        nodes, root={'inputs': {name: name for name in nodes}})))}


def github(revision='b', original=(), **locked):
    return {'original': dict({'type': 'github', 'owner': 'owner', 'repo': 'repo', 'ref': 'main'}, **dict(original)),
            'locked': dict({'type': 'github', 'owner': 'owner', 'repo': 'repo', 'rev': revision * 40,
                            'narHash': 'sha256-' + revision * 43 + '=', 'lastModified': 1}, **locked)}


def gitlab(original=(), **locked):
    node = github(original={'type': 'gitlab', **dict(original)}, type='gitlab', **locked)
    if 'ref' not in dict(original):
        del node['original']['ref']
    return node


class OriginTests(unittest.TestCase):
    def check(self, node, status='ahead', approved=()):
        query = mock.Mock(return_value={'status': status})
        routine.verify_origins(files(dependency=node), list(approved), query)
        return query

    def test_approved_inputs_need_no_lookup(self):
        self.check(github(), approved=[files(renamed=github())]).assert_not_called()

    def test_new_revision_must_be_on_its_declared_branch(self):
        for status in ('ahead', 'identical'):
            query = self.check(github(), status, approved=[files(dependency=github('a'))])
            query.assert_called_once_with('https://api.github.com/repos/owner/repo/compare/'
                                          + 'b' * 40 + '...main?per_page=1&page=2')
        for status in ('diverged', 'behind', None):
            with self.assertRaisesRegex(routine.PolicyError, 'not on its declared branch: dependency'):
                self.check(github(), status)

    def test_missing_ref_means_the_default_branch(self):
        node = github(); del node['original']['ref']
        self.assertIn('...HEAD?', self.check(node).call_args.args[0])

    def test_references_outside_the_branches_are_rejected(self):
        for ref in ('pull/1/head', 'refs/pull/1/head', 'b' * 40, 'main...other', 'main?x', '../x', ''):
            with self.subTest(ref=ref), self.assertRaises(routine.PolicyError):
                self.check(github(original={'ref': ref}))

    def test_other_locations_need_operator_approval(self):
        for node in (github(host='example.org'), github('z'),
                     gitlab(host='example.org'), {'locked': gitlab()['locked']},
                     {'locked': {'type': 'path', 'path': '/tmp/x', 'narHash': 'x'}}, {}):
            with self.subTest(node=node), self.assertRaises(routine.PolicyError):
                self.check(node)

    def test_visible_locations_are_left_to_the_reviewer(self):
        locked = {'type': 'git', 'url': 'https://example.org/x', 'rev': 'b' * 40, 'narHash': 'x'}
        self.check({'locked': locked, 'original': {'type': 'git', 'url': locked['url']}}).assert_not_called()
        for url in ('https://github.com/owner/repo', 'https://codeload.GitHub.com/owner/repo/tar.gz/x'):
            with self.subTest(url=url), self.assertRaises(routine.PolicyError):
                self.check({'locked': dict(locked, url=url)})

    def test_gitlab_revision_must_be_on_its_declared_branch(self):
        project = 'https://gitlab.com/api/v4/projects/owner%2Frepo'
        refs = project + '/repository/commits/' + 'b' * 40 + '/refs?type=branch&per_page=100'
        for node, branches, accepted in (
                (gitlab(), ['other', 'master'], True), (gitlab(), ['other'], False),
                (gitlab(), [], False),  # A commit that GitLab knows only from a fork.
                (gitlab(original={'ref': 'other'}), ['other'], True), (gitlab(original={'ref': 'other'}), ['master'], False)):
            answers = {project: {'default_branch': 'master'}, refs: [{'type': 'branch', 'name': name} for name in branches]}
            with self.subTest(node=node, branches=branches), (contextlib.nullcontext() if accepted else
                    self.assertRaisesRegex(routine.PolicyError, 'not on its declared branch')):
                routine.verify_origins(files(dependency=node), [], answers.__getitem__)

    def test_failed_lookup_is_not_an_approval(self):
        with self.assertRaisesRegex(routine.PolicyError, 'lookup failed'):
            routine.verify_origins(files(dependency=github()), [], mock.Mock(side_effect=OSError))


class RoutineSourceTests(unittest.TestCase):
    """The extension inputs may move along their default branch, and nothing else about them."""
    alias = 'firefox-addons'

    def lock(self, rev, original=(), **locked):
        node = gitlab(original={'owner': 'rycee', 'repo': 'nur-expressions', **dict(original)},
                      rev=rev, **{'owner': 'rycee', 'repo': 'nur-expressions', **locked})
        return files(**{self.alias: node})

    def test_new_revision_is_checked_with_the_publisher(self):
        verify = mock.Mock()
        routine.validate_lock(self.lock('a' * 40), self.lock('c' * 40), verify)
        self.assertEqual(verify.call_args.args[0], self.alias)

    def test_other_publisher_host_or_branch_is_refused(self):
        for before, after in ((dict(original={'owner': 'other'}, owner='other'),) * 2,
                              (dict(original={'host': 'example.org'}),) * 2,
                              (dict(original={'ref': 'fix-ci'}),) * 2, ({}, dict(host='example.org')),
                              ({}, dict(owner='other'))):
            with self.subTest(after=after), self.assertRaises(routine.PolicyError):
                routine.validate_lock(self.lock('a' * 40, **before), self.lock('c' * 40, **after), mock.Mock())


def derivation(name, output, inputs=(), fixed=False):
    path = STORE + name + '.drv'
    text = 'Derive([("out","%s","%s","%s")],[%s],["/nix/store/builder.sh"],"x86_64-linux","sh",[],[])' % (
        output, 'r:sha256' if fixed else '', '00' if fixed else '',
        ','.join('("%s",["out"])' % item for item in inputs))
    return path, text


class DownloadTests(unittest.TestCase):
    """system <- package <- new source; import <- imported source, needed by the evaluation."""

    def setUp(self):
        directory = tempfile.TemporaryDirectory(); self.addCleanup(directory.cleanup)
        self.evaluation = Path(directory.name) / 'evaluation'
        self.store = self.evaluation / 'nix/store'; self.store.mkdir(parents=True)
        self.plan, self.calls, self.failing = None, [], None
        self.source = self.add('source', STORE + 'source-out', fixed=True)
        self.package = self.add('package', STORE + 'package-out', [self.source])
        self.system = self.add('system', STORE + 'closure', [self.package])

    def add(self, name, output, inputs=(), fixed=False):
        path, text = derivation(name, output, inputs, fixed)
        (self.store / Path(path).name).write_text(text)
        return path

    def run_nix(self, arguments, progress=None):
        self.calls.append(arguments)
        if '--dry-run' in arguments:
            plan = self.plan if self.plan is not None else [self.source, self.package, self.system]
            half = len(text := 'these derivations will be built:\n' + ''.join('  %s\n' % path for path in plan)) // 2
            for part in (text[:half], review.BUILD_HEARTBEAT, text[half:]):
                progress(part)
        elif self.failing and self.failing in arguments:
            raise review.BuildError('build-failed', '')
        return b''

    def verify(self, known=None):
        graph = deploy.read_derivations
        def read(root, pending):
            if root:
                return graph(root, pending)
            if known is None:
                raise FileNotFoundError
            return {'approved.drv': (set(known), [], True)}
        with mock.patch.object(deploy, 'read_derivations', side_effect=read), \
             mock.patch.object(review, 'run', return_value=b'unknown-deriver\n'):
            deploy.verify_downloads({'nixStore': 'nix-store'}, self.evaluation, 'local?root=x', STORE + 'closure',
                                    STORE + 'approved', review, self.run_nix)
        return [call for call in self.calls if '--dry-run' not in call]

    def test_new_source_is_fetched_again(self):
        self.assertEqual(self.verify(known=[]), [
            ['copy', '--derivation', '--from', 'local?root=x', self.source],
            ['build', '--no-link', self.source + '^*'],
            ['build', '--no-link', '--rebuild', self.source + '^*']])

    def test_source_of_the_approved_system_is_not_fetched_again(self):
        self.assertEqual(self.verify(known=[STORE + 'source-out']), [])

    def test_unknown_approved_recipe_makes_every_source_new(self):
        self.assertEqual(len(self.verify(known=None)), 3)

    def test_source_from_the_binary_cache_is_not_fetched_again(self):
        self.plan = [self.package, self.system]
        self.assertEqual(self.verify(known=[]), [])

    def test_source_imported_by_the_evaluation_is_fetched_again(self):
        # Nothing else in the graph depends on it, and its output is already there.
        imported = self.add('imported', STORE + 'imported-out', fixed=True)
        (self.store / 'imported-out').write_text('content')
        self.assertIn(imported, self.verify(known=[STORE + 'source-out'])[0])

    def test_source_behind_an_imported_package_joins_the_plan(self):
        hidden = self.add('hidden', STORE + 'hidden-out', fixed=True)
        self.add('generated', STORE + 'generated-out', [hidden])
        (self.store / 'generated-out').write_text('content')
        self.verify(known=[])
        self.assertIn(hidden + '^*', self.calls[0])

    def test_mismatch_names_the_download(self):
        self.failing = '--rebuild'
        with self.assertRaises(ValueError) as failure:
            self.verify(known=[])
        self.assertIn('source', failure.exception.summary)

    def test_plan_of_another_system_is_rejected(self):
        for plan in ([], [self.source], [self.system, STORE + 'foreign.drv']):
            self.plan = plan
            with self.subTest(plan=plan), self.assertRaises(ValueError):
                self.verify(known=[])

    def test_unknown_derivation_format_is_rejected(self):
        (self.store / 'odd.drv').write_text('DrvWithVersion("x",[],[],[])')
        with self.assertRaisesRegex(ValueError, 'format'):
            self.verify(known=[])


class LockTests(unittest.TestCase):
    def test_nix_refuses_an_input_that_the_lock_does_not_contain(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            for name in ('locked', 'other', 'top'):
                (root / name).mkdir()
                (root / name / 'flake.nix').write_text('{ outputs = _: { value = "%s"; }; }' % name)
            flake = '{ inputs.x.url = "path:%s"; outputs = { x, ... }: { inherit (x) value; }; }'
            nix = ['nix', '--extra-experimental-features', 'nix-command flakes']
            env = dict(os.environ, HOME=directory)
            (root / 'top/flake.nix').write_text(flake % (root / 'locked'))
            subprocess.run([*nix, 'flake', 'lock', 'path:%s/top' % root], check=True, capture_output=True, env=env)
            command = [*nix, 'eval', '--raw', *review.LOCKED, 'path:%s/top#value' % root]
            self.assertEqual(review.run_build(command, env=env, timeout=60), b'locked')
            (root / 'top/flake.nix').write_text(flake % (root / 'other'))
            with self.assertRaises(review.BuildError) as failure:
                review.run_build(command, env=env, timeout=60)
            self.assertEqual(failure.exception.code, 'lock-file-outdated')

    def test_content_added_by_the_evaluation_cannot_stand_in_for_an_input(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            for name, value in (('real', 'real'), ('top/fixture', 'planted')):
                (root / name).mkdir(parents=True)
                (root / name / 'flake.nix').write_text('{ outputs = _: { value = "%s"; }; }' % value)
            (root / 'top/flake.nix').write_text("""{ inputs.x.url = "path:%s"; outputs = { x, ... }: {
                value = builtins.seq "${builtins.path { path = ./fixture; name = "source"; }}" x.value; }; }""" % (root / 'real'))
            nix = ['nix', '--extra-experimental-features', 'nix-command flakes']
            env, store = dict(os.environ, HOME=directory), 'local?root=%s/store&require-sigs=false' % root
            def run_nix(arguments, **kwargs):
                return review.run_build([*nix, *arguments], env=env, timeout=60)
            top = str(root / 'top')
            subprocess.run([*nix, 'flake', 'lock', 'path:' + top], check=True, capture_output=True, env=env)
            lock = json.loads((root / 'top/flake.lock').read_text())
            planted = run_nix(['hash', 'path', '--sri', top + '/fixture']).decode().strip()
            lock['nodes']['x']['locked']['narHash'] = planted
            (root / 'top/flake.lock').write_text(json.dumps(lock))
            with self.assertRaises(review.BuildError) as failure:
                deploy.fetch_inputs(top, store, review, run_nix)
            self.assertEqual(failure.exception.code, 'input-hash-mismatch')

    def test_two_inputs_cannot_share_a_hash(self):
        for other, accepted in ((github(), True), (github('c', narHash=github()['locked']['narHash']), False)):
            lock = files(dependency=github(), other=other)['flake.lock']
            run_nix = mock.Mock(return_value=json.dumps(dict(locks=json.loads(lock))).encode())
            with self.subTest(accepted=accepted), (contextlib.nullcontext() if accepted else
                                                   self.assertRaisesRegex(deploy.DeploymentFailure, 'input-hash-mismatch')):
                deploy.verify_lock({'flake.lock': lock}, STORE + 'source', 'local', review, run_nix)

    def test_the_lock_used_by_nix_must_be_the_frozen_one(self):
        frozen = files(dependency=github())
        for used, accepted in ((frozen, True), (files(dependency=github('a')), False),
                               (files(dependency=github(), added=github('a')), False)):
            run_nix = mock.Mock(return_value=json.dumps(dict(locks=json.loads(used['flake.lock']))).encode())
            with self.subTest(accepted=accepted), (contextlib.nullcontext() if accepted else
                                                   self.assertRaisesRegex(deploy.DeploymentFailure, 'lock-file-outdated')):
                deploy.verify_lock(frozen, STORE + 'source', 'local', review, run_nix)


class FetchCacheTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(); self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.config = {'work': str(self.root / 'requests')}
        self.kept = deploy.fetch_cache(self.config)
        self.home = self.root / 'requests/build'
        self.downloads = self.home / '.cache/nix'
        (self.downloads / 'tarball-cache-v2/objects').mkdir(parents=True)
        (self.downloads / 'tarball-cache-v2/objects/pack').write_text('new')
        (self.downloads / 'fetcher-cache-v4.sqlite').write_text('index')
        (self.downloads / 'eval-cache-v6').mkdir()

    def test_only_downloads_are_kept_and_lent_as_a_copy(self):
        deploy.keep_fetches(self.config, self.home, self.root / 'requests/fetches', 'lock')
        self.assertEqual({path.name for path in self.kept.iterdir()}, {'tarball-cache-v2', 'fetcher-cache-v4.sqlite', 'flake.lock'})
        self.assertEqual(self.kept.stat().st_mode & 0o777, 0o700)
        other = self.root / 'other'; other.mkdir()
        self.assertTrue(deploy.lend_fetches(self.config, other, 'lock'))
        self.assertFalse((other / '.cache/nix/flake.lock').exists())
        self.assertFalse(deploy.lend_fetches(self.config, self.root / 'third', 'another lock'))
        (other / '.cache/nix/tarball-cache-v2/objects/pack').write_text('changed by a build')
        self.assertEqual((self.kept / 'tarball-cache-v2/objects/pack').read_text(), 'new')

    def test_unusual_or_oversized_downloads_are_refused(self):
        with mock.patch.object(deploy, 'FETCH_LIMIT', 4), self.assertRaisesRegex(ValueError, 'large'):
            deploy.copy_fetches(self.downloads, self.root / 'large')
        (self.downloads / 'gitv3').symlink_to(self.root)
        with self.assertRaisesRegex(ValueError, 'special'):
            deploy.copy_fetches(self.downloads, self.root / 'special')
        self.kept.mkdir()
        deploy.keep_fetches(self.config, self.home, self.root / 'requests/fetches', 'lock')
        self.assertEqual([path.name for path in self.root.iterdir()], ['requests'])

    def test_unreadable_cache_means_an_empty_start(self):
        self.kept.mkdir(); (self.kept / 'gitv3').symlink_to(self.root)
        other = self.root / 'other'; other.mkdir()
        self.assertFalse(deploy.lend_fetches(self.config, other, 'lock'))
        self.assertFalse((other / '.cache/nix').exists())


class StageTests(unittest.TestCase):
    def verify(self, states, **failures):
        security = mock.Mock(); security.approved_states.return_value = states
        update = mock.Mock(); update.verify_origins.side_effect = failures.get('origins')
        with contextlib.ExitStack() as stack:
            for name, value in (('load_routine_update', mock.Mock(return_value=update)),
                                ('verify_downloads', mock.Mock(side_effect=failures.get('downloads')))):
                stack.enter_context(mock.patch.object(deploy, name, value))
            native = mock.Mock(); native.baseline_files.side_effect = lambda path: {'flake.lock': str(path)}
            deploy.verify_sources({}, security, dict(target='metal', files={}), 'source', 'closure',
                                  Path('/evaluation'), 'local', native, mock.Mock())
            return update.verify_origins, deploy.verify_downloads

    def test_exact_approval_needs_no_second_proof(self):
        origins, downloads = self.verify([dict(source='source', closure='closure')])
        origins.assert_not_called(); downloads.assert_not_called()

    def test_all_approved_locks_and_the_newest_closure_are_the_reference(self):
        origins, downloads = self.verify([dict(source='new', closure='newest'), dict(source='old', closure='older')])
        self.assertEqual(origins.call_args.args[1], [{'flake.lock': 'new'}, {'flake.lock': 'old'}])
        self.assertEqual(downloads.call_args.args[4], 'newest')

    def test_failures_are_typed(self):
        for failures, code in (({'origins': routine.PolicyError('no', 'dependency')}, 'input-origin-unverified'),
                               ({'origins': KeyError('x')}, 'input-origin-unverified'),
                               ({'downloads': TimeoutError()}, 'download-unverified')):
            with self.subTest(code=code), self.assertRaises(deploy.DeploymentFailure) as failure:
                self.verify([], **failures)
            self.assertEqual((failure.exception.stage, failure.exception.code), ('sources', code))
            self.assertTrue(failure.exception.summary)


if __name__ == '__main__':
    unittest.main()
