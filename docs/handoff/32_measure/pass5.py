import sys,json,zstandard,io,os,collections,math
D=sys.argv[1]
rows=[json.loads(l) for l in open('rows.jsonl')]
w=[r for r in rows if r.get('world')=='World' and not r.get('skip') and r['file'].startswith('match') and r['keys']>=20 and r['dur']>=30 and r['n_brains']>=1]
BANDS=[(0,150),(150,300),(300,500),(500,800),(800,10**9)]
def band(d):
  for a,b in BANDS:
    if a<=d<b: return f'{a}-{b if b<10**9 else "+"}'
stat={'me':collections.defaultdict(lambda:[0,0,0.0]),'ai':collections.defaultdict(lambda:[0,0,0.0])}  # casts, hits, dmg
closer=collections.Counter()
for r in w:
  pid=r['pid']; pos={}; kind={}; pending=[]
  with open(os.path.join(D,r['file']),'rb') as f:
    t=io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(f),encoding='utf-8',errors='replace')
    prevd={}
    for line in t:
      if not any(k in line for k in ('"type":"wizard"','"type":"hit"','"type":"cast"')): continue
      d=json.loads(line); ty=d['type']; tt=d['t']
      if ty=='wizard':
        i=d.get('id'); kind[i]=d.get('kind')
        if 'x' in d:
          pos[i]=(d['x'],d['y'],d.get('vx',0))
      elif ty=='cast':
        i=d.get('id')
        if i not in pos: continue
        if i==pid:
          others=[(math.hypot(x-pos[i][0],y-pos[i][1]),j) for j,(x,y,_) in pos.items() if j!=pid and kind.get(j)=='brain']
          if not others: continue
          dist,j=min(others); who='me'
        elif kind.get(i)=='brain' and pid in pos:
          dist=math.hypot(pos[pid][0]-pos[i][0],pos[pid][1]-pos[i][1]); j=pid; who='ai'
        else: continue
        if dist>1500: continue
        s=stat[who][band(dist)]; s[0]+=1
        pending.append([tt,i,j,s])
      elif ty=='hit':
        by=d.get('by'); v=d.get('victim')
        for p in pending:
          if p[1]==by and p[2]==v and 0<=tt-p[0]<=2.0:
            if len(p)==4: p[3][1]+=1; p.append(True)
            p[3][2]+=d.get('amount') or 0
            break
        pending=[p for p in pending if tt-p[0]<=2.0]
for who in ('me','ai'):
  print('casts by',who,'(band px: casts, share that hit, dmg per cast)')
  for a,b in BANDS:
    k=f'{a}-{b if b<10**9 else "+"}'; c,h,dm=stat[who][k]
    if c: print(f'  {k:9s} {c:5d}  {100*h/c:4.0f}%  {dm/c:5.1f}')
