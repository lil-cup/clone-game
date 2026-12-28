"""Offline 2x2 vault depth and lock trials."""
import json,sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import campaign_batch as cb


def options(card,old):
    rows=card['map']
    size=max(len(rows),len(rows[0]))
    cells={(x+(size-len(row))//2,y+(size-len(rows))//2) for y,row in enumerate(rows)
           for x,k in enumerate(row) if k!='.'}
    def depth(x,y):
        return min(sum((x+i,t) in cells for t in ray) if vertical else sum((t,y+i) in cells for t in ray)
                   for i in range(2) for vertical,d in [(True,y),(False,x)]
                   for ray in (range(d),range(d+2,size)))
    initial=depth(*old)
    choices=[]
    for x,y in sorted(cells):
        if max(abs(x-old[0]),abs(y-old[1]))<3:continue
        if not all((x+i,y+j) in cells for i in range(-1,3) for j in range(-1,3)):continue
        d=depth(x,y)
        if d>max(1,initial):choices.append(dict(x=x,y=y,depth=d,old=initial))
    target={'E':4,'M':6,'H':8,'V':9}[card['goal']['tier']]
    return sorted(choices,key=lambda c:abs(c['depth']-target))[:24]


def run(n):
    card=cards[n]
    folder=root/f'new{n}'
    folder.mkdir(exist_ok=True,parents=True)
    job=dict(card,original=origins[n],options=options(card,origins[n]))
    cb.write_json(folder/'job.json',job)
    cb.godot_run(engine,folder,'game',['quick',folder/'job.json'],'PASS quick',script='tools/key_trial.gd')
    lines=(folder/'game.txt').read_text().splitlines()
    result={k:[json.loads(l[len(k)+1:]) for l in lines if l.startswith(k+' ')] for k in ['pick','run','control']}
    print(n,len(result['run']),flush=True)
    cb.write_json(folder/'result.json',result)


if __name__=='__main__':
    engine,src,dest=sys.argv[1:]
    root=Path(dest).resolve()
    if root==cb.ROOT or cb.ROOT in root.parents:raise ValueError('External folder required')
    cards={c['level']:c for c in json.load(open(src)) if 'vaults' in c['mechanics']}
    origins={40:(6,20),45:(1,17),49:(1,13),53:(5,27),63:(2,21),71:(3,15),86:(2,8),90:(2,11),142:(3,11),147:(3,10),177:(4,12),184:(2,11)}
    with ThreadPoolExecutor(5) as pool:list(pool.map(run,cards))
