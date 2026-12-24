"""12.4.2. Коррекция по проблемным очередям и проверка двух видов спама."""
import argparse
import csv
import json
from concurrent.futures import ThreadPoolExecutor
from itertools import product
from pathlib import Path
from statistics import mean

from batch_pilot import write_json, godot_run
from pressure_pilot import evaluate, protect
from decision_regions import variant
from quality_pilot import score
from report_calibration import measure, read, runs, difficulty
from select_pilot import BANDS
from storage_pilot import load_result, comparison, simulate, save


def trial(engine,dest,mode,job):
    n,t = job["goal"]["level"],"EMHVT".index(job["goal"]["tier"])
    folder = dest/mode/f"{n}-{t}"
    folder.mkdir(exist_ok=True,parents=True)
    src,log = folder/"input.json",folder/"trial.txt"
    marker = f"PASS {n} {t}"
    if not (src.exists() and json.loads(src.read_text())==job and log.exists()
            and log.read_text().rstrip().endswith((marker,"reject variant"))
            and "SCRIPT ERROR" not in (folder/"trial.err").read_text()):
        log.unlink(missing_ok=True)
        write_json(src,job)
        godot_run(engine,folder,"trial",[n,t,mode,src],marker,script="tools/adaptive_pilot.gd")
    if log.read_text().rstrip().endswith("reject variant"):
        return None
    data = read(log,n,t)
    data["adaptive"] = [json.loads(x[9:]) for x in log.read_text().splitlines() if x.startswith("adaptive ")]
    expected = [(s+1,i) for s in sorted(job["slots"]) for i in [*range(500,520),*range(7600,7605)]]
    if sorted((r["layout"],r["trial"]) for r in data["adaptive"] if r["mode"]=="break5" and r["interval"]==6)!=expected:
        raise ValueError(f"Неполная проверка адаптивного спама {folder}")
    return data


def baseline(base,card):
    g = card["goal"]
    n,t = g["level"],"EMHVT".index(g["tier"])
    key = f"{n}-{t}"
    picks = json.loads((base/f"selected-{key}.json").read_text())["picks"]
    logs = {}
    for mode in set(picks):
        path = base/{"old":"base","wave":"pick6","art":"pick7"}[mode]/key/"trial.txt"
        logs[mode] = read(path,n,t)
    if set(picks)=={"old"}:
        old = logs["old"].copy()
        old["audit"] = load_result(base/"audit"/key/"trial.txt",n,t)["audit"]
    else:
        old = load_result(base/"confirm"/key/"trial.txt",n,t)
    assert old["card"]==[card]
    old.update(run=[],index=[])
    for k,mode in enumerate(picks):
        data = logs[mode]
        source, = data["card"]
        assert source["layouts"][k]==card["layouts"][k] and all(source[a]==card[a] for a in ("goal","name","map","seconds"))
        old["run"].extend(runs(data,False,k+1))
        old["index"].extend(r for r in data["index"] if r[0]==k+1)
    return old


def adapt(rows,k,hold=False):
    selected = [r for r in rows if (not k or r["layout"]==k) and (r["trial"]>=7600)==hold]
    expected = [(s,i) for s in ([k] if k else range(1,5)) for i in (range(7600,7605) if hold else range(500,520))]
    if sorted((r["layout"],r["trial"]) for r in selected)!=expected:
        raise ValueError("Разные старты")
    return sum(r["outcome"]=="clear" for r in selected)


def correction(card,old):
    g = card["goal"]
    low,high = BANDS[g["tier"]]
    result = measure(old,old,0)
    risk = []
    for k in range(4):
        row = measure(old,old,k+1)
        spam = 5*row["spam"]
        adaptive = 5*adapt(old["adaptive"],k+1)
        delta = g["d_target"]-result["d"]
        # Основной сигнал по карте, меньшая поправка по конкретной очереди.
        bias = max(-17,min(17,2*delta+.25*(g["d_target"]-row["d"])))
        profiles = [r["profile"] for r in runs(old,False,k+1) if r["mode"]=="plan"]
        bands = [mean(p) for p in zip(*profiles)]
        harder = max(spam,adaptive)>high or delta>0
        phase = (min if harder else max)(range(1,8),key=bands.__getitem__)
        cost = max(0,spam-high)+max(0,adaptive-high)+abs(row["d"]-g["d_target"])
        risk.append((cost,k,dict(aim=g["d_target"]+bias,harder=harder,phase=phase)))
    size = 2 if not result["within"] or result["spam"]>.8*high or g["tier"]=="V" else 1
    chosen = sorted(risk,reverse=True)[:size]
    return dict(card,slots=[k for _,k,_ in chosen],fix={str(k):x for _,k,x in chosen})


