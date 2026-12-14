import sys,json,zstandard,io,os,collections,statistics as st
D=sys.argv[1]
rows=[json.loads(l) for l in open('rows.jsonl')]
w=[r for r in rows if r.get('world')=='World' and not r.get('skip') and r['file'].startswith('match') and r['keys']>=20 and r['dur']>=30 and r['n_brains']>=1]
DEF={"Barrier","Decoy","Stone Wall","Smoke Screen","Gust","Eclipse","Sneak","Blizzard","Ice Prison","Mudslide","Silence","Crimson Veil","Obsidian Armor","Shadow Step"}
travel=collections.defaultdict(list)   # attacker spell -> seconds from cast to hit on me
draw=collections.defaultdict(list)     # my spell -> seconds from button down to cast
reply=collections.Counter()            # what I did within 1.5 s of an incoming cast aimed near me
incoming_n=0; def_cast_total=0; def_in_time=0
aicast=collections.Counter()
for r in w:
  pid=r['pid']; wiz={}; lastcast={}; down=None; incoming=[]; mycasts=[]; pos={}
  with open(os.path.join(D,r['file']),'rb') as f:
    t=io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(f),encoding='utf-8',errors='replace')
    for line in t:
      if not any(k in line for k in ('"type":"wizard"','"type":"hit"','"type":"cast"','"type":"click"')): continue
      d=json.loads(line); ty=d['type']; tt=d['t']
      if ty=='wizard':
        wiz[d.get('id')]=d.get('kind')
        if 'x' in d: pos[d.get('id')]=(d['x'],d['y'])
      elif ty=='click':
        if d.get('down'):
          if down is None: down=tt
      elif ty=='cast':
        i=d.get('id')
        if i==pid:
          if down is not None and tt-down<5: draw[d['spell']].append(tt-down)
          down=None; mycasts.append((tt,d['spell']))
        elif wiz.get(i)=='brain':
          aicast[d['spell']]+=1
          lastcast[i]=(tt,d['spell'])
          if pid in pos and i in pos:
            px,py=pos[pid]; ax,ay=pos[i]
            if abs(px-ax)<900 and abs(py-ay)<500: incoming.append((tt,d['spell']))
      elif ty=='hit' and d.get('victim')==pid and wiz.get(d.get('by'))=='brain':
        c=lastcast.get(d.get('by'))
        if c and 0<=tt-c[0]<4: travel[c[1]].append(tt-c[0])
  for tt,s in incoming:
    incoming_n+=1
    resp=[m for m in mycasts if 0<m[0]-tt<=1.5]
    reply['nothing' if not resp else 'defense' if any(m[1] in DEF for m in resp) else 'attack/other']+=1
  def_cast_total+=sum(1 for m in mycasts if m[1] in DEF)
def q(xs): xs=sorted(xs); return f"{xs[len(xs)//4]:.2f}/{st.median(xs):.2f}/{xs[3*len(xs)//4]:.2f} (n={len(xs)})"
print('INCOMING: seconds from AI cast to the hit landing on me (q1/median/q3)')
for s,v in sorted(travel.items(),key=lambda x:-len(x[1]))[:12]: print(f'  {s:16s} {q(v)}')
allt=[x for v in travel.values() for x in v]; print('  all',q(allt), ' share under 0.5s',f"{100*sum(1 for x in allt if x<0.5)/len(allt):.0f}%",' under 1s',f"{100*sum(1 for x in allt if x<1)/len(allt):.0f}%")
print('MINE: seconds from first button down to the spell going off')
for s,v in sorted(draw.items(),key=lambda x:-len(x[1]))[:22]:
  print(f'  {s:16s} {q(v)}', '  <- defense' if s in DEF else '')
print('my reply within 1.5 s of an AI cast near me:',dict(reply),'of',incoming_n)
print('my defensive casts total',def_cast_total)
print('AI casts top',aicast.most_common(12))
