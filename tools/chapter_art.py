"""13.10.9. Offline artwork only. No campaign writer."""
import argparse
import csv
import json
import math
import re
from collections import Counter
from pathlib import Path
from tempfile import TemporaryDirectory

from mosaic_shape import cells, front

ROOT = Path(__file__).resolve().parents[1]
PALETTE = dict(re.findall(r'"([A-Z])": Color\("([0-9a-f]{6})"', (ROOT/'scripts/level.gd').read_text()))
# Keep recognisable sprites in their original slots, independent of tier.
SPRITES = {102,103,105,106,108, 111,114,115,117,118,
           121,123,124,126,129, 131,132,133,137,138,
           141,144,147,149,150, 152,153,155,157,159,
           161,162,164,166,168, 173,174,175,177,180,
           182,183,185,186,188, 190,192,194,196,197}
COLORS = 'VBTWHY VPMROW NDPBSW HGDYOW PMROYS VBDHGY NVPSWO DGBTYW VRMOYW NVDGBW'.split()
# Do not put similar colors next to one another in small accents.
SHADES = dict(zip("WNGDBYRSOVTPMH", "BNHDVOMMRNBPND"))
FAMILIES = ('волны','грани','складки','веер','косы','разлом','поток','витраж','плетение','лепестки')


def neighbors(x, y):
    return ((x-1,y),(x+1,y),(x,y-1),(x,y+1))


def components(board):
    rest = set(board)
    for start in board:
        if start not in rest:
            continue
        rest.remove(start)
        area = [start]
        for p in area:
            for q in neighbors(*p):
                if q in rest and board[q] == board[p]:
                    rest.remove(q)
                    area.append(q)
        yield area


