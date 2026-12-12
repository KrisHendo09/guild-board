#!/usr/bin/env python3
"""Export what the Power Check (Guild Board repo, tools/power_check.py) needs from this PC, Dec 12 2026:
  out/power_ah.json    gear on the AH at the last Auctionator scan: name (suffix named the way Auctionator keyed it),
                       item level, required level, class/subclass, slot, min price, how many listed, scan day
  out/power_items.json item level / required level / class / subclass for every weapon and armor piece (to rate
                       what guildies have equipped; the Armory API doesn't give item levels)
Run: python3 export_power.py   (then Claude copies both files into the repo's data/power/ folder)"""
import json, os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import wowdb
from gearplan import slot_from_name
from shop import SUF, SUF_REAL, SUF_AT

full = json.load(open(os.path.join(HERE, 'out', '_items_full.json')))
AH, LAST, _ = wowdb.ah()
try:
    db, _s = wowdb.snapshot(); QUAL = db.get('ahQuality') or {}
except Exception:
    QUAL = {}
rows = []
for key, a in AH.items():
    gr = key.startswith('gr:')
    if not gr and not key.isdigit():
        continue
    parts = key.split(':')
    iid = parts[1] if gr else key
    it = full.get(iid)
    if not it or it.get('c') not in (2, 4):
        continue
    qty = (a.get('avail') or {}).get(LAST, 0); price = a.get('m') or 0
    if not qty or not price:
        continue
    suffix, verified = (None, True)
    if gr:
        suffix, verified = SUF.get(int(parts[2]), (None, False)) if parts[2].isdigit() else (None, False)
        if not suffix:
            continue
    q = (QUAL.get(iid) or QUAL.get(int(iid)) or {}).get('q') if isinstance(QUAL, dict) else None
    if gr:
        q = q or 2
    rows.append({'id': int(iid), 'name': it['n'] + (' ' + suffix if suffix else ''), 'suffix': suffix, 'verified': verified,
                 'il': it.get('il') or 0, 'rq': it.get('rq') or 0, 'c': it['c'], 's': it.get('s'), 'q': q,
                 'slot': slot_from_name(it['n']), 'price': price, 'listed': qty, 'base': (not gr) and any(k.startswith('gr:' + iid + ':') for k in ())})
# a base key mixes every suffix of that item; drop it when named suffix keys exist
has_suffix = {r['id'] for r in rows if r['suffix']}
rows = [r for r in rows if r['suffix'] or r['id'] not in has_suffix]
for r in rows: r.pop('base', None)
scan_day = LAST
out = {'builtAt': time.strftime('%Y-%m-%d %H:%M'), 'scanDay': scan_day, 'suffixNamesChecked': SUF_REAL, 'suffixCheckedAt': SUF_AT, 'rows': rows}
json.dump(out, open(os.path.join(HERE, 'out', 'power_ah.json'), 'w'), separators=(',', ':'))
items = {k: [v.get('il') or 0, v.get('rq') or 0, v.get('c'), v.get('s')] for k, v in full.items() if v.get('c') in (2, 4)}
json.dump(items, open(os.path.join(HERE, 'out', 'power_items.json'), 'w'), separators=(',', ':'))
print(len(rows), 'AH gear rows, scan day', scan_day, '|', len(items), 'items')
