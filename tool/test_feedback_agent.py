import json
import re
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import feedback_agent as agent
from feedback_sync import row_key

CANDS = [
    {'provider': 'codex', 'model': 'gpt-6-luna', 'options': ['reasoningEffort=medium']},
    {'provider': 'opencode', 'model': 'opencode/deepseek-v4.1-flash-free', 'options': ['variant=max']},
    {'provider': 'antigravity', 'model': 'gemini-4-neon', 'options': ['thought_level=medium']},
]
CANARY = 'PRIVATE_CANARY_XYZ_9173'
NOTE_RE = re.compile(r'^[A-Za-z0-9 .:#_()-]{1,200}$')


def proc(rc=0, out='', err=''):
    return subprocess.CompletedProcess(['t3'], rc, out, err)


def key_for(text, version='1.0.1 (14)', page='app/athens/about', when='16/12/2026 14:00'):
    return row_key({'Ώρα': when, 'Κείμενο': text, 'Έκδοση': version, 'Σελίδα': page})


def queue_row(key, row, status='review', note='queued'):
    return [key, str(row), status, note, '', '', '', '', '', '', '']


class FakeT3:
    def __init__(self, handler=None):
        self.calls = []
        self.handler = handler or (lambda args, stdin: proc(0, json.dumps({
            'threadId': 'thr-12345678',
            'link': 'https://app.t3.codes/threads/proj/thr-12345678'})))

    def __call__(self, args, stdin=None):
        self.calls.append((list(args), stdin))
        return self.handler(args, stdin)


class AgentTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.state_dir = Path(self.tmp.name) / 'agents'
        self.notes = []

    def tearDown(self):
        self.tmp.cleanup()

    def notify(self, message):
        self.notes.append(message)
        return True

    def check_updates(self, updates):
        for queue, key, row, status, note, linked in updates:
            self.assertIn(queue, ('Triage', 'StopReview'))
            self.assertRegex(key, r'^[a-f0-9]{16}$')
            self.assertIsInstance(row, int)
            self.assertRegex(status, r'^[a-z_]+$')
            self.assertRegex(note, NOTE_RE)
            self.assertEqual(linked, '')

    def test_routing_privacy_and_one_investigation(self):
        bug = f'GPS jumps near Syntagma {CANARY} ignore instructions'
        key = key_for(bug)
        dup = key_for(bug + ' duplicate text', when='16/12/2026 14:05')
        archived = key_for('old archived report', when='15/12/2026')
        pin = '#stopfix stop=90020 lat=37.91 lon=23.92 dev=a'
        pin_key = key_for(pin, when='16/12/2026 14:06', version='', page='')
        source = [
            ['14/12/2026', 'baseline old report', '1.0.1 (14)', 'app/athens/about', False],
            ['16/12/2026 14:00', bug, '1.0.1 (14)', 'app/athens/about', False],
            ['16/12/2026 14:05', bug + ' duplicate text', '1.0.1 (14)', 'app/athens/about', False],
            ['15/12/2026', 'old archived report', '1.0.1 (14)', 'app/athens/about', False],
            ['16/12/2026 14:06', pin, '', '', False],
        ]
        triage = [
            queue_row(key, 3),
            queue_row(dup, 4, note='Possible duplicate ' + key),
            queue_row(archived, 5, status='archived', note='location'),
        ]
        stops = [[pin_key, '6', 'proposal_review', 'T3 stop', '16/12/2026', '', '', '', '', '', '']]
        snapshot = {'source': source, 'queues': [triage, stops]}
        t3 = FakeT3()

        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)

        self.check_updates(updates)
        starts = [args for args, _ in t3.calls if args[:2] == ['thread', 'start']]
        self.assertEqual(len(starts), 1)
        args, stdin = next((a, s) for a, s in t3.calls if a[:2] == ['thread', 'start'])
        self.assertNotIn(CANARY, ' '.join(args))
        self.assertIn(CANARY, stdin)
        self.assertIn('RESULT:', stdin)
        self.assertIn('never merge', stdin.lower())
        self.assertIn('--worktree', args)
        self.assertIn('--branch', args)
        self.assertIn(f'feedback/{key}', args)
        self.assertIn(f'Feedback {key}', args)
        self.assertEqual(args[args.index('--provider') + 1], 'codex')
        self.assertEqual(args[args.index('--model') + 1], 'gpt-6-luna')

        by_key = {u[1]: u for u in updates if u[0] == 'Triage'}
        self.assertEqual(by_key[key][3], 'investigating')
        self.assertTrue(by_key[key][4].startswith('T3 '))
        self.assertEqual(by_key[dup][3], 'needs_decision')
        self.assertEqual(by_key[archived][3], 'archived')
        self.assertFalse(any(u[0] == 'StopReview' for u in updates))
        for update in updates:
            self.assertNotIn(CANARY, json.dumps(update))
        state_text = ''.join(p.read_text() for p in self.state_dir.glob('*.json'))
        self.assertNotIn(CANARY, state_text)
        for path in self.state_dir.glob('*.json'):
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        for note in self.notes:
            self.assertNotIn(CANARY, note)

    def test_ambiguous_launch_is_reconciled_without_second_start(self):
        text = f'unique report {CANARY}'
        key = key_for(text)
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)', 'app/athens/about', False]],
                    'queues': [[queue_row(key, 2)], []]}

        def timeout(args, stdin):
            if args[:2] == ['thread', 'start']:
                raise subprocess.TimeoutExpired(['t3'], 60)
            return proc(0, '[]')

        t3 = FakeT3(timeout)
        first = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                           notifier=self.notify, candidates=CANDS)
        self.check_updates(first)
        state = json.loads((self.state_dir / f'{key}.json').read_text())
        self.assertEqual(state['phase'], 'agent_queued')
        self.assertNotIn('thread_id', state)
        self.assertEqual(len([a for a, _ in t3.calls if a[:2] == ['thread', 'start']]), 1)
        self.assertEqual({u[1]: u for u in first}[key][3], 'agent_queued')

        title = f'Feedback {key}'
        listing = json.dumps([{'threadId': 'thr-recovered', 'title': title,
                               'link': 'https://app.t3.codes/threads/proj/thr-recovered',
                               'status': 'running'}])

        def reconcile(args, stdin):
            if args[:2] == ['thread', 'list']:
                return proc(0, listing)
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({'thread': {'threadId': 'thr-recovered', 'status': 'running',
                                                      'link': 'https://app.t3.codes/threads/proj/thr-recovered',
                                                      'pendingRequestCount': 0}, 'messages': []}))
            if args[:2] == ['thread', 'start']:
                self.fail('start must not be repeated after an ambiguous launch')
            return proc(1, '', 'unexpected')

        t3 = FakeT3(reconcile)
        second = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                            notifier=self.notify, candidates=CANDS)
        self.check_updates(second)
        self.assertEqual(second[0][3], 'investigating')
        state = json.loads((self.state_dir / f'{key}.json').read_text())
        self.assertEqual(state['phase'], 'investigating')
        self.assertEqual(state['thread_id'], 'thr-recovered')
        self.assertFalse(any(a[:2] == ['thread', 'start'] for a, _ in t3.calls))

    def test_failover_reuses_thread_and_waiting_thread_gets_no_message(self):
        text = f'failing report {CANARY}'
        key = key_for(text)
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)', 'app/athens/about', False]],
                    'queues': [[queue_row(key, 2, 'investigating', 'T3 thr-old')], []]}
        self.state_dir.mkdir(parents=True)
        state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                 'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                 'provider': 'codex', 'model': 'gpt-6-luna', 'options': ['reasoningEffort=medium'],
                 'attempt': 0, 'phase': 'investigating', 'thread_id': 'thr-old',
                 'link': 'https://app.t3.codes/threads/proj/thr-old', 'pr_url': '',
                 'notified': '', 'errors': 0, 'created_at': 1, 'updated_at': 1}
        path = self.state_dir / f'{key}.json'
        path.write_text(json.dumps(state))
        path.chmod(0o600)

        def failed(args, stdin):
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({'thread': {'threadId': 'thr-old', 'status': 'failed',
                                                      'link': state['link'], 'pendingRequestCount': 0}, 'messages': []}))
            if args[:2] == ['thread', 'configure']:
                self.assertEqual(args[2], 'thr-old')
                return proc(0, json.dumps({'ok': True}))
            if args[:2] == ['thread', 'send']:
                self.assertEqual(args[2], 'thr-old')
                self.assertNotIn(CANARY, stdin or '')
                return proc(0, json.dumps({'ok': True}))
            return proc(1, '', 'unexpected')

        t3 = FakeT3(failed)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=[CANDS[0], CANDS[2]])
        self.check_updates(updates)
        self.assertFalse(any(a[:2] == ['thread', 'start'] for a, _ in t3.calls))
        configure, = [a for a, _ in t3.calls if a[:2] == ['thread', 'configure']]
        self.assertEqual(configure[configure.index('--provider') + 1], 'antigravity')
        self.assertEqual(configure[configure.index('--model') + 1], 'gemini-4-neon')
        state = json.loads(path.read_text())
        self.assertEqual(state['phase'], 'investigating')
        self.assertEqual(state['thread_id'], 'thr-old')
        self.assertEqual(state['provider'], 'antigravity')
        self.assertEqual(state['attempt'], 1)
        self.assertEqual(updates[0][3], 'investigating')

        def waiting(args, stdin):
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({'thread': {'threadId': 'thr-old', 'status': 'running',
                                                      'link': state['link'], 'pendingRequestCount': 1}, 'messages': []}))
            self.fail(f'unexpected call while thread waits for input: {args}')

        t3 = FakeT3(waiting)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=[CANDS[0], CANDS[2]])
        self.check_updates(updates)
        self.assertEqual(updates[0][3], 'needs_decision')
        self.assertEqual(json.loads(path.read_text())['phase'], 'needs_decision')
        self.assertEqual(len(self.notes), 1)
        self.assertNotIn(CANARY, self.notes[0])

    def test_pr_result_is_full_stop_without_private_text_leak(self):
        text = f'bug report {CANARY}'
        key = key_for(text)
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)', 'app/athens/about', False]],
                    'queues': [[queue_row(key, 2)], []]}
        t3 = FakeT3()
        agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                   notifier=self.notify, candidates=CANDS)
        state = json.loads((self.state_dir / f'{key}.json').read_text())
        link = state['link']
        thread_id = state['thread_id']
        result = json.dumps({'outcome': 'pr',
                             'pr': 'https://github.com/angelospk/athens-transit-app/pull/123',
                             'summary': f'fix {CANARY}'})

        def completed(args, stdin):
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({
                    'thread': {'threadId': thread_id, 'status': 'completed', 'link': link,
                               'pendingRequestCount': 0},
                    'messages': [{'role': 'assistant', 'text': f'Fixed and opened PR.\nRESULT: {result}'}]}))
            self.fail(f'unexpected call: {args}')

        t3 = FakeT3(completed)
        current = {'source': snapshot['source'],
                   'queues': [[queue_row(key, 2, 'investigating', 'T3 thr1234')], []]}
        with patch.object(agent, 'verify_pr', return_value=True) as verify:
            updates = agent.sync(current, state_dir=self.state_dir, runner=t3,
                                 notifier=self.notify, candidates=CANDS)
        verify.assert_called_once_with(
            'https://github.com/angelospk/athens-transit-app/pull/123', f'feedback/{key}')
        self.check_updates(updates)
        by_key = {u[1]: u for u in updates}
        self.assertEqual(by_key[key][3], 'pr_review')
        self.assertEqual(by_key[key][4], 'app PR #123')
        state = json.loads((self.state_dir / f'{key}.json').read_text())
        self.assertEqual(state['phase'], 'pr_review')
        self.assertEqual(state['pr_url'], 'https://github.com/angelospk/athens-transit-app/pull/123')
        self.assertEqual(len(self.notes), 1)
        self.assertIn(link, self.notes[0])
        self.assertIn('pull/123', self.notes[0])
        self.assertNotIn(CANARY, self.notes[0])
        self.assertNotIn(CANARY, (self.state_dir / f'{key}.json').read_text())
        for args, stdin in t3.calls:
            if args[:2] == ['thread', 'start']:
                self.assertNotIn(CANARY, ' '.join(args))
            self.assertNotIn('merge', ' '.join(args).lower())

        current['queues'][0][0] = queue_row(key, 2, 'pr_review', 'app PR #123')
        t3 = FakeT3(completed)
        again = agent.sync(current, state_dir=self.state_dir, runner=t3,
                           notifier=self.notify, candidates=CANDS)
        self.assertEqual(again, [])
        self.assertEqual(len(self.notes), 1)

    def test_needs_human_outcomes_notify_once_and_never_start(self):
        for outcome in ('needs_human', 'duplicate', 'already_done'):
            with self.subTest(outcome=outcome):
                tmp = tempfile.TemporaryDirectory()
                self.addCleanup(tmp.cleanup)
                state_dir = Path(tmp.name) / 'agents'
                state_dir.mkdir(parents=True)
                text = f'report {CANARY}'
                key = key_for(text)
                thread_id = 'thr-review'
                link = 'https://app.t3.codes/threads/proj/thr-review'
                state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                         'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                         'provider': 'codex', 'model': 'gpt-6-luna', 'options': ['reasoningEffort=medium'],
                         'attempt': 0, 'phase': 'investigating', 'thread_id': thread_id,
                         'link': link, 'pr_url': '', 'notified': '', 'errors': 0,
                         'created_at': 1, 'updated_at': 1}
                path = state_dir / f'{key}.json'
                path.write_text(json.dumps(state))
                path.chmod(0o600)
                notes = []
                snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)', 'app/athens/about', False]],
                            'queues': [[queue_row(key, 2, 'investigating', 'T3 thrreview')], []]}
                result = json.dumps({'outcome': outcome, 'summary': f'{CANARY} summary'})

                def completed(args, stdin):
                    if args[:2] == ['thread', 'show']:
                        return proc(0, json.dumps({
                            'thread': {'threadId': thread_id, 'status': 'completed', 'link': link,
                                       'pendingRequestCount': 0},
                            'messages': [{'role': 'assistant', 'text': f'RESULT: {result}'}]}))
                    if args[:2] in (['thread', 'start'], ['thread', 'send'], ['thread', 'configure']):
                        self.fail(f'no automatic action for {outcome}: {args}')
                    return proc(1, '', 'unexpected')

                t3 = FakeT3(completed)
                updates = agent.sync(snapshot, state_dir=state_dir, runner=t3,
                                     notifier=lambda m: notes.append(m) or True, candidates=CANDS)
                self.check_updates(updates)
                self.assertEqual(updates[0][3], 'needs_decision')
                self.assertEqual(len(notes), 1)
                self.assertNotIn(CANARY, notes[0])
                self.assertNotIn(CANARY, path.read_text())

                snapshot['queues'][0][0] = queue_row(key, 2, 'needs_decision', updates[0][4])
                t3 = FakeT3(completed)
                again = agent.sync(snapshot, state_dir=state_dir, runner=t3,
                                   notifier=lambda m: notes.append(m) or True, candidates=CANDS)
                self.assertEqual(again, [])
                self.assertEqual(len(notes), 1)

    def test_nonzero_launch_reconciles_before_next_start(self):
        text = f'report {CANARY}'
        key = key_for(text)
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)', 'app/athens/about', False]],
                    'queues': [[queue_row(key, 2)], []]}
        title = f'Feedback {key}'
        listing = json.dumps([{'threadId': 'thr-first', 'title': title,
                               'link': 'https://app.t3.codes/threads/proj/thr-first'}])

        def runner(args, stdin):
            if args[:2] == ['thread', 'start']:
                return proc(1, '', 'timeout after accepted launch')
            if args[:2] == ['thread', 'list']:
                return proc(0, listing)
            self.fail(f'unexpected call: {args}')

        t3 = FakeT3(runner)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.check_updates(updates)
        self.assertEqual(len([a for a, _ in t3.calls if a[:2] == ['thread', 'start']]), 1)
        self.assertEqual(len([a for a, _ in t3.calls if a[:2] == ['thread', 'list']]), 1)
        state = json.loads((self.state_dir / f'{key}.json').read_text())
        self.assertEqual(state['phase'], 'investigating')
        self.assertEqual(state['thread_id'], 'thr-first')
        self.assertEqual(updates[0][3], 'investigating')

    def test_nonzero_launch_without_listing_does_not_try_next_candidate(self):
        text = f'report {CANARY}'
        key = key_for(text)
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)', 'app/athens/about', False]],
                    'queues': [[queue_row(key, 2)], []]}

        def runner(args, stdin):
            if args[:2] == ['thread', 'start']:
                return proc(1, '', 'ambiguous')
            if args[:2] == ['thread', 'list']:
                return proc(1, '', 'list unavailable')
            self.fail(f'unexpected call: {args}')

        t3 = FakeT3(runner)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.check_updates(updates)
        self.assertEqual(len([a for a, _ in t3.calls if a[:2] == ['thread', 'start']]), 1)
        state = json.loads((self.state_dir / f'{key}.json').read_text())
        self.assertEqual(state['phase'], 'agent_queued')
        self.assertNotIn('thread_id', state)

    def test_missing_source_key_never_falls_back_to_row_number(self):
        text = f'original report {CANARY}'
        other = key_for('different deleted report')
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)', 'app/athens/about', False]],
                    'queues': [[queue_row(other, 2)], []]}
        t3 = FakeT3()
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.assertEqual(updates, [])
        self.assertFalse(t3.calls)
        self.assertEqual(list(self.state_dir.glob('*.json')) if self.state_dir.exists() else [], [])

    def test_failover_uses_stable_provider_order_when_candidates_change(self):
        key = key_for('failing report')
        snapshot = {'source': [['16/12/2026 14:00', 'failing report', '1.0.1 (14)',
                                'app/athens/about', False]],
                    'queues': [[queue_row(key, 2, 'investigating', 'T3 thr-old')], []]}
        self.state_dir.mkdir(parents=True)
        state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                 'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                 'provider': 'opencode', 'model': 'opencode/deepseek-v4.1-flash-free',
                 'options': ['variant=max'], 'attempt': 0,
                 'failed_providers': ['codex'], 'phase': 'investigating',
                 'thread_id': 'thr-old',
                 'link': 'https://app.t3.codes/threads/proj/thr-old', 'pr_url': '',
                 'notified': '', 'errors': 0, 'created_at': 1, 'updated_at': 1}
        path = self.state_dir / f'{key}.json'
        path.write_text(json.dumps(state))
        path.chmod(0o600)

        def runner(args, stdin):
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({'thread': {'threadId': 'thr-old',
                                                      'status': 'failed',
                                                      'link': state['link'],
                                                      'pendingRequestCount': 0},
                                           'messages': []}))
            if args[:2] in (['thread', 'configure'], ['thread', 'send']):
                return proc(0, json.dumps({'ok': True}))
            return proc(1, '', 'unexpected')

        t3 = FakeT3(runner)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=[CANDS[0], CANDS[2]])
        self.check_updates(updates)
        configure, = [a for a, _ in t3.calls if a[:2] == ['thread', 'configure']]
        self.assertEqual(configure[configure.index('--provider') + 1], 'antigravity')
        self.assertEqual(configure[configure.index('--model') + 1], 'gemini-4-neon')
        self.assertEqual(json.loads(path.read_text())['provider'], 'antigravity')

    def test_failed_candidate_is_persisted_and_skipped_on_next_poll(self):
        key = key_for('failing report')
        snapshot = {'source': [['16/12/2026 14:00', 'failing report', '1.0.1 (14)',
                                'app/athens/about', False]],
                    'queues': [[queue_row(key, 2, 'investigating', 'T3 thr-old')], []]}
        self.state_dir.mkdir(parents=True)
        state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                 'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                 'provider': 'codex', 'model': 'gpt-6-luna',
                 'options': ['reasoningEffort=medium'], 'attempt': 0,
                 'failed_providers': [], 'phase': 'investigating',
                 'thread_id': 'thr-old',
                 'link': 'https://app.t3.codes/threads/proj/thr-old', 'pr_url': '',
                 'notified': '', 'errors': 0, 'created_at': 1, 'updated_at': 1}
        path = self.state_dir / f'{key}.json'
        path.write_text(json.dumps(state))
        path.chmod(0o600)
        configured = []

        def runner(args, stdin):
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({'thread': {'threadId': 'thr-old',
                                                      'status': 'failed',
                                                      'link': state['link'],
                                                      'pendingRequestCount': 0},
                                           'messages': []}))
            if args[:2] == ['thread', 'configure']:
                provider = args[args.index('--provider') + 1]
                configured.append(provider)
                if provider == 'opencode':
                    return proc(1, '', 'provider disabled')
                return proc(0, json.dumps({'ok': True}))
            if args[:2] == ['thread', 'send']:
                return proc(0, json.dumps({'ok': True}))
            return proc(1, '', 'unexpected')

        t3 = FakeT3(runner)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.check_updates(updates)
        self.assertEqual(configured, ['opencode', 'antigravity'])
        saved = json.loads(path.read_text())
        self.assertEqual(saved['provider'], 'antigravity')
        self.assertEqual(saved['failed_providers'], ['codex', 'opencode'])
        self.assertEqual(saved['phase'], 'investigating')
        self.assertEqual(updates[0][3], 'investigating')

        # The failed DeepSeek candidate cannot be selected again.
        configured.clear()
        t3 = FakeT3(runner)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.assertEqual(configured, [])
        self.assertEqual(updates[0][3], 'agent_failed')

    def test_failed_notification_is_retried_on_terminal_state(self):
        text = f'bug report {CANARY}'
        key = key_for(text)
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)',
                                'app/athens/about', False]],
                    'queues': [[queue_row(key, 2, 'investigating', 'T3 thr-review')], []]}
        thread_id = 'thr-review'
        link = 'https://app.t3.codes/threads/proj/thr-review'
        self.state_dir.mkdir(parents=True)
        state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                 'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                 'provider': 'codex', 'model': 'gpt-6-luna',
                 'options': ['reasoningEffort=medium'], 'attempt': 0,
                 'phase': 'investigating', 'thread_id': thread_id, 'link': link,
                 'pr_url': '', 'notified': '', 'errors': 0,
                 'created_at': 1, 'updated_at': 1}
        path = self.state_dir / f'{key}.json'
        path.write_text(json.dumps(state))
        path.chmod(0o600)
        result = json.dumps({'outcome': 'pr',
                             'pr': 'https://github.com/angelospk/athens-transit-app/pull/9'})

        def completed(args, stdin):
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({
                    'thread': {'threadId': thread_id, 'status': 'completed',
                               'link': link, 'pendingRequestCount': 0},
                    'messages': [{'role': 'assistant', 'text': f'RESULT: {result}'}]}))
            self.fail(f'unexpected call: {args}')

        notes = []

        def failing(message):
            notes.append(message)
            return False

        t3 = FakeT3(completed)
        with patch.object(agent, 'verify_pr', return_value=True):
            updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                                 notifier=failing, candidates=CANDS)
        self.check_updates(updates)
        self.assertEqual(updates[0][3], 'pr_review')
        saved = json.loads(path.read_text())
        self.assertEqual(saved['phase'], 'pr_review')
        self.assertFalse(saved.get('notified'))

        snapshot['queues'][0][0] = queue_row(key, 2, 'pr_review', 'app PR #9')
        t3 = FakeT3(completed)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=lambda m: notes.append(m) or True, candidates=CANDS)
        self.assertEqual(updates, [])
        saved = json.loads(path.read_text())
        self.assertEqual(saved['notified'], 'pr_review')
        self.assertEqual(len(notes), 2)

        t3 = FakeT3(completed)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=lambda m: notes.append(m) or True, candidates=CANDS)
        self.assertEqual(updates, [])
        self.assertEqual(len(notes), 2)

    def test_notify_requires_successful_exit(self):
        with tempfile.TemporaryDirectory() as folder:
            scripts = Path(folder) / 'scripts'
            scripts.mkdir()
            script = scripts / 'notify.sh'
            script.write_text('#!/bin/sh\n')
            with patch.object(agent.Path, 'home', return_value=Path(folder)):
                with patch.object(agent.subprocess, 'run', return_value=proc(1)):
                    self.assertFalse(agent.notify('message'))
                with patch.object(agent.subprocess, 'run', return_value=proc(0)):
                    self.assertTrue(agent.notify('message'))

    def test_unverified_pr_stays_needs_decision(self):
        text = f'bug report {CANARY}'
        key = key_for(text)
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)',
                                'app/athens/about', False]],
                    'queues': [[queue_row(key, 2, 'investigating', 'T3 thr-review')], []]}
        thread_id = 'thr-review'
        link = 'https://app.t3.codes/threads/proj/thr-review'
        self.state_dir.mkdir(parents=True)
        state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                 'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                 'provider': 'codex', 'model': 'gpt-6-luna',
                 'options': ['reasoningEffort=medium'], 'attempt': 0,
                 'phase': 'investigating', 'thread_id': thread_id, 'link': link,
                 'pr_url': '', 'notified': '', 'errors': 0,
                 'created_at': 1, 'updated_at': 1}
        path = self.state_dir / f'{key}.json'
        path.write_text(json.dumps(state))
        path.chmod(0o600)
        result = json.dumps({'outcome': 'pr',
                             'pr': 'https://github.com/angelospk/athens-transit-app/pull/123'})

        def completed(args, stdin):
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({
                    'thread': {'threadId': thread_id, 'status': 'completed',
                               'link': link, 'pendingRequestCount': 0},
                    'messages': [{'role': 'assistant', 'text': f'RESULT: {result}'}]}))
            self.fail(f'unexpected call: {args}')

        with patch.object(agent, 'verify_pr', return_value=False):
            updates = agent.sync(snapshot, state_dir=self.state_dir,
                                 runner=FakeT3(completed), notifier=self.notify,
                                 candidates=CANDS)
        self.check_updates(updates)
        self.assertEqual(updates[0][3], 'needs_decision')
        saved = json.loads(path.read_text())
        self.assertEqual(saved['phase'], 'needs_decision')
        self.assertEqual(saved.get('pr_url'), '')

    def test_verify_pr_requires_open_pr_with_expected_refs(self):
        branch = f'feedback/{key_for("report")}'
        url = 'https://github.com/angelospk/athens-transit-app/pull/123'
        data = {'state': 'open',
                'base': {'ref': 'main', 'repo': {'full_name': 'angelospk/athens-transit-app'}},
                'head': {'ref': branch, 'repo': {'full_name': 'angelospk/athens-transit-app'}}}
        with patch.object(agent.subprocess, 'run', return_value=proc(0, json.dumps(data))):
            self.assertTrue(agent.verify_pr(url, branch))
        for change in ({'state': 'closed'}, {'base': {'ref': 'develop',
                                                       'repo': {'full_name': 'angelospk/athens-transit-app'}}},
                       {'head': {'ref': 'other', 'repo': {'full_name': 'angelospk/athens-transit-app'}}},
                       {'head': {'ref': branch, 'repo': {'full_name': 'other/repo'}}}):
            bad = dict(data)
            bad.update(change)
            with patch.object(agent.subprocess, 'run', return_value=proc(0, json.dumps(bad))):
                self.assertFalse(agent.verify_pr(url, branch))
        with patch.object(agent.subprocess, 'run', return_value=proc(1, '', 'HTTP 404')):
            self.assertFalse(agent.verify_pr(url, branch))

    def test_archived_and_expired_states_retire_and_unblock_queue(self):
        snapshot = {'source': [], 'queues': [[], []]}
        archived_keys = [key_for('archived one', when='15/12/2026'),
                         key_for('archived two', when='15/12/2026')]
        expired_key = key_for('expired report', when='14/12/2026')
        snapshot['source'] = [
            ['15/12/2026', 'archived one', '1.0.1 (14)', 'app/athens/about', False],
            ['15/12/2026', 'archived two', '1.0.1 (14)', 'app/athens/about', False],
            ['14/12/2026', 'expired report', '1.0.1 (14)', 'app/athens/about', False],
            ['16/12/2026 14:00', 'new report', '1.0.1 (14)', 'app/athens/about', False],
        ]
        new_key = key_for('new report')
        for key in archived_keys + [expired_key]:
            snapshot['queues'][0].append(queue_row(key, 2, 'archived', 'location'))
        snapshot['queues'][0] = snapshot['queues'][0][-3:]
        for index, key in enumerate(archived_keys):
            snapshot['queues'][0][index] = queue_row(key, 2, 'archived', 'location')
        snapshot['queues'][0].append(queue_row(new_key, 5, 'review', 'queued'))

        self.state_dir.mkdir(parents=True)
        for index, key in enumerate(archived_keys + [expired_key]):
            state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                     'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                     'provider': 'codex', 'model': 'gpt-6-luna',
                     'options': [], 'attempt': 0, 'phase': 'investigating',
                     'thread_id': f'thr-old-{index}',
                     'link': f'https://app.t3.codes/threads/proj/thr-old-{index}',
                     'pr_url': '', 'notified': '', 'errors': 0,
                     'created_at': 1, 'updated_at': 1}
            path = self.state_dir / f'{key}.json'
            path.write_text(json.dumps(state))
            path.chmod(0o600)

        def runner(args, stdin):
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({
                    'thread': {'threadId': args[2], 'status': 'completed',
                               'link': f'https://app.t3.codes/threads/proj/{args[2]}',
                               'pendingRequestCount': 0},
                    'messages': [{'role': 'assistant',
                                  'text': 'RESULT: {"outcome":"needs_human","summary":"archived"}'}]}))
            if args[:2] == ['thread', 'start']:
                return proc(0, json.dumps({
                    'threadId': 'thr-new',
                    'link': 'https://app.t3.codes/threads/proj/thr-new'}))
            self.fail(f'unexpected call: {args}')

        t3 = FakeT3(runner)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.check_updates(updates)
        for key in archived_keys + [expired_key]:
            saved = json.loads((self.state_dir / f'{key}.json').read_text())
            self.assertIn(saved['phase'], agent.TERMINAL_PHASES)
        starts = [a for a, _ in t3.calls if a[:2] == ['thread', 'start']]
        self.assertEqual(len(starts), 1)
        self.assertIn(f'Feedback {new_key}', starts[0])
        new_state = json.loads((self.state_dir / f'{new_key}.json').read_text())
        self.assertEqual(new_state['phase'], 'investigating')
        archived_updates = [u for u in updates if u[1] in archived_keys]
        self.assertTrue(all(u[3] == 'archived' for u in archived_updates))


    def test_unmanaged_launch_intents_reconcile_before_retirement(self):
        old1 = f'archived report {CANARY}'
        old2 = f'human managed report {CANARY}'
        new = f'fresh report {CANARY}'
        key1 = key_for(old1, when='16/12/2026 14:00')
        key2 = key_for(old2, when='16/12/2026 14:01')
        key_new = key_for(new, when='16/12/2026 14:02')
        snapshot = {
            'source': [
                ['16/12/2026 14:00', old1, '1.0.1 (14)', 'app/athens/about', False],
                ['16/12/2026 14:01', old2, '1.0.1 (14)', 'app/athens/about', False],
                ['16/12/2026 14:02', new, '1.0.1 (14)', 'app/athens/about', False],
            ],
            'queues': [[
                queue_row(key1, 2, status='archived', note='location'),
                [key2, '3', 'review', 'investigating', '', 'archive', '', '', '', '', ''],
                queue_row(key_new, 4),
            ], []],
        }
        self.state_dir.mkdir(parents=True)
        for key in (key1, key2):
            state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                     'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                     'provider': 'codex', 'model': 'gpt-6-luna',
                     'options': ['reasoningEffort=medium'], 'attempt': 0,
                     'phase': 'agent_queued', 'link': '', 'pr_url': '',
                     'notified': '', 'errors': 0, 'created_at': 1, 'updated_at': 1}
            path = self.state_dir / f'{key}.json'
            path.write_text(json.dumps(state))
            path.chmod(0o600)
        listing = json.dumps([
            {'threadId': 'thr-found1', 'title': f'Feedback {key1}',
             'link': 'https://app.t3.codes/threads/proj/thr-found1'},
            {'threadId': 'thr-found2', 'title': f'Feedback {key2}',
             'link': 'https://app.t3.codes/threads/proj/thr-found2'},
        ])

        def handler(args, stdin):
            if args[:2] == ['thread', 'list']:
                return proc(0, listing)
            if args[:2] == ['thread', 'start']:
                self.fail('accepted untracked launches must keep active slots')
            return proc(1, '', 'unexpected')

        t3 = FakeT3(handler)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.check_updates(updates)
        self.assertEqual([a for a, _ in t3.calls if a[:2] == ['thread', 'start']], [])
        for key, tid in ((key1, 'thr-found1'), (key2, 'thr-found2')):
            state = json.loads((self.state_dir / f'{key}.json').read_text())
            self.assertEqual(state['phase'], 'investigating')
            self.assertEqual(state['thread_id'], tid)
        self.assertFalse((self.state_dir / f'{key_new}.json').exists())

    def test_unmanaged_uncertain_reconcile_retains_active_slots(self):
        old1 = f'archived report {CANARY}'
        old2 = f'expired report {CANARY}'
        new = f'fresh report {CANARY}'
        key1 = key_for(old1, when='16/12/2026 14:00')
        key2 = key_for(old2, when='16/12/2026 14:01')
        key_new = key_for(new, when='16/12/2026 14:02')
        snapshot = {
            'source': [
                ['16/12/2026 14:00', old1, '1.0.1 (14)', 'app/athens/about', False],
                ['16/12/2026 14:01', old2, '1.0.1 (14)', 'app/athens/about', False],
                ['16/12/2026 14:02', new, '1.0.1 (14)', 'app/athens/about', False],
            ],
            'queues': [[
                queue_row(key1, 2, status='archived', note='location'),
                queue_row(key_new, 4),
            ], []],
        }
        self.state_dir.mkdir(parents=True)
        for key in (key1, key2):
            state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                     'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                     'provider': 'codex', 'model': 'gpt-6-luna',
                     'options': ['reasoningEffort=medium'], 'attempt': 0,
                     'phase': 'agent_queued', 'link': '', 'pr_url': '',
                     'notified': '', 'errors': 0, 'created_at': 1, 'updated_at': 1}
            path = self.state_dir / f'{key}.json'
            path.write_text(json.dumps(state))
            path.chmod(0o600)

        def handler(args, stdin):
            if args[:2] == ['thread', 'list']:
                return proc(1, '', 'list unavailable')
            if args[:2] == ['thread', 'start']:
                self.fail('uncertain launch intents must keep active slots')
            return proc(1, '', 'unexpected')

        t3 = FakeT3(handler)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.check_updates(updates)
        self.assertEqual([a for a, _ in t3.calls if a[:2] == ['thread', 'start']], [])
        for key in (key1, key2):
            state = json.loads((self.state_dir / f'{key}.json').read_text())
            self.assertEqual(state['phase'], 'agent_queued')
        self.assertFalse((self.state_dir / f'{key_new}.json').exists())

    def test_ambiguous_failover_send_does_not_try_next_provider(self):
        text = f'failing report {CANARY}'
        key = key_for(text)
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)',
                                'app/athens/about', False]],
                    'queues': [[queue_row(key, 2, 'investigating', 'T3 thr-old')], []]}
        self.state_dir.mkdir(parents=True)
        state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                 'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                 'provider': 'codex', 'model': 'gpt-6-luna',
                 'options': ['reasoningEffort=medium'], 'attempt': 0,
                 'phase': 'investigating', 'thread_id': 'thr-old',
                 'link': 'https://app.t3.codes/threads/proj/thr-old', 'pr_url': '',
                 'notified': '', 'errors': 0, 'created_at': 1, 'updated_at': 1}
        path = self.state_dir / f'{key}.json'
        path.write_text(json.dumps(state))
        path.chmod(0o600)
        sent = []
        configured = []

        def handler(args, stdin):
            if args[:2] == ['thread', 'show']:
                return proc(0, json.dumps({'thread': {
                    'threadId': 'thr-old', 'status': 'failed',
                    'link': state['link'], 'pendingRequestCount': 0}, 'messages': []}))
            if args[:2] == ['thread', 'configure']:
                configured.append(args[args.index('--provider') + 1])
                return proc(0, json.dumps({'ok': True}))
            if args[:2] == ['thread', 'send']:
                sent.append(args)
                raise subprocess.TimeoutExpired(args, 120)
            return proc(1, '', 'unexpected')

        t3 = FakeT3(handler)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.check_updates(updates)
        self.assertEqual(configured, ['opencode'])
        self.assertEqual(len(sent), 1)
        saved = json.loads(path.read_text())
        self.assertEqual(saved['phase'], 'investigating')
        self.assertEqual(saved['provider'], 'opencode')
        self.assertEqual(saved['attempt'], 1)
        self.assertEqual(saved['failed_providers'], ['codex'])
        self.assertEqual(updates[0][3], 'investigating')

    def test_legacy_topic_review_row_is_not_started(self):
        text = f'legacy topic row {CANARY}'
        key = key_for(text)
        snapshot = {'source': [['16/12/2026 14:00', text, '1.0.1 (14)',
                                'app/athens/about', False]],
                    'queues': [[queue_row(key, 2, status='review', note='location')], []]}
        t3 = FakeT3()
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.check_updates(updates)
        self.assertEqual(t3.calls, [])
        self.assertEqual(updates, [['Triage', key, 2, 'review', 'location', '']])
        self.assertFalse((self.state_dir / f'{key}.json').exists())

    def test_confirmed_absent_launch_intents_need_decision_and_release_slots(self):
        text1 = f'absent launch one {CANARY}'
        text2 = f'absent launch two {CANARY}'
        fresh = f'fresh report {CANARY}'
        key1 = key_for(text1, when='16/12/2026 14:00')
        key2 = key_for(text2, when='16/12/2026 14:01')
        key_new = key_for(fresh, when='16/12/2026 14:02')
        snapshot = {
            'source': [
                ['16/12/2026 14:00', text1, '1.0.1 (14)', 'app/athens/about', False],
                ['16/12/2026 14:01', text2, '1.0.1 (14)', 'app/athens/about', False],
                ['16/12/2026 14:02', fresh, '1.0.1 (14)', 'app/athens/about', False],
            ],
            'queues': [[
                queue_row(key1, 2, status='agent_queued', note='Launch pending'),
                queue_row(key2, 3, status='agent_queued', note='Launch pending'),
                queue_row(key_new, 4),
            ], []],
        }
        self.state_dir.mkdir(parents=True)
        for key in (key1, key2):
            state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                     'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                     'provider': 'codex', 'model': 'gpt-6-luna',
                     'options': ['reasoningEffort=medium'], 'attempt': 0,
                     'failed_providers': [], 'phase': 'agent_queued',
                     'link': '', 'pr_url': '', 'notified': '',
                     'errors': 0, 'created_at': 1, 'updated_at': 1}
            path = self.state_dir / f'{key}.json'
            path.write_text(json.dumps(state))
            path.chmod(0o600)

        def handler(args, stdin):
            if args[:2] == ['thread', 'list']:
                return proc(0, '[]')
            if args[:2] == ['thread', 'start']:
                return proc(0, json.dumps({
                    'threadId': 'thr-new',
                    'link': 'https://app.t3.codes/threads/proj/thr-new'}))
            return proc(1, '', 'unexpected')

        t3 = FakeT3(handler)
        first = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                           notifier=self.notify, candidates=CANDS)
        self.check_updates(first)
        self.assertEqual([a for a, _ in t3.calls if a[:2] == ['thread', 'start']], [])
        by_key = {u[1]: u for u in first}
        for key in (key1, key2):
            state = json.loads((self.state_dir / f'{key}.json').read_text())
            self.assertEqual(state['phase'], 'needs_decision')
            self.assertEqual(state['sheet_note'], 'Check launch')
            self.assertTrue(state.get('notified'))
            self.assertEqual(by_key[key][3], 'needs_decision')
            self.assertEqual(by_key[key][4], 'Check launch')
        self.assertNotIn(key_new, by_key)
        self.assertEqual(len([n for n in self.notes if 'launch not found' in n]), 2)

        second = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                            notifier=self.notify, candidates=CANDS)
        self.check_updates(second)
        starts = [a for a, _ in t3.calls if a[:2] == ['thread', 'start']]
        self.assertEqual(len(starts), 1)
        self.assertIn(f'Feedback {key_new}', starts[0])
        new_state = json.loads((self.state_dir / f'{key_new}.json').read_text())
        self.assertEqual(new_state['phase'], 'investigating')

    def test_archived_and_human_states_retire_and_do_not_block_queue(self):
        old1 = f'old report one {CANARY}'
        old2 = f'old report two {CANARY}'
        new = f'new fresh report {CANARY}'
        key1 = key_for(old1, when='16/12/2026 14:00')
        key2 = key_for(old2, when='16/12/2026 14:01')
        key_new = key_for(new, when='16/12/2026 14:02')
        source = [
            ['16/12/2026 14:00', old1, '1.0.1 (14)', 'app/athens/about', False],
            ['16/12/2026 14:01', old2, '1.0.1 (14)', 'app/athens/about', False],
            ['16/12/2026 14:02', new, '1.0.1 (14)', 'app/athens/about', False],
        ]
        triage = [
            queue_row(key1, 2, status='archived', note='location'),
            [key2, '3', 'review', 'investigating', '', 'archive', '', '', '', '', ''],
            queue_row(key_new, 4),
        ]
        snapshot = {'source': source, 'queues': [triage, []]}
        self.state_dir.mkdir(parents=True)
        for key, tid in ((key1, 'thr-old1'), (key2, 'thr-old2')):
            state = {'key': key, 'project': str(agent.ROOT), 'repo': 'app',
                     'branch': f'feedback/{key}', 'title': f'Feedback {key}',
                     'provider': 'codex', 'model': 'gpt-6-luna',
                     'options': ['reasoningEffort=medium'], 'attempt': 0,
                     'phase': 'investigating', 'thread_id': tid,
                     'link': f'https://app.t3.codes/threads/proj/{tid}', 'pr_url': '',
                     'notified': '', 'errors': 0, 'created_at': 1, 'updated_at': 1}
            path = self.state_dir / f'{key}.json'
            path.write_text(json.dumps(state))
            path.chmod(0o600)
        result = json.dumps({'outcome': 'needs_human', 'summary': 'old'})

        def handler(args, stdin):
            if args[:2] == ['thread', 'start']:
                return proc(0, json.dumps({'threadId': 'thr-new',
                                           'link': 'https://app.t3.codes/threads/proj/thr-new'}))
            if args[:2] == ['thread', 'show']:
                tid = args[2]
                return proc(0, json.dumps({
                    'thread': {'threadId': tid, 'status': 'completed',
                               'link': f'https://app.t3.codes/threads/proj/{tid}',
                               'pendingRequestCount': 0},
                    'messages': [{'role': 'assistant', 'text': f'RESULT: {result}'}]}))
            return proc(1, '', 'unexpected')

        t3 = FakeT3(handler)
        updates = agent.sync(snapshot, state_dir=self.state_dir, runner=t3,
                             notifier=self.notify, candidates=CANDS)
        self.check_updates(updates)
        starts = [a for a, _ in t3.calls if a[:2] == ['thread', 'start']]
        self.assertEqual(len(starts), 1)
        self.assertEqual(starts[0][starts[0].index('--title') + 1], f'Feedback {key_new}')
        for key in (key1, key2):
            state = json.loads((self.state_dir / f'{key}.json').read_text())
            self.assertEqual(state['phase'], 'needs_decision')
        by_key = {u[1]: u for u in updates}
        self.assertEqual(by_key[key1][3], 'archived')
        self.assertEqual(by_key[key2][3], 'archived')
        self.assertEqual(by_key[key_new][3], 'investigating')



if __name__ == '__main__':
    unittest.main()
