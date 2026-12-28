"""Bounded offline repair on fixed draft maps."""
import os,json,sys
from pathlib import Path
from statistics import mean
from copy import deepcopy
from concurrent.futures import ThreadPoolExecutor
import phase_geometry as pg
from phase_selector import cb
ps=pg.pr.ps


def trace(c,tests,tempos):
    job=dict(c,tests=tests,tempos=tempos,seed=12000)
    folder=root/cb.digest(job)
    folder.mkdir(exist_ok=True,parents=True)
    file=folder/'result.json'
    if not file.exists():
        cb.write_json(folder/'job.json',job)
        cb.godot_run(engine,folder,'probe',['trace',folder/'job.json'],'PASS trace',script=str(root/'probe.gd'))
        rows=[json.loads(line[6:]) for line in (folder/'probe.txt').read_text().splitlines() if line.startswith('trace ')]
        cb.write_json(file,rows)
    return json.loads(file.read_text())


def probe(pair):
    n,s=pair
    c=read(n)
    old=before(n)
    tempos=[r[2] for r in old['runs'] if r[0]==s and r[1]=='plan' and r[3]!='clear']
    tempos+= [t for t in (30,21,39,26,34) if t not in tempos]
    ref=trace(c,[ps.baseline(c)[s]],tempos[:1])
    tests=ps.variants(c,ref,32)[:24]
    for i,test in enumerate(tests):test['id']=i
    ranked=[]
    for i,_,proof,stats in trace(c,tests,tempos):
        if len(stats)!=5 or any(r[2]!='clear' for r in stats):continue
        d=cb.difficulty(mean(r[0] for r in stats))
        entry=tests[i]['entry']
        entry['proof']=proof
        ranked.append((abs(d-c['goal']['d_target']),i,entry))
    print(n,s,len(ranked),flush=True)
    cb.write_json(root/f'options{n}-{s}.json',[r[2] for r in sorted(ranked)])


def read(n):
    return json.loads((src/f'pick{n}.json').read_text())


def before(n):
    return json.loads((src/f'end{n}.json').read_text())


def prepare():
    root.mkdir(exist_ok=True,parents=True)
    script=(cb.ROOT/'tools/phase_trace.gd').read_text()
    script=script.replace(' and packs._maps[n].map==job.map','').replace('board.cache_lane_fronts()', '''var data: Dictionary=packs._maps[n].duplicate(true)
	data.map=job.map
	board=Packs.new(func(_first):return {n:data}).open(n)
	board.cache_lane_fronts()''').replace('for test in restore_numbers(job.tests):','''var success:=0
	for test in restore_numbers(job.tests):
		if success>=3:break''').replace('print("trace ",','''if stats.back()[2]=="clear":success+=1
		print("trace ",''')
    (root/'probe.gd').write_text(script)


def targets(n):
    old=before(n)
    return [(n,s) for s,m in enumerate(old['slots']) if m['lost'] or
            (not old['metrics']['lost'] and cb.deviation(read(n)['goal'],old['metrics']['d']) and cb.deviation(read(n)['goal'],m['d']))]


def init():
    global src,root,engine
    engine=sys.argv[1]
    src,root=map(lambda x:Path(x).resolve(),sys.argv[2:4])
    if root==src or root==cb.ROOT or cb.ROOT in root.parents:raise ValueError('External output required')
    prepare()
    with ThreadPoolExecutor(5) as pool:
        list(pool.map(probe,[pair for n in (109,104,102,103) for pair in targets(n)]))


def finish(n):
    from itertools import product
    from auto_balance import SPREAD_LIMITS
    c=read(n)
    old=before(n)
    cb.validate_runs(old['runs'],'main',list(range(4)),full=True)
    trial=deepcopy(c)
    slots=[]
    for _,s in targets(n):
        opts=json.loads((root/f'options{n}-{s}.json').read_text())
        if opts:
            trial['layouts'][s]=opts[0]
            slots.append(s)
    ps.guard(c,trial)
    fresh=cb.sample(engine,root,trial,'main',slots) if slots else None
    if fresh and not all(row[2] for row in fresh['checked']):
        raise ValueError('charges')
    choices=[]
    for mask in product([False,True],repeat=len(slots) if fresh else 0):
        use={s for s,enabled in zip(slots,mask) if enabled}
        candidate=deepcopy(c)
        rows=[]
        for s in range(4):
            if s in use:candidate['layouts'][s]=trial['layouts'][s]
            rows.extend(r for r in (fresh['run'] if s in use else old['runs']) if r[0]==s)
        cb.validate_runs(rows,'main',list(range(4)),full=True)
        stats=pg.assess(dict(run=rows))
        m=stats['metrics']
        g=c['goal']
        cost=cb.spam_gap(g,m)+cb.adaptive_gap(g,m,old['metrics'])
        for key,limit in SPREAD_LIMITS.items():
            rates=[r[key] for r in stats['slots']]
            cost+=max(0,max(rates)-min(rates)-limit)
            cost+=m[key]+100*m[key+'_limit']/m[key+'_runs']
        key=(m['lost'],cb.deviation(g,m['d']),cost,len(use))
        choices.append((key,candidate,stats))
    key,best,result=min(choices,key=lambda item:item[0])
    ps.guard(c,best)
    cb.write_json(root/f'pick{n}.json',best)
    cb.write_json(root/f'end{n}.json',result)
    print(n,key,flush=True)


def complete():
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(finish,ps.DEFAULT))


if __name__=='__main__':
    init()
    complete()