def alternate(card,old):
    g = card["goal"]
    high = BANDS[g["tier"]][1]
    result = measure(old,old,0)
    if result["within"] and max(result["spam"],adapt(old["adaptive"],0))<=.8*high:
        return None
    # Меняем только стык двух цветовых областей и проверяем все четыре очереди.
    seed = g["level"]*100+"EMHVT".index(g["tier"])+64
    for attempt in range(3):
        change = variant(card,seed+attempt,budget=16)
        if change and protect(card["map"],change["rows"]):
            job = correction(card,old)
            job.update(variant=change["rows"],slots=list(range(4)))
            return job
    return None


def retry(card,old,data):
    job = correction(card,old)
    high = BANDS[card["goal"]["tier"]][1]
    result = measure(old,old,0)
    fixes = {}
    for k in job["slots"]:
        primary = runs(data,False,k+1)
        plan = [r for r in primary if r["mode"]=="plan"]
        wins = sum(r["outcome"]=="clear" and r["mode"]=="reserve5" for r in primary)
        previous = measure(old,old,k+1)
        failed = any(r["outcome"]!="clear" for r in plan)
        excess = max(wins,adapt(data["adaptive"],k+1))*5>high
        if not (failed or excess or not result["within"]):
            continue
        fix = job["fix"][str(k)]
        # Вторая итерация смещает правку ближе к началу при перегрузке.
        # При избытке побед наугад проверяем другое окно доступности цвета.
        fix["phase"] = max(0,fix["phase"]-2) if failed else (fix["phase"]+3)%8
        fix["harder"] = not failed and (excess or fix["harder"])
        if not failed:
            observed = difficulty(mean(r["raw"] for r in plan))
            fix["aim"] = max(0,min(100,fix["aim"]+previous["d"]-observed))
        fixes[str(k)] = fix
    return dict(card,slots=list(map(int,fixes)),fix=fixes,round=1) if fixes else None


def branch(card,old):
    g = card["goal"]
    high = BANDS[g["tier"]][1]
    if measure(old,old,0)["spam"]<=.8*high:
        return None
    job = correction(card,old)
    job["slots"] = sorted(range(4),key=lambda k:measure(old,old,k+1)["spam"],reverse=True)[:2]
    for k in job["slots"]:
        job["fix"].setdefault(str(k),dict(aim=g["d_target"]))
    return job


def options_for(engine,dest,key,tag,data):
    slots = sorted({r["layout"]-1 for r in data["run"]})
    options = evaluate(engine,dest,key,tag,data,slots)
    for x in options:
        k = x["slot"]+1
        x["adaptive"] = [r for r in data["adaptive"] if r["layout"]==k]
        x["wins"] = adapt(x["adaptive"],k)
    return options


def choose(card,options,art,alternative):
    def combinations():
        yield from ((card,c) for c in product(*options))
        if art and len(alternative)==4:
            yield art,alternative
    best = None
    tested = 0
    low,high = BANDS[card["goal"]["tier"]]
    for board,combo in combinations():
        group = [x["features"] for x in combo]
        if len({x["signature"] for x in group}) != 4:
            continue
        tested += 1
        s = score(board["goal"],group)
        s["adaptive"] = 1.25*sum(x["wins"] for x in combo)
        if best is None:
            reference = s
        if any(s[k]>reference[k] for k in ("gap","failed","rate","adaptive")):
            continue
        if s["stuck"]>reference["stuck"]+1 or s["spread"]>max(20,reference["spread"]):
            continue
        if low<=reference["rate"]<=high and s["rate"]<low:
            continue
        # Сохраняем исходную шкалу качества в отчёте. При отборе отдельно
        # штрафуем превышение целевого потолка по каждой стратегии.
        s["priority"] = (s["value"]-.65*max(0,s["rate"]-high)
                         -.55*max(0,s["adaptive"]-high)-.10*s["cycles"])
        if best is None or s["priority"]>best["priority"]:
            best,chosen,selected = s,combo,board
    if best is None:
        raise ValueError("Нет решения")
    main = dict(card=[dict(selected,layouts=[x["entry"] for x in chosen])],
                run=[r for x in chosen for r in x["trials"]],
                adaptive=[r for x in chosen for r in x["adaptive"]],
                index=[r for x in chosen for r in x["index"]])
    return main,[x["tag"] for x in chosen],dict(before=reference,after=best,tested=tested)


