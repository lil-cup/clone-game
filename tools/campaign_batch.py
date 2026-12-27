"""Этап 13.0. Отбор на копиях карт кампании. Пакеты игры не записываются."""
import argparse
import csv
import json
import random
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
from pathlib import Path
from statistics import mean

from batch_pilot import ROOT, digest, engine_version, fingerprint, godot_run, write_json
from decision_regions import variant
from mosaic_shape import shape
from pressure_pilot import protect
from report_calibration import difficulty
from select_pilot import BANDS

ROUNDS = {"quick": (5,[27]), "main": (20,[21,26,30,34,39]), "final": (50,[18,22,24,32,38])}


def execute(engine,cache,mode,job=None):
    folder = cache/mode/digest(job)
    folder.mkdir(exist_ok=True,parents=True)
    file = folder/"result.json"
    if file.exists():
        return json.loads(file.read_text())
    args = [mode]
    if job is not None:
        write_json(folder/"job.json",job)
        args.append(folder/"job.json")
    godot_run(engine,folder,"trial",args,"PASS "+mode,script="tools/campaign_batch.gd")
    result = defaultdict(list)
    for line in (folder/"trial.txt").read_text().splitlines():
        key,_,data = line.partition(" ")
        if key in ("run","checked","card","palette"):
            result[key].append(json.loads(data))
        if key=="rejected":
            result["rejected"]=data
    temp = file.with_suffix(".tmp")
    write_json(temp,result)
    temp.replace(file)
    return result


def inventory(engine,cache):
    data = execute(engine,cache,"inventory")
    cards = data["card"]
    with (ROOT/"docs/generation-3000.csv").open(encoding="utf-8-sig") as file:
        goals = list(csv.DictReader(file))
    with (ROOT/"docs/schedule-3000.csv").open(encoding="utf-8-sig") as file:
        plans = list(csv.DictReader(file))
    if [c["level"] for c in cards]!=list(range(1,201)):
        raise ValueError("Неполная кампания")
    for c in cards:
        n = c["level"]
        g = c["goal"]
        for key,v in goals[n-1].items():
            if (v!=g[key] if key=="tier" else abs(float(v)-g[key])>.0001):
                raise ValueError(f"Цель №{n} расходится с CSV, {key}")
        c["plan"] = plans[n-1]
        if any(str(g[k])!=c["plan"][k] for k in ("level","tier","layouts","columns","link")):
            raise ValueError(f"Календарь №{n} расходится с заданием")
    return cards,data["palette"][0]


def validate_runs(rows,mode,slots,*,full=False):
    count,tempos = ROUNDS[mode]
    expected = [(s,"plan",i) for s in slots for i in tempos]
    strategies = ["reserve5","break5"]
    if full or any(r[1] in ("mixed","random") for r in rows):
        strategies.extend(["mixed","random"])
    expected += [(s,m,i) for s in slots for m in strategies for i in range(count)]
    if sorted(tuple(r[:3]) for r in rows)!=sorted(expected):
        raise ValueError("Пропущенные или повторные попытки")
    pairs = {(s,i):(result,frames) for s,m,i,result,frames,_ in rows if m=="reserve5"}
    for s,m,i,result,frames,escapes in rows:
        if result not in ("clear","timeout","overflow","limit"):
            raise ValueError("Неизвестный исход")
        if m=="break5" and not escapes and pairs[s,i]!=(result,frames):
            raise ValueError("До смены колонки партии разошлись")


def sample(engine,cache,card,mode,slots):
    job = {k:card[k] for k in ("level","map","layouts","signature")}
    result = execute(engine,cache,mode,dict(job,slots=slots,protocol="13.4.11"))
    if "rejected" in result:
        return None
    if [r[0] for r in result["checked"]]!=list(range(len(card["layouts"]))):
        raise ValueError("Неполная проверка очередей")
    validate_runs(result["run"],mode,slots,full=True)
    return result


def metrics(rows):
    plan = [r for r in rows if r[1]=="plan"]
    lost = sum(r[3]!="clear" for r in plan)
    result = dict(lost=lost,planned=len(plan),d=None if lost else difficulty(mean(r[4] for r in plan)))
    # Архивы до 13.4.11 содержат только две стратегии спама.
    mixed = any(r[1]=="mixed" for r in rows)
    strategies = [("reserve5","reserve5" if mixed else "spam"),("break5","adaptive")]
    if mixed:
        strategies.extend([("mixed","mixed"),("random","random")])
    for mode,name in strategies:
        group = [r for r in rows if r[1]==mode]
        wins = sum(r[3]=="clear" for r in group)
        result[name] = 100*wins/len(group)
        result[name+"_wins"] = wins
        result[name+"_limit"] = sum(r[3]=="limit" for r in group)
        result[name+"_runs"] = len(group)
    if mixed:
        for suffix in ("","_wins","_limit","_runs"):
            result["spam"+suffix] = result["mixed"+suffix]
    return result


