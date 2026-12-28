"""One external chapter preview and regression gate."""
from pathlib import Path
import json,csv,sys
from concurrent.futures import ThreadPoolExecutor
from statistics import mean
import mixed_art as art
import phase_geometry as pg
from phase_selector import FIXED
from collections import Counter
from copy import deepcopy
import auto_balance as auto
import campaign_batch as cb

cb.ROUNDS['pilot']=(5,[21,27,39])


def minimum_charge(rows):
    from chapter_art import cells,neighbors
    board=cells(rows)
    counts=Counter(board.values())
    for color in sorted(counts):
        while counts[color]<10:
            border={q for pos,c in board.items() if c==color for q in neighbors(*pos)
                    if q in board and board[q]!=color and counts[board[q]]>10}
            if not border:raise ValueError('Cannot expand accent')
            def rank(q):
                around=[board.get(pos) for pos in neighbors(*q)]
                return around.count(color)-around.count(board[q]),counts[board[q]],q
            pos=max(border,key=rank)
            counts[board[pos]]-=1
            board[pos]=color
            counts[color]+=1
    return [''.join(board.get((x,y),'.') for x in range(len(r))) for y,r in enumerate(rows)]


def pressure_repairs(r):
    """Shift a scarce color forward in one lane at a time; keep a second lane open."""
    goal,layouts,traces = r['draft'][0]
    result=[]
    for step in range(8):
        for slot,source in enumerate(layouts):
            e=deepcopy(source)
            cols=e['columns']
            for phase,w in enumerate(traces[slot]):
                if not w['samples'] or w['peak']>=5 or phase%2!=step%2:
                    continue
                edge=w['edge']
                starts=[len(c)-left for c,left in zip(cols,w['left'])]
                lane=(slot+phase+step//2)%len(cols)
                if not any(j!=lane and pos<len(cols[j]) and cols[j][pos]['color'] in edge
                           for j,pos in enumerate(starts)):
                    continue
                for d in range(2+step//4):
                    pos=starts[lane]+d
                    if pos>=len(cols[lane]):break
                    dest=cols[lane][pos]
                    if FIXED.intersection(dest):continue
                    choices=[gun for j,c in enumerate(cols) for gun in c[starts[j]+3:]
                             if not FIXED.intersection(gun)]
                    if not choices:continue
                    gun=min(choices,key=lambda a:edge.get(a['color'],0)/a['ammo'])
                    for k in ('color','ammo'):
                        gun[k],dest[k]=dest[k],gun[k]
            if cb.layout_key(e)!=cb.layout_key(source):
                assert pg.pr.fingerprint(e)==pg.pr.fingerprint(source)
                e.pop('attempt',None)
                result.append(e)
    return result


def phase_repairs(r):
    """Prioritize edits across the actual five snapshots, preserving linked/locked teams."""
    goal, layouts, traces = r['draft'][0]
    base = pg.assess(r)
    base['trace'] = [(i,i,0,[(None,w,'clear')]) for i,w in enumerate(traces)]
    layers = pg.shape(r['job']['map'],r['job']['map'])['layers']
    groups = [[] for _ in layouts]
    for v in pg.pr.edits(dict(level=goal['level'],layouts=layouts),base):
        entry, slot = v['entry'], v['slot']
        windows = [w for w in traces[slot] if w['samples']]
        risk = mean(pg.pr.exposure(entry,w) for w in windows) if windows else 0
        groups[slot].append((risk + pg.forecast(entry,layers),entry))
    for group in groups:
        group.sort(key=lambda pair:pair[0])
    return [g[i][1] for i in range(max(map(len,groups),default=0)) for g in groups if i<len(g)]


def combine_slots(records):
    """Reuse only results measured in the same slot, with identical board and goals."""
    from itertools import product
    groups = {}
    for r in records:
        g, entries, traces = r['draft'][0]
        j = r['job']
        key = cb.digest([g,j['map'],j.get('vault'),j.get('seconds')])
        groups.setdefault(key,[]).append(r)
    for pool in groups.values():
        if len(pool)<2:
            continue
        for picks in product(range(len(pool)),repeat=4):
            if len(set(picks))==1:
                continue
            parts=[pool[i] for i in picks]
            layouts=[r['draft'][0][1][s] for s,r in enumerate(parts)]
            if len({cb.layout_key(e) for e in layouts})!=4:
                continue
            traces=[r['draft'][0][2][s] for s,r in enumerate(parts)]
            job={k:v for k,v in pool[0]['job'].items() if k in ('level','map','vault','seconds')}
            job.update(fixed=True,repair=layouts,offset=0)
            result=dict(job=job,draft=[[pool[0]['draft'][0][0],layouts,traces]])
            for field in ('run','control'):
                result[field]=[x for s,r in enumerate(parts) for x in r[field] if x[0]==s]
            yield result


def best_trial(records):
    from itertools import chain
    initial=evaluate(records[0])
    def rank(r):
        score=evaluate(r)
        # When both boards are safe, don't trade away proven spam resistance for D.
        worse=not initial['rank'][0] and any(
            score['metrics'][k]>initial['metrics'][k] for k in ('reserve5','adaptive'))
        return (worse,score['rank'])
    return min(chain(records,combine_slots(records)),key=rank)


def generate(n):
    rows=minimum_charge(maps[n]['map'])
    art.validate(rows)
    g=goals[n]
    candidates=[None]
    if 'vaults' in cards[n]['mechanics']:
        depth=dict(E=2,M=3,H=4,V=5)[g['tier']]
        # The older sampler sorts at 4/6/8/9 before truncation. Enumerate all safe pockets.
        cells=art.art.cells(rows)
        candidates=[]
        for x,y in sorted(cells):
            if not all((x+i,y+j) in cells for i in range(-1,3) for j in range(-1,3)):continue
            rays=[sum((x+i,t) in cells if vertical else (t,y+i) in cells for t in ray)
                  for i in range(2) for vertical,d in [(True,y),(False,x)]
                  for ray in (range(d),range(d+2,len(rows)))]
            rest=Counter(cells.values())
            rest.subtract(cells[x+i,y+j] for i in range(2) for j in range(2))
            if min(rest.values())<10:continue
            if min(rays) in (depth,depth+1):
                candidates.append(dict(x=x,y=y,depth=min(rays)))
        candidates.sort(key=lambda c:(c['depth'],c['y']))
        if not candidates:return []
    records=[]
    partial={}
    for attempt in range(4):
        job=dict(map=rows,level=n,offset=120*attempt)
        if candidates[0]:
            pos=candidates[0 if not attempt else -1]
            job['vault']={k:pos[k] for k in ('x','y','depth')}
        if attempt>=2 and records:
            winner=best_trial(records)
            if vault:=winner['job'].get('vault'):job['vault']=vault
            job['repair']=phase_repairs(winner) if attempt==2 else pressure_repairs(winner) + phase_repairs(winner)
        bucket=cb.digest(job.get('vault'))
        if partial.get(bucket):
            job['repair']=partial[bucket]+job.get('repair',[])
        folder=cache/cb.digest(job)
        folder.mkdir(exist_ok=True,parents=True)
        file=folder/'result.json'
        if not file.exists():
            cb.write_json(folder/'job.json',job)
            cb.godot_run(engine,folder,'trial',['pipeline',folder/'job.json'],'PASS pipeline',script='tools/chapter_pipeline.gd')
            lines=(folder/'trial.txt').read_text().splitlines()
            result={k:[json.loads(l[len(k)+1:]) for l in lines if l.startswith(k+' ')] for k in ('draft','run','control')}
            cb.write_json(file,result)
        result=json.loads(file.read_text())
        print(n,attempt,len(result['draft'][0][1]),len(result['run']),flush=True)
        if result['run']:
            records.append(dict(job=job,**result))
            partial.pop(bucket,None)
            if evaluate(best_trial(records))['status']=='кандидат':
                break
        else:
            partial[bucket]=result['draft'][0][1]
    if records:
        best=best_trial(records)
        if best not in records:
            records.append(best)
        records.remove(best)
        records.insert(0,best)
    return records


def evaluate(r):
    goal,layouts,traces=r['draft'][0]
    n=goal['level']
    assert len(layouts)==len(traces)==4
    cb.validate_runs(r['run'],'pilot',list(range(4)),full=True)
    stats=pg.assess(dict(run=r['run']))
    m=stats['metrics']
    job=r['job']
    rows=job['map']
    colors=art.validate(rows)
    vault=job.get('vault')
    if vault:
        assert vault['depth']>=2
        colors.subtract(rows[y][x] for x in range(vault['x'],vault['x']+2)
                        for y in range(vault['y'],vault['y']+2))
    for e in layouts:
        cols=e['columns']
        assert len(cols)==goal['columns'] and min(map(len,cols))>=goal['min_rows']
        assert pg.pr.fingerprint(e)[0]==colors
        locks=[g for col in cols for g in col if 'lock' in g]
        assert len(locks)==int(bool(vault))
        if locks:assert sum(col[0]['color']==locks[0]['color'] for col in cols)==1
    flags=[]
    if m['lost']:flags.append('планировщик')
    limits=sum(x[3]=='limit' for x in r['run'])
    if limits:flags.append('лимит')
    control=None
    if vault:
        assert sorted((x[0],x[2]) for x in r['control'])==[(s,t) for s in range(4) for t in (21,27,39)]
        if all(x[3]=='clear' for x in r['control']):
            control=cb.difficulty(mean(x[4] for x in r['control']))
        else:flags.append('контроль без замка')
    if len(set(cb.layout_key(e) for e in layouts))<4:flags.append('дубли')
    if not goal['blocks_min']<=sum(colors.values())<=goal['blocks_max']:flags.append('блоки')
    if max(colors.values())*100>goal['dominant_pct']*sum(colors.values()):flags.append('доля цвета')
    hard=len(flags)
    if m['d'] is not None and cb.deviation(goal,m['d']):flags.append('D')
    if cb.spam_gap(goal,m):flags.append('смешанный')
    if cb.adaptive_gap(goal,m):flags.append('адаптивный')
    if m['reserve5']>=80:flags.append('5 ячеек')
    spread={}
    for k,threshold in auto.SPREAD_LIMITS.items():
        rates=[s[k] for s in stats['slots']]
        spread[k]=max(rates)-min(rates)
        if spread[k]>threshold:flags.append('разброс '+k)
    # Penalize inconsistent blind play even if the global D happens to match.
    excess=sum(max(0,spread[k]-cap) for k,cap in auto.SPREAD_LIMITS.items())
    penalty=excess/4 + 2*max(0,m['reserve5']-75)
    # Once blind spam is contained, avoid making either spammer stronger
    # merely to gain a few points of D.
    penalty += (m['reserve5'] + m['adaptive']) / 2
    flags.extend(maps[n]['after']['flags'])
    return dict(level=n,metrics=m,spread=spread,control=control,limits=limits,flags=flags,
                status='отклонён' if hard else ('проверить' if flags else 'кандидат'),
                rank=(bool(hard),m['lost'],limits,hard,bool(flags),bool(cb.deviation(goal,m["d"])),
                      cb.cost(goal,m)+penalty,len(flags)))


def execute(n):
    if set(cards[n]['mechanics'])-{'vaults'}:
        return dict(level=n,status='требуется адаптер механики')
    trials=generate(n)
    if not trials:return dict(level=n,status='нет четырёх очередей')
    scored=[evaluate(r) for r in trials]
    i=0  # generate places the chosen review draft first
    cb.write_json(root/f'{n}.json',dict(trials=trials,checks=scored,best_review=i,selected=i if scored[i]['status']=='кандидат' else None))
    return scored[i]


def export(report):
    import html
    headers=['№','Цель D','D','С умом','5 мест','Адаптивный','Смешанный','Случайный','Лимит','D без замка','Проверка']
    page=['<meta charset=utf-8><style>body{font:15px system-ui;margin:4%;background:#101627;color:white}table{border-collapse:collapse}td,th{padding:9px;border-bottom:1px solid #49566b}h2,th{color:#8edfcf}</style><h1>13.10.12 · Проверка копий</h1><p>Доли побед в процентах. Лимиты входят в общее число запусков. Прочерк D означает неполное прохождение планировщиком.</p>']
    def table(title,rows):
        page.append('<h2>'+title+'</h2><table>')
        for row in [headers]+rows:
            page.append('<tr>'+''.join('<td>'+html.escape(str(v))+'</td>' for v in row)+'</tr>')
        page.append('</table>')
    def line(n,g,m,limits,note,control=None):
        return [n,f"{g['d_min']}–{g['d_max']}",round(m['d'],2) if m['d'] is not None else '—',
                f"{m['planned']-m['lost']}/{m['planned']}",m['reserve5'],m['adaptive'],m['mixed'],m['random'],limits,
                round(control,2) if control is not None else '—',note]
    table('Новые черновики · 20 запусков каждой стратегии спама на карту',
          [line(r['level'],goals[r['level']],r['metrics'],r['limits'],r['status']+' · '+', '.join(r['flags']),r['control'])
           for r in report if 'metrics' in r])
    for r in report:
        if 'metrics' not in r:
            page.append(str(r['level'])+' · '+r['status'])
            continue
        page.append('<p>№ '+str(r['level'])+' · разброс в п.п. '+str(r['spread'])+'</p>')
    for folder,ids in [('13.10.10.4',[102,103,104,109]),('13.10.11',[40,45,49,53,63,71,86,90,142,147,177,184])]:
        rows=[]
        for n in ids:
            file=root.parent/folder/(f'end{n}.json' if folder.endswith('.4') else f'new{n}/result.json')
            if not file.exists():continue
            data=json.loads(file.read_text())
            raw=data.get('runs',data.get('run'))
            cb.validate_runs(raw,'main' if folder.endswith('.4') else 'pilot',list(range(4)),full=True)
            m=cb.metrics(raw)
            limits=sum(r[3]=='limit' for r in raw)
            rows.append(line(n,cards[n]['goal'],m,limits,'отклонён' if limits or m['lost'] else 'проверить'))
        if rows:table('Архив '+folder+' · повторная оценка сохранённых результатов',rows)
    (root/'report.html').write_text(''.join(page))


def main():
    global engine,root,cache,cards,goals,maps
    engine,dest,*nums=sys.argv[1:]
    root=Path(dest).resolve()
    if root==cb.ROOT or cb.ROOT in root.parents:raise ValueError('External folder required')
    cache=root/auto.runtime_key(engine)
    inventory,_=cb.inventory(engine,cache)
    cards={c['level']:c for c in inventory}
    with (cb.ROOT/'docs/generation-101-200-next.csv').open() as f:
        goals={int(g['level']):{k:float(v) if k.startswith('d_') else v for k,v in g.items()} for g in csv.DictReader(f)}
    maps={c['level']:c for c in art.mix(inventory,art.art.generate(inventory))}
    cb.write_json(root/'mosaics.json',list(maps.values()))
    with ThreadPoolExecutor(5) as pool:
        report=list(pool.map(execute,list(map(int,nums)) or [110,142,147,177,184]))
    cb.write_json(root/'summary.json',report)
    export(report)


if __name__=='__main__':main()
