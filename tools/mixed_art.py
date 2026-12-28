"""13.10.9.2. Mix art sources in an external preview only."""
import argparse
import csv
import json
import random
from collections import Counter
from pathlib import Path
from tempfile import TemporaryDirectory

import chapter_art as art

# 1–20 are art samples, 101–200 are source slots, negative IDs are patterns.
GROUPS = {
    'Персонажи': [1,4,9,14,102,106,121,131,141,149,155,161,173,180,184],
    'Мини-сюжеты': [2,6,11,18,20,112,113,116,125,130,134,140,156,172,189],
    'Простые предметы': [103,105,108,114,115,117,118,129,132,162,164,169,174,182,196],
    'Детали': [5,10,12,16,124,126,147,168,175,197],
    'Природа': [3,7,13,15,104,128,148,158,183,198],
    'Геометрия': [8,-1,-2,-3,-4,-5,-6,-7,-8,-9],
    'Орнаменты': [17,-10,-11,-12,-13,-14,-15,-16,-17,-18],
    'Необычные композиции': [19,101,109,119,123,133,136,142,166,176],
    'Эксперименты': [110,122,160,191,193],
}
# Semantic tags are independent of style. No generated level names.
TAGS = [
    (1,125,140,155,161,180,11), (2,121), (18,106), (4,112), (6,109,123,136,101,119),
    (3,104,128,148,158,142,13), (7,183,1), (15,198,149,19,102,114,189),
    (9,108,118,132,162), (5,124,147), (10,3), (12,105,115,174), (16,126,168),
    (110,193), (122,160,175), (130,156,172), (20,173), (131,6),
    (8,-1,-2,-3), (17,-10,-11,-12), (-4,-5,-6), (-7,-8,-9),
    (-13,-14,-15), (-16,-17,-18)
]
ABSTRACT = {'Геометрия','Орнаменты'}


def validate(rows):
    if not rows or not rows[0] or any(len(row)!=len(rows[0]) for row in rows):
        raise ValueError('Invalid grid')
    colors = Counter(''.join(rows))
    colors.pop('.',None)
    if len(art.PALETTE)!=14 or not colors or set(colors)-set(art.PALETTE):
        raise ValueError('Invalid game palette')
    return colors


def temperature(rows):
    colors = validate(rows)
    warm = sum(colors[x] for x in 'RYOSM')
    cold = sum(colors[x] for x in 'BTVDP')
    return 'warm' if warm>cold else 'cold'