def deviation(g,d):
    return 100 if d is None else max(0,g["d_min"]-d,d-g["d_max"])


def spam_gap(g,stat):
    # До №20 нет утверждённого коридора для спама.
    if g["level"]<20:
        return 0
    low,high = BANDS[g["tier"]]
    return max(0,low-stat["spam"],stat["spam"]-high)


def adaptive_gap(g,stat,baseline=None):
    """Красные карты ограничены и потолком, и результатом исходной серии."""
    if g["tier"] != "V" or "mixed" not in stat:
        return 0
    limit = 40 if baseline is None else min(40, baseline["adaptive"])
    return max(0, stat["adaptive"] - limit)


def cost(g,stat):
    return (stat["lost"]*1000 + 5*deviation(g,stat["d"]) + spam_gap(g,stat) + adaptive_gap(g,stat)
            + abs((stat["d"] if stat["d"] is not None else 100)-g["d_target"]))


def layout_key(layout,opening=False):
    colors = {}
    def key(gun):
        if not opening:
            return (gun["color"],gun["ammo"],gun["hide"])
        if gun["hide"]:
            return -1
        return colors.setdefault(gun["color"],len(colors))
    return tuple(tuple(key(g) for g in (col[:3] if opening else col)) for col in layout["columns"])


def rearrange(card,slot,attempt):
    # Сохраняем группы, трубы, замки, маски, начальный ряд и сумму по цвету.
    rng = random.Random(card["level"]*10000+slot*100+attempt)
    candidate = deepcopy(card)
    layout = candidate["layouts"][slot]
    guns = [g for col in layout["columns"] for g in col[1:]
            if not any(k in g for k in ("pair","pipe","lock","group_size"))]
    for _ in range(32):
        if len(guns)<2:
            return None
        a,b = rng.sample(guns,2)
        if a["color"]==b["color"]:
            continue
        for key in ("color","ammo"):
            a[key],b[key] = b[key],a[key]
        if len({layout_key(x) for x in candidate["layouts"]})==len(card["layouts"]):
            layout.pop("attempt",None)
            return candidate
        return None


def analyse(card,run):
    g = card["goal"]
    slots = [metrics([r for r in run["run"] if r[0]==k]) for k in range(len(card["layouts"]))]
    stats = metrics(run["run"])
    reasons = []
    if stats["lost"]:
        reasons.append("планирование")
    elif deviation(g,stats["d"]):
        reasons.append("D")
    if spam_gap(g,stats):
        reasons.append("спам")
    if adaptive_gap(g,stats):
        reasons.append("адаптивный спам")
    if not card["fits"]:
        reasons.append("параметры мозаики")
    if not shape(card["map"],card["map"])["valid"]:
        reasons.append("кольца")
    if len(card["layouts"])!=g["layouts"] or card["columns"]!=g["columns"]:
        reasons.append("размер очереди")
    if len({layout_key(x) for x in card["layouts"]})!=len(slots):
        reasons.append("одинаковые очереди")
    for k,_,balanced,depth in run["checked"]:
        guns = [gun for col in card["layouts"][k]["columns"] for gun in col]
        slots[k].update(depth=depth,guns=len(guns),hidden=sum(x["hide"] for x in guns))
        if not balanced or not g["pandas_min"]<=len(guns)<=g["pandas_max"]:
            reasons.append("заряды или число пушек")
    scores = [s["d"] for s in slots if s["d"] is not None]
    if scores and (max(scores)-min(scores)>12 or max(abs(v-g["d_target"]) for v in scores)>7):
        reasons.append("разброс D")
    return dict(stats=stats,slots=slots,reasons=list(dict.fromkeys(reasons)))


def rank(g,record):
    stats = record["stats"]
    scores = [s["d"] for s in record["slots"] if s["d"] is not None]
    spread = max(scores)-min(scores) if scores else 100
    return (stats["lost"],deviation(g,stats["d"])>0,spam_gap(g,stats)>0,adaptive_gap(g,stats),
            cost(g,stats)+.5*max(0,spread-12))


def candidate_run(engine,cache,card,slots,base):
    quick = sample(engine,cache,card,"quick",slots)
    if not quick or metrics(quick["run"])["lost"]:
        return None
    if not all(row[2] for row in quick["checked"]):
        return None
    trial = sample(engine,cache,card,"main",slots)
    if not trial:
        return None
    trial["run"].extend(r for r in base["run"] if r[0] not in slots)
    for k,proof,_,_ in trial["checked"]:
        card["layouts"][k]["proof"]=proof
    return trial


