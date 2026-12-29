"""Offline selection on 13.10.10 copies. No campaign writes."""
import json
import random
from collections import Counter
from copy import deepcopy
from itertools import product
from pathlib import Path
from statistics import mean
import phase_selector as ps
from phase_selector import cb


def fingerprint(entry):
    ammo=Counter()
    mask=[]
    for col in entry['columns']:
        row=[]
        for g in col:
            ammo[g['color']]+=g['ammo']
            row.append(g if ps.FIXED.intersection(g) else {k:v for k,v in g.items() if k not in ('color','ammo')})
        mask.append(row)
    return ammo,mask


def edits(c,base):
    rng=random.Random(1310101+c['level'])
    tests=[]
    for _,s,_,stats in base['trace']:
        src=c['layouts'][s]
        seen={cb.layout_key(src)}
        phases=max((w for _,w,_ in stats),key=lambda ws:sum(bool(w['samples']) for w in ws))
        for attempt in range(12):
            e=deepcopy(src)
            cols=e['columns']
            guns=[(x,y,g) for x,col in enumerate(cols) for y,g in enumerate(col) if not ps.FIXED.intersection(g)]
            for j in range(1+attempt%3):
                w=phases[(attempt+j*2)%5]
                if not w['samples']:continue
                edge=w['edge']
                starts=[len(col)-left for col,left in zip(cols,w['left'])]
                heads=[g for x,y,g in guns if y==starts[x]]
                deep=[g for x,y,g in guns if y>=starts[x]+1]
                if not heads or not deep:continue
                ease=w['peak']==5 and (base['slots'][s]['lost'] or attempt%4==0)
                def priority(g):
                    return edge.get(g['color'],0)/g['ammo']+rng.random()*.55
                a=(min if ease else max)(heads,key=priority)
                b=(max if ease else min)(deep,key=priority)
                if attempt%4!=3:
                    for k in ('color','ammo'):a[k],b[k]=b[k],a[k]
                pairs=[(u,v) for u in heads for v in deep if u['color']==v['color']]
                if pairs:
                    u,v=rng.choice(pairs)
                    # Leave more partially spent shooters on the belt when reserve pressure is low.
                    if ease:u,v=v,u
                    delta=min(rng.randint(3,10),v['ammo']-10,40-u['ammo'])
                    if delta>0:
                        v['ammo']-=delta
                        u['ammo']+=delta
            key=cb.layout_key(e)
            if key in seen:continue
            seen.add(key)
            assert fingerprint(src)==fingerprint(e)
            e.pop('attempt',None)
            tests.append(dict(id=len(tests),slot=s,entry=e))
    return tests


def exposure(e,w):
    # Estimate cost of a wrong choice by the unused charge after visible hits.
    edge=w['edge']
    heads=[col[len(col)-left] for col,left in zip(e['columns'],w['left']) if left]
    hits=[min(1,edge.get(g['color'],0)/g['ammo']) for g in heads]
    alternatives=len({g['color'] for g in heads if g['color'] in edge})
    mistake=max(hits,default=0)-mean(hits or [0])
    return max(0,alternatives-2)+abs(w['peak']-4)-2*mistake+.25*w['options']/w['samples']


def shortlist(engine,root,c,base):
    tests=edits(c,base)
    ranks=[[] for _ in range(4)]
    for i,s,proof,stats in ps.trace(engine,root,c,tests,[26,34,21]):
        if any(outcome!='clear' for _,_,outcome in stats):continue
        e=tests[i]['entry']
        e['proof']=proof
        d=cb.difficulty(mean(r[0] for r in stats))
        penalties=[exposure(e,w) for _,ws,_ in stats for w in ws if w['samples']]
        score=abs(d-c['goal']['d_target'])+2*mean(penalties)+max(penalties)
        ranks[s].append((score,i,e))
    return [[e for _,_,e in sorted(group)] for group in ranks]


def select(engine,root,c,ranks):
    from auto_balance import SPREAD_LIMITS
    opts=[[] for _ in ranks]
    for i in [-1,0,1]:
        trial=deepcopy(c)
        for s,group in enumerate(ranks):
            if 0<=i<len(group):trial['layouts'][s]=group[i]
        res=ps.play(engine,root,trial,'quick')
        for s,e in enumerate(trial['layouts']):
            if i>=len(ranks[s]):continue
            rows=[r for r in res['run'] if r[0]==s]
            opts[s].append((e,rows,cb.metrics(rows)))
    def score(combo):
        m=cb.metrics([r for _,rows,_ in combo for r in rows])
        cost=cb.spam_gap(c['goal'],m)+cb.adaptive_gap(c['goal'],m)
        if not m['lost']:cost+=4*cb.deviation(c['goal'],m['d'])
        for k,weight in [('adaptive',1.4),('reserve5',1),('mixed',.2),('random',.1)]:
            # Treat a limit as a possible win for selection.
            rates=[s[k]+100*s[k+'_limit']/s[k+'_runs'] for _,_,s in combo]
            cost+=weight*(mean(rates)+.45*max(rates)+.4*max(0,max(rates)-min(rates)-SPREAD_LIMITS[k]))
        return m['lost'],cost
    combos=(x for x in product(*opts) if len({cb.layout_key(e) for e,_,_ in x})==4)
    best=min(combos,key=score)
    return dict(c,layouts=[e for e,_,_ in best])


def evaluate(engine,root,c,base,ranks):
    updated=select(engine,root,c,ranks)
    # A previous planner failure cannot be hidden by a good quick score.
    for slot,m in enumerate(base['slots']):
        if not m['lost'] or updated['layouts'][slot]!=c['layouts'][slot]:
            continue
        tests=[dict(slot=slot,id=i,entry=e) for i,e in enumerate(ranks[slot])]
        if not tests:continue
        stats=ps.trace(engine,root,c,tests,[19,23,25,31,37])
        good=[(abs(cb.difficulty(mean(x[0] for x in st))-c['goal']['d_target']),i)
              for i,_,_,st in stats if st[-1][2]=='clear']
        if good:
            updated['layouts'][slot]=ranks[slot][min(good)[1]]
    assert len({cb.layout_key(e) for e in updated['layouts']})==4
    assert dict(updated,layouts=c['layouts'])==c
    assert list(map(fingerprint,c['layouts']))==list(map(fingerprint,updated['layouts']))
    cb.write_json(root/f"picked{c['level']}.json",updated)
    result=dict(level=c['level'],goal=c['goal'],layouts=updated['layouts'],
                before=base,after=ps.holdout(engine,root,updated))
    result['no_plan']=ps.no_plan.measure(engine,root,updated)
    result['audit']=ps.audit(result)
    cb.write_json(root/f"test{c['level']}.json",result)
    return result


if __name__=='__main__':
    import argparse
    from auto_balance import runtime_key
    cli=argparse.ArgumentParser()
    cli.add_argument('source',type=Path)
    cli.add_argument('output',type=Path)
    cli.add_argument('--engine',default='godot')
    args=cli.parse_args()
    if args.output.resolve()==cb.ROOT or cb.ROOT in args.output.resolve().parents:
        cli.error('Choose an external output folder')
    root=args.output/runtime_key(args.engine)
    def task(n):
        c=json.loads((args.source/f'selected{n}.json').read_text())
        base=ps.holdout(args.engine,root,c)
        ranks=shortlist(args.engine,root,c,base)
        return evaluate(args.engine,root,c,base,ranks)
    with ps.ThreadPoolExecutor(4) as executor:
        list(executor.map(task,ps.DEFAULT))
