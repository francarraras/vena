"""Run with authenticated gh: python3 .github/scripts/triage.py"""
from datetime import datetime, timezone
import json
import subprocess


REPO = 'francarraras/vena'
WEB = f'https://github.com/{REPO}'
MAINTAINERS = {'OWNER', 'MEMBER', 'COLLABORATOR'}


class GitHub:
    def __init__(self):
        self.remaining = 200

    def get(self, path=''):
        if not self.remaining:
            raise SystemExit('Triage incomplete: reached the GitHub request limit for this report.')
        self.remaining -= 1
        return json.loads(subprocess.check_output(
            ['gh', 'api', '--hostname', 'github.com', '--method', 'GET', f'repos/{REPO}{path}'],
            stderr=subprocess.DEVNULL, timeout=20))

    def pages(self, path, options=''):
        page = 1
        while True:
            rows = self.get(f'{path}?per_page=100&page={page}{options}')
            if not isinstance(rows, list):
                raise ValueError('Expected a GitHub collection')
            yield from rows
            if len(rows) < 100:
                return
            page += 1


def conversation(api, item):
    yield item
    number = item['number']
    if item['comments']:
        yield from api.pages(f'/issues/{number}/comments')
    if 'pull_request' in item:
        yield from api.pages(f'/pulls/{number}/reviews')
        yield from api.pages(f'/pulls/{number}/comments')


def waiting_since(api, item):
    # GitHub's UTC timestamps sort across the separate comment and review feeds.
    reply = ''
    outside = []
    for post in conversation(api, item):
        if not post['user'] or post['user']['type'] != 'User' or post.get('state') == 'PENDING':
            continue
        when = post['submitted_at'] if 'submitted_at' in post else post['created_at']
        if post['author_association'] in MAINTAINERS:
            reply = max(reply, when)
        else:
            outside.append(when)
    # A reminder must not reset the age of an unanswered conversation.
    return min((when for when in outside if when > reply), default=None)


def report(api, now):
    repo = api.get()
    if repo['full_name'] != REPO or repo['visibility'] != 'public':
        raise SystemExit('Triage requires the public Vena repository.')
    opened = {'Issue': 0, 'PR': 0}
    waiting = {'Issue': 0, 'PR': 0}
    older, recent = [], []
    # The repository issues endpoint includes pull requests, as does open_issues_count.
    for item in api.pages('/issues', '&state=open&sort=created&direction=asc'):
        number = item['number']
        if type(number) is not int or number < 1:
            raise ValueError('Invalid item number')
        kind, path = ('PR', 'pull') if 'pull_request' in item else ('Issue', 'issues')
        opened[kind] += 1
        since = waiting_since(api, item)
        if since:
            waiting[kind] += 1
            days = max(0, (now - datetime.fromisoformat(since.replace('Z', '+00:00'))).days)
            link = f'[{kind} #{number}]({WEB}/{path}/{number})'
            (older if days >= 7 else recent).append((days, link))
    if sum(opened.values()) != repo['open_issues_count']:
        raise SystemExit('Triage incomplete: GitHub open counts changed or access is limited.')

    lines = ['## Vena triage', '',
             f"[Issues]({WEB}/issues): {opened['Issue']} open, **{waiting['Issue']} waiting**  ",
             f"[Pull requests]({WEB}/pulls): {opened['PR']} open, **{waiting['PR']} waiting**", '',
             'Wait starts at the first outside post, comment or review without a maintainer reply.']
    for heading, queue in [('7 days or more', older), ('Under 7 days', recent)]:
        if queue:
            lines.extend(['', f'### {heading} ({len(queue)})', ''])
            for days, link in sorted(queue, reverse=True):
                lines.append(f'- {link} · {days}d')
    return '\n'.join(lines)


if __name__ == '__main__':
    try:
        print(report(GitHub(), datetime.now(timezone.utc)))
    except (OSError, subprocess.SubprocessError):
        raise SystemExit('Triage incomplete: gh api failed. Check authentication, read access and rate limits.')
    except (KeyError, TypeError, ValueError):
        raise SystemExit('Triage incomplete: unexpected GitHub API response.')
