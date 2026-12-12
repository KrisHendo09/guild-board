#!/usr/bin/env python3
"""Power Check: one Discord card per active guildie, refreshed nightly (#power-check).

For each member who logged in during the last few days (level 10+), from the WoW Forever Armory:
  equipped gear and active spec. Item levels come from data/power/power_items.json (the Armory doesn't send them).
Then three short sections per card:
  Weakest slots  the lowest item levels for their level
  AH buys        upgrades on the auction house that fit their class and spec, with price and how many were listed
                 (data/power/power_ah.json, exported from Kris's Auctionator scan; the card says how old it is)
  Leads          quest rewards / dungeon drops / crafts from Blexas's game-changer lists (data/forever_gamechangers.csv)
Posts through the #power-check webhook and edits the same messages on later runs (state in tools/out/power_state.json).

Env / files (never printed):
  BLIZZARD_CLIENT_ID / BLIZZARD_CLIENT_SECRET   or tools/blizzard_api.txt
  POWER_CHECK_WEBHOOK                           webhook URL of #power-check
  DAYS (default 3)                              how recent a login counts as active
Run:  python3 tools/power_check.py --dry       build the cards into tools/out/power_payload.json, send nothing
      python3 tools/power_check.py             build and post / edit"""
import base64, csv, hashlib, json, os, re, sys, time, urllib.error, urllib.request
from datetime import date, datetime, timedelta, timezone

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, '..')
OUT = os.path.join(HERE, 'out'); os.makedirs(OUT, exist_ok=True)
DATA = os.path.join(ROOT, 'data')
GUILD = os.environ.get('GUILD_SLUG', 'push-to-prod'); NS = 'profile-forever-us'; API = 'https://us.api.blizzard.com'
STATE = os.path.join(OUT, 'power_state.json'); PAYLOAD = os.path.join(OUT, 'power_payload.json')
DAYS = int(os.environ.get('DAYS', '3'))
CLASSES = {1: 'WARRIOR', 2: 'PALADIN', 3: 'HUNTER', 4: 'ROGUE', 5: 'PRIEST', 7: 'SHAMAN', 8: 'MAGE', 9: 'WARLOCK', 11: 'DRUID'}
COLOR = {'WARRIOR': 0xC79C6E, 'PALADIN': 0xF58CBA, 'HUNTER': 0xABD473, 'ROGUE': 0xFFF569, 'PRIEST': 0xFFFFFF, 'SHAMAN': 0x2E8CFF,
         'MAGE': 0x69CCF0, 'WARLOCK': 0xA996E8, 'DRUID': 0xFF7D0A}

# ===== what each class can use =====
CLOTH, LEATHER, MAIL, PLATE, MISC, SHIELD = 1, 2, 3, 4, 0, 6
def armor_types(cls, level):
    big = level >= 40
    return {'MAGE': {CLOTH}, 'PRIEST': {CLOTH}, 'WARLOCK': {CLOTH}, 'ROGUE': {LEATHER}, 'DRUID': {LEATHER},
            'HUNTER': {MAIL} if big else {LEATHER}, 'SHAMAN': {MAIL} if big else {LEATHER},
            'WARRIOR': {PLATE} if big else {MAIL}, 'PALADIN': {PLATE} if big else {MAIL}}[cls]
# weapon subclasses: 0 1H axe, 1 2H axe, 2 bow, 3 gun, 4 1H mace, 5 2H mace, 6 polearm, 7 1H sword, 8 2H sword,
# 10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow, 19 wand
WEAPONS = {'WARRIOR': {0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18}, 'PALADIN': {0, 1, 4, 5, 6, 7, 8},
           'HUNTER': {0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18}, 'ROGUE': {2, 3, 4, 7, 13, 15, 16, 18},
           'PRIEST': {4, 10, 15, 19}, 'SHAMAN': {0, 1, 4, 5, 10, 13, 15}, 'MAGE': {7, 10, 15, 19},
           'WARLOCK': {7, 10, 15, 19}, 'DRUID': {4, 5, 6, 10, 13, 15}}