def process(engine,cache,source,attempts,screen_only):
    n,g = source["level"],source["goal"]
    all_slots = list(range(len(source["layouts"])))
    mode = "quick" if screen_only else "main"
    base = sample(engine,cache,source,mode,all_slots)
    if not base:
        raise ValueError(f"Исходное решение №{n} не подтверждено")
    before = analyse(source,base)
    best,record,current = source,before,base
    tried = 0
    editable = not screen_only and n>3 and not source["plan"]["lesson"]
    if editable and before["reasons"]:
        for attempt in range(attempts):
            if not record["reasons"]:
                break
            order = sorted(all_slots,key=lambda k:cost(g,record["slots"][k]),reverse=True)
            slot = order[attempt%len(order)]
            candidate = rearrange(best,slot,attempt)
            if not candidate: continue
            tried += 1
            run = candidate_run(engine,cache,candidate,[slot],current)
            if run:
                result = analyse(candidate,run)
                if rank(g,result)<rank(g,record):
                    best,record,current = candidate,result,run
        # Не трогаем поле при попадании в D, даже если спам вне коридора.
        if (attempts and deviation(g,before["stats"]["d"]) and deviation(g,record["stats"]["d"])
                and source["fits"] and not source["mechanics"] and not g["link"]):
            change = variant(best,13000+n)
            if change and protect(source["map"],change["rows"]):
                candidate = deepcopy(best)
                candidate["map"] = change["rows"]
                tried += 1
                run = candidate_run(engine,cache,candidate,all_slots,current)
                if run:
                    result = analyse(candidate,run)
                    if (rank(g,result)<rank(g,record) and
                        not adaptive_gap(g,result["stats"],before["stats"])):
                        best,record,current = candidate,result,run
    final = None
    if not screen_only:
        check = sample(engine,cache,best,"final",all_slots)
        if not check:
            raise ValueError(f"Кандидат №{n} не прошёл проверку")
        final = analyse(best,check)
        if g["tier"] == "V" and best != source:
            original = sample(engine,cache,source,"final",all_slots)
            if not original:
                raise ValueError(f"Исходный контроль №{n} не подтверждён")
            control = analyse(source,original)
            if (adaptive_gap(g,record["stats"],before["stats"]) or
                    adaptive_gap(g,final["stats"],control["stats"])):
                best,record,final = source,before,control
    reasons = list(record["reasons"])
    if final:
        for reason in final["reasons"]:
            if reason not in reasons:
                reasons.append("контроль · "+reason)
    if not editable and not screen_only:
        reasons.append("проверить обучение")
    action = "исходный" if best==source else ("очереди" if best["map"]==source["map"] else "мозаика")
    return dict(level=n,source=source,candidate=best,action=action,before=before,after=record,
                final=final,tried=tried,reasons=reasons,screen_only=screen_only)


def compare_openings(cards,results):
    by_level = {r["level"]:r for r in results}
    openings = defaultdict(set)
    for card in cards:
        n = card["level"]
        for layout in by_level.get(n,{}).get("candidate",card)["layouts"]:
            openings[layout_key(layout,True)].add(n)
    for n,r in by_level.items():
        matches = set().union(*(openings[layout_key(x,True)] for x in r["candidate"]["layouts"]))-{n}
        r["repeats"] = sorted(matches)
        if any(abs(i-n)==1 for i in matches):
            r["reasons"].append("повтор начала у соседа")


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("first",type=int)
    parser.add_argument("last",type=int)
    parser.add_argument("output",type=Path)
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--workers",type=int,default=4)
    parser.add_argument("--attempts",type=int,default=4)
    parser.add_argument("--screen",action="store_true",help="Только быстрый замер исходных карт")
    args = parser.parse_args()
    output = args.output.resolve()
    if ROOT==output or ROOT in output.parents:
        parser.error("Нужна папка за пределами проекта")
    if not 1<=args.first<=args.last<=200 or args.workers<1 or args.attempts<0:
        parser.error("Нужен диапазон 1–200, workers ≥ 1 и attempts ≥ 0")
    cache = output/"cache"/fingerprint(engine_version(args.godot))
    cards,palette = inventory(args.godot,cache)
    results = []
    def task(c):
        return process(args.godot,cache,c,args.attempts,args.screen)
    with ThreadPoolExecutor(args.workers) as pool:
        for result in pool.map(task,cards[args.first-1:args.last]):
            results.append(result)
            print(result["level"],result["action"],result["reasons"],flush=True)
    compare_openings(cards,results)
    folder = output/f'{args.first:03}-{args.last:03}-{"screen" if args.screen else "batch"}-{args.attempts}-{cache.name[:10]}'
    folder.mkdir(parents=True,exist_ok=True)
    write_json(folder/"results.json",results)
    from campaign_report import report
    report(folder,results,palette)
    print(folder)


if __name__=="__main__":
    run()
