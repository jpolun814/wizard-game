import json,collections,statistics as st,re
rows=[json.loads(l) for l in open('rows.jsonl')]
w=[r for r in rows if r.get('world')=='World' and not r.get('skip') and r['file'].startswith('match') and r['keys']>=20 and r['dur']>=30 and r['n_brains']>=1]
print('worlds',len(w),'dates',min(r['file'][6:16] for r in w),max(r['file'][6:16] for r in w))
print('by stage',collections.Counter(r['stage'] for r in w))
print('brains',collections.Counter(r['n_brains'] for r in w))
T=sum(r['dur'] for r in w); print('total minutes',round(T/60))
def q(xs): xs=sorted(xs); return (round(xs[len(xs)//4],1),round(st.median(xs),1),round(xs[3*len(xs)//4],1)) if xs else None
# time split by nearest rival
near=collections.Counter()
for r in w:
  for k,v in r['near'].items(): near[k]+=v
tot=sum(near.values()); print('nearest living rival:',{k:f'{100*v/tot:.0f}%' for k,v in near.items()})
# fights
F=[f for r in w for f in r['fights']]
real=[f for f in F if f['dealt']+f['taken']>=20]
print('fights(>=20 dmg)',len(real),'per world-minute',round(len(real)/(T/60),2))
print('fight length s q',q([f['len'] for f in real]))
print('dealt per fight q',q([f['dealt'] for f in real]),'taken q',q([f['taken'] for f in real]))
print('one-sided fights (taken<10% of dealt):',sum(1 for f in real if f['taken']<0.1*max(1,f['dealt'])),'/',len(real))
# time to first fight and gaps
first=[min([f['start'] for f in r['fights'] if f['dealt']+f['taken']>=20] or [None]) if any(f['dealt']+f['taken']>=20 for f in r['fights']) else None for r in w]
print('worlds with no fight',sum(1 for x in first if x is None),'/',len(w),' first fight s q',q([x for x in first if x is not None]))
gaps=[]
for r in w:
  fs=sorted(f['start'] for f in r['fights'] if f['dealt']+f['taken']>=20)
  gaps+= [b-a for a,b in zip(fs,fs[1:])]
print('gap between fights s q',q(gaps))
# kills, loot
print('kills by me',sum(r['kills'] for r in w),' AI-on-AI kills',sum(r['ai_kills_ai'] for r in w),' other falls',sum(r['other_falls'] for r in w))
L=[x for r in w for x in r['loot_at_kill']]
print('loot at my kills (victim pages, new to me):',L[:40])
print('  share of kills with 0 new pages', sum(1 for a,b in L if b==0),'/',len(L), ' median new',st.median([b for a,b in L]) if L else None)
print('I fell',sum(1 for r in w if r['fell']), collections.Counter(r['fell_to'] for r in w if r['fell']))
print('dealt to wizards',sum(r['dealt_to_wizards'] for r in w),'taken',sum(r['taken'] for r in w))
# spells
allc=collections.Counter()
for r in w: allc.update(r['casts'])
n=sum(allc.values()); print('casts',n,'per minute',round(n/(T/60),1))
print('top spells',[(k,v,f'{100*v/n:.0f}%') for k,v in allc.most_common(15)])
print('distinct spells ever cast',len(allc))
per=[]
for r in w:
  c=r['casts']; s=sum(c.values())
  if s>=5: per.append((len(c), round(max(c.values())/s,2), len(r['book_end'])))
print('per world (distinct cast, top-spell share, book size) q: distinct',q([a for a,b,c in per]),'topshare',q([b for a,b,c in per]),'book',q([c for a,b,c in per]))
print('misfires',sum(r['misfires'] for r in w),'chants',sum(r['chants'] for r in w),'heals',sum(r['heals'] for r in w))
print('pages read',sum(r['pages_read'] for r in w),'per world q',q([r['pages_read'] for r in w]))
# matches
m=collections.defaultdict(list)
for r in w: m[r['file'][6:25]].append(r)
print('matches',len(m), 'worlds reached',collections.Counter(max(x['stage'] for x in v) for v in m.values()))
