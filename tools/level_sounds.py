"""Sets the loudness of every sound so they sit together (data/sound_levels.json, and Sfx.VOLUME for the voices).

    python tools/level_sounds.py            # lists the sounds that are more than 3 dB from their target
    python tools/level_sounds.py --apply    # and writes the new values into scripts/core/sfx.gd

A sound's level is the RMS of its loud parts (everything over a tenth of its peak) plus its VOLUME entry. Each kind has a target, by the event in its name (owner__event): footsteps -46 dB,
landings -42, the voices -30, interface and weather -32, rumbles and whirls -20, explosions -22, creatures -26 and everything else -24. A boost is limited so
that the file's peak stays under -1 dB. Calls that pass their own volume_db (Sfx.play(name, at, db)) are not counted. Numbers only: judge by ear after.
"""
import os,re,glob,sys,numpy as np,soundfile as sf
os.chdir(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
path="scripts/core/sfx.gd"
src=open(path,encoding="utf-8",newline="").read(); nl="\r\n" if "\r\n" in src else "\n"; src=src.replace("\r\n","\n")
import json
blk=src[src.index("const VOLUME"):src.index("const REGISTRY")]
LV="data/sound_levels.json"; levels=json.load(open(LV))
vol={k:float(v) for k,v in re.findall(r'"([a-z_0-9]+)": (-?[0-9.]+)',blk)}; vol.update(levels)
peaks=[]
def level(p):
    x,r=sf.read(p,always_2d=True); x=x.mean(axis=1)
    win=int(0.05*r); e=np.array([np.sqrt(np.mean(x[i:i+win]**2)) for i in range(0,max(1,len(x)-win),win)])
    act=e[e>e.max()*0.1]; peaks.append(20*np.log10(np.abs(x).max()+1e-9)); return 20*np.log10(np.sqrt(np.mean(act**2))+1e-9)
g={}; pk={}
for f in glob.glob("audio/*"):
    if f.endswith(".import"): continue
    b=re.sub(r"\.(wav|ogg|mp3)$","",os.path.basename(f)); k=re.sub(r"_\d+$","",b); g.setdefault(k,[]).append(level(f)); pk[k]=max(pk.get(k,-99),peaks[-1])
def target(k):
    if k.startswith("wizard__step"): return -46
    if k.startswith("wizard__land"): return -42
    ev=k.partition("__")[2]
    if ev in ("click","page","book_open","book_close","rustle","wind"): return -32
    if ev in ("rumble","whirl"): return -20
    if ev=="explosion": return -22
    if k.startswith(("jump_voice","hurt_voice")): return -30  # a voice hurt is as loud as a jump
    if k.startswith("mob_"): return -26
    return -24
changes={}
for k,v in g.items():
    rms=float(np.mean(v)); cur=vol.get(k,0.0); eff=rms+cur; t=target(k)
    if abs(eff-t)>3.0:
        nv=min(round((t-rms)*2)/2, -1.0-pk[k]); changes[k]=(cur,nv)
        if nv<(t-rms)-0.5: print('  (peak-limited)',k,'effective',round(rms+nv,1),'target',t)
for k,(a,b) in sorted(changes.items()): print("%-16s %5.1f -> %5.1f"%(k,a,b))
if "--apply" in sys.argv:
    new=blk
    for k,(a,b) in changes.items():
        if k in levels or "__" in k: levels[k]=b
        elif re.search(r'"%s": -?[0-9.]+'%k,new): new=re.sub(r'"%s": -?[0-9.]+'%k,'"%s": %.1f'%(k,b),new)
        else: print("missing",k)
    json.dump(dict(sorted(levels.items())),open(LV,"w"),indent=1)
    src=src.replace(blk,new)
    open(path,"w",encoding="utf-8",newline="").write(src.replace("\n",nl))