TWO_HAND = {1, 5, 6, 8, 10}
RANGED_SUB = {2, 3, 16, 18, 19}
SHIELD_USERS = {'WARRIOR', 'PALADIN', 'SHAMAN'}

# random-suffix names that fit each kind of spec, best first
STR = ['of the Tiger', 'of Strength', 'of the Beast', 'of Power', 'of the Bear', 'of the Monkey', 'of the Boar', 'of the Champion', 'of the Gorilla']
AGI = ['of the Monkey', 'of the Tiger', 'of Agility', 'of the Bandit', 'of the Falcon', 'of the Wolf', 'of the Beast', 'of Power']
TANK = ['of the Bear', 'of Defense', 'of the Defender', 'of the Knight', 'of the Champion', 'of Stamina', 'of Strength', 'of the Monkey']
CASTER = ['of the Sorcerer', 'of the Eagle', 'of Intellect', 'of the Owl', 'of Fiery Wrath', 'of Shadow Wrath', 'of Frozen Wrath', 'of Arcane Wrath', "of Nature's Wrath", 'of Magic']
HEAL = ['of Healing', 'of the Prophet', 'of the Physician', 'of the Owl', 'of the Elder', 'of Intellect', 'of Spirit', 'of the Whale']
KIND = {('WARRIOR', 'arms'): STR, ('WARRIOR', 'fury'): STR, ('WARRIOR', 'protection'): TANK,
        ('PALADIN', 'retribution'): STR, ('PALADIN', 'protection'): TANK, ('PALADIN', 'holy'): HEAL,
        ('SHAMAN', 'enhancement'): STR, ('SHAMAN', 'elemental'): CASTER, ('SHAMAN', 'restoration'): HEAL,
        ('ROGUE', None): AGI, ('HUNTER', None): AGI, ('DRUID', 'feral'): AGI + ['of the Bear'], ('DRUID', 'balance'): CASTER,
        ('DRUID', 'restoration'): HEAL, ('PRIEST', 'shadow'): CASTER, ('PRIEST', 'holy'): HEAL, ('PRIEST', 'discipline'): HEAL,
        ('MAGE', None): CASTER, ('WARLOCK', None): CASTER}
def suffixes(cls, spec):
    return KIND.get((cls, spec)) or KIND.get((cls, None)) or STR

SPEC_KEY = {'beast mastery': 'beastmastery', 'feral combat': 'feral', 'shadow magic': 'shadow'}   # Armory names -> list keys
EQUIP_SLOTS = ['HEAD', 'NECK', 'SHOULDER', 'BACK', 'CHEST', 'WRIST', 'HANDS', 'WAIST', 'LEGS', 'FEET', 'FINGER_1', 'FINGER_2',
               'TRINKET_1', 'TRINKET_2', 'MAIN_HAND', 'OFF_HAND', 'RANGED']
NICE = {'HEAD': 'Head', 'NECK': 'Neck', 'SHOULDER': 'Shoulder', 'BACK': 'Back', 'CHEST': 'Chest', 'WRIST': 'Wrist', 'HANDS': 'Hands',
        'WAIST': 'Waist', 'LEGS': 'Legs', 'FEET': 'Feet', 'FINGER': 'Ring', 'TRINKET': 'Trinket', 'MAIN_HAND': 'Weapon',
        'OFF_HAND': 'Off hand', 'RANGED': 'Ranged'}
NAME_SLOT = {'Head': 'HEAD', 'Neck': 'NECK', 'Shoulder': 'SHOULDER', 'Back': 'BACK', 'Chest': 'CHEST', 'Wrist': 'WRIST',
             'Hands': 'HANDS', 'Waist': 'WAIST', 'Legs': 'LEGS', 'Feet': 'FEET', 'Finger': 'FINGER'}
