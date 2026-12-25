#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Anıl Metin and AndroMac contributors
# SPDX-License-Identifier: GPL-3.0-or-later
# Additional terms under GPLv3 section 7: see NOTICE.
"""Runs scripts/play.py against a local stand-in for Google Play that takes only what Google's own
description of the API allows (androidpublisher-v3.json). Nothing leaves this computer."""
import http.server
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.parse

ROOT = Path(__file__).resolve().parents[2]
SPEC = json.loads(Path(__file__).with_name('androidpublisher-v3.json').read_text())
DRAFT_APP = 'Only releases with status draft may be created on draft app.'
NOT_SENT = 'Changes cannot be sent for review automatically. Please set the query parameter changesNotSentForReview to true.'
IN_REVIEW = 'You already have changes in review. Cancel this review or wait for it to complete before you try again.'


def fits(value, schema, where):
    """Fails on an unknown field, a wrong type or a value outside an enum."""
    if '$ref' in schema:
        schema = SPEC['schemas'][schema['$ref']]
    kinds = {'object': dict, 'array': list, 'string': str, 'integer': int, 'number': (int, float), 'boolean': bool}
    assert isinstance(value, kinds[schema['type']]), f'{where}: {value!r} is no {schema["type"]}'
    assert value in schema.get('enum', [value]), f'{where}: {value!r}'
    if schema['type'] == 'array':
        for item in value:
            fits(item, schema['items'], where)
    if schema['type'] == 'object':
        for key, item in value.items():
            assert key in schema['properties'], f'{where}: unknown field {key}'
            fits(item, schema['properties'][key], f'{where}.{key}')


class Play(http.server.BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def answer(self):
        server, url = self.server, urllib.parse.urlsplit(self.path)
        body = self.rfile.read(int(self.headers.get('Content-Length') or 0))
        query = dict(urllib.parse.parse_qsl(url.query))
        try:
            name, method, values = next(
                (n, m, found.groupdict()) for n, m in SPEC['methods'].items() if m['httpMethod'] == self.command
                and (found := re.fullmatch(re.sub(r'\\{(\w+)\\}', r'(?P<\1>[^/:]+)', re.escape(m['path'])), url.path[1:])))
            assert self.headers['Authorization'] == 'Bearer token'
            assert values['packageName'] == 'dev.andromac'
            for key, value in query.items():
                if key != 'uploadType':  # a parameter of every upload, not of this method
                    known = method['query'][key]
                    assert value in known.get('enum', [value]), value
                    assert known['type'] != 'boolean' or value in ('true', 'false'), value
            if 'request' in method:
                body = json.loads(body)
                fits(body, {'$ref': method['request']}, name)
            else:
                assert name == 'bundles.upload' or not body, 'the body must be empty'
        except (StopIteration, AssertionError, KeyError, ValueError) as error:
            server.broken.append(f'{self.command} {self.path}: {error!r}')
            return self.send(400, {'error': {'message': 'not in the API'}})
        server.calls.append((name, values.get('track'), body, query))
        self.send(*server.reply(name, values, body, query))

    def send(self, code, value):
        data = json.dumps(value).encode() if value is not None else b''
        self.send_response(code)
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    do_GET = do_POST = do_PUT = do_DELETE = answer


class Publishing(unittest.TestCase):
    def publish(self, channel='stable', track='', draft=False, rejected=False, review=False, bundle=567,
                tracks=(('production', 0), ('beta', 0), ('alpha', 472), ('internal', 0))):
        self.live, sent = {}, {}

        def reply(name, values, body, query):
            def no(message):
                return 400, {'error': {'code': 400, 'message': message}}
            if name == 'insert':
                return 200, {'id': 'e1', 'expiryTimeSeconds': '1'}
            if name == 'tracks.list':
                return 200, {'tracks': [{'track': t, **({'releases': [{'versionCodes': [str(c)], 'status': 'completed'}]} if c else {})}
                                        for t, c in tracks]}
            if name == 'bundles.upload':
                return 200, {'versionCode': bundle}
            if name == 'tracks.update':
                sent[values['track']] = body['releases']
                return 200, body
            if name == 'commit':
                if draft and any(r['status'] != 'draft' for releases in sent.values() for r in releases):
                    return no(DRAFT_APP)
                if rejected != (query.get('changesNotSentForReview') == 'true'):
                    return no(NOT_SENT if rejected else 'The query parameter changesNotSentForReview must not be set.')
                if review and query.get('changesInReviewBehavior') == 'ERROR_IF_IN_REVIEW':
                    return no(IN_REVIEW)
                self.live.update(sent)
                return 200, {'id': 'e1'}
            return 204, None

        server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Play)
        server.reply, server.calls, server.broken = reply, [], []
        threading.Thread(target=server.serve_forever, daemon=True).start()
        with tempfile.TemporaryDirectory() as folder:
            aab, summary = Path(folder, 'app.aab'), Path(folder, 'summary.md')
            aab.write_bytes(b'bundle')
            env = dict(os.environ, PLAY_API=f'http://127.0.0.1:{server.server_port}', PLAY_TOKEN='token', CHANNEL=channel,
                       VERSION=(ROOT / 'VERSION').read_text().strip(), BUILD='567', PLAY_STABLE_TRACK=track,
                       GITHUB_STEP_SUMMARY=str(summary), no_proxy='127.0.0.1')
            env.pop('PREVIOUS', None)
            result = subprocess.run([sys.executable, str(ROOT / 'scripts/play.py'), 'publish', str(aab)],
                                    env=env, capture_output=True, text=True, timeout=60)
            server.shutdown()
            server.server_close()
            self.assertEqual(server.broken, [])
            self.assertEqual(result.stderr, '')
            self.calls = server.calls
            return result.returncode, summary.read_text()

    def test_stable_goes_to_the_closed_and_the_internal_test(self):
        code, summary = self.publish()
        self.assertEqual(code, 0, summary)
        self.assertEqual(set(self.live), {'alpha', 'internal'})
        release, = self.live['alpha']
        self.assertEqual((release['versionCodes'], release['status']), (['567'], 'completed'))
        self.assertEqual([n['language'] for n in release['releaseNotes']], ['en-US', 'tr-TR'])
        self.assertTrue(all(0 < len(n['text']) <= 500 for n in release['releaseNotes']))
        self.assertIn('is on alpha and internal', summary)

    def test_one_variable_moves_stable_to_production(self):
        self.assertEqual(self.publish(track='production')[0], 0)
        self.assertEqual(set(self.live), {'production', 'internal'})

    def test_a_nightly_stays_in_the_internal_test_and_leaves_a_review_alone(self):
        self.assertEqual(self.publish(channel='nightly', track='production')[0], 0)
        self.assertEqual(set(self.live), {'internal'})
        code, summary = self.publish(channel='nightly', review=True)
        self.assertEqual((code, self.live), (1, {}))
        self.assertIn(IN_REVIEW, summary)
        self.assertEqual(self.calls[-1][0], 'delete')
        # A newer release takes the place of the one in review.
        self.assertEqual(self.publish(review=True)[0], 0)

    def test_the_internal_test_by_its_documented_name(self):
        self.assertEqual(self.publish(tracks=[('alpha', 0), ('qa', 0)])[0], 0)
        self.assertEqual(set(self.live), {'alpha', 'qa'})

    def test_draft_app(self):
        code, summary = self.publish(draft=True)
        self.assertEqual((code, self.live['alpha'][0]['status']), (0, 'draft'))
        self.assertIn('roll it out', summary)

    def test_after_a_rejection(self):
        code, summary = self.publish(rejected=True)
        self.assertEqual((code, set(self.live)), (0, {'alpha', 'internal'}))
        self.assertIn('press Send for review', summary)
        self.assertEqual(self.publish(rejected=True, draft=True)[0], 0)
        self.assertEqual(self.publish(channel='nightly', rejected=True)[0], 1)

    def test_nothing_is_released_when_the_build_is_wrong(self):
        for wrong in [{'tracks': [('alpha', 567), ('internal', 0)]}, {'tracks': [('alpha', 0), ('internal', 600)]},
                      {'tracks': [('internal', 0)]}, {'bundle': 1}]:
            with self.subTest(wrong=wrong):
                code, summary = self.publish(**wrong)
                self.assertEqual((code, self.live), (1, {}))
                self.assertIn('Not on Google Play', summary)
                self.assertNotIn('commit', [c[0] for c in self.calls])


