"""Offline five-window queue selection. All boards are copies."""
import json
import random
from copy import deepcopy
from statistics import mean
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import campaign_batch as cb
import no_plan

DEFAULT = [102,103,104,109]
FIXED = {'lock','pair','group_size','pipe'}


def trace(engine,root,card,tests,tempos):
    job = {k:card[k] for k in ('level','signature','map','layouts')}
    job.update(tests=tests,tempos=tempos)
    folder = root/'trace'/cb.digest(job)
    folder.mkdir(exist_ok=True,parents=True)
    file=folder/'result.json'
    if not file.exists():
        cb.write_json(folder/'job.json',job)
        cb.godot_run(engine,folder,'phase',['trace',folder/'job.json'],'PASS trace',
                     script='tools/phase_trace.gd')
        rows=[json.loads(line[6:]) for line in (folder/'phase.txt').read_text().splitlines()
              if line.startswith('trace ')]
        cb.write_json(file,rows)
    return json.loads(file.read_text())


def baseline(card):
    return [dict(id=i,slot=i,entry=e) for i,e in enumerate(card['layouts'])]


def variants(card,reference,attempts):
    rng=random.Random(101010+card['level'])
    tests=[]
    for _,slot,_,stats in reference:
        raw,windows,outcome=stats[0]
        src=card['layouts'][slot]
        valid=[w for w in windows if w['samples']]
        seen={cb.layout_key(src)}
        for attempt in range(attempts):
            entry=deepcopy(src)
            cols=entry['columns']
            guns=[(x,y,g) for x,col in enumerate(cols) for y,g in enumerate(col)
                  if not FIXED.intersection(g)]
            # Reopen a congested phase or defer a useful color in an easy one.
            for j in range(1+attempt%4):
                w=valid[(attempt+j)%len(valid)]
                edge=w['edge']
                starts=[len(col)-left for col,left in zip(cols,w['left'])]
                active=[t for t in guns if 0<=t[1]-starts[t[0]]<=1]
                later=[t for t in guns if t[1]-starts[t[0]]>=2]
                if not active or not later:
                    continue
                relieve=(outcome!='clear' and w==valid[-1]) or w['peak']==5 or attempt%5==0
                def score(t):
                    g=t[2]
                    return edge.get(g['color'],0)/g['ammo']+rng.random()*.7
                a=(min if relieve else max)(active,key=score)[2]
                b=(max if relieve else min)(later,key=score)[2]
                for k in ('color','ammo'):
                    a[k],b[k]=b[k],a[k]
            key=cb.layout_key(entry)
            if key not in seen:
                entry.pop('attempt',None)
                seen.add(key)
                tests.append(dict(id=len(tests),slot=slot,entry=entry))
    return tests


def pressure(w):
    return (w['peak']+w['depth']/max(1,w['found'])+
            min(2,w['empty_returns'])-w['options']/max(1,w['samples']))


def screen(engine,root,c,attempts):
    base=trace(engine,root,c,baseline(c),[27])
    assert len(base)==4
    tests=variants(c,base,attempts)
    results=trace(engine,root,c,tests,[27,21,39])
    ranked=[[] for _ in range(4)]
    for idx,slot,proof,stats in results:
        if len(stats)!=3 or any(s[2]!='clear' for s in stats):
            continue
        d=cb.difficulty(mean(s[0] for s in stats))
        profile=[mean(pressure(s[1][k]) for s in stats) for k in range(5)]
        cost=abs(d-c['goal']['d_target'])-mean(profile)-min(profile)
        entry=tests[idx]['entry']
        entry['proof']=proof
        ranked[slot].append((cost,idx,entry))
    for record in base:
        slot=record[1]
        if ranked[slot]:
            continue
        extra=variants(c,[record],attempts*4)[attempts:]
        for i,t in enumerate(extra):
            t['id']=i
        if not extra:
            continue
        for idx,_,proof,stats in trace(engine,root,c,extra,[21,27,39]):
            if all(s[2]=='clear' for s in stats):
                e=extra[idx]['entry']
                e['proof']=proof
                d=cb.difficulty(mean(s[0] for s in stats))
                ranked[slot].append((abs(d-c['goal']['d_target']),idx,e))
    print(c['level'],'shortlist' ,list(map(len,ranked)),flush=True)
    return [[t[2] for t in sorted(group)] for group in ranked]


def guard(original,card):
    if dict(card,layouts=original['layouts'])!=original or len(card['layouts'])!=4:
        raise ValueError('Only queues may change')
    if len({cb.layout_key(e) for e in card['layouts']})!=4:
        raise ValueError('Duplicate queues')
    def fingerprint(e):
        columns=e['columns']
        payload=sorted((g['color'],g['ammo']) for col in columns for g in col)
        masks=[[g if FIXED.intersection(g) else {k:v for k,v in g.items() if k not in ('color','ammo')}
                for g in col] for col in columns]
        return payload,masks
    if list(map(fingerprint,original['layouts']))!=list(map(fingerprint,card['layouts'])):
        raise ValueError('Invalid mutation')