LEAD_SLOT = {'Head': 'HEAD', 'Neck': 'NECK', 'Shoulder': 'SHOULDER', 'Back': 'BACK', 'Chest': 'CHEST', 'Wrist': 'WRIST',
             'Hands': 'HANDS', 'Waist': 'WAIST', 'Legs': 'LEGS', 'Feet': 'FEET', 'Finger': 'FINGER', 'Trinket': 'TRINKET',
             'Two-Hand': 'MAIN_HAND', 'Main Hand': 'MAIN_HAND', 'One-Hand': 'MAIN_HAND', 'Off Hand': 'OFF_HAND',
             'Held In Off-hand': 'OFF_HAND', 'Shield': 'OFF_HAND', 'Ranged': 'RANGED', 'Thrown': 'RANGED', 'Wand': 'RANGED', 'Relic': 'RANGED'}


def secret(env, fname, line=0):
    v = os.environ.get(env)
    if v:
        return v.strip()
    p = os.path.join(HERE, fname)
    if os.path.exists(p):
        lines = [x.strip() for x in open(p).read().splitlines() if x.strip()]
        if len(lines) > line:
            return lines[line]
    return None


_tok = None
def get(path, ns=NS):
    global _tok
    if not _tok:
        cid, sec = secret('BLIZZARD_CLIENT_ID', 'blizzard_api.txt', 0), secret('BLIZZARD_CLIENT_SECRET', 'blizzard_api.txt', 1)
        r = urllib.request.Request('https://oauth.battle.net/token', data=b'grant_type=client_credentials',
                                   headers={'Authorization': 'Basic ' + base64.b64encode(f'{cid}:{sec}'.encode()).decode()})
        _tok = json.load(urllib.request.urlopen(r, timeout=30))['access_token']
    url = API + path + ('&' if '?' in path else '?') + f'namespace={ns}&locale=en_US'
    for attempt in range(3):
        try:
            return json.load(urllib.request.urlopen(urllib.request.Request(url, headers={'Authorization': 'Bearer ' + _tok}), timeout=30))
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            time.sleep(2 + attempt * 3)
        except Exception:
            time.sleep(2 + attempt * 3)
    return None


def load_leads():
    rows = list(csv.DictReader(open(os.path.join(DATA, 'forever_gamechangers.csv'), encoding='utf-8')))
    for r in rows:
        for k in ('rank_horde', 'rank_alliance', 'trigger_level', 'good_until_level', 'item_level', 'chain_first_req_level', 'chain_length'):
            r[k] = int(float(r[k])) if r.get(k) else None
    return rows


SHORT = {'Wailing Caverns': 'WC', 'Shadowfang Keep': 'SFK', 'Blackfathom Deeps': 'BFD', 'The Deadmines': 'Deadmines',
         'Ragefire Chasm': 'RFC', 'Razorfen Kraul': 'RFK', 'Razorfen Downs': 'RFD', 'Scarlet Monastery': 'SM',
         'Scarlet Monastery: Library': 'SM Library', 'Gnomeregan': 'Gnomer', 'Uldaman': 'Ulda', "Zul'Farrak": 'ZF',
         'Maraudon': 'Mara', "The Temple of Atal'Hakkar": 'Sunken Temple', 'Blackrock Depths': 'BRD', 'Dire Maul': 'DM',
         'The Stockade': 'Stockade'}


def meter(pct):
    """10-square bar, red under 50%, yellow under 75%, green above"""
    n = max(0, min(10, round(pct / 10)))
    sq = '\U0001F7E5' if pct < 50 else ('\U0001F7E8' if pct < 75 else '\U0001F7E9')
    return sq * n + '\u2B1B' * (10 - n)


def money(cp):
    cp = int(round(cp or 0)); g, s, c = cp // 10000, cp % 10000 // 100, cp % 100
    return f'{g}g {s}s' if g else (f'{s}s' if s else f'{c}c')


def scan_date(day):
    # Auctionator counts days from 2020-01-01
    try:
        return date(2020, 1, 1) + timedelta(days=int(day))
    except Exception:
        return None


