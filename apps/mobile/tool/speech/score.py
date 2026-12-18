"""Score saved public replay locally. Never calls the provider."""
import base64
import json
from pathlib import Path
from statistics import median
import sys
import unicodedata

def tokens(s):
    return ''.join(c if unicodedata.category(c)[0] in 'LMN' else ' '
                   for c in unicodedata.normalize('NFC',s.casefold())).split()

def distance(a,b,indel=False):
    costs=list(range(len(b)+1))
    for i,x in enumerate(a):
        new=[i+1]
        for j,y in enumerate(b):
            new.append(min(new[-1]+1,costs[j+1]+1,costs[j]+(0 if x==y else 2 if indel else 1)))
        costs=new
    return costs[-1]

def latin(words):
    return [w for w in words if w.isascii() and w.isalpha()]

def local(words):
    return [w for w in words if any('\u0900'<=c<='\u0dff' for c in w)]

def retention(a,b):
    # LCS counts matches in order, with repetitions counted at most once.
    return [(len(a)+len(b)-distance(a,b,True))//2,len(a)]

roman_refs=json.loads(Path(__file__).with_name('roman.json').read_text(encoding='utf8'))

def metrics(case):
    ref,raw,native,roman=[tokens(case[k]) for k in ('reference','raw','native','romanized')]
    rc=''.join(ref)
    result={'wer':[distance(ref,raw),len(ref)],
            'cer':[distance(rc,''.join(raw)),len(rc)],
            'native_wer':[distance(ref,native),len(ref)],
            'english':retention(latin(ref),latin(raw)),
            'local':retention(local(ref),local(raw)),
            'latin_kept':retention(latin(raw),latin(roman))}
    reference=' '.join(roman_refs.get(f,'') for f in case['files']).strip()
    if reference:
        case['romanReference']=reference
        result['roman_formatter']=retention(tokens(reference),tokens(case['romanFromReference']))
    if case.get('romanReference'):
        result['roman_matches']=retention(tokens(case['romanReference']),roman)
    return result

def summarize(cases):
    fields=set().union(*(c['scores'] for c in cases))
    summary={}
    for key in sorted(fields):
        a,b=map(sum,zip(*(c['scores'][key] for c in cases if key in c['scores'])))
        summary[key]=round(100*a/b,2) if b else None
    return summary

if __name__=='__main__':
    for path in sys.argv[1:]:
        root=Path(path)
        cases=json.loads((root/'replay.json').read_text(encoding='utf8'))
        ok=[]
        for case in cases:
            if not case.get('raw','').strip(): continue
            case['scores']=metrics(case)
            ok.append(case)
            print(case['id'],case['detected'],summarize([case]))
        print('failure rate',1-len(ok)/len(cases),'median ms',median(c['ms'] for c in cases))
        print(summarize(ok))
        with (root/'android.tsv').open('w',encoding='utf8') as fixture:
            for c in ok:
                texts=[base64.b64encode(c[k].encode()).decode() for k in ('raw','native','romanized')]
                print(c['id'],c['language'],*texts,sep='\t',file=fixture)
        (root/'scores.json').write_text(json.dumps(cases,ensure_ascii=False,indent=2),encoding='utf8')