def play(engine,root,c,mode):
    result=cb.sample(engine,root,c,mode,[0,1,2,3])
    if not result or not all(row[2] for row in result['checked']):
        raise ValueError('Proof or charges failed')
    return result


def choose(engine,root,card,ranked,width=3):
    from itertools import product
    options=[[] for _ in range(4)]
    goal=card['goal']
    for i in range(-1,width):
        trial=deepcopy(card)
        if i>=0:
            for slot,group in enumerate(ranked):
                if i<len(group):
                    trial['layouts'][slot]=group[i]
        guard(card,trial)
        quick=play(engine,root,trial,'quick')
        for s,e in enumerate(trial['layouts']):
            if i>=len(ranked[s]):
                continue
            rows=[r for r in quick['run'] if r[0]==s]
            options[s].append((e,rows))
    # Additional tempos are used for screening only. Never count truncated runs as defeats.
    tests=[dict(id=i,slot=s,entry=e) for s,opts in enumerate(options)
           for i,(e,_) in enumerate(opts)]
    stats={(s,i):runs for i,s,_,runs in trace(engine,root,card,tests,[22,26,30,34,38])}
    def rank(combo):
        runs=[stats[s,i] for s,i in enumerate(combo)]
        failures=sum(any(r[2]!='clear' for r in group) for group in runs)
        rows=[r for s,i in enumerate(combo) for r in options[s][i][1]]
        m=cb.metrics(rows)
        if failures or m['lost']:
            return (failures+m['lost'],sum(len(group)<5 for group in runs),
                    m['adaptive']+m['reserve5']+cb.spam_gap(goal,m))
        d=cb.difficulty(mean(r[0] for group in runs for r in group))
        rates=[cb.metrics(options[s][i][1]) for s,i in enumerate(combo)]
        spread=sum(max(r[k] for r in rates)-min(r[k] for r in rates) for k in ('adaptive','mixed','reserve5'))
        return (0,6*cb.deviation(goal,d)+abs(d-goal['d_target'])+cb.spam_gap(goal,m)
                +.55*m['reserve5']+m['adaptive']+.15*m['random']+.08*spread
                +sum(m[k+'_limit'] for k in ('adaptive','mixed','reserve5','random')))
    best=min(product(*(range(len(o)) for o in options)),key=rank)
    after=dict(card,layouts=[options[s][i][0] for s,i in enumerate(best)])
    guard(card,after)
    print(card['level'],'selected',best,rank(best),flush=True)
    return after


def compare(engine,root,card,after,mode='main'):
    guard(card,after)
    result={'level':card['level'],'goal':card['goal'],'layouts':after['layouts']}
    for label,c in [('before',card),('after',after)]:
        run=play(engine,root,c,mode)
        rows=run['run']
        result[label]=dict(metrics=cb.metrics(rows),runs=rows,
                           slots=[cb.metrics([r for r in rows if r[0]==s]) for s in range(4)],
                           trace=trace(engine,root,c,baseline(c),[27]))
    return result


def process(engine,root,card,attempts=20,width=3,mode='main'):
    ranked=screen(engine,root,card,attempts)
    candidate=choose(engine,root,card,ranked,width)
    return compare(engine,root,card,candidate,mode)


def holdout(engine,root,card):
    job={k:card[k] for k in ('level','signature','map','layouts')}
    job.update(tests=baseline(card),tempos=[18,22,24,32,38],seed=13000,holdout=10)
    folder=root/'holdout'/cb.digest(job)
    folder.mkdir(exist_ok=True,parents=True)
    file=folder/'result.json'
    if file.exists():
        return json.loads(file.read_text())
    cb.write_json(folder/'job.json',job)
    cb.godot_run(engine,folder,'phase',['trace',folder/'job.json'],'PASS trace',
                 script='tools/phase_trace.gd')
    lines=(folder/'phase.txt').read_text().splitlines()
    rows=[json.loads(line[4:]) for line in lines if line.startswith('run ')]
    traces=[json.loads(line[6:]) for line in lines if line.startswith('trace ')]
    for _,s,_,stats in traces:
        for tempo,(raw,_,outcome) in zip(job['tempos'],stats):
            rows.append([s,'plan',tempo,outcome,raw,None])
    cb.ROUNDS['holdout']=(job['holdout'],job['tempos'])
    cb.validate_runs(rows,'holdout',list(range(4)),full=True)
    data=dict(metrics=cb.metrics(rows),runs=rows,trace=traces,
              slots=[cb.metrics([r for r in rows if r[0]==s]) for s in range(4)])
    cb.write_json(file,data)
    return data