def paired(main,extra,k):
    paired = {(r["layout"],r["trial"]):r for r in main["run"]+extra["extra"]
              if r["mode"]=="reserve5" and (not k or r["layout"]==k)}
    rows = [r for r in main["adaptive"] if not k or r["layout"]==k]
    result = dict(adaptive=adapt(rows,k),extra_adaptive=adapt(rows,k,True))
    for r in rows:
        prior = paired[r["layout"],r["trial"]]
        if not r["escapes"] and (r["outcome"],r["frames"])!=(prior["outcome"],prior["frames"]):
            raise ValueError("Разные результаты до смены колонки")
    for h in (False,True):
        group = [r for r in rows if (r["trial"]>=7600)==h]
        name = "extra_adaptive_" if h else "adaptive_"
        for outcome in ("overflow","timeout","limit"):
            result[name+outcome] = sum(r["outcome"]==outcome for r in group)
        result[name+"changed"] = sum(r["escapes"]>0 for r in group)
    return result


def run_one(engine,base,dest,card):
    g = card["goal"]
    n,t = g["level"],"EMHVT".index(g["tier"])
    key = f"{n}-{t}"
    old = baseline(base,card)
    initial = trial(engine,dest,"initial",dict(card,slots=list(range(4))))
    assert initial["card"]==[card]
    old["adaptive"] = initial["adaptive"]
    options = [[x] for x in options_for(engine,dest,key,"old",old)]
    assert len(options)==4
    first = trial(engine,dest,"correct",correction(card,old))
    second = retry(card,old,first)
    wide = branch(card,old)
    for tag,data in [("correct",first),("branch",trial(engine,dest,"branch",wide) if wide else None),("retry",trial(engine,dest,"retry",second) if second else None)]:
        if not data: continue
        source, = data["card"]
        assert all(source[a]==card[a] for a in ("goal","name","map","seconds"))
        for x in options_for(engine,dest,key,tag,data):
            bucket = options[x["slot"]]
            if not any(x["entry"]["columns"]==y["entry"]["columns"] for y in bucket):
                bucket.append(x)
    art,alternative = None,[]
    job = alternate(card,old)
    data = trial(engine,dest,"region",job) if job else None
    if data:
        art, = data["card"]
        assert art["map"]==job["variant"] and protect(card["map"],art["map"])
        alternative = options_for(engine,dest,key,"region",data)
    main,picks,details = choose(card,options,art,alternative)
    selected, = main["card"]
    write_json(dest/f"selected-{key}.json",dict(card=selected,picks=picks,**details))
    extra = simulate(engine,dest,n,t,"confirm",selected) if selected!=card else old
    selected,stats = comparison(n,t,old,old,main,extra,picks)
    for k,row in enumerate(stats):
        for tag,log,control in (("before",old,old),("after",main,extra)):
            row.update({tag+"_"+a:v for a,v in paired(log,control,k).items()})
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
    parser.add_argument("base",type=Path)
    parser.add_argument("dest",type=Path)
    parser.add_argument("--godot",required=True)
    parser.add_argument("--workers",type=int,default=6)
    args = parser.parse_args()
    cards = json.loads((args.base/"cards.json").read_text())
    if len(cards)!=25 or args.dest.resolve()==args.base.resolve():
        parser.error("Нужны 25 карт и новый каталог")
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda c:run_one(args.godot,args.base,args.dest,c),cards))
    with (args.base/"compare.csv").open(encoding="utf-8-sig") as file:
        rows = list(csv.DictReader(file))
    assert len(rows)==125
    for a,b in zip(rows,[r for _,stats in results for r in stats]):
        for key,value in a.items():
            if key.startswith("after_"):
                v = b.get("before_"+key[6:])
                assert value==("" if v is None else str(v)), (a["name"],key,value,v)
    save(args.dest,results,"12.4.2, tools/adaptive_pilot.py")