def member_card(m, ITEMS, AH, LEADS, scan_txt):
    cls, lvl, spec = m['class'], m['level'], m['spec']
    eq = {}
    for it in m['equipment']:
        st = it['slot']; iid = str(it['id'])
        meta = ITEMS.get(iid)
        eq[st] = {'name': it['name'], 'il': (meta[0] if meta else None), 'c': it.get('c'), 's': it.get('s'), 'inv': it.get('inv')}
    has_2h = eq.get('MAIN_HAND', {}).get('inv') == 'TWOHWEAPON'
    uses_shield = eq.get('OFF_HAND', {}).get('s') == SHIELD and eq.get('OFF_HAND', {}).get('c') == 4
    def il_of(slot):
        if slot in ('FINGER', 'TRINKET'):
            vals = [(eq.get(f'{slot}_{i}') or {}).get('il') or 0 for i in (1, 2)]
            return min(vals)
        e = eq.get(slot)
        return (e or {}).get('il') or 0

    # weakest slots (things they can actually fill)
    slots = ['HEAD', 'NECK', 'SHOULDER', 'BACK', 'CHEST', 'WRIST', 'HANDS', 'WAIST', 'LEGS', 'FEET', 'FINGER', 'MAIN_HAND']
    if cls in SHIELD_USERS and not has_2h and uses_shield:
        slots.append('OFF_HAND')
    if cls in ('HUNTER',):
        slots.append('RANGED')
    weak = sorted(slots, key=lambda s: il_of(s))[:3]

    # AH buys
    kinds = suffixes(cls, spec); armor = armor_types(cls, lvl); weapons = WEAPONS[cls]
    best = {}
    for r in AH:
        if r['rq'] > lvl or r['rq'] < max(1, lvl - 10):
            continue
        c, s = r['c'], r['s']
        if c == 4:
            if s == SHIELD:
                if not (cls in SHIELD_USERS and uses_shield):
                    continue
                slot = 'OFF_HAND'
            else:
                slot = NAME_SLOT.get(r['slot'] or '')
                if not slot:
                    continue
                if s == CLOTH and slot == 'BACK':
                    pass
                elif s == MISC and slot in ('NECK', 'FINGER'):
                    pass
                elif s not in armor:
                    continue
        elif c == 2:
            if s not in weapons:
                continue
            if s in RANGED_SUB:
                if cls != 'HUNTER' and s != 19:
                    continue
                slot = 'RANGED'
            else:
                if has_2h != (s in TWO_HAND) and not (cls == 'SHAMAN' and spec == 'enhancement'):
                    continue
                slot = 'MAIN_HAND'
        else:
            continue
        if r['suffix']:
            if r['suffix'] not in kinds:
                continue
            rank = kinds.index(r['suffix'])
        else:
            if (r.get('q') or 2) < 2:
                continue
            rank = len(kinds) + (0 if (r.get('q') or 0) >= 3 else 3)    # no suffix: stats unknown, blues ahead of greens
        gain = (r['il'] or 0) - il_of(slot)
        if gain < 5:
            continue
        cand = (gain, -rank, -r['price'])
        if slot not in best or cand > best[slot][0]:
            best[slot] = (cand, r)
    buys = sorted(best.items(), key=lambda kv: -kv[1][0][0])[:4]

    # leads from Blexas's lists
    rank_key = 'rank_horde' if m['faction'] == 'Horde' else 'rank_alliance'
    leads, seen = [], set()
    for r in LEADS:
        if r['class'] != cls or (spec and r['spec'] != spec) or not r.get(rank_key):
            continue
        if r['faction'] not in (m['faction'], 'Both'):
            continue
        if not ((r['trigger_level'] or 0) <= lvl <= (r['good_until_level'] or 60)) or r['item_id'] in seen:
            continue
        slot = LEAD_SLOT.get(r['item_slot'])
        if not slot or (r['item_level'] or 0) - il_of(slot) < 5:
            continue
        seen.add(r['item_id']); leads.append(r)
    leads.sort(key=lambda r: r[rank_key])
    one_each, used = [], set()            # best lead per slot, so three weapons don't crowd out the rest
    for r in leads:
        sl = LEAD_SLOT.get(r['item_slot'])
        if sl not in used:
            used.add(sl); one_each.append(r)
    leads = one_each[:3]

    # gear meter: each fillable slot scores il / (level + 3), empty = 0
    target = (lvl or 1) + 3
    score = round(100 * sum(min(1.0, il_of(sl) / target) for sl in slots) / len(slots))
    empty = [NICE.get(sl, sl) for sl in slots if not il_of(sl)]
    def gain_bar(g):          # one block per 5 item levels, max 5
        n = max(1, min(5, round(g / 5)))
        return '\u25B0' * n + '\u25B1' * (5 - n)
    desc = [f"{meter(score)}  **{score}%** geared"]
    if empty:
        desc.append(f"Empty: {', '.join(empty)}")
    else:
        desc.append('Weakest: ' + ', '.join(f"{NICE.get(sl, sl)} il {il_of(sl)}" for sl in weak))
    fields = []
    if buys:
        rows = []
        for slot, (_, r) in buys:
            g = r['il'] - il_of(slot)
            warn = '  \u26A0\uFE0F last one' if r['listed'] <= 1 else ''
            rows.append(f"`+{g:<2}` {gain_bar(g)}  {NICE.get(slot, slot)}: **{r['name']}**  \u00B7  {money(r['price'])}{warn}")
        fields.append({'name': f"\U0001F6D2  Buy on the AH  ({scan_txt})", 'value': '\n'.join(rows)[:1024]})
    if leads:
        rows = []
        for r in leads:
            slot = LEAD_SLOT.get(r['item_slot']); g = (r['item_level'] or 0) - il_of(slot)
            if r['source'] == 'quest':
                zone = r['zone_name'] or ''
                if ' / ' in zone and '(A)' in zone:
                    a, h = zone.split(' / ', 1); zone = (h if m['faction'] == 'Horde' else a).replace(' (H)', '').replace(' (A)', '')
                zone = SHORT.get(zone, zone)
                where = f"*{r['quest_name']}*" + (f' ({zone})' if zone else '')
            elif r['source'] == 'dungeon_drop':
                where = f"{r['boss']}, {SHORT.get(r['zone_name'], r['zone_name'])}"
            else:
                where = f"{r['craft_profession']} craft"
            rows.append(f"`+{g:<2}` {gain_bar(g)}  {NICE.get(slot, slot)}: **{r['item_name']}**  \u00B7  {where}")
        fields.append({'name': '\U0001F4DC  Quest and dungeon upgrades', 'value': '\n'.join(rows)[:1024]})
    if not buys and not leads:
        fields.append({'name': '\u2705  Nothing big to grab right now', 'value': 'Gear is solid for this level.'})
    spec_txt = (spec or '').replace('beastmastery', 'beast mastery').title()
    title = f"{m['name']}  \u00B7  {lvl} {(spec_txt + ' ') if spec_txt else ''}{cls.title()}"
    return {'title': title, 'description': '\n'.join(desc), 'fields': fields, 'color': COLOR.get(cls, 0x888888)}