def combine(card,reports):
    """Choose one layout per slot on training runs, not on held-out runs."""
    from itertools import product
    g=card['goal']
    pools=[{} for _ in range(4)]
    for report in reports:
        guard(card,dict(card,layouts=report['layouts']))
        for label in ('before','after'):
            layouts=card['layouts'] if label=='before' else report['layouts']
            for slot,e in enumerate(layouts):
                rows=[r for r in report[label]['runs'] if r[0]==slot]
                pools[slot][cb.layout_key(e)]=(e,rows,cb.metrics(rows))
    def rank(combo):
        rows=[r for _,runs,_ in combo for r in runs]
        m=cb.metrics(rows)
        spread=0
        for key,limit in [('reserve5',35),('adaptive',35),('mixed',20),('random',35)]:
            rates=[s[key] for _,_,s in combo]
            spread+=max(0,max(rates)-min(rates)-limit)
        # A simulation limit is unresolved. Charge half a win for it in selection.
        risk=sum(w*(m[k]+50*m[k+'_limit']/m[k+'_runs'])
                 for k,w in [('reserve5',1),('adaptive',1.3),('random',.15)])
        distance=cb.deviation(g,m['d']) if not m['lost'] else 0
        return (m['lost'],3*distance+1.5*cb.spam_gap(g,m)+risk+.2*spread)
    best=min(product(*(o.values() for o in pools)),key=rank)
    result=dict(card,layouts=[e for e,_,_ in best])
    guard(card,result)
    return result


def verify(engine,root,card,reports):
    winner=combine(card,reports)
    return dict(level=card['level'],goal=card['goal'],layouts=winner['layouts'],
                before=holdout(engine,root,card),after=holdout(engine,root,winner),
                no_plan=no_plan.measure(engine,root,winner))


def audit(result):
    from auto_balance import SPREAD_LIMITS
    before=result['before']['metrics']
    after=result['after']['metrics']
    goal=result['goal']
    reasons=[]
    if after['lost']:
        reasons.append('plan')
    elif cb.deviation(goal,after['d']):
        reasons.append('D')
    if cb.spam_gap(goal,after):
        reasons.append('mixed')
    if cb.adaptive_gap(goal,after,before):
        reasons.append('adaptive-cap')
    for key in ('reserve5','adaptive'):
        if after[key]>before[key]:
            reasons.append(key)
    spreads={}
    for key,limit in SPREAD_LIMITS.items():
        rates=[s[key] for s in result['after']['slots']]
        spreads[key]=max(rates)-min(rates)
        if spreads[key]>limit:
            reasons.append('spread-'+key)
    if 'no_plan' in result:
        reasons.extend(no_plan.reasons(result['no_plan']))
    elif no_plan.required(result):
        reasons.append('no-plan-missing')
    return dict(review=reasons,spread=spreads)


def improve(engine,root,card,first):
    """Retry unstable slots while keeping every other column mask unchanged."""
    candidate=dict(card,layouts=deepcopy(first['layouts']))
    reference=first['before']['trace']
    for slot,m in enumerate(first['after']['slots']):
        old=first['before']['slots'][slot]
        if not m['lost']:
            continue
        tests=variants(card,reference[slot:slot+1],55)[18:45]
        for i,t in enumerate(tests):
            t['id']=i
        good=[]
        if tests:
            for i,_,proof,stats in trace(engine,root,card,tests,[26,30,34,21,39]):
                if all(s[2]=='clear' for s in stats):
                    entry=tests[i]['entry']
                    entry['proof']=proof
                    d=cb.difficulty(mean(s[0] for s in stats))
                    good.append((abs(d-card['goal']['d_target']),i,entry))
        if good:
            candidate['layouts'][slot]=min(good)[2]
        elif old['lost']<m['lost']:
            candidate['layouts'][slot]=card['layouts'][slot]
    return compare(engine,root,card,candidate)


def run():
    import argparse
    from auto_balance import runtime_key
    parser=argparse.ArgumentParser()
    parser.add_argument('output',type=Path)
    parser.add_argument('--engine',default='godot')
    parser.add_argument('--levels',type=int,nargs='+',default=DEFAULT)
    parser.add_argument('--mode',choices=('main','final'),default='main')
    parser.add_argument('--verify',action='store_true')
    parser.add_argument('--workers',type=int,default=4)
    args=parser.parse_args()
    folder=args.output.resolve()
    if cb.ROOT in folder.parents or folder==cb.ROOT:
        parser.error('Choose an output directory outside the game')
    root=folder/runtime_key(args.engine)
    cards,_=cb.inventory(args.engine,root)
    def task(n):
        if not 1<=n<=len(cards) or len(cards[n-1]['layouts'])!=4:
            raise ValueError(n)
        result=process(args.engine,root,cards[n-1],mode=args.mode)
        cb.write_json(folder/f'{n}-{args.mode}.json',result)
        if args.verify:
            if args.mode!='main':
                raise ValueError('Use main for selection to keep holdout independent')
            second=improve(args.engine,root,cards[n-1],result)
            test=verify(args.engine,root,cards[n-1],[result,second])
            test['audit']=audit(test)
            cb.write_json(folder/f'{n}-holdout.json',test)
    with ThreadPoolExecutor(args.workers) as executor:
        list(executor.map(task,args.levels))


if __name__=='__main__':
    run()