class Texts(unittest.TestCase):
    def check(self, english, turkish='## 3.0.0\n\nKısa.\n'):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / 'scripts').mkdir()
            (root / 'scripts/play.py').write_text((ROOT / 'scripts/play.py').read_text())
            (root / 'VERSION').write_text('3.0.0\n')
            (root / 'CHANGELOG.md').write_text(english)
            (root / 'CHANGELOG.tr.md').write_text(turkish)
            def run(command):
                return subprocess.run([sys.executable, str(root / 'scripts/play.py'), command], capture_output=True, text=True,
                                      env=dict(os.environ, CHANNEL='stable', VERSION='3.0.0'))
            return run('check').returncode, run('notes').stdout

    def test_missing_and_too_long_texts_fail(self):
        old = '\n## 2.0.0\n\nOld.\n'
        self.assertEqual(self.check('## 3.0.0 - 2027-01-01\n\n' + 'x' * 500 + '\n\n### New\n' + old)[0], 0)
        for section in ['## 3.0.0\n\n' + 'x' * 501 + '\n', '## 3.0.0\n\n### New\n- A\n', '## 3.0.0\n\n- A\n', '## 3.0.0\n', '']:
            with self.subTest(section=section[:30]):
                self.assertEqual(self.check(section + old)[0], 1)
        self.assertEqual(self.check('## 3.0.0\n\nShort.\n', '## 2.0.0\n\nEski.\n')[0], 1)

    def test_markdown_becomes_plain_text(self):
        self.assertIn('en-US:\nA b c d.\n', self.check('## 3.0.0\n\n**A** [b](https://x.y)\n`c` d.\n\nNot this.\n')[1])


if __name__ == '__main__':
    unittest.main(verbosity=2)
