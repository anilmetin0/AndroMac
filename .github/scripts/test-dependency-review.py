#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
"""Exercise the actual workflow shell, the merge gate with a fake gh; never contact GitHub, merge or publish."""
import copy
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[2]
SHA = 'a' * 40
REPO = 'owner/repo'


def workflow_script(name):
    source = (ROOT / '.github/workflows' / name).read_text()
    # These workflows deliberately have one inline shell step and no PR checkout.
    before, script = source.split('        run: |\n')
    if '        run: |\n' in script:
        raise AssertionError('Update the test extractor for multiple shell steps')
    return textwrap.dedent(script)


def commit(*updates, login='dependabot[bot]'):
    """A Dependabot commit as `gh pr view --json commits` gives it, one (name, level) per update."""
    lines = ''.join(f'- dependency-name: {name}\n  dependency-type: direct:production\n'
                    + (f'  update-type: version-update:semver-{level}\n' if level else '')
                    for name, level in updates)
    return {'authors': [{'login': login}],
            'messageBody': f'Bumps something.\n\n---\nupdated-dependencies:\n{lines}...\n\nSigned-off-by: x'}


APPROVAL = {'id': 2, 'user': {'login': REPO.split('/')[0], 'type': 'User'}, 'commit_id': SHA, 'state': 'APPROVED'}


def eligible():
    return {
        'pr': {'author': {'login': 'app/dependabot'},
               'headRepository': {'nameWithOwner': REPO},
               'headRefName': 'dependabot/gradle/android/example', 'headRefOid': SHA,
               'commits': [commit(('com.android.application', 'patch'))],
               'baseRefName': 'main', 'isDraft': False, 'mergeStateStatus': 'CLEAN'},
        'files': 'android/build.gradle.kts\nandroid/app/build.gradle.kts',
        'checks': [{'name': name, 'bucket': 'pass'} for name in
                   ['version', 'lint', 'Android · APK', 'macOS · crypto', 'macOS · verify + .app', 'CodeRabbit']],
        'reviews': [[{'id': 1, 'user': {'login': 'coderabbitai[bot]', 'type': 'Bot'},
                      'commit_id': SHA, 'state': 'APPROVED'}, dict(APPROVAL)]],
        'threads': {'data': {'repository': {'pullRequest': {'headRefOid': SHA,
                    'reviewThreads': {'nodes': [], 'pageInfo': {'hasNextPage': False}}}}}},
    }


FAKE_GH = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
args = sys.argv[1:]
f = json.loads(Path(os.environ['FIXTURE']).read_text())
with Path(os.environ['CALLS']).open('a') as out:
    out.write(json.dumps(args) + '\n')
if args[:2] == ['pr', 'list']:
    print('\n'.join(f['prs']))
    sys.exit()
if args[:2] == ['pr', 'merge']:
    sys.exit(1 if f.get('merge_fail') else 0)
if args[:2] == ['workflow', 'run']:
    sys.exit()
number = args[2] if args[0] == 'pr' else (
    next((x.split('/')[-2] for x in args if '/reviews' in x), None)
    or next((x.split('=')[1] for x in args if x.startswith('number=')), '1'))
p = f.get('items', {}).get(number, {})
kind = {'view': 'pr', 'diff': 'files', 'checks': 'checks'}.get(args[1]) if args[0] == 'pr' else (
    'threads' if 'graphql' in args else 'reviews')
if p.get('fail') == kind:
    sys.exit(1)
