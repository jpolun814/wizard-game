import sys,json,zstandard,io,os,collections,statistics as st
D=sys.argv[1]
rows=[json.loads(l) for l in open('rows.jsonl')]
w=[r for r in rows if r.get('world')=='World' and not r.get('skip') and r['file'].startswith('match') and r['keys']>=20 and r['dur']>=30 and r['n_brains']>=1]
dbg=collections.Counter(); W7=[]
eff=collections.defaultdict(lambda:[0,0])  # spell -> [damage to wizards, stamina spent]
withcls=collections.Counter()
for r in w:
  pid=r['pid']; wiz=set(); states=set(); fights=[]; lasthit={}; falls=0; mine_k=0; unk=0
  lastcast_st=None; spent=collections.Counter(); dmg=collections.Counter()
  prev_st=None; pend=None
  with open(os.path.join(D,r['file']),'rb') as f:
    t=io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(f),encoding='utf-8',errors='replace')
    for line in t:
      if not any(k in line for k in ('"type":"wizard"','"type":"states"','"type":"hit"','"type":"fall"','"type":"cast"')): continue
      d=json.loads(line); ty=d['type']; tt=d['t']
      if ty=='wizard': wiz.add(d.get('id'))
      elif ty=='states' and d.get('id')==pid:
        for s in (d.get('states') or {}): states.add(s)
      elif ty=='cast' and d.get('id')==pid:
        spent[d['spell']]+=1
      elif ty=='hit':
        if d.get('by')==pid and d.get('victim') in wiz and d.get('victim')!=pid:
          withcls[d.get('with')]+=d.get('amount') or 0
        if (d.get('by')==pid and d.get('victim') in wiz) or (d.get('victim')==pid and d.get('by') in wiz and d.get('by')!=pid):
          fights.append((tt,d.get('by')==pid,d.get('amount') or 0))
  for s in states: dbg[s]+=1
  # wizard-only fights
  fs=[]
  for tt,mine,a in fights:
    if fs and tt-fs[-1]['e']<8: x=fs[-1]
    else: x={'s':tt,'e':tt,'d':0,'k':0}; fs.append(x)
    x['e']=tt; x['d' if mine else 'k']+=a
  r['wf']=fs; r['dbg']=sorted(states)
  if r['n_brains']==7: W7.append(r)
print('person states seen (worlds):',dbg.most_common())
def q(xs): xs=sorted(xs); return (round(xs[len(xs)//4],1),round(st.median(xs),1),round(xs[3*len(xs)//4],1)) if xs else None
for name,S in (('all',w),('7-AI',W7)):
  T=sum(r['dur'] for r in S)
  real=[f for r in S for f in r['wf'] if f['d']+f['k']>=20]
  near=collections.Counter()
  for r in S:
    for k,v in r['near'].items(): near[k]+=v
  tot=sum(near.values())
  gaps=[]
  for r in S:
    ss=sorted(f['s'] for f in r['wf'] if f['d']+f['k']>=20); gaps+=[b-a for a,b in zip(ss,ss[1:])]
  first=[min(f['s'] for f in r['wf'] if f['d']+f['k']>=20) for r in S if any(f['d']+f['k']>=20 for f in r['wf'])]
  print(f'--- {name}: worlds {len(S)}, minutes {T/60:.0f}, fell {sum(1 for r in S if r["fell"])}, kills>= {sum(r["kills"] for r in S)}, worlds with debug states {sum(1 for r in S if r["dbg"])}')
  print('  rival within ~1 screen',f"{100*near['on_screen']/tot:.0f}%", 'near',f"{100*near['near']/tot:.0f}%",'far',f"{100*near['far']/tot:.0f}%")
  print('  wizard fights',len(real),'first fight s',q(first),'gap s',q(gaps),'len s',q([f['e']-f['s'] for f in real]))
  print('  per fight dealt',q([f['d'] for f in real]),'taken',q([f['k'] for f in real]),'one-sided(taken<10%)',sum(1 for f in real if f['k']<0.1*max(1,f['d'])),'/',len(real))
  c=collections.Counter()
  for r in S: c.update(r['casts'])
  per=[(len(r['casts']),max(r['casts'].values())/sum(r['casts'].values()),len(r['book_end'])) for r in S if sum(r['casts'].values())>=5]
  print('  distinct cast/world',q([a for a,b,c in per]),'top share',q([b for a,b,c in per]),'book',q([c for a,b,c in per]))
print('damage to wizards by what struck (mine):',withcls.most_common(15))
