"""Offline checks for the public maintainer report: python3 tests/triage.py"""
from datetime import datetime, timedelta, timezone
from pathlib import Path
import runpy
import unittest
from urllib.parse import parse_qs


triage = runpy.run_path(str(Path(__file__).resolve().parents[1] / '.github/scripts/triage.py'))
NOW = datetime(2026, 4, 10, 12, tzinfo=timezone.utc)


def date(days):
    return (NOW - timedelta(days=days)).strftime('%Y-%m-%dT%H:%M:%SZ')


def post(days, role='NONE', **fields):
    return {'author_association': role, 'user': {'type': 'User'}, 'created_at': date(days), **fields}


def report(items, feeds=None, **metadata):
    def get(path=''):
        if not path:
            return {'full_name': 'francarraras/vena', 'visibility': 'public',
                    'open_issues_count': len(items), **metadata}
        endpoint, query = path.split('?')
        rows = items if endpoint == '/issues' else feeds[endpoint]
        params = parse_qs(query)
        size = int(params['per_page'][0])
        start = (int(params['page'][0]) - 1) * size
        return rows[start:start + size]

    api = triage['GitHub']()
    api.get = get
    return triage['report'](api, NOW)


class Triage(unittest.TestCase):
    def test_later_pages_and_unanswered_followup(self):
        items = [post(30, 'OWNER', number=n, comments=0) for n in range(1, 101)]
        comments = [post(20)] * 99 + [post(10, 'COLLABORATOR'), post(7, 'CONTRIBUTOR'),
                                     post(2), post(1, 'OWNER', user={'type': 'Bot'})]
        items.append(post(25, number=101, comments=len(comments)))
        text = report(items, {'/issues/101/comments': comments})
        self.assertIn('101 open, **1 waiting**', text)
        self.assertIn('7 days or more (1)', text)
        self.assertIn('[Issue #101](https://github.com/francarraras/vena/issues/101) · 7d', text)

    def test_reviews_and_inline_comments_in_time_order(self):
        items = [post(15, number=n, comments=1, pull_request={}) for n in (1, 2)]
        review = {'user': {'type': 'User'}, 'author_association': 'MEMBER',
                  'state': 'CHANGES_REQUESTED', 'submitted_at': date(3)}
        text = report(items, {
            '/issues/1/comments': [post(5)], '/pulls/1/reviews': [review], '/pulls/1/comments': [],
            '/issues/2/comments': [post(1)], '/pulls/2/comments': [post(2)],
            '/pulls/2/reviews': [review, dict(review, state='PENDING', submitted_at=None)],
        })
        self.assertIn('2 open, **1 waiting**', text)
        self.assertNotIn('PR #1', text)
        self.assertIn('Under 7 days (1)', text)
        self.assertIn('[PR #2](https://github.com/francarraras/vena/pull/2) · 2d', text)

    def test_only_fixed_links_and_numbers(self):
        payload = '](/private)\n::warning::secret'
        text = report([post(1, 'FIRST_TIMER', number=4, comments=0, title=payload, body=payload,
                            html_url=payload, user={'type': 'User', 'login': payload})])
        self.assertIn('[Issue #4](https://github.com/francarraras/vena/issues/4)', text)
        self.assertNotIn('private', text)
        with self.assertRaises(ValueError):
            report([post(1, number=payload, comments=0)])

    def test_empty_is_not_incomplete_or_private(self):
        self.assertEqual(report([]).count('0 open, **0 waiting**'), 2)
        with self.assertRaises(SystemExit):
            report([], open_issues_count=1)
        with self.assertRaises(SystemExit):
            report([], visibility='private')


if __name__ == '__main__':
    unittest.main()
