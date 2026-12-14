"""Reads every arena match log the owner played and measures the gameplay loop.
One JSON row per world file, written to rows.jsonl next to this script."""
import sys, json, zstandard, io, os, glob, math, collections
from multiprocessing import Pool

KEEP = ('"type":"head"', '"type":"wizard"', '"type":"cast"', '"type":"hit"', '"type":"fall"',
        '"type":"page"', '"type":"book"', '"type":"misfire"', '"type":"chant"', '"type":"end"',
        '"type":"key"', '"type":"click"', '"type":"heal"')


def read(p):
    row = {"file": os.path.basename(p)}
    pid = None
    alive = {}          # id -> last stamina
    pos = {}            # id -> (x, y)
    kind = {}
    books = {}          # id -> set(pages)
    casts = collections.Counter()
    others_casts = 0
    last_hit_by = {}    # victim -> (t, by)
    hits = []           # (t, victim, by, amount)
    falls = []          # (t, id, killer)
    pages_read = []     # (t, page)
    misfires = 0
    keys = clicks = 0
    near = collections.Counter()  # seconds the nearest living rival was in a distance band
    last_sample = -1.0
    end_t = 0.0
    book_at_kill = []   # for each kill by the person: how many of the victim's pages were new
    chants = 0
    heals = 0
    cast_times = []
    with open(p, 'rb') as f:
        t = io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(f), encoding='utf-8', errors='replace')
        for line in t:
            if not any(k in line for k in KEEP):
                continue
            try:
                d = json.loads(line)
            except Exception:
                continue
            ty = d['type']; tt = d.get('t', 0.0); end_t = max(end_t, tt)
            if ty == 'head':
                row.update(world=d.get('world'), biome=d.get('biome'), stage=d.get('stage'), seed=d.get('seed'))
            elif ty == 'wizard':
                i = d.get('id'); kind[i] = d.get('kind')
                if d.get('kind') == 'person' and pid is None:
                    pid = i
                alive[i] = d.get('stamina', 0)
                if 'x' not in d: continue
                pos[i] = (d['x'], d['y'])
                if pid is not None and tt - last_sample >= 0.5 and i == pid:
                    last_sample = tt
                    px, py = pos[pid]
                    best = 1e9
                    for j, (x, y) in pos.items():
                        if j == pid or alive.get(j, 0) <= 0:
                            continue
                        best = min(best, math.hypot(x - px, y - py))
                    band = ('on_screen' if best < 700 else 'near' if best < 1600 else 'far' if best < 1e8 else 'none')
                    near[band] += 0.5
            elif ty == 'book':
                pg = d.get('pages')
                if isinstance(pg, str):
                    pg = [x for x in pg.split('|') if x and x != '-']
                books[d.get('id')] = set(pg or [])
            elif ty == 'cast':
                if d.get('id') == pid:
                    casts[d['spell']] += 1; cast_times.append(tt)
                else:
                    others_casts += 1
            elif ty == 'hit':
                hits.append((tt, d.get('victim'), d.get('by'), d.get('amount', 0)))
                last_hit_by[d.get('victim')] = (tt, d.get('by'))
            elif ty == 'fall':
                v = d.get('id'); k = last_hit_by.get(v)
                killer = k[1] if k and tt - k[0] < 15 else None
                falls.append((tt, v, killer))
                if killer == pid and pid is not None:
                    mine = books.get(pid, set()); theirs = books.get(v, set())
                    book_at_kill.append((len(theirs), len(theirs - mine)))
            elif ty == 'page':
                if d.get('id') == pid:
                    pages_read.append((tt, d.get('page')))
            elif ty == 'misfire':
                if d.get('id') == pid:
                    misfires += 1
            elif ty == 'chant':
                if d.get('id') == pid:
                    chants += 1
            elif ty == 'heal':
                if d.get('id') == pid:
                    heals += 1
            elif ty == 'key':
                keys += 1
            elif ty == 'click':
                clicks += 1
    if pid is None:
        row['skip'] = 'no person'; return row
    # fights: hits involving the person, grouped with gaps under 8 s
    mine = sorted([h for h in hits if h[1] == pid or h[2] == pid], key=lambda h: h[0])
    fights = []
    for h in mine:
        if fights and h[0] - fights[-1]['end'] < 8:
            f = fights[-1]
        else:
            f = {'start': h[0], 'end': h[0], 'dealt': 0, 'taken': 0, 'rivals': set()}; fights.append(f)
        f['end'] = h[0]
        if h[2] == pid and h[1] != pid:
            f['dealt'] += h[3] or 0; f['rivals'].add(h[1])
        elif h[1] == pid:
            f['taken'] += h[3] or 0
            if h[2] is not None and h[2] != pid:
                f['rivals'].add(h[2])
    # casts aimed at no one: person's casts that are not within 3 s of any fight
    person_fell = [f for f in falls if f[1] == pid]
    row.update(
        pid=pid, dur=round(end_t, 1), keys=keys, clicks=clicks, n_wizards=len(kind),
        n_brains=sum(1 for k in kind.values() if k == 'brain'),
        casts=dict(casts), misfires=misfires, chants=chants, heals=heals,
        book_end=sorted(books.get(pid, set())),
        pages_read=len(pages_read), first_page_t=pages_read[0][0] if pages_read else None,
        near=dict(near),
        fights=[{'start': round(f['start'], 1), 'len': round(f['end'] - f['start'], 1), 'dealt': f['dealt'],
                 'taken': f['taken'], 'rivals': len(f['rivals'])} for f in fights],
        kills=sum(1 for f in falls if f[2] == pid and f[1] != pid),
        ai_kills_ai=sum(1 for f in falls if f[2] not in (None, pid) and f[1] != pid),
        other_falls=sum(1 for f in falls if f[1] != pid),
        fell=round(person_fell[0][0], 1) if person_fell else None,
        fell_to=('self' if person_fell and person_fell[0][2] == pid else
                 'wizard' if person_fell and person_fell[0][2] in kind else
                 'other' if person_fell else None),
        loot_at_kill=book_at_kill,
        dealt=sum((h[3] or 0) for h in hits if h[2] == pid and h[1] != pid),
        taken=sum((h[3] or 0) for h in hits if h[1] == pid),
        dealt_to_wizards=sum((h[3] or 0) for h in hits if h[2] == pid and h[1] in kind and h[1] != pid),
        cast_times=cast_times,
    )
    return row


if __name__ == '__main__':
    files = sorted(glob.glob(os.path.join(sys.argv[1], '*.zst')))
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'rows.jsonl')
    with Pool(8) as pool, open(out, 'w') as o:
        for i, r in enumerate(pool.imap_unordered(read, files, chunksize=2)):
            o.write(json.dumps(r) + '\n')
            if i % 100 == 0:
                print(i, flush=True)
    print('done', len(files))