def resize(rows, size):
    side = max(len(rows), len(rows[0]))
    def pixel(x,y):
        i,j = (int((p+.5)*side/size)-(side-d)//2 for p,d in ((x,len(rows[0])),(y,len(rows))))
        return rows[j][i] if 0 <= j < len(rows) and 0 <= i < len(rows[0]) else '.'
    return [''.join(pixel(x,y) for x in range(size)) for y in range(size)]


def sprite(rows, minimum, limit):
    for size in range(max(len(rows),len(rows[0])), 46):
        board = cells(resize(rows,size))
        if len(board) >= minimum:
            break
    # Only retouch the paired template border. Never recolor interior linework.
    if metrics(rows)['shell']:
        rim = set()
        rest = board.copy()
        for _ in range(2):
            edge = {p for p in front(rest) if rest[p] == "V" and p[1]>=size*.38}
            rim.update(edge)
            for p in edge:
                del rest[p]
        pigment = [p for p in rest if rest[p] not in 'NV']
        for x,y in sorted(rim):
            if not pigment:
                break
            u,w = min(pigment,key=lambda p:(p[0]-x)**2+(p[1]-y)**2)
            c = board[u,w]
            board[x,y] = dict(zip("WNGDBYRSOVTPMH","SNHDNOMMRDBPND"))[c]
        for x,y in sorted(rim):
            local = Counter(board[q] for q in neighbors(x,y) if q in board)
            if local and local.most_common(1)[0][1]>=2:
                board[x,y] = local.most_common(1)[0][0]
    # Merge only adjacent shades in the same color family, keeping ink and highlights.
    for src,dst in ('TB','SM','GH','BV','MR','SP','TD','BD'):
        usage = Counter(board.values())
        clashes = src == 'T' and any(board[p]=='T' and any(board.get(q)=='S' for q in neighbors(*p)) for p in board)
        if len(usage)<=8 and not clashes:
            continue
        if usage[src] and usage[dst] and usage[dst]+usage[src]<=limit*len(board)/100:
            board = {p:dst if c==src else c for p,c in board.items()}
    # Shade the lower right of broad surfaces. Preserve eyes, lines and tiny details.
    counts = Counter(board.values())
    for area in sorted(components(board), key=len, reverse=True):
        color = board[area[0]]
        excess = counts[color] - int(limit*len(board)/100)
        cut = max(excess, int(len(area)*.34) if len(area) > .12*len(board) else 0)
        if cut <= 0 or len(area) < 14:
            continue
        shade = SHADES[color]
        if shade == color or counts[shade]+cut > limit*len(board)/100:
            if excess <= 0:
                continue
            shade = next((v for v in {'N':'VD','V':'BN','B':'TD','W':'ST','R':'MO'}.get(color,'')
                          if counts[v]+cut <= limit*len(board)/100),None)
            if not shade:
                continue
        cut = min(cut,len(area)//2)
        for p in sorted(area,key=lambda p: p[0]+2*p[1])[-cut:]:
            board[p] = shade
        counts[color] -= cut
        counts[shade] += cut
    return [''.join(board.get((x,y),'.') for x in range(size)) for y in range(size)]


def pattern(f, variant, size, palette):
    # Continuous fields quantized into broad facets, with open negative space.
    sin, cos, pi = math.sin, math.cos, math.pi
    angle = variant*.61 + f*.29
    def pixel(i,j):
        u,v = ((2*p+1-size)/size for p in (i,j))
        x,y = u*cos(angle)-v*sin(angle), v*cos(angle)+u*sin(angle)
        r,t = math.hypot(x,y), math.atan2(y,x)
        k = 3+variant%5
        outlines = (r > 1+.12*cos(k*t+f), abs(u)+abs(v)>1.38,
                    max(abs(u),abs(v))+.28*min(abs(u),abs(v))>1.08,
                    r > 1.01+.18*sin(3*t), abs(u+.18*sin(4*v))>.88 or abs(v)>.96)
        if outlines[(f+variant)%5] or (f in (3,6,9) and r < .16):
            return '.'
        if f == 0:
            z = 4*y+1.4*sin(k*x+2*y)+2*x
        elif f == 1:
            z = 4*abs(x+.2)+3*abs(y-.1)+2*(x>-.2)+3*(y>.1)
        elif f == 2:
            z = 4*x+3*abs(y)+1.2*cos(k*y)
        elif f == 3:
            z = (6 if variant%2 else 12)*t/(2*pi)+2*r
        elif f == 4:
            z = 3*abs(x+.33*sin(k*y))+4*y+3*(x<-.33*sin(k*y))
        elif f == 5:
            z = 3*x+3*y+2*sin(k*x-y)+3*(y>.2*cos(k*x))
        elif f == 6:
            z = 6*t/(2*pi)+4*r+sin(k*t)
        elif f == 7:
            z = math.floor(3*x+y)+2*math.floor(3*y-x)
        elif f == 8:
            z = math.floor(3*x+sin(k*y))+2*math.floor(3*y+cos(k*x))
        else:
            z = 2.4*sin(k*t+2*r)+3*r+2*cos(t)
        return palette[math.floor(z)%len(palette)]
    board = cells([''.join(pixel(i,j) for i in range(size)) for j in range(size)])
    for area in list(components(board)):
        if len(area) <= 2:
            local = Counter(board[q] for p in area for q in neighbors(*p) if q in board and q not in area)
            if local:
                for p in area:
                    board[p] = local.most_common(1)[0][0]
    return [''.join(board.get((x,y),'.') for x in range(size)) for y in range(size)]


def metrics(rows):
    b = cells(rows)
    n = len(b)
    colors = Counter(b.values())
    edges = [(c,b[q]) for (x,y),c in b.items() for q in ((x+1,y),(x,y+1)) if q in b]
    layers, rings, shell = [], 0, False
    rest = b.copy()
    for _ in range(5):
        edge = front(rest)
        if not edge:
            break
        top = [rest[p] for p in edge if p[1]<len(rows)/2]
        low = [rest[p] for p in edge if p[1]>=len(rows)/2]
        shell |= top.count('N') > .45*len(top) and low.count('V') > .45*len(low)
        layer = Counter(rest.pop(p) for p in edge)
        rings += int(len(layer)==1 and len(edge)>=12 and bool(rest))
        layers.append(''.join(sorted(layer)))
    # Two or three broad horizontal bands across a mostly filled field.
    stripes = []
    for row in rows:
        key, weight = Counter(row).most_common(1)[0]
        if key != '.' and weight >= .55*len(row):
            stripes.append(key)
    bands = len(stripes)>=.45*len(rows) and 2<=len(set(stripes))<=3
    areas = list(components(b))
    return dict(bands=bands, blocks=n, colors=len(colors), dominant=100*max(colors.values())/n,
                patch=100*max(map(len,areas))/n, noise=100*sum(len(a)==1 for a in areas)/n,
                contacts=100*sum(a+b in ('TS','ST') for a,b in edges)/max(1,len(edges)),
                shell=shell, rings=rings, layers=layers,
                switches=sum(a!=b for a,b in zip(layers,layers[1:])),
                cell_px=round(300/max(len(rows),len(rows[0])),1))


def signature(rows):
    # Occupied area and internal seams, insensitive to palette permutations.
    grid = resize(rows,24)
    mask = seams = 0
    for y,row in enumerate(grid):
        for x,c in enumerate(row):
            mask = mask*2 + (c!='.')
            for other in (row[x-1] if x else '.',grid[y-1][x] if y else '.'):
                seams = seams*2 + (c!=other)
    return mask,seams


def similarity(a,b):
    def overlap(x,y):
        return bin(x&y).count('1')/max(1,bin(x|y).count('1'))
    return round(.35*overlap(a[0],b[0])+.65*overlap(a[1],b[1]),3)


def review(m,g):
    flags = []
    for key,bad in (
        ('blocks',not int(g['blocks_min'])<=m['blocks']<=int(g['blocks_max'])),
        ('palette',not 5<=m['colors']<=8), ('dominant',m['dominant']>float(g['dominant_pct'])),
        ('patch',m['patch']>12), ('noise',m['noise']>4), ('contacts',m['contacts']>1),
        ('bands',m['bands']), ('shell',m['shell']), ('rings',m['rings']), ('similar',m['similarity']>.75),
        ('small',m['cell_px']<8)):
        if bad:
            flags.append(key)
    return flags


def generate(cards):
    with (ROOT/'docs/generation-101-200-next.csv').open() as file:
        goals = list(csv.DictReader(file))
    assert [c['level'] for c in cards] == list(range(1,201))
    archive = [signature(c['map']) for c in cards]
    history = archive[:100]
    result = []
    number = 0
    for goal in goals:
        n = int(goal['level'])
        original = cards[n-1]['map']
        minimum = int(goal['blocks_min'])
        def assess(rows, refs):
            m = metrics(rows)
            sig = signature(rows)
            scores = [similarity(sig,s) for s in refs]
            m.update(similarity=max(scores), closest=scores.index(max(scores))+1,
                     neighbor=scores[-1])
            m['flags'] = review(m,goal)
            return m
        if n in SPRITES:
            family = 'объект'
            rows = sprite(original,minimum,float(goal['dominant_pct']))
        else:
            f = (number*7+number//10*2)%10
            v = number//10
            family = FAMILIES[f]
            number += 1
            signatures = history[-3:] + [signature(c['map']) for c in result if c['family']==family]
            def cost(rows):
                m = metrics(rows)
                sig = signature(rows)
                return (1000*(m['blocks']<minimum or m['rings']>0)
                        +20*max(0,m['dominant']-float(goal['dominant_pct']))
                        +5*max(0,m['patch']-12)+4*m['noise']+20*max(similarity(sig,s) for s in signatures))
            palette = COLORS[(number*3+v)%10]
            size = 36 if minimum>=800 else 28+2*(number%3)
            rows = min((pattern(f,v+i*7,size,palette) for i in range(6)),key=cost)
        result.append(dict(level=n, family=family, map=rows,
                           before=assess(original,archive[:n-1]), after=assess(rows,history)))
        history.append(signature(rows))
    return result


def gallery(result,cards):
    # Canvas uses exact game colors, with a second view at phone scale.
    data = [dict(c,original=cards[c['level']-1]['map']) for c in result]
    return """<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width, initial-scale=1">
<title>101–200 · Мозаики</title><style>
body{background:#101627;color:#eef2ff;font:16px system-ui;margin:4%}
main{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(345px,100%),1fr));gap:16px}
article{background:#1c253c;border-radius:16px;padding:14px}canvas{width:49%;image-rendering:pixelated}
small{display:block;color:#a6e2d9;margin-top:8px}button{padding:10px;margin:0 6px 12px 0;border-radius:9px;border:none}
b{color:#ffd291}dialog{background:#1c253c;color:white;border:0;border-radius:14px}dialog canvas{width:min(300px,80vw)}
</style><h1>101–200 · Черновики мозаик</h1>
<p>Слева кампания, справа кандидат. Нажмите на рисунок для просмотра на поле 300 пикселей.</p>
<button onclick="show(0)">Все</button><button onclick="show(1)">Объекты</button>
<button onclick="show(2)">Абстракции</button><button onclick="show(3)">На проверку</button>
<main></main><dialog onclick="this.close()"></dialog><script>const cards="""+json.dumps(data)+""",pal="""+json.dumps(PALETTE)+""";
const flags={bands:'полосы фона',patch:'крупное пятно',noise:'мелкие детали',palette:'палитра',shell:'контур',rings:'кольцо',similar:'повтор',small:'масштаб',dominant:'доля цвета',contacts:'бирюзовый рядом с розовым',blocks:'размер'};
function show(mode){
let main=document.querySelector('main');main.replaceChildren();
for(let c of cards){
let a=c.after, obj=c.family==='объект';
if(mode===1&&!obj||mode===2&&obj||mode===3&&!a.flags.length)continue;
let el=document.createElement('article');main.append(el);
el.innerHTML='<strong>№ '+c.level+' · '+c.family+'</strong><p>Кампания → Черновик</p>';
for(let r of [c.original,c.map]){
let cv=document.createElement('canvas');cv.width=cv.height=Math.max(r.length,r[0].length);let ctx=cv.getContext('2d');
r.forEach((s,y)=>[...s].forEach((k,x)=>{if(k!=='.'){ctx.fillStyle='#'+pal[k];ctx.fillRect(x+Math.floor((cv.width-s.length)/2),y+Math.floor((cv.height-r.length)/2),1,1)}}));
el.append(cv);cv.onclick=()=>{let d=document.querySelector('dialog');d.innerHTML='<p>№ '+c.level+'</p><canvas width="300" height="300"></canvas>';let g=d.querySelector('canvas').getContext('2d');g.imageSmoothingEnabled=false;g.drawImage(cv,0,0,300,300);d.showModal()}
}
el.insertAdjacentHTML('beforeend','<small>'+a.blocks+' блоков · '+a.colors+' цветов · крупнейшее пятно '+c.before.patch.toFixed(1)+' → '+a.patch.toFixed(1)+'%<br>Ближайшая карта № '+a.closest+' · сходство '+Math.round(100*a.similarity)+'%</small><b>'+a.flags.map(k=>flags[k]).join(' · ')+'</b>')
}}</script><script>show(0)</script>"""


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('output',type=Path)
    parser.add_argument('--inventory',type=Path)
    parser.add_argument('--engine',default='godot')
    args = parser.parse_args()
    folder = args.output.resolve()
    if folder == ROOT or ROOT in folder.parents:
        parser.error('Выберите каталог вне проекта')
    if args.inventory:
        cards = json.loads(args.inventory.read_text())
    else:
        from campaign_batch import inventory
        with TemporaryDirectory() as tmp:
            cards,_ = inventory(args.engine,Path(tmp))
    result = generate(cards)
    folder.mkdir(exist_ok=True,parents=True)
    (folder/'art.json').write_text(json.dumps(result,ensure_ascii=False,indent=2))
    (folder/'art.html').write_text(gallery(result,cards))
    for k in ('before','after'):
        print(k,Counter(flag for c in result for flag in c[k]['flags']))
