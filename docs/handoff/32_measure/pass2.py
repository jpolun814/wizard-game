import sys,json,zstandard,io,os,collections,statistics as st
D=sys.argv[1]
rows=[json.loads(l) for l in open('rows.jsonl')]
w=[r for r in rows if r.get('world')=='World' and not r.get('skip') and r['file'].startswith('match') and r['keys']>=20 and r['dur']>=30 and r['n_brains']>=1]
lv=collections.Counter(); after=[]; used_new=[]; ends=collections.Counter(); firstuse=[]; spell_age=[]
low=[]
for r in w:
  pid=r['pid']; book=set(); learned={}  # page -> t learned
  lasthit={}; kills=[]; cast_after_kill=collections.Counter(); levels=set(); ended=False; alive={}
  casts=[]; minst=999
  with open(os.path.join(D,r['file']),'rb') as f:
    t=io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(f),encoding='utf-8',errors='replace')
    for line in t:
      if not any(k in line for k in ('"type":"wizard"','"type":"book"','"type":"hit"','"type":"fall"','"type":"cast"','"type":"end"')): continue
      d=json.loads(line); ty=d['type']; tt=d['t']
      if ty=='wizard':
        if d.get('kind')=='brain': levels.add(d.get('level'))
        alive[d.get('id')]=d.get('stamina',0)
        if d.get('id')==pid: minst=min(minst,d.get('stamina',999))
      elif ty=='book' and d.get('id')==pid:
        pg=d.get('pages'); pg=set(x for x in (pg.split('|') if isinstance(pg,str) else pg or []) if x and x!='-')
        for p in pg-book: learned[p.replace('_',' ')]=tt
        book=pg
      elif ty=='hit': lasthit[d.get('victim')]=(tt,d.get('by'))
      elif ty=='fall':
        k=lasthit.get(d.get('id'))
        if k and k[1]==pid and tt-k[0]<15 and d.get('id')!=pid: kills.append(tt)
      elif ty=='cast' and d.get('id')==pid: casts.append((tt,d['spell']))
      elif ty=='end': ended=True
  for l in levels: lv[l]+=1
  low.append(minst)
  # pages learned within 30 s after a kill = spoils
  spoils=[p for p,tl in learned.items() if any(0<=tl-k<=30 for k in kills)]
  castset=set(s for _,s in casts)
  after.append(len(spoils)); used_new.append(sum(1 for p in spoils if any(s==p and tt>learned[p] for tt,s in casts)))
  # for each spell cast: was it known from the start or learned mid-world
  for tt,s in casts:
    spell_age.append('start' if learned.get(s,0)<=1 else 'learned_here')
  ends['end' if ended else 'quit/cut']+=1
print('AI levels seen',sorted(lv.items(),key=lambda x:str(x[0])))
print('spoils pages taken per world total',sum(after),' of those ever cast',sum(used_new))
print('casts by spell origin',collections.Counter(spell_age))
print('ends',ends)
print('lowest stamina reached per world q', st.quantiles(low,n=4), 'worlds below 50:',sum(1 for x in low if x<50),'/',len(low))
