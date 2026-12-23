"""phoenix-push against disposable local repositories; no network or real remote."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

COMMANDS = Path(__file__).resolve().parents[1]


class Push(unittest.TestCase):
    path = 'modules/tool'

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.env = {**os.environ, 'GIT_CONFIG_GLOBAL': '/dev/null', 'GIT_CONFIG_SYSTEM': '/dev/null',
                    'GIT_AUTHOR_NAME': 'T', 'GIT_AUTHOR_EMAIL': 't@users.noreply.github.com',
                    'GIT_COMMITTER_NAME': 'T', 'GIT_COMMITTER_EMAIL': 't@users.noreply.github.com'}
        for name in ('origin', 'tool'):
            self.git('init', '-q', '--bare', '-b', 'main', str(self.root / name), cwd=self.root)
        self.repo = self.root / 'phoenix'
        self.git('init', '-q', '-b', 'main', str(self.repo), cwd=self.root)
        self.git('remote', 'add', 'origin', str(self.root / 'origin'))
        (self.repo / 'commands').mkdir()
        for name in ('phoenix-push', 'publish-paths.py'):
            shutil.copy2(COMMANDS / name, self.repo / 'commands')
        self.publish()
        self.commit('modules/tool/a', '1')

    def git(self, *args, cwd=None):
        return subprocess.run(['git', *args], cwd=cwd or self.repo, env=self.env, check=True,
                              text=True, capture_output=True).stdout.strip()

    def commit(self, name, content):
        path = self.repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        self.git('add', '-A')
        self.git('commit', '-qm', 'change ' + name)

    def publish(self, former=''):
        self.commit('config/published-modules', f'[phoenix]\nrepository = o/phoenix\n[module "tool"]\npath = {self.path}\nurl = {self.root / "tool"}\n{former}')

    def push(self, *args, cwd=None):
        return subprocess.run([str(self.repo / 'commands/phoenix-push'), *args], cwd=cwd or self.repo, env=self.env,
                              text=True, capture_output=True)

    def log(self, name):
        return self.git('log', '--format=%s', 'main', cwd=self.root / name).splitlines()

    def heads(self, name):
        return self.git('for-each-ref', cwd=self.root / name)

    def test_one_commit_reaches_both_repositories(self):
        self.assertEqual(self.push().returncode, 0)
        self.commit('unrelated', 'x')
        self.commit('modules/tool/a', '2')
        result = self.push()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.log('tool'), ['change modules/tool/a'] * 2)
        self.assertEqual(self.git('show', 'main:a', cwd=self.root / 'tool'), '2')
        self.assertEqual(self.git('rev-parse', 'main', cwd=self.root / 'origin'), self.git('rev-parse', 'main'))

    def test_messages_point_to_the_original_and_mark_side_effects(self):
        (self.repo / 'x').write_text('1'); (self.repo / 'y').write_text('1')
        self.git('add', '-A')
        (self.repo / 'modules/tool/a').write_text('2')
        self.git('commit', '-qam', 'fix(x): both\n\nWhy.\n\nCo-Authored-By: A <noreply@example.com>')
        original = self.git('rev-parse', 'main')
        self.assertEqual(self.push().returncode, 0)
        tool = self.root / 'tool'
        self.assertEqual(self.git('log', '-1', '--format=%B', 'main', cwd=tool), f'''fix(x): both

Why.

This commit also changed other parts of Phoenix, which are not shown here.

Co-Authored-By: A <noreply@example.com>
Phoenix-commit: o/phoenix@{original}''')
        first = self.git('log', '--format=%B', 'main~1', cwd=tool)
        self.assertRegex(first, r'^change modules/tool/a\n\nPhoenix-commit: o/phoenix@[0-9a-f]{40}$')

    def test_private_addresses_are_never_published(self):
        self.env['GIT_AUTHOR_EMAIL'] = 'person@home.org'
        self.commit('modules/tool/a', '2')
        result = self.push()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('person@home.org', result.stderr)
        self.assertEqual(self.heads('origin') + self.heads('tool'), '')

    def test_private_addresses_in_messages_and_files_stop_the_push(self):
        for content, message in (('mail person@home.org', 'text'), ('2', 'text\n\nAsk person@home.org.')):
            (self.repo / 'modules/tool/a').write_text(content)
            self.git('commit', '-qam', message)
            self.commit('modules/tool/a', 'removed again')
            result = self.push()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('person@home.org', result.stderr)
            self.git('reset', '-q', '--hard', 'main~2')
        self.assertEqual(self.push().returncode, 0)

    def test_works_from_another_repository(self):
        self.assertEqual(self.push(cwd=self.root / 'origin').returncode, 0)
        self.assertEqual(self.log('tool'), ['change modules/tool/a'])

    def test_a_broken_list_stops_everything(self):
        self.commit('config/published-modules', '[module "tool"\n')
        result = self.push()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('cannot read config/published-modules', result.stderr)
        self.assertEqual(self.heads('origin'), '')

    def test_only_checked_commits_are_pushed(self):
        checked = self.git('rev-parse', 'main')
        fake = self.root / 'bin'
        fake.mkdir()
        (fake / 'git').write_text(f'''#!/bin/sh
[ "$1" != ls-remote ] || {shutil.which('git')} -C {self.repo} commit -q --allow-empty -m late
exec {shutil.which('git')} "$@"
''')
        (fake / 'git').chmod(0o755)
        self.env['PATH'] = f"{fake}:{self.env['PATH']}"
        result = self.push()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.git('rev-parse', 'main', cwd=self.root / 'origin'), checked)
        self.assertNotEqual(self.git('rev-parse', 'main'), checked)

    def test_a_reused_former_path_is_something_else(self):
        self.commit('notes/a', 'first')
        self.git('mv', 'notes/a', 'modules/tool/b')
        self.git('commit', '-qm', 'move into the module')
        self.publish('former = notes/a==>b\n')
        self.assertEqual(self.push().returncode, 0)
        published = self.git('rev-parse', 'main', cwd=self.root / 'tool')
        # The module renames its file, and an unrelated one appears at the former path.
        self.git('mv', 'modules/tool/b', 'modules/tool/c')
        self.git('commit', '-qm', 'rename inside the module')
        self.commit('notes/a', 'private')
        result = self.push()
        self.assertEqual(result.returncode, 0, result.stderr)
        tool = self.root / 'tool'
        self.git('merge-base', '--is-ancestor', published, 'main', cwd=tool)
        self.assertEqual(self.log('tool')[0], 'rename inside the module')
        self.assertNotIn('private', self.git('log', '-p', 'main', cwd=tool))

    def test_dry_run_changes_nothing(self):
        result = self.push('--dry-run')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('would push tool', result.stdout)
        self.assertEqual(self.heads('origin') + self.heads('tool'), '')

    def test_foreign_commits_stop_everything(self):
        self.assertEqual(self.push().returncode, 0)
        other = self.root / 'other'
        self.git('clone', '-q', str(self.root / 'tool'), str(other), cwd=self.root)
        (other / 'b').write_text('foreign')
        self.git('add', 'b', cwd=other)
        self.git('commit', '-qm', 'foreign', cwd=other)
        self.git('push', '-q', 'origin', 'main', cwd=other)
        before = self.heads('origin')
        self.commit('modules/tool/a', '3')
        result = self.push()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('commits from elsewhere', result.stderr)
        self.assertEqual(self.heads('origin'), before)

    def test_moves_keep_history_messages_and_published_hashes(self):
        body = 'explain the reason\n\nProblem: long text, see 1234567.\n\nApproach: details'
        (self.repo / 'old.py').write_text('first version\n' * 9)
        self.git('add', '-A')
        self.git('commit', '-qm', body)
        self.git('mv', 'old.py', 'modules/tool/new.py')
        self.git('commit', '-qm', 'move into the module')
        self.publish('former = old.py==>new.py\n')
        self.assertEqual(self.push().returncode, 0)
        published = self.git('rev-parse', 'main', cwd=self.root / 'tool')
        self.assertEqual(self.git('log', '--format=%B', '--follow', '--', 'new.py', cwd=self.root / 'tool').split('\n\n\n')[-1].rpartition('\n\nPhoenix-commit: ')[0], body)
        # The old path lives on for something else: neither collides nor leaks in.
        self.commit('old.py', 'unrelated')
        # Moving the whole module only appends to what is already published.
        (self.repo / 'tools').mkdir()
        self.git('mv', 'modules/tool', 'tools/tool')
        self.path = 'tools/tool'
        self.publish('former = modules/tool/==>\nformer = old.py==>new.py\n')
        self.commit('tools/tool/new.py', 'after the move')
        result = self.push()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.git('merge-base', '--is-ancestor', published, 'main', cwd=self.root / 'tool')
        self.assertEqual(self.log('tool')[0], 'change tools/tool/new.py')
        self.assertEqual(self.git('show', 'main:new.py', cwd=self.root / 'tool'), 'after the move')
        # So does the next move, with something else now living at the first folder.
        published = self.git('rev-parse', 'main', cwd=self.root / 'tool')
        self.git('mv', 'tools/tool', 'final')
        self.path = 'final'
        self.publish('former = tools/tool/==>\nformer = modules/tool/==>\nformer = old.py==>new.py\n')
        self.commit('modules/tool/new.py', 'a different module')
        self.commit('final/new.py', 'after the second move')
        result = self.push()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.git('merge-base', '--is-ancestor', published, 'main', cwd=self.root / 'tool')
        self.assertNotIn('change modules/tool/new.py', self.log('tool'))
        self.assertEqual(self.git('show', 'main:new.py', cwd=self.root / 'tool'), 'after the second move')

    def test_history_can_start_at_a_commit(self):
        self.commit('modules/tool/a', 'retired example')
        self.commit('modules/tool/b', 'kept')
        self.commit('modules/tool/a', 'clean')
        start = self.git('rev-parse', 'main')
        before = self.git('rev-parse', 'main~2')
        self.publish(f'start = {start}\n')
        self.commit('modules/tool/a', 'later')
        result = self.push()
        self.assertEqual(result.returncode, 0, result.stderr)
        tool = self.root / 'tool'
        self.assertEqual(self.log('tool'), ['change modules/tool/a'] * 2)
        self.assertEqual(self.git('show', 'main~1:b', cwd=tool), 'kept')
        self.assertEqual(self.git('log', '-1', '--format=%b', 'main~1', cwd=tool),
                         f'Earlier history is not part of this repository.\n\nPhoenix-commit: o/phoenix@{start}')
        self.assertNotIn('retired', self.git('log', '-p', '--all', cwd=tool))
        # Later commits continue what is published.
        published = self.git('rev-parse', 'main', cwd=tool)
        self.commit('modules/tool/a', 'even later')
        self.assertEqual(self.push().returncode, 0)
        self.git('merge-base', '--is-ancestor', published, 'main', cwd=tool)
        # Merging work that began earlier would bring the old history back.
        heads = self.heads('origin') + self.heads('tool')
        self.git('checkout', '-qb', 'old', before)
        self.commit('modules/tool/c', 'from an old branch')
        self.git('checkout', '-q', 'main')
        self.git('merge', '-q', '--no-edit', 'old')
        result = self.push()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('older than its start', result.stderr)
        self.assertEqual(self.heads('origin') + self.heads('tool'), heads)

    def test_export_writes_a_local_repository(self):
        target = self.root / 'export'
        result = self.push('--export', 'tool', str(target))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.git('log', '--format=%s', cwd=target), 'change modules/tool/a')
        self.assertEqual(self.heads('origin') + self.heads('tool'), '')


if __name__ == '__main__':
    unittest.main()