value = p[kind]
print(value if isinstance(value, str) else json.dumps(value))
'''


class Workflows(unittest.TestCase):
    def run_workflow(self, filename, items=None, dry_run=False, merge_fail=False):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            gh = folder / 'gh'
            gh.write_text(FAKE_GH)
            gh.chmod(0o755)
            fixture, calls = folder / 'fixture.json', folder / 'calls.jsonl'
            fixture.write_text(json.dumps({'prs': list(items or {}), 'items': items or {},
                                           'merge_fail': merge_fail}))
            env = dict(os.environ, PATH=str(folder) + os.pathsep + os.environ['PATH'],
                       FIXTURE=str(fixture), CALLS=str(calls), GH_REPO=REPO,
                       HEAD_SHA=SHA, PR_NUMBER='1', RUNNER_TEMP=tmp,
                       DRY_RUN=str(dry_run).lower(), GH_TOKEN='test-token')
            result = subprocess.run(['bash', '-e', '-o', 'pipefail', '-c', workflow_script(filename)],
                                    env=env, capture_output=True, text=True, timeout=15)
            self.assertEqual(result.returncode, 1 if merge_fail else 0, result.stderr)
            return [json.loads(line) for line in calls.read_text().splitlines()], result.stdout

    def assert_merge(self, item, expected):
        calls, _ = self.run_workflow('dependabot.yml', {'1': item})
        merges = [call for call in calls if call[:2] == ['pr', 'merge']]
        self.assertEqual(bool(merges), expected)
        if merges:
            self.assertEqual(merges[0][-2:], ['--match-head-commit', SHA])
            self.assertIn(['workflow', 'run', 'build.yml', '--ref', 'main', '--field', 'channel=none'], calls)
        else:
            self.assertFalse(any(c[:2] == ['workflow', 'run'] for c in calls))

    def test_eligible_and_skipped_release(self):
        item = eligible()
        item['checks'] += [{'name': name, 'bucket': 'skipping'}
                           for name in ['Android · signature', 'GitHub Release', 'Website']]
        self.assert_merge(item, True)

    def test_only_minor_and_patch_updates_of_the_android_build(self):
        for commits, merges in [
            ([commit(('a', 'minor'), ('b', 'patch'))], True),
            ([commit(('a', 'major'))], False),
            ([commit(('a', 'patch'), ('b', 'major'))], False),
            ([commit(('a', 'patch'), ('b', None))], False),
            ([commit()], False),
            ([commit(('a', 'patch')), commit(('b', 'patch'), login='someone')], False),
        ]:
            with self.subTest(commits=commits):
                item = eligible()
                item['pr']['commits'] = commits
                self.assert_merge(item, merges)
        for files in ['.github/workflows/build.yml', 'android/build.gradle.kts\n.github/workflows/build.yml',
                      'scripts/sign-apk.sh', 'docs/android/x', '']:
            with self.subTest(files=files):
                item = eligible()
                item['files'] = files
                self.assert_merge(item, False)

    def test_metadata_rejections(self):
        for field, value in [('author', {'login': 'someone'}),
                             ('headRepository', {'nameWithOwner': 'fork/repo'}),
                             ('headRefName', 'feature/example'), ('baseRefName', 'other'),
                             ('isDraft', True), ('mergeStateStatus', 'UNSTABLE')]:
            with self.subTest(field=field):
                item = eligible()
                item['pr'][field] = value
                self.assert_merge(item, False)

    def test_check_failures_and_missing_checks(self):
        for bucket in ['fail', 'pending', 'cancel', 'skipping']:
            with self.subTest(bucket=bucket):
                item = eligible()
                item['checks'][0]['bucket'] = bucket
                self.assert_merge(item, False)
        for name in ['version', 'lint', 'Android · APK', 'macOS · crypto', 'macOS · verify + .app']:
            with self.subTest(missing=name):
                item = eligible()
                item['checks'] = [c for c in item['checks'] if c['name'] != name]
                self.assert_merge(item, False)

    def test_review_decisions(self):
        # CodeRabbit ignores the review request a bot posts: its approval is not awaited,
        # but a change request from it still blocks.
        for state, merges in [('CHANGES_REQUESTED', False), ('DISMISSED', True), ('COMMENTED', True)]:
            with self.subTest(state=state):
                item = eligible()
                item['reviews'][0][0]['state'] = state
                self.assert_merge(item, merges)
        item = eligible()
        item['reviews'] = [[dict(APPROVAL)]]
        item['checks'] = [c if c['name'] != 'CodeRabbit' else dict(c, bucket='skipping') for c in item['checks']]
        self.assert_merge(item, True)
        item = eligible()
        comment = copy.deepcopy(item['reviews'][0][0])
        comment.update(id=3, state='COMMENTED')
        item['reviews'][0].append(comment)
        self.assert_merge(item, True)
        for reviewer_type in ['User', 'Bot']:
            item = eligible()
            login = 'reviewer' if reviewer_type == 'User' else 'coderabbitai[bot]'
            item['reviews'][0].append({'id': 3, 'user': {'login': login, 'type': reviewer_type},
                                       'state': 'CHANGES_REQUESTED', 'commit_id': SHA})
            self.assert_merge(item, False)

    def test_owner_approves_this_commit(self):
        for case, reviews in {
            'nobody': [], 'an older commit': [dict(APPROVAL, commit_id='b' * 40)],
            'somebody else': [dict(APPROVAL, user={'login': 'reviewer', 'type': 'User'})],
            'taken back': [dict(APPROVAL), dict(APPROVAL, id=3, state='DISMISSED')],
            'changes asked for': [dict(APPROVAL), dict(APPROVAL, id=3, state='CHANGES_REQUESTED')],
        }.items():
            with self.subTest(case=case):
                item = eligible()
                item['reviews'] = [reviews]
                self.assert_merge(item, False)

    def test_threads_and_head_race(self):
        for case in ['unresolved', 'pagination', 'changed-head', 'graphql-error']:
            with self.subTest(case=case):
                item = eligible()
                pr = item['threads']['data']['repository']['pullRequest']
                if case == 'unresolved':
                    pr['reviewThreads']['nodes'] = [{'isResolved': False}]
                elif case == 'pagination':
                    pr['reviewThreads']['pageInfo']['hasNextPage'] = True
                elif case == 'changed-head':
                    pr['headRefOid'] = 'b' * 40
                else:
                    item['threads']['errors'] = [{'message': 'Unavailable'}]
                self.assert_merge(item, False)

    def test_api_failure_skips_only_affected_pr(self):
        for kind in ['pr', 'files', 'checks', 'reviews', 'threads']:
            with self.subTest(kind=kind):
                broken = eligible()
                broken['fail'] = kind
                calls, _ = self.run_workflow('dependabot.yml', {'1': broken, '2': eligible()})
                merges = [call for call in calls if call[:2] == ['pr', 'merge']]
                self.assertEqual([call[2] for call in merges], ['2'])

    def test_only_one_merge_per_run(self):
        calls, _ = self.run_workflow('dependabot.yml', {'1': eligible(), '2': eligible()})
        self.assertEqual(sum(c[:2] == ['pr', 'merge'] for c in calls), 1)

    def test_dry_run_never_merges(self):
        calls, output = self.run_workflow('dependabot.yml', {'1': eligible()}, dry_run=True)
        self.assertFalse(any(c[:2] == ['pr', 'merge'] for c in calls))
        self.assertFalse(any(c[:2] == ['workflow', 'run'] for c in calls))
        self.assertIn('eligible; dry run, no merge performed', output)

    def test_dispatches_only_after_successful_merge(self):
        calls, _ = self.run_workflow('dependabot.yml', {'1': eligible()})
        self.assertIn(['workflow', 'run', 'dependencies.yml', '--ref', 'main'], calls)
        calls, _ = self.run_workflow('dependabot.yml', {'1': eligible()}, merge_fail=True)
        self.assertFalse(any(c[:2] == ['workflow', 'run'] for c in calls))


class Channel(unittest.TestCase):
    """The version job of build.yml: which run publishes. A push and a pull request have no inputs."""
    def version(self, ref, requested='', replace='', released=False):
        source = (ROOT / '.github/workflows/build.yml').read_text()
        step = source.split('      - id: v\n')[1].split('\n\n')[0]
        self.assertIn('REQUESTED: ${{ inputs.channel }}\n', step)
        with tempfile.TemporaryDirectory() as tmp:
            output = Path(tmp, 'output')
            Path(tmp, 'VERSION').write_text('3.0.0\n')
            env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GITHUB_REF=ref, GITHUB_SHA=SHA, GITHUB_RUN_NUMBER='400',
                       GITHUB_OUTPUT=str(output), REQUESTED=requested, REPLACE=replace)
            tags = ['v2.0.0'] + ['v3.0.0'] * released
            for command in [['init', '-q'], ['-c', 'user.name=x', '-c', 'user.email=x', 'commit', '-q', '--allow-empty', '-m', 'x'],
                            *(['tag', tag] for tag in tags)]:
                subprocess.run(['git', *command], cwd=tmp, env=env, check=True)
            result = subprocess.run(['bash', '-e', '-o', 'pipefail', '-c', textwrap.dedent(step.split('        run: |\n')[1])],
                                    cwd=tmp, env=env, capture_output=True, text=True, timeout=15)
            if result.returncode:
                self.assertIn('::error::', result.stdout)
                return 'refused'
            values = dict(line.split('=', 1) for line in output.read_text().splitlines())
            self.assertEqual((values['version'], values['build']), ('3.0.0', '650'))
            return values['channel'], values['name'], values['previous']

    def test_a_push_or_pull_request_publishes_nothing(self):
        for ref in ['refs/heads/main', 'refs/heads/fix', 'refs/pull/1/merge']:
            for released in [False, True]:
                with self.subTest(ref=ref, released=released):
                    self.assertEqual(self.version(ref, released=released)[0], 'none')

    def test_a_run_started_on_main_publishes_what_it_is_asked_for(self):
        main = 'refs/heads/main'
        self.assertEqual(self.version(main, 'none', 'false')[0], 'none')
        self.assertEqual(self.version(main, 'beta', 'false'), ('beta', 'AndroMac-beta', 'v2.0.0'))
        self.assertEqual(self.version(main, 'stable', 'false'), ('stable', 'AndroMac-3.0.0', 'v2.0.0'))

    def test_a_released_version_is_replaced_only_on_request(self):
        self.assertEqual(self.version('refs/heads/main', 'stable', 'false', released=True), 'refused')
        self.assertEqual(self.version('refs/heads/main', 'stable', 'true', released=True), ('stable', 'AndroMac-3.0.0', 'v2.0.0'))

    def test_a_beta_comes_before_its_version(self):
        self.assertEqual(self.version('refs/heads/main', 'beta', 'false', released=True), 'refused')

    def test_the_keys_need_the_release_environment(self):
        source = (ROOT / '.github/workflows/build.yml').read_text().split('\njobs:\n')[1]
        jobs = [job for job in re.split(r'\n(?=  [a-z-]+:\n)', '\n' + source) if '${{ secrets.' in job]
        self.assertEqual(len(jobs), 3)
        for job in jobs:
            self.assertRegex(job, r"\n    environment: (release|\$\{\{ needs\.version\.outputs\.channel != 'none' && 'release' \|\| '' \}\})\n")

    def test_only_main_is_published(self):
        for channel in ['beta', 'stable']:
            self.assertEqual(self.version('refs/heads/fix', channel, 'true'), 'refused')
        self.assertEqual(self.version('refs/heads/fix', 'none', 'false')[0], 'none')


if __name__ == '__main__':
    unittest.main(verbosity=2)