def refine(rows,limit):
    validate(rows)
    b = art.cells(rows)
    cap = int(len(b)*limit/100)
    def distance(c,d):
        return sum((x-y)**2 for x,y in zip(bytes.fromhex(art.PALETTE[c]),bytes.fromhex(art.PALETTE[d])))
    counts = Counter(b.values())
    while len(counts)>8:
        _,c,d = min((distance(c,d)*counts[c],c,d) for c in counts if c not in 'NW'
                    for d in counts if c!=d and counts[d]+counts[c]<=cap)
        b = {p:d if v==c else v for p,v in b.items()}
        counts=Counter(b.values())
    for area in list(art.components(b)):
        if len(area)>1:
            continue
        p=area[0]
        if b[p] in 'NW':
            continue
        near=Counter(b[q] for q in art.neighbors(*p) if q in b)
        if near and near.most_common(1)[0][1]>=2 and counts[b[p]]>5:
            d=near.most_common(1)[0][0]
            counts[b[p]]-=1
            counts[d]+=1
            b[p]=d
    counts=Counter(b.values())
    for area in sorted(art.components(b),key=len,reverse=True):
        c=b[area[0]]
        excess=counts[c]-cap
        if len(area)<16 or (excess<=0 and len(area)<=.12*len(b)):
            continue
        cut=min(len(area)//2,max(excess,int(.32*len(area))))
        candidates=[d for d in (art.PALETTE if len(counts)<8 else counts)
                    if d!=c and counts[d]+cut<=cap and c+d not in ('TS','ST')]
        if not candidates:
            continue
        d=min(candidates,key=lambda v:distance(c,v))
        if distance(c,d)>44000 and excess<=0:
            continue
        for p in sorted(area,key=lambda p:p[0]+2*p[1])[-cut:]:
            b[p]=d
        counts[c]-=cut
        counts[d]+=cut
    # Smooth disconnected edge pixels first. Leave enclosed ink and highlights intact.
    singles=[a[0] for a in art.components(b) if len(a)==1]
    left=len(singles)
    for p in sorted(singles,key=lambda q:-counts[b[q]]):
        if left<=.032*len(b):
            break
        near=Counter(b[q] for q in art.neighbors(*p) if q in b)
        if sum(near.values())==4 and b[p] in 'NW':
            continue
        options=[v for v in near if counts[v]<cap]
        if options and counts[b[p]]>6:
            v=max(options,key=lambda k:near[k])
            counts[b[p]]-=1
            counts[v]+=1
            b[p]=v
            left-=1
    if 'S' in counts and 'T' in counts:
        for p,c in list(b.items()):
            if c=='T' and any(b.get(q)=='S' for q in art.neighbors(*p)):
                for v in 'BDVW':
                    if 0<counts[v]<cap:
                        b[p]=v
                        counts[c]-=1
                        counts[v]+=1
                        break
    # Short ink segments can dominate a detailed sprite even without large patches.
    for c in list(counts):
        extra=counts[c]-cap
        if extra<=0:
            continue
        for area in sorted(art.components(b),key=len,reverse=True):
            if b[area[0]]!=c or len(area)<3:
                continue
            near=Counter(b[q] for p in area for q in art.neighbors(*p) if q in b and b[q]!=c)
            options=[v for v in near if counts[v]+min(extra,len(area))<=cap]
            if not options:
                continue
            v=min(options,key=lambda k:distance(c,k))
            for p in sorted(area,key=lambda p:-p[1])[:extra]:
                b[p]=v
                counts[v]+=1
                counts[c]-=1
                extra-=1
            if not extra:
                break
    return [''.join(b.get((x,y),'.') for x in range(len(r))) for y,r in enumerate(rows)]


def brightness(rows):
    colors=validate(rows)
    return sum(count*sum(x*w for x,w in zip(bytes.fromhex(art.PALETTE[k]),(.299,.587,.114)))
               for k,count in colors.items())/sum(colors.values())


def pool(cards, previous):
    samples = json.loads(Path(__file__).with_name('art_samples.json').read_text())
    for style, ids in GROUPS.items():
        for key in ids:
            if key<0:
                family = ([1,2,7] if key>=-9 else [0,4,6])[(-key-1)//3%3]
                variant = (-key-1)%3
                rows = art.pattern(family,variant,32,art.COLORS[-key%10])
            elif key<=20:
                rows = samples[key-1]
            elif key in art.SPRITES:
                rows = previous[key-101]['map']
            else:
                rows = art.sprite(cards[key-1]['map'],450,26)
            if key in (104,113,116,119,128,134,148,158,160,176,191,193,198):
                rows = art.resize(rows,31)
            rows = refine(rows,26)
            if art.metrics(rows)['bands']:
                rows = art.sprite(cards[key-1]['map'],450,26) if key>100 else rows
                rows = refine(rows,26)
            m = art.metrics(rows)
            if m['shell'] or m['rings']:
                raise ValueError(('rim',key))
            yield dict(source=key, family=style, map=rows, temp=temperature(rows), light=brightness(rows),
                       detail=m['noise']+len(m['layers'][0]), blocks=m['blocks'])


def order(items, goals):
    rng = random.Random(131092)
    tags = {c['source']:{i for i,t in enumerate(TAGS) if c['source'] in t} for c in items}
    for _ in range(500):
        remaining = items[:]
        chosen = []
        for g in goals:
            prev = chosen[-1] if chosen else None
            recent = set().union(*(tags[c['source']] for c in chosen[-10:]))
            counts = Counter(c['family'] for c in remaining)
            candidates = [c for c in remaining if c['blocks']>=int(g['blocks_min'])
                          and not recent & tags[c['source']]
                          and (not prev or (c['family']!=prev['family'] and
                              not (c['family'] in ABSTRACT and prev['family'] in ABSTRACT)))]
            slot=len(chosen)
            used=sum(c['family'] in ABSTRACT for c in chosen[slot-slot%10:])
            if used==2:
                candidates=[c for c in candidates if c['family'] not in ABSTRACT]
            elif 10-slot%10==2-used:
                candidates=[c for c in candidates if c['family'] in ABSTRACT]
            if slot%5==0:
                demo_slot, pattern_slot = rng.sample(range(5),2)
            if slot%5 in (demo_slot,pattern_slot):
                demo = slot%5==demo_slot
                subset=[c for c in candidates if (1<=c['source']<=20 if demo else c['family'] in ABSTRACT)]
                if subset:
                    candidates=subset
            if int(g['blocks_min'])==800 and any(c['family'] not in ABSTRACT for c in candidates) and rng.random()<.7:
                candidates = [c for c in candidates if c['family'] not in ABSTRACT]
            if not candidates:
                break
            def rank(c):
                score = counts[c['family']]*.4 + (1.3 if c['family'] in ABSTRACT else 0) + rng.random()*2
                if prev:
                    score += (prev['temp']!=c['temp']) + .5*((prev['detail']>=6)!=(c['detail']>=6))
                    score += .5*((prev['light']>=150)!=(c['light']>=150))
                    score -= sum(p['family']==c['family'] for p in chosen[-4:])
                if int(g['blocks_min'])<800 and c['blocks']>=800:
                    score -= .3
                if c['family'] in ABSTRACT:
                    score-=1.5
                if 1<=c['source']<=20:
                    score-=1
                return score
            pick = max(candidates,key=rank)
            chosen.append(pick)
            remaining.remove(pick)
        if not remaining:
            return chosen
    raise ValueError('No valid style schedule')


def mix(cards,previous):
    with (art.ROOT/'docs/generation-101-200-next.csv').open() as f:
        goals = list(csv.DictReader(f))
    items = order(list(pool(cards,previous)),goals)
    history = [art.signature(c['map']) for c in cards[:100]]
    for c,g,old in zip(items,goals,previous):
        rows = c['map']
        sig = art.signature(rows)
        scores = [art.similarity(sig,h) for h in history]
        m = art.metrics(rows)
        m.update(similarity=max(scores), closest=scores.index(max(scores))+1,neighbor=scores[-1])
        m['flags'] = art.review(m,g)
        c.update(level=int(g['level']),before=old['after'],after=m)
        history.append(sig)
    if any(set(c['after']['flags']) & {'dominant','blocks','shell','rings','palette','similar','small'} for c in items):
        raise ValueError('Draft failed required artwork checks')
    return items


if __name__=='__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('output',type=Path)
    parser.add_argument('--inventory',type=Path)
    parser.add_argument('--engine',default='godot')
    args = parser.parse_args()
    folder = args.output.resolve()
    if folder==art.ROOT or art.ROOT in folder.parents:
        parser.error('Output must be outside project')
    if args.inventory:
        cards=json.loads(args.inventory.read_text())
    else:
        from campaign_batch import inventory
        with TemporaryDirectory() as tmp:
            cards,_=inventory(args.engine,Path(tmp))
    old = art.generate(cards)
    mixed = mix(cards,old)
    folder.mkdir(exist_ok=True,parents=True)
    (folder/'mixed.json').write_text(json.dumps(mixed,ensure_ascii=False,indent=2))
    html = art.gallery(mixed,cards[:100]+old).replace('Слева кампания','Слева этап 13.10.9').replace('Кампания → Черновик','13.10.9 → 13.10.9.2')
    html = html.replace("c.family==='объект'","!['Геометрия','Орнаменты'].includes(c.family)")
    (folder/'mixed.html').write_text(html)
    for batch in (old,mixed):
        print(Counter(f for c in batch for f in c['after']['flags']))
        print('temperature changes',sum(temperature(a['map'])!=temperature(b['map']) for a,b in zip(batch,batch[1:])))