def collect():
    roster = (get(f'/data/wow/guild/{GUILD}/roster') or {}).get('members') or []
    cutoff = (time.time() - DAYS * 86400) * 1000
    out = []
    for mem in roster:
        c = mem['character']
        if (c.get('level') or 0) < 10:
            continue
        slug = c['key']['href'].split('/character/')[1].split('?')[0]
        prof = get(f'/profile/wow/character/{slug}') or {}
        if (prof.get('last_login_timestamp') or 0) < cutoff:
            continue
        eqd = get(f'/profile/wow/character/{slug}/equipment') or {}
        spd = get(f'/profile/wow/character/{slug}/specializations') or {}
        spec = None
        for g in spd.get('specialization_groups') or []:
            if g.get('is_active'):
                top = sorted(g.get('specializations') or [], key=lambda s: -(s.get('spent_points') or 0))
                if top and (top[0].get('spent_points') or 0) > 0:
                    nm = top[0]['specialization']['name'].lower()
                    spec = SPEC_KEY.get(nm, nm.replace(' ', ''))
        cls = CLASSES.get((c.get('playable_class') or {}).get('id')) or (prof.get('character_class') or {}).get('name', '').upper()
        eq = [{'slot': it['slot']['type'], 'id': it['item']['id'], 'name': it.get('name'), 'c': (it.get('item_class') or {}).get('id'),
               's': (it.get('item_subclass') or {}).get('id'), 'inv': (it.get('inventory_type') or {}).get('type')}
              for it in eqd.get('equipped_items') or []]
        out.append({'name': c['name'], 'level': c.get('level'), 'class': cls, 'spec': spec,
                    'faction': ((prof.get('faction') or {}).get('name') or 'Horde'), 'equipment': eq,
                    'last': prof.get('last_login_timestamp')})
        time.sleep(0.1)
    return sorted(out, key=lambda m: (-(m['level'] or 0), m['name']))


