"""Addon Requests & Pushes: one post in the #guild-board thread of the same name.

Shows who asked for what in the Guild Board addon, when they asked, and whether it is queued,
pushed (on main, in the next update) or shipped (with the version and date). Built from the logs the
daily bug fix patrol keeps: data/feedback.json (requests) and CHANGELOG.md (versions and dates).

Runs from .github/workflows/requests-board.yml. Edits one webhook message in place; it only posts a
new one when there is no saved message yet, or the old one can't be edited (deleted, or the thread
went inactive), and then deletes the old one so the thread never fills up.

Env:
  DISCORD_WEBHOOK_URL  webhook of #guild-board (the same one the board uses)
  REQUESTS_THREAD_ID   the thread's id
  DRY_RUN=1            print the payload instead of posting
State: tools/out/requests_state.json  {message_id, hash}
"""
import hashlib, json, os, re, sys, time, urllib.error, urllib.request
from datetime import date

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, '..')
STATE = os.path.join(HERE, 'out', 'requests_state.json')
SHIPPED_SHOWN = 15
STATE_V = 2  # bump to force a fresh post (e.g. to change the poster name), old one is deleted
COLORS = {'queued': 0xE0A030, 'pushed': 0x3B82F6, 'shipped': 0x2EB872}


def short(d):
    try:
        y, m, dd = (int(x) for x in d.split('-'))
        return date(y, m, dd).strftime('%b %-d')
    except Exception:
        return d or '?'


def changelog():
    """Version -> release date, and the Unreleased lines."""
    text = open(os.path.join(ROOT, 'CHANGELOG.md'), encoding='utf-8').read()
    dates = dict(re.findall(r'^###\s+(\d+\.\d+\.\d+)\s+\((\d{4}-\d{2}-\d{2})\)', text, re.M))
    latest = next(iter(re.findall(r'^###\s+(\d+\.\d+\.\d+)\s+\(', text, re.M)), None)
    m = re.search(r'^## Unreleased\s*\n(.*?)(?=^## |\Z)', text, re.M | re.S)
    unreleased = [l[2:].strip() for l in (m.group(1) if m else '').splitlines() if l.startswith('- ')]
    return dates, latest, unreleased


def clip(lines, limit=3900):
    out, n = [], 0
    for i, l in enumerate(lines):
        if n + len(l) + 1 > limit:
            out.append(f'...and {len(lines) - i} more')
            break
        out.append(l); n += len(l) + 1
    return '\n'.join(out)


def build():
    fb = json.load(open(os.path.join(ROOT, 'data', 'feedback.json'), encoding='utf-8'))
    dates, latest, unreleased = changelog()
    items = [i for i in fb.get('items', []) if i.get('status') in ('queued', 'pushed', 'shipped')]
    tag = lambda i: ' (bug)' if i.get('kind') == 'bug' else ''

    queued = sorted([i for i in items if i['status'] == 'queued'], key=lambda i: i.get('date', ''))
    pushed = sorted([i for i in items if i['status'] == 'pushed'], key=lambda i: i.get('date', ''))
    shipped = sorted([i for i in items if i['status'] == 'shipped'],
                     key=lambda i: (dates.get(i.get('version', ''), i.get('date', '')), i.get('date', '')), reverse=True)

    def ship(i):
        v = i.get('version', '')
        if re.fullmatch(r'\d+\.\d+\.\d+', v):
            return f'v{v}' + (f' ({short(dates[v])})' if v in dates else '')
        return v or 'shipped'

    embeds = []
    q = [f"`{short(i.get('date'))}` **{i['who']}**: {i['title']}{tag(i)}" for i in queued]
    embeds.append({'title': f'Queued ({len(q)})', 'color': COLORS['queued'],
                   'description': clip(q) if q else 'Nothing waiting.'})
    p = [f"`{short(i.get('date'))}` **{i['who']}**: {i['title']}{tag(i)}" for i in pushed]
    if p:
        embeds.append({'title': f'Pushed, in the next update ({len(p)})', 'color': COLORS['pushed'],
                       'description': clip(p)})
    s = [f"`{short(i.get('date'))}` **{i['who']}**: {i['title']}{tag(i)} → {ship(i)}" for i in shipped[:SHIPPED_SHOWN]]
    more = f'\n...plus {len(shipped) - SHIPPED_SHOWN} older' if len(shipped) > SHIPPED_SHOWN else ''
    embeds.append({'title': f'Shipped ({len(shipped)})', 'color': COLORS['shipped'],
                   'description': (clip(s) + more) if s else 'Nothing yet.'})

    head = ['**Addon Requests & Pushes**',
            'Date is when it was asked. Ask in #guild-board and it lands here after the daily check.']
    if latest:
        head.append(f'Latest release: v{latest} ({short(dates.get(latest))})'
                    + (f'. {len(unreleased)} change(s) on deck for the next one.' if unreleased else '.'))
    body = {'content': '\n'.join(head), 'embeds': embeds, 'allowed_mentions': {'parse': []}}
    digest = hashlib.sha1(json.dumps(body, sort_keys=True).encode()).hexdigest()
    body['embeds'][-1]['footer'] = {'text': 'Updated ' + time.strftime('%b %-d, %Y', time.gmtime()) + ' from the patrol logs'}
    return body, digest


def http(url, data=None, method='GET'):
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={'Content-Type': 'application/json', 'User-Agent': 'GuildBoard (requests)'})
    with urllib.request.urlopen(req, timeout=30) as r:
        raw = r.read()
        return json.loads(raw) if raw else {}


def main():
    body, digest = build()
    if os.environ.get('DRY_RUN'):
        print(json.dumps(body, indent=1, ensure_ascii=False)); print('HASH', digest); return
    hook = os.environ.get('DISCORD_WEBHOOK_URL', '').strip()
    thread = os.environ.get('REQUESTS_THREAD_ID', '').strip()
    if not hook.startswith('https://discord.com/api/webhooks/'): raise SystemExit('BAD_WEBHOOK')
    if not thread.isdigit(): raise SystemExit('NO_THREAD_ID')
    try: state = json.load(open(STATE))
    except Exception: state = {}
    mid = state.get('message_id')
    fresh = state.get('v') != STATE_V
    if mid and not fresh and state.get('hash') == digest:
        print('UNCHANGED', mid); return
    data = json.dumps(body).encode()
    if mid and not fresh:
        try:
            http(f'{hook}/messages/{mid}?thread_id={thread}', data, 'PATCH')
            print('EDITED', mid)
            mid_new = mid
        except urllib.error.HTTPError as e:
            print('EDIT_FAILED', e.code, e.read()[:200])
            mid_new = None
    else:
        mid_new = None
    if not mid_new:
        data = json.dumps(dict(body, username='Guild Board')).encode()
        mid_new = http(f'{hook}?wait=true&thread_id={thread}', data, 'POST').get('id')
        print('POSTED', mid_new)
        if mid and mid != mid_new:
            try: http(f'{hook}/messages/{mid}?thread_id={thread}', None, 'DELETE'); print('DELETED_OLD', mid)
            except urllib.error.HTTPError as e: print('OLD_NOT_DELETED', e.code)
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    json.dump({'message_id': mid_new, 'hash': digest, 'v': STATE_V}, open(STATE, 'w'))


if __name__ == '__main__':
    main()
