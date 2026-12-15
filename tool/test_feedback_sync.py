import json
import unittest
from unittest.mock import patch

import feedback_sync as sync


class FeedbackTest(unittest.TestCase):
    def setUp(self):
        self.rows = [sync.COLUMNS[:4], ['1', 'GPS private@example.org', 'secret', 'app/private']]

    def test_private_sheet(self):
        with patch('urllib.request.urlopen') as fetch:
            fetch.return_value.__enter__.return_value.read.return_value = json.dumps(
                {'values': self.rows}).encode()
            rows = sync.read_sheet('token')
            request = fetch.call_args.args[0]
            self.assertEqual(request.get_header('Authorization'), 'Bearer token')
            self.assertIn('Feedback!A:D', request.full_url)
            self.assertEqual(rows[0]['Κείμενο'], 'GPS private@example.org')

    def test_fail_closed(self):
        for bad in ([], [['wrong']], [sync.COLUMNS[:4], ['1']]):
            with self.assertRaises(ValueError):
                sync.parse_rows(bad)

    def test_group_and_redact(self):
        rows = sync.parse_rows(self.rows + self.rows[1:] + [
            ['2', 'gps', 'other', 'app/'],
            ['3', '#stopfix stop=XYZ lat=37.91 lon=23.92', 'v', '/'],
            ['4', 'test row', 'v', '/']])
        pending = sync.triage(rows, {})
        self.assertEqual(len(pending), 3)
        body = sync.summary(pending)
        self.assertIn('Location · 2', body)
        self.assertIn('Stop pin · 1', body)
        for private in ('XYZ', '37.91', 'app/private', 'secret', 'GPS', '@'):
            self.assertNotIn(private, body)
        self.assertEqual(sync.triage(rows[::-1], pending), {})

    def test_recover_after_failed_push(self):
        pending = sync.triage(sync.parse_rows(self.rows), {})
        comment = {'user': {'login': 'github-actions[bot]'}, 'body': sync.summary(pending)}
        self.assertEqual(sync.posted_keys([comment]), set(pending))
        comment['user']['login'] = 'someone'
        self.assertFalse(sync.posted_keys([comment]))

    @patch('feedback_sync.subprocess.run')
    def test_post_retry_and_next_poll(self, run):
        rows = sync.parse_rows(self.rows)
        state = {'seen': {}, 'last_post': 'baseline'}
        run.return_value.stdout = '[[]]'
        self.assertTrue(sync.sync(rows, state, {}, 'owner/repo', 74, False))
        self.assertEqual(run.call_count, 2)
        body = run.call_args.kwargs['input']
        self.assertNotIn('private@example.org', body)
        run.reset_mock()
        run.return_value.stdout = json.dumps([[{'user': {'login': 'github-actions[bot]'}, 'body': body}]])
        retry = {'seen': {}, 'last_post': 'baseline'}
        self.assertTrue(sync.sync(rows, retry, {}, 'owner/repo', 74, False))
        self.assertFalse(sync.sync(rows, retry, {}, 'owner/repo', 74, False))
        self.assertEqual(run.call_count, 2)
        self.assertTrue(all(call.args[0][1] == "api" for call in run.call_args_list))
        self.assertEqual(retry['seen'].keys(), state['seen'].keys())

    @patch('feedback_sync.subprocess.run')
    def test_failed_comment_keeps_pending(self, run):
        state = {'seen': {}}
        run.side_effect = [sync.subprocess.CompletedProcess([], 0, '[[]]'),
                           sync.subprocess.CalledProcessError(1, 'gh')]
        with self.assertRaises(sync.subprocess.CalledProcessError):
            sync.sync(sync.parse_rows(self.rows), state, {}, 'owner/repo', 74, False)
        self.assertEqual(state, {'seen': {}})

    @patch('feedback_sync.subprocess.run')
    def test_status_reverts_after_failed_push(self, run):
        digest = 'da39a3ee5e6b4b0d'  # empty status table
        state = {'seen': {}, 'status_hash': digest}
        run.return_value.stdout = json.dumps([[
            {'user': {'login': 'github-actions[bot]'}, 'body': f'<!-- feedback-status:{key} -->'}
            for key in [digest, '0123456789abcdef']]])
        self.assertTrue(sync.sync([], state, {}, 'owner/repo', 74, False))
        self.assertIn(f'<!-- feedback-status:{digest} -->', run.call_args.kwargs['input'])