def build(members):
    ITEMS = json.load(open(os.path.join(DATA, 'power', 'power_items.json')))
    ahd = json.load(open(os.path.join(DATA, 'power', 'power_ah.json')))
    LEADS = load_leads()
    sd = scan_date(ahd.get('scanDay'))
    scan_txt = (sd.strftime('%b %d') if sd else '?') + ' prices'
    if not ahd.get('suffixNamesChecked'):
        scan_txt += ', suffix names unchecked'
    cards = [member_card(m, ITEMS, ahd['rows'], LEADS, scan_txt) for m in members]
    head = {'title': 'Power Check', 'color': 0xE8B964,
            'description': (f"Everyone who played in the last {DAYS} days, straight from the Armory. Updated nightly.\n\n"
                            f"{meter(80)}  how geared you are for your level\n"
                            "`+15` \u25B0\u25B0\u25B0\u25B1\u25B1  item level gain, one bar per +5\n"
                            "\u26A0\uFE0F last one  only one was listed, it may be sold"),
            'footer': {'text': 'Push To Prod · ' + datetime.now(timezone.utc).strftime('%b %d %H:%M UTC')}}
    # Discord: at most 10 embeds and 6000 characters of embed text per message
    def size(e): return (len(e.get('title', '')) + len(e.get('description', '')) + len((e.get('footer') or {}).get('text', ''))
                        + sum(len(f['name']) + len(f['value']) for f in e.get('fields') or []))
    msgs, chunk = [], [head]
    for c in cards:
        if len(chunk) == 10 or sum(size(e) for e in chunk) + size(c) > 5500:
            msgs.append(chunk); chunk = []
        chunk.append(c)
    if chunk:
        msgs.append(chunk)
    return msgs


def post(msgs):
    hook = secret('POWER_CHECK_WEBHOOK', 'power_check_webhook.txt')
    if not hook:
        sys.exit('No POWER_CHECK_WEBHOOK set')
    state = json.load(open(STATE)) if os.path.exists(STATE) else {'ids': []}
    ids = state.get('ids') or []
    new_ids = []
    def call(method, url, body=None):
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(url, data=data, method=method, headers={'Content-Type': 'application/json', 'User-Agent': 'GuildBoard/3.0'})
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                return json.load(r) if r.status != 204 else None
        except urllib.error.HTTPError as e:
            print('Discord said', e.code, e.read()[:300].decode('utf-8', 'replace'))
            raise
    for i, embeds in enumerate(msgs):
        body = {'username': 'Power Check', 'embeds': embeds, 'allowed_mentions': {'parse': []}}
        mid = ids[i] if i < len(ids) else None
        try:
            if mid:
                call('PATCH', f'{hook}/messages/{mid}', body); new_ids.append(mid); continue
        except urllib.error.HTTPError:
            pass
        r = call('POST', hook + '?wait=true', body); new_ids.append(r['id'])
        time.sleep(1)
    for mid in ids[len(msgs):]:          # fewer active members than last time: remove the extra posts
        try:
            call('DELETE', f'{hook}/messages/{mid}')
        except urllib.error.HTTPError:
            pass
    json.dump({'ids': new_ids, 'at': time.time()}, open(STATE, 'w'))
    print('posted', len(new_ids), 'messages')


if __name__ == '__main__':
    members = collect()
    msgs = build(members)
    json.dump(msgs, open(PAYLOAD, 'w'), indent=1)
    print(len(members), 'active members ->', len(msgs), 'messages')
    if '--dry' not in sys.argv:
        post(msgs)
