import json, subprocess, glob
from script import LINES
def dur(f): return float(subprocess.check_output(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',f]))
t=0.5; out=[]; prev=None
for i,(sc,_,who,txt) in enumerate(LINES):
    f=glob.glob(f'vo/{i:02d}_*.mp3')[0]; d=dur(f)
    if prev is not None: t += 0.2 if sc==prev else 0.4
    if sc=='turn': t+=0.2
    if sc=='end' and prev!='end': t+=0.4
    out.append(dict(i=i,scene=sc,who=who,file=f,start=round(t,2),dur=round(d,2),text=txt)); t+=d; prev=sc
json.dump(out,open('timing.json','w'),ensure_ascii=False,indent=1)
print('VO ends at', round(t,2))
for o in out: print(f"{o['start']:5.2f}-{o['start']+o['dur']:5.2f} {o['scene']:8s} {o['who']}")
inputs=[]; flt=[]
for k,o in enumerate(out):
    inputs+=['-i',o['file']]; ms=int(o['start']*1000); flt.append(f'[{k}:a]aresample=48000,adelay={ms}|{ms},highpass=f=85,acompressor=threshold=0.12:ratio=3:attack=5:release=120,equalizer=f=3200:t=q:w=1.2:g=2.5,equalizer=f=250:t=q:w=1:g=-2[v{k}]')
n=len(out)
flt.append(''.join(f'[v{k}]' for k in range(n))+f'amix=inputs={n}:normalize=0,asplit=2[vo][sc]')
flt.append(f'[{n}:a]aresample=48000,volume=0.32,afade=t=out:st=58.5:d=1.5[mu]')
flt.append('[mu][sc]sidechaincompress=threshold=0.02:ratio=8:attack=15:release=450:makeup=1[duck]')
flt.append('[duck][vo]amix=inputs=2:normalize=0,loudnorm=I=-14:TP=-1.0:LRA=9,atrim=0:60[out]')
subprocess.check_call(['ffmpeg','-y','-v','error',*inputs,'-i','music.mp3','-filter_complex',';'.join(flt),'-map','[out]','-ar','48000','-b:a','256k','draft_mix.mp3'])
print('mix ok', dur('draft_mix.mp3'))
