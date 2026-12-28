"""Read-only trial of localized color exchanges and queue chains."""
import json, random
from collections import Counter
from copy import deepcopy
from pathlib import Path
from statistics import mean
import phase_reserve as pr
from phase_selector import cb, DEFAULT, ThreadPoolExecutor, FIXED
from mosaic_shape import cells, front, shape
from chapter_art import metrics, neighbors


def art(rows,seed):
    rng=random.Random(seed)
    b=cells(rows)
    remaining=b.copy()
    # Local exchanges across detail boundaries. No new cells or added outlines.
    for layer in range(6):
        edge=front(remaining)
        inside=set(remaining)-edge
        if not inside:break
        count=Counter(b[p] for p in edge)
        order=sorted(edge,key=lambda p:(count[b[p]],p))
        for p in order:
            c=b[p]
            shell=layer==0 and c=='V' and p[1]>=len(rows)/2 and count['N']>20
            if shell and len(rows) in (24,25) and rng.random()<.38:continue
            if not shell and (count[c]>8 or rng.random()>.8):continue
            local=[q for q in sorted(inside) if abs(q[0]-p[0])+abs(q[1]-p[1])<=(8 if shell and len(rows)<=25 else 4)
                   and b[q]!=c and (b[q] not in 'NV' if shell else count[b[q]]>=5)]
            if not local:continue
            def merit(q):
                return sum(b.get(t)==b[q] for t in neighbors(*p))+sum(b.get(t)==c for t in neighbors(*q))+rng.random()*(7 if shell and len(rows)<=25 else 2)
            q=max(local,key=merit)
            count[c]-=1
            count[b[q]]+=1
            b[p],b[q]=b[q],b[p]
            inside.remove(q)
        for p in edge:remaining.pop(p)
    if len(rows)<=25:
        rest=b.copy()
        for _ in range(5):
            rim=front(rest)
            for t in rim:rest.pop(t)
            lower=sorted(t for t in rim if t[1]>=len(rows)/2)
            blue=[t for t in lower if b[t]=='V']
            rng.shuffle(blue)
            for t in blue[:max(0,len(blue)-int(.42*len(lower)))]:
                choices=[q for q in rest if b[q] not in 'NV']
                if not choices:break
                u=min(choices,key=lambda q:abs(q[0]-t[0])+abs(q[1]-t[1])+rng.random()*4)
                b[u],b[t]=b[t],b[u]
    new=[''.join(b.get((x,y),'.') for x in range(len(r))) for y,r in enumerate(rows)]
    assert Counter(''.join(new))==Counter(''.join(rows))
    return new


def forecast(entry,layers):
    # Approximate three consecutive column launches, subtracting already claimed hits.
    penalties=[]
    for i,edge in enumerate(layers):
        start=i/len(layers)
        groups=[col[int(start*len(col)):][:3] for col in entry['columns']]
        risks=[]
        for group in groups:
            left=edge.copy()
            returns=0
            for g in group:
                c=g['color']
                hits=min(left.get(c,0),g['ammo'])
                returns+=int(hits<g['ammo'])
                left[c]=left.get(c,0)-hits
            risks.append(returns)
        # Keep a way out with one free slot, penalize universally easy choices.
        penalties.append(max(0,min(risks)-1)+sum(x<=1 for x in risks)/len(risks))
    return mean(penalties)


def candidates(c,base):
    pool=[]
    for seed in range(24):
        rows=art(c['map'],seed)
        check=shape(c['map'],rows)
        m=metrics(rows)
        if not check['valid'] or m['shell'] or rows==c['map']:continue
        layers=check['layers']
        score=mean(len(layer) for layer in layers)+m['noise']*.4+m['patch']*.05
        pool.append((score,rows,layers))
    if not pool:return
    edits=pr.edits(c,base)
    for i,(_,rows,layers) in enumerate(sorted(pool)[:6]):
        d=deepcopy(c)
        d['map']=rows
        if i:
            for s,e in enumerate(c['layouts']):
                group=[t['entry'] for t in edits if t['slot']==s]
                if not group:continue
                ranked=sorted(group,key=lambda t:forecast(t,layers))
                d['layouts'][s]=ranked[(i-1)%len(ranked)]
        yield d


def assess(r):
    return dict(runs=r['run'],metrics=cb.metrics(r['run']),
                slots=[cb.metrics([x for x in r['run'] if x[0]==s]) for s in range(4)])


