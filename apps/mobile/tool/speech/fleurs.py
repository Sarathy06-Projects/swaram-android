"""Public Google FLEURS dev set, Conneau et al., CC BY 4.0.
https://huggingface.co/datasets/google/fleurs
Create PCM16 fixtures with joined speakers and speed/noise variations.
"""
import math, csv, io, json, random, struct, sys, tarfile, wave
from pathlib import Path
import requests

root = Path(sys.argv[1])
root.mkdir(parents=True, exist_ok=True)
matched = '--matched' in sys.argv

def samples(code):
    url = f'https://huggingface.co/datasets/google/fleurs/resolve/main/data/{code}/'
    r = requests.get(url+'dev.tsv', timeout=40)
    r.raise_for_status()
    refs = {row[1]: row[2] for row in csv.reader(io.StringIO(r.content.decode()), delimiter='\t') if len(row)>3}
    items = []
    with requests.get(url+'audio/dev.tar.gz', headers={'Range':'bytes=0-12582911'}, stream=True,timeout=60) as stream:
        stream.raise_for_status()
        with tarfile.open(fileobj=stream.raw,mode='r|gz') as tar:
            for member in tar:
                key = Path(member.name).name
                if not member.isfile() or key not in refs: continue
                data = tar.extractfile(member).read()
                fmt, channels, rate = struct.unpack_from('<HHI',data,20)
                assert channels==1 and rate==16000 and fmt in (1,3)
                start = data.index(b'data')+8
                raw = data[start:start+struct.unpack_from('<I',data,start-4)[0]]
                if fmt==3:
                    raw = b''.join(struct.pack('<h', max(-32768,min(32767,round(n*32767)))) for n, in struct.iter_unpack('<f',raw))
                items.append((len(raw),key,refs[key],raw))
                if len(items)>=12: break
    print(code,len(items),flush=True)
    return sorted(items)

dataset = {c[:2]:samples(c) for c in ['ta_in','te_in','kn_in','ml_in','hi_in','en_us']}
cases=[]
def case(name,code,parts,speed=1,noise=0):
    if matched and name not in ('ta-en','te-en','hi-slow','ta-fast'): return
    def level(pcm):
        if not matched: return pcm
        samples = [v for v, in struct.iter_unpack('<h',pcm)]
        rms = math.sqrt(sum(v*v for v in samples)/len(samples))
        gain = min(2200/max(rms,1), 30000/max(map(abs,samples)))
        return b''.join(struct.pack('<h',round(v*gain)) for v in samples)
    raw=(b'\0'*6400).join(level(x[3]) for x in parts)
    if speed!=1 or noise:
        rng=random.Random(23)
        arr=[x for x, in struct.iter_unpack('<h',raw)]
        raw=b''.join(struct.pack('<h',max(-32768,min(32767,arr[int(i*speed)]+rng.randint(-noise,noise))))
                     for i in range(int(len(arr)/speed)))
    with wave.open(str(root/(name+'.wav')),'wb') as f:
        f.setparams((1,2,16000,0,'NONE','NONE'))
        f.writeframes(raw)
    cases.append(dict(id=name,matched=matched,language=code,reference=' '.join(x[2] for x in parts),
        files=[x[1] for x in parts],speed=speed,noise=noise,seconds=len(raw)/32000))
en=dataset['en']
for i,c in enumerate(['ta','hi','te','kn','ml']):
    case(c+'-en',c,[dataset[c][0],en[i]])
case('ta-only','ta',[dataset['ta'][1]])
case('en-only','ta',[en[1]])
case('ta-fast','ta',[dataset['ta'][2],en[0],dataset['ta'][3]],1.12)
case('ta-noise','ta',[dataset['ta'][4],en[1]],1,120)
case('hi-slow','hi',[dataset['hi'][1],en[0]],0.94)
(root/'cases.json').write_text(json.dumps(cases,ensure_ascii=False,indent=2),encoding='utf8')
print('Seconds',sum(c['seconds'] for c in cases))
