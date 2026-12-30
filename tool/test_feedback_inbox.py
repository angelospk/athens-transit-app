import base64
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import feedback_inbox as app


class InboxTest(unittest.TestCase):
    def setUp(self):
        self.data = {'source': [['1', 'private GPS', 'build', 'page', False]], 'queues': [[], []]}

    @patch('feedback_inbox.inbox')
    def test_decide_cli_and_validation(self, inbox):
        key = '0123456789abcdef'
        with tempfile.TemporaryDirectory() as tmp, patch.object(Path, 'home', return_value=Path(tmp)), \
                patch.dict(os.environ, {'INBOX_URL': 'existing'}, clear=True):
            env = Path(tmp) / '.config/staseis-inbox/env'
            env.parent.mkdir(parents=True)
            env.write_text('INBOX_URL=ignored\nINBOX_KEY="synthetic"\n')
            app.main(['decide', 'Triage', key, 'archive', '--issue', ''])
            self.assertEqual(os.environ['INBOX_URL'], 'existing')
            self.assertEqual(os.environ['INBOX_KEY'], 'synthetic')
        inbox.assert_called_once_with('decide', queue='Triage', id=key, decision='archive', issue='')
        for fields in [{}, {'body': '+1'}, {'title': ' =1'}, {'area': 'other'}, {'issue': 'bad'},
                       {'decision': 'a'*201}, {'title': 'a'*301}, {'body': 'a'*10001}, {'note': ''}]:
            with self.assertRaises(ValueError):
                app.decide('StopReview', key, **fields)
        self.assertEqual(inbox.call_count, 1)

    @patch('feedback_inbox.inbox')
    def test_private_image_cli(self, inbox):
        data = b'synthetic image'
        encoded = base64.b64encode(data).decode()
        inbox.return_value = {'image': {'type': 'image/png', 'data': encoded}}
        with tempfile.TemporaryDirectory() as tmp, patch.object(Path, 'home', return_value=Path(tmp)), \
                patch('feedback_inbox.load_env'), patch('builtins.print') as output:
            app.main(['image', '2', 'test.png'])
            inbox.assert_called_once_with('image', row=2)
            path = Path(tmp) / '.local/state/staseis-inbox/images/test.png'
            self.assertEqual(path.read_bytes(), data)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            self.assertEqual(path.parent.stat().st_mode & 0o777, 0o700)
            self.assertIn(str(path), str(output.call_args))
            self.assertNotIn(encoded, str(output.call_args))
            with self.assertRaises(FileExistsError):
                app.fetch_image(2, 'test.png')
            with self.assertRaises(ValueError):
                app.fetch_image(2, '../test.png')
            with self.assertRaises(ValueError):
                app.fetch_image(1)
            inbox.return_value = {'image': None}
            self.assertIsNone(app.fetch_image(2))

    @patch('feedback_inbox.classify', return_value='stop_location')
    @patch('feedback_inbox.create_issue')
    def test_suggestion_cannot_route_or_publish(self, create, classify):
        self.data['source'].append(['2', 'PRIVATE gps', '', '', False])
        a, b = app.process(self.data, {})
        self.assertEqual(a[0], 'Triage')
        self.assertEqual(b[4], 'Possible duplicate ' + a[1])
        self.assertNotIn('private GPS', str(a))
        self.assertEqual(app.process(self.data, {a[1], b[1]}), [])
        create.assert_not_called()

    @patch('feedback_inbox.stop_check', return_value={'123': {}})
    @patch('feedback_inbox.classify')
    def test_pin_only(self, classify, check):
        self.data['source'][0][1] = '#stopfix stop=123 lat=37.91 lon=23.92 dev=a'
        item, = app.process(self.data, {})
        self.assertEqual(item[0:4:3], ['StopReview', 'proposal_review'])
        self.assertNotIn('37.91', str(item))
        classify.assert_not_called()
        check.assert_called_once_with([(self.data['source'][0][1], False)])

    @patch('feedback_inbox.issue_status', return_value='done')
    @patch('feedback_inbox.create_issue', return_value=('issue_opened','app #1','https://github.com/angelospk/athens-transit-app/issues/1'))
    @patch('feedback_inbox.classify', return_value='location')
    def test_approval_scope(self, classify, create, status):
        item, = app.process(self.data, {})
        key = item[1]
        old = [key, '2', 'review', 'location', '', 'create wrong', 'app', 'Title', 'Body', '', '']
        self.data['queues'][0].append(old)
        self.assertEqual(app.process(self.data, {})[0][3], 'check_decision')
        create.assert_not_called()
        old[5] = 'create ' + key
        update, = app.process(self.data, {})
        create.assert_called_once_with(key, 'app', 'Title', 'Body')
        old[-1] = update[-1]
        self.assertEqual(app.process(self.data, {})[0][3], 'done')
        self.assertEqual(create.call_count, 1)

    @patch('feedback_inbox.command')
    def test_uncertain_create(self, command):
        with tempfile.TemporaryDirectory() as folder, patch.object(Path, 'home', return_value=Path(folder)):
            command.side_effect = [TimeoutError, json.dumps([[]])]
            with self.assertRaises(TimeoutError):
                app.create_issue('abc', 'web', 'Title', 'Body')
            self.assertEqual(app.create_issue('abc', 'web', 'Title', 'Body')[0], 'check_request')
            self.assertIn('--slurp', command.call_args.args)

    def test_reject_foreign_link(self):
        self.assertEqual(app.issue_status('https://github.com/other/account/issues/1'), 'invalid_link')

    @patch('feedback_inbox.command')
    def test_deleted_issue(self, command):
        command.side_effect = app.subprocess.CalledProcessError(1, 'gh', stderr='gh: Not Found (HTTP 404)')
        self.assertEqual(app.issue_status('https://github.com/angelospk/staseis-map/issues/1'), 'invalid_link')

    @patch('feedback_inbox.classify', return_value='location')
    def test_agent_state_and_human_decision(self, classify):
        item, = app.process(self.data, {})
        key = item[1]
        row = [key, '2', 'agent_queued', 'Waiting for provider', '', '', '', '', '', '', '']
        self.data['queues'][0].append(row)
        preserved = app.process(self.data, {})[0]
        self.assertEqual(preserved[3:5], ['agent_queued', 'Waiting for provider'])
        row[2], row[3] = 'needs_decision', 'Needs decision'
        row[5] = 'archive'
        archived = app.process(self.data, {})[0]
        self.assertEqual(archived[3], 'archived')
        classify.reset_mock()
        row[5] = ''
        row[2], row[3] = 'pr_review', 'app PR #123'
        app.process(self.data, {})
        classify.assert_not_called()

    @patch('feedback_inbox.classify', side_effect=TimeoutError)
    @patch('feedback_inbox.stop_check', side_effect=TimeoutError)
    @patch('feedback_inbox.issue_status', side_effect=TimeoutError)
    @patch('feedback_inbox.create_issue', side_effect=TimeoutError)
    def test_isolate_failed_rows(self, create, status, check, classify):
        self.data['source'].extend([['2', 'second', '', '', False], ['3', 'third', '', '', False],
                                    ['4', '#stopfix stop=123 lat=37 lon=23 dev=a', '', '', False]])
        items = app.process(self.data, {})
        for item in items:
            self.assertRegex(item[1], '^[a-f0-9]{16}$')
        self.assertEqual(items[0][4], 'other')
        a, b = [item[1] for item in items[:2]]
        self.data['queues'][0] = [
            [a, '2', 'review', 'other', '', 'create ' + a, 'app', 'Title', 'Body', '', ''],
            [b, '3', 'review', 'other', '', '', '', '', '', 'link', '']]
        self.assertEqual([u[3] for u in app.process(self.data, {})],
                         ['create_failed', 'check_failed', 'review', 'audit_failed'])

    @patch('feedback_inbox.classify', return_value='location')
    def test_agent_status_is_preserved_until_human_decides(self, classify):
        item, = app.process(self.data, {})
        key = item[1]
        old = [key, '2', 'investigating', 'location t3:abc-123', '', '', '', '', '', '', '']
        self.data['queues'][0].append(old)
        update, = app.process(self.data, {})
        self.assertEqual(update[3], 'investigating')
        self.assertEqual(update[4], 'location t3:abc-123')
        old[5] = 'archive'
        update, = app.process(self.data, {})
        self.assertEqual(update[3], 'archived')

    @patch('feedback_inbox.classify_local')
    @patch('feedback_inbox.classify_gemini', return_value='arrivals')
    def test_cloud_topic_used_before_local(self, gemini, local):
        self.assertEqual(app.classify('some private report'), 'arrivals')
        local.assert_not_called()

    @patch('feedback_inbox.classify_local', return_value='other')
    @patch('feedback_inbox.classify_gemini', side_effect=TimeoutError)
    def test_local_topic_is_last_resort(self, gemini, local):
        self.assertEqual(app.classify('some private report'), 'other')
        local.assert_called_once_with('some private report')

    @patch('feedback_inbox.classify_local')
    def test_agent_mode_does_not_call_local_model(self, local):
        with patch.dict(os.environ, {'FEEDBACK_AGENT': '1'}):
            item, = app.process(self.data, {})
        self.assertEqual(item[3:5], ['review', 'queued'])
        local.assert_not_called()

    @patch('feedback_inbox.classify', return_value='location')
    def test_agent_mode_env_is_strict(self, classify):
        for value in ('0', 'false', 'no', ''):
            with self.subTest(value=value), patch.dict(
                    os.environ, {'FEEDBACK_AGENT': value}):
                self.assertFalse(app.agent_mode())
        for value in ('1', 'true', 'TRUE', 'yes', ' Yes '):
            with self.subTest(value=value), patch.dict(
                    os.environ, {'FEEDBACK_AGENT': value}):
                self.assertTrue(app.agent_mode())
        with patch.dict(os.environ, {'FEEDBACK_AGENT': '0'}):
            item, = app.process(self.data, {})
        self.assertEqual(item[3:5], ['review', 'location'])
        classify.assert_called_once()

    def test_classifier_allowlist_excludes_cli_agents(self):
        self.assertFalse(hasattr(app, 'classify_codex'))
        self.assertFalse(hasattr(app, 'classify_deepseek'))
        called_cmds = []

        def fake_run(args, **kwargs):
            called_cmds.append((list(args), kwargs.get('env')))
            raise TimeoutError('gemini unavailable')

        with patch('feedback_inbox.subprocess.run', side_effect=fake_run), \
                patch('feedback_inbox.post', return_value={'response': '{"topic":"stability"}'}):
            topic = app.classify('App freezes on line 040')
        self.assertEqual(topic, 'stability')
        for cmd, _ in called_cmds:
            self.assertNotIn('codex', cmd[0])
            self.assertNotIn('opencode', cmd[0])

    @patch('feedback_inbox.classify_local', return_value='arrivals')
    @patch('feedback_inbox.subprocess.run')
    def test_empty_gemini_candidates_falls_back_to_local(self, run, local):
        run.return_value = app.subprocess.CompletedProcess([], 0, '{"candidates": []}', '')
        self.assertEqual(app.classify('private report'), 'arrivals')
        local.assert_called_once_with('private report')

    def test_investigate_decision_is_preserved(self):
        with patch.dict(os.environ, {'FEEDBACK_AGENT': '1'}):
            item, = app.process(self.data, {})
        key = item[1]
        row = [key, '2', 'review', 'queued', '', f'investigate {key}', '', '', '', '', '']
        self.data['queues'][0].append(row)
        update, = app.process(self.data, {})
        self.assertEqual(update[3], 'review')
        row[2], row[3] = 'investigating', 'T3 thr-1'
        update, = app.process(self.data, {})
        self.assertEqual(update[3:5], ['investigating', 'T3 thr-1'])
        row[6] = 'app'
        update, = app.process(self.data, {})
        self.assertEqual(update[3], 'check_decision')

    def test_subprocesses_strip_inbox_secrets(self):
        secret_env = {'INBOX_KEY': 'super-secret-key', 'INBOX_URL': 'https://script.google.com/macros/s/abc/exec',
                      'PATH': os.environ.get('PATH', '')}
        with patch.dict(os.environ, secret_env, clear=True):
            with patch('feedback_inbox.subprocess.run',
                       return_value=app.subprocess.CompletedProcess([], 0, '{"candidates": [{"content": {"parts": [{"text": "arrivals"}]}}]}', '')) as run:
                self.assertEqual(app.classify_gemini('bus late'), 'arrivals')
                env = run.call_args.kwargs['env']
                self.assertNotIn('INBOX_KEY', env)
                self.assertNotIn('INBOX_URL', env)
            with patch('feedback_inbox.subprocess.run',
                       return_value=app.subprocess.CompletedProcess([], 0, '{}', '')) as run:
                app.stop_check([('#stopfix stop=1 lat=37 lon=23 dev=a', False)])
                env = run.call_args.kwargs['env']
                self.assertNotIn('INBOX_KEY', env)
                self.assertNotIn('INBOX_URL', env)
            with patch('feedback_inbox.subprocess.run',
                       return_value=app.subprocess.CompletedProcess([], 0, 'ok', '')) as run:
                app.command('gh', 'api', 'repos/angelospk/athens-transit-app/issues/1')
                env = run.call_args.kwargs['env']
                self.assertNotIn('INBOX_KEY', env)
                self.assertNotIn('INBOX_URL', env)
