"""Этап 12.3. Общая оценка сочетаний очередей одного рисунка."""
import argparse
import csv
import json
from concurrent.futures import ThreadPoolExecutor
from itertools import product
from pathlib import Path
from statistics import mean

from batch_pilot import compact, godot_run, write_json
from decision_pilot import simulate as search, count_peaks
from report_calibration import read, runs, measure, difficulty
from storage_pilot import storage, load_result, comparison, simulate, save
from select_pilot import BANDS, POINTS


def search_job(card, rows):
    goal = card["goal"]
    high = BANDS[goal["tier"]][1]
    def risk(slot):
        row = rows[slot+1]
        return abs(float(row["after_d"])-goal["d_target"]) + max(0, 5*int(row["after_spam"])-high)
    size = 2 if int(rows[0]["after_within"]) else 4
    slots = sorted(range(4), key=risk, reverse=True)[:size]
    delta = goal["d_target"]-float(rows[0]["after_d"])
    return dict(card, slots=slots, bias=max(-16, min(16, 1.5*delta)))


def gather(base, earlier, dest, engine, card, rows):
    n, tier = card["goal"]["level"], "EMHVT".index(card["goal"]["tier"])
    key = f"{n}-{tier}"
    old = load_result(base/"confirm"/key/"trial.txt",n,tier)
    assert old["card"] == [card]
    picks = json.loads((base/f"selected-{key}.json").read_text())["picks"]
    for k, mode in enumerate(picks):
        data = read(base/mode/key/"trial.txt",n,tier)
        source, = data["card"]
        assert source["layouts"][k] == card["layouts"][k]
        assert all(source[a] == card[a] for a in ("name","goal","seconds","map"))
        old["run"].extend(runs(data,False,k+1))
        old["index"].extend(r for r in data["index"] if r[0]==k+1)
    for k,row in enumerate(rows):
        for field,v in measure(old,old,k).items():
            assert row["after_"+field] == ("" if v is None else str(v)), (key,k,field,v)
    fresh = search(engine,dest,n,tier,"pick4",search_job(card,rows))
    if fresh is None:
        raise ValueError(f"Отклонена новая очередь {key}")
    logs = {"old":old,"pick4":fresh}
    if not int(rows[0]["after_within"]):
        job = search_job(card,rows)
        job["slots"] = job["slots"][:2]
        job["bias"] = 20 if job["bias"]>0 else -20
        logs["pick5"] = search(engine,dest,n,tier,"pick5",job)
    # Архивные варианты пригодны только для исходного слота и того же поля.
    # Из их журналов берём только основные прогоны, без контрольных стартов.
    for folder,pattern in [(base,"*"),(earlier,"pick*")]:
        for f in sorted(folder.glob(pattern+"/"+key+"/trial.txt")):
            if f.read_text().rstrip().endswith(f"PASS {n} {tier}"):
                logs[f.parent.parent.name] = read(f,n,tier)
    pool, options = [], [[] for _ in range(4)]
    for tag,data in logs.items():
        if not data or not data["run"]:
            continue
        source, = data["card"]
        if any(source[a] != card[a] for a in ("name","goal","seconds","map")):
            continue
        for k,entry in enumerate(source["layouts"]):
            if not any(r["layout"]==k+1 for r in data["run"]):
                continue
            trials = runs(data,False,k+1)
            if any(r["outcome"]!="clear" for r in trials if r["mode"]=="plan"):
                continue
            if any(x["entry"]["columns"]==entry["columns"] for x in options[k]):
                continue
            token = f"{tag}-{k}"
            pool.append(dict(slot=k,entry=entry,token=token))
            options[k].append(dict(entry=entry,tag=tag,token=token,trials=trials,
                                   index=[r for r in data["index"] if r[0]==k+1]))
    probes = {}
    for batch in ("probe","retry"):
        subset = [x for x in pool if x["token"].startswith("pick5-") == (batch=="retry")]
        if subset:
            probes.update(check_batch(engine,dest/batch/key,card,subset,n,tier))
    return old, options, probes


def check_batch(engine,folder,card,pool,n,tier):
    folder.mkdir(exist_ok=True,parents=True)
    job = dict(card,pool=pool)
    src, result = folder/"input.json", folder/"trial.txt"
    if not (result.exists() and src.exists() and json.loads(src.read_text()) == job
            and result.read_text().rstrip().endswith(f"PASS {n} {tier}")
            and "SCRIPT ERROR" not in (folder/"trial.err").read_text()):
        result.unlink(missing_ok=True)
        write_json(src,job)
        godot_run(engine,folder,"trial",[n,tier,"probe",src],f"PASS {n} {tier}",script="tools/storage_pilot.gd")
    probes = dict(json.loads(line[6:]) for line in result.read_text().splitlines() if line.startswith("probe "))
    assert len(probes)==len(pool)
    return probes


