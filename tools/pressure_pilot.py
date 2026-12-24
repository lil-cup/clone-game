"""Этап 12.4.1. Локальные изменения рисунка и волны нагрузки на запас."""
import argparse
import json
from collections import Counter
from statistics import mean
from concurrent.futures import ThreadPoolExecutor
from itertools import product
from pathlib import Path

from batch_pilot import godot_run, write_json
from decision_regions import variant
from mosaic_shape import shape, cells, front
from report_calibration import read, runs
from storage_pilot import simulate, save, comparison
from quality_pilot import features, score, check_batch


def propose(engine,dest,card,art):
    g = card["goal"]
    n, tier = g["level"], "EMHVT".index(g["tier"])
    mode = "pick7" if art else "pick6"
    job = dict(card)
    if art:
        change = variant(card, n*100+tier+41, budget=36)
        if not change:
            return None
        job["variant"] = change["rows"]
    folder = dest/mode/f"{n}-{tier}"
    folder.mkdir(exist_ok=True,parents=True)
    src, result = folder/"input.json", folder/"trial.txt"
    marker = f"PASS {n} {tier}"
    if not (result.exists() and src.exists() and json.loads(src.read_text())==job
            and result.read_text().rstrip().endswith((marker,"reject variant"))
            and "SCRIPT ERROR" not in (folder/"trial.err").read_text()):
        result.unlink(missing_ok=True)
        write_json(src,job)
        godot_run(engine,folder,"trial",[n,tier,mode,src],marker,script="tools/pressure_pilot.gd")
    if result.read_text().rstrip().endswith("reject variant"):
        return None
    return read(result,n,tier)


def protect(source, new):
    # Проверяем также внутренние срезы за пределами первых пяти слоёв.
    a,b = cells(source),cells(new)
    if (not shape(source,new)["valid"] or set(a)!=set(b) or
            Counter(a.values())!=Counter(b.values()) or any(a[p]!=b[p] for p in front(a))):
        return False
    while len(b)>=12:
        edge = front(b)
        if len(edge)>=12 and len(edge)<len(b):
            old = max(Counter(a[p] for p in edge).values())
            current = max(Counter(b[p] for p in edge).values())
            if current > old and current >= .9*len(edge):
                return False
        for p in edge:
            del b[p]
    return True


def evaluate(engine,dest,key,tag,data,slots=range(4)):
    card, = data["card"]
    n,tier = map(int,key.split("-"))
    options = []
    pool = []
    for k,entry in enumerate(card["layouts"]):
        if k not in slots:
            continue
        trials = runs(data,False,k+1)
        if any(r["outcome"]!="clear" for r in trials if r["mode"]=="plan"):
            continue
        token = f"{tag}-{k}"
        pool.append(dict(slot=k,entry=entry,token=token))
        options.append(dict(slot=k,tag=tag,token=token,entry=entry,trials=trials,
                            index=[r for r in data["index"] if r[0]==k+1]))
    if pool:
        probes = check_batch(engine,dest/"probes"/tag/key,card,pool,n,tier)
        for x in options:
            x["features"] = features(x,probes[x["token"]])
    return options


def choose(card, options, art, alternative):
    def combinations():
        yield from ((card,c) for c in product(*options))
        if art and len(alternative)==4:
            yield art,alternative
    best = None
    tested = 0
    for board,combo in combinations():
        group = [x["features"] for x in combo]
        if len({x["signature"] for x in group}) != 4:
            continue
        tested += 1
        s = score(board["goal"],group)
        if best is None:
            reference = s
        if any(s[k]>reference[k] for k in ("gap","failed","rate")):
            continue
        if s["stuck"]>reference["stuck"]+1 or s["spread"]>max(20,reference["spread"]):
            continue
        if best is None or s["value"]>best["value"]:
            best, chosen, selected = s,combo,board
    if best is None:
        raise ValueError("Нет решения")
    main = dict(card=[dict(selected,layouts=[x["entry"] for x in chosen])],
                run=[r for x in chosen for r in x["trials"]],
                index=[r for x in chosen for r in x["index"]])
    return main, [x["tag"] for x in chosen], dict(before=reference,after=best,tested=tested)


def run_one(engine,dest,card):
    g = card["goal"]
    n,tier = g["level"],"EMHVT".index(g["tier"])
    key = f"{n}-{tier}"
    old = simulate(engine,dest,n,tier,"base",card)
    before = simulate(engine,dest,n,tier,"audit",card)
    options = [[x] for x in evaluate(engine,dest,key,"old",old)]
    assert len(options)==4
    art, alternative = None, []
    for edit in (False,True):
        data = propose(engine,dest,card,edit)
        if not data:
            continue
        candidate, = data["card"]
        if any(candidate[k]!=card[k] for k in ("goal","name","seconds")):
            raise ValueError("Изменено задание")
        if edit:
            if protect(card["map"],candidate["map"]):
                art = candidate
                alternative = evaluate(engine,dest,key,"art",data)
        else:
            assert candidate["map"]==card["map"]
            for x in evaluate(engine,dest,key,"wave",data):
                if x["entry"]["columns"]!=card["layouts"][x["slot"]]["columns"]:
                    options[x["slot"]].append(x)
    main,picks,details = choose(card,options,art,alternative)
    selected, = main["card"]
    write_json(dest/f"selected-{key}.json",dict(card=selected,picks=picks,**details))
    extra = simulate(engine,dest,n,tier,"confirm",selected) if selected!=card else dict(old,audit=before["audit"])
    selected,stats = comparison(n,tier,old,before,main,extra,picks)
    stats[0]["cells_changed"] = sum(a!=b for x,y in zip(card["map"],selected["map"])
                                    for a,b in zip(x,y))
    for k,row in enumerate(stats):
        for tag,log in (("before",old),("after",extra)):
            peaks = [r["peak"] for r in log["extra"] if r["mode"]=="plan"
                     and (not k or r["layout"]==k)]
            row[tag+"_slots"] = round(mean(peaks),2)
            row[tag+"_full"] = peaks.count(5)
    stats[0]["combinations"] = details["tested"]
    stats[0]["candidates"] = sum(map(len,options))+len(alternative)
    for tag in ("before","after"):
        parts = dict(details[tag]["parts"],total=details[tag]["value"])
        for name,value in parts.items():
            stats[0][tag+"_quality_"+name] = round(value,3)
    print(key,picks,flush=True)
    return selected,stats


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path)
    parser.add_argument("dest",type=Path)
    parser.add_argument("--godot",required=True)
    parser.add_argument("--workers",type=int,default=6)
    args = parser.parse_args()
    cards = json.loads(args.source.read_text())
    if len(cards)!=25 or args.dest.resolve()==args.source.resolve().parent:
        parser.error("Нужны 25 карт и новый каталог")
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda c:run_one(args.godot,args.dest,c),cards))
    save(args.dest,results,"12.4.1, tools/pressure_pilot.py")