def recover(engine,root,n,c,base):
    import os,subprocess
    o=root/f'proof{n}'
    o.mkdir(exist_ok=True,parents=True)
    (o/'screen.gd').write_text('extends SceneTree\nconst Packs=preload("res://scripts/campaign_maps.gd")\nconst Builder=preload("res://tools/campaign_queues.gd")\nfunc restore(v):\n\tif v is Dictionary:\n\t\tfor k in v:v[k]=restore(v[k])\n\telif v is Array:\n\t\tfor k in v.size():v[k]=restore(v[k])\n\telif v is float and v==floor(v):return int(v)\n\treturn v\nfunc _initialize():\n\tvar job=restore(JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])))\n\tvar n=int(job.level)\n\tvar packs=Packs.new()\n\tpacks.open_playable(n)\n\tvar builder=Builder.new()\n\tfor i in job.maps.size():\n\t\tvar data=packs._maps[n].duplicate(true)\n\t\tdata.map=job.maps[i]\n\t\tvar board=Packs.new(func(_first):return {n:data}).open(n)\n\t\tif not board:continue\n\t\tboard.cache_lane_fronts()\n\t\tvar result=[]\n\t\tfor group in job.groups:\n\t\t\tvar found=[]\n\t\t\tfor k in group.size():\n\t\t\t\tvar cols:Array[Array]=[]\n\t\t\t\tcols.assign(group[k].columns)\n\t\t\t\tfor seed in 2:\n\t\t\t\t\tif builder.solved(board,cols,seed):\n\t\t\t\t\t\tfound.append([k,seed])\n\t\t\t\t\t\tbreak\n\t\t\t\tif found.size()>=3:break\n\t\t\tresult.append(found)\n\t\t\tif not found:break\n\t\tif result.size()==4 and result[3]:\n\t\t\tprint("ok ",JSON.stringify([i,result]))\n\t\t\tif i>3:break\n\tquit()\n')
    ed=pr.edits(c,base)
    maps=[art(c['map'],s) for s in range(12)]
    maps=[m for m in maps if not metrics(m)['shell'] and shape(c['map'],m)['valid']]
    groups=[[e]+[q['entry'] for q in ed if q['slot']==s] for s,e in enumerate(c['layouts'])]
    cb.write_json(o/'job.json',dict(level=n,groups=groups,maps=maps))
    subprocess.run([engine,'--headless','--path','.', '--script',str(o/'screen.gd'),'--',str(o/'job.json')],env=dict(os.environ,HOME=str(o)),stdout=open(o/'screenlog','w'),timeout=90,check=True,cwd=cb.ROOT)
    pool=[]
    for line in open(o/'screenlog'):
     if not line.startswith('ok '):continue
     i,r=json.loads(line[3:])
     d=deepcopy(c);d['map']=maps[i]
     layers=shape(c['map'],d['map'])['layers']
     for s,opts in enumerate(r):
      k,seed=min(opts,key=lambda x:forecast(groups[s][x[0]],layers))
      d['layouts'][s]=dict(groups[s][k],proof=seed)
     res=cb.sample(engine,o,d,'quick',list(range(4)))
     if res:
      m=cb.metrics(res['run'])
      pool.append((cb.cost(c['goal'],m)+m['adaptive']+m['reserve5'],i,d))
      if not m['lost'] or len(pool)>=2:break
    return pool


def trial(engine,source,root,n):
    c=json.loads((source/f'picked{n}.json').read_text())
    base=json.loads((source/f'test{n}.json').read_text())['after']
    pool=[]
    for i,d in enumerate(candidates(c,base)):
        r=cb.sample(engine,root,d,'quick',list(range(4)))
        if not r or not all(t[2] for t in r['checked']):continue
        x=assess(r)
        m=x['metrics']
        score=cb.cost(c['goal'],m)
        for k in ('adaptive','reserve5'):
            score+=m[k]+.5*max(s[k] for s in x['slots'])+5*m[k+'_limit']
        pool.append((score,i,d))
        print(n,i,round(score),flush=True)
        if len(pool)>=3:break
    if not pool:pool=recover(engine,root,n,c,base)
    if not pool:raise ValueError(('no proof',n))
    _,_,best=min(pool)
    cb.write_json(root/f'pick{n}.json',best)
    after=assess(pr.ps.play(engine,root,best,'main'))
    cb.write_json(root/f'end{n}.json',after)


if __name__=='__main__':
    import sys
    engine,source,root=sys.argv[1:]
    root=Path(root).resolve()
    if root==cb.ROOT or cb.ROOT in root.parents:raise ValueError('External folder required')
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(lambda n:trial(engine,Path(source),root,n),DEFAULT))