def features(item, probe):
    columns = item["entry"]["columns"]
    plan = [r for r in item["trials"] if r["mode"]=="plan"]
    spam = [r for r in item["trials"] if r["mode"]=="reserve5"]
    # Сравниваем видимые повторы, даже если палитры различаются.
    colors = {}
    opening = tuple(-1 if g["hide"] else colors.setdefault(g["color"],len(colors))
                    for depth in range(3) for col in columns for g in col[depth:depth+1])
    return dict(probe, opening=opening, signature=compact([[g["color"] for g in col] for col in columns]),
                raw=mean(r["raw"] for r in plan),
                peaks=mean(count_peaks(tuple(r["profile"])) for r in plan),
                wins=sum(r["outcome"]=="clear" for r in spam),
                cycles=storage(spam)["cycles"],
                stuck=sum(r["outcome"]=="limit" and not r["front_useful"] and not r["active_useful"] for r in spam))


def score(goal, group):
    def total(field):
        return sum(x[field] for x in group)
    d = difficulty(total("raw")/4)
    gap = max(0, goal["d_min"]-d, d-goal["d_max"])
    low,high = BANDS[goal["tier"]]
    rate = 1.25*total("wins")
    spread = 5*(max(x["wins"] for x in group)-min(x["wins"] for x in group))
    lost = total("errors")-total("recovered")
    desired = dict(E=1,M=2,H=3,V=4,T=2)[goal["tier"]]
    parts = dict(
        accuracy=35*max(0,1-.10*gap-.02*abs(d-goal["d_target"])),
        spam=25*max(0,1-max(0,low-rate,rate-high)/40),
        stability=15*(1-spread/100),
        decisions=10*mean(min(1,x["peaks"]/desired) for x in group),
        recovery=10*(1-lost/max(1,total("errors"))) if total("errors") else 5,
        openings=5*len({x["opening"] for x in group})/4)
    return dict(d=d,gap=gap,rate=rate,spread=spread,lost=lost,failed=total("failures"),
                cycles=total("cycles"),stuck=total("stuck"),parts=parts,value=sum(parts.values()))


def choose(card, options, probes):
    for group in options:
        assert group[0]["tag"]=="old"
        for x in group:
            x["features"] = features(x,probes[x["token"]])
    best = None
    tested = 0
    for combo in product(*options):
        group = [x["features"] for x in combo]
        if len({x["signature"] for x in group}) != 4:
            continue
        tested += 1
        s = score(card["goal"],group)
        if best is None:
            reference = s
        if any(s[k]>reference[k] for k in ("gap","failed")):
            continue
        # Допускаем рост побед только до границы целевого диапазона.
        if (s["rate"]>max(reference["rate"],BANDS[card["goal"]["tier"]][1])
                or s["stuck"]>reference["stuck"]+1 or s["spread"]>max(20,reference["spread"])):
            continue
        if best is None or s["value"]>best["value"]:
            best, chosen = s,combo
    if best is None:
        raise ValueError("Нет допустимого набора")
    main = dict(card=[dict(card,layouts=[x["entry"] for x in chosen])],
                run=[r for x in chosen for r in x["trials"]],
                index=[r for x in chosen for r in x["index"]])
    return main, [x["tag"] for x in chosen], dict(before=reference,after=best,tested=tested)


def run_one(args,card,rows):
    n, tier = card["goal"]["level"], "EMHVT".index(card["goal"]["tier"])
    key = f"{n}-{tier}"
    engine,dest = args.godot,args.dest
    old, options, probes = gather(args.base,args.earlier,dest,engine,card,rows)
    main,picks,details = choose(card,options,probes)
    selected, = main["card"]
    write_json(dest/f"selected-{key}.json",dict(card=selected,picks=picks,**details))
    extra = simulate(engine,dest,n,tier,"confirm",selected)
    selected,stats = comparison(n,tier,old,old,main,extra,picks)
    stats[0]["combinations"] = details["tested"]
    stats[0]["candidates"] = len(probes)
    for tag in ("before","after"):
        parts = dict(details[tag]["parts"],total=details[tag]["value"])
        for name,value in parts.items():
            stats[0][tag+"_quality_"+name] = round(value,3)
    return selected,stats


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("base","earlier","dest"):
        parser.add_argument(name,type=Path)
    parser.add_argument("--godot",required=True)
    parser.add_argument("--workers",type=int,default=6)
    args = parser.parse_args()
    if args.dest.resolve() in (args.base.resolve(),args.earlier.resolve()):
        parser.error("Нужна отдельная папка вывода")
    if not (args.earlier/"pick0").is_dir():
        parser.error("Нужен архив 12.1 с основными прогонами")
    cards = json.loads((args.base/"cards.json").read_text())
    with (args.base/"compare.csv").open(encoding="utf-8-sig") as file:
        rows = list(csv.DictReader(file))
    assert len(cards)==25 and len(rows)==125
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda j:run_one(args,cards[j],rows[j*5:j*5+5]),range(25)))
    save(args.dest,results,"12.3, tools/quality_pilot.py")
