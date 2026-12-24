"""12.4.3. Проверка на новых стартах, отдельно от подбора и калибровки D."""
import argparse
import csv
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from statistics import mean

from adaptive_pilot import baseline, choose, options_for, paired
from batch_pilot import godot_run, write_json
from pressure_pilot import protect
from report_calibration import read, runs, measure
from storage_pilot import comparison, load_result, save, simulate

TEMPOS = [18,22,24,32,38]


def job_run(engine,dest,mode,job):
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
        godot_run(engine,folder,"trial",[n,t,mode,src],marker,script="tools/final_pilot.gd")
    if log.read_text().rstrip().endswith("reject variant"):
        return None
    data = read(log,n,t)
    for field in ("fresh","adaptive","gate"):
        data[field] = [json.loads(x.split(" ",1)[1]) for x in log.read_text().splitlines() if x.startswith(field+" ")]
    return data


def jobs(card,rows):
    g = card["goal"]
    issues = [i for i,r in enumerate(rows[1:]) if int(r["after_extra_plan"])<5 or int(r["after_audit_plan_wins"])<1]
    if g["tier"]=="V" and int(rows[0]["after_spam"])>16:
        for i in range(3):
            yield f"opening{i}",dict(card,slots=list(range(4)),round=8+i,repair=False)
    if issues:
        for i in range(3):
            yield f"repair{i}",dict(card,slots=issues,round=i,repair=True)
    if g["tier"]=="V" and not int(rows[0]["after_spam_in_band"]) or not int(rows[0]["after_within"]):
        worst = sorted(range(4),key=lambda k:int(rows[k+1]["after_spam"]),reverse=True)
        for i in range(2):
            yield f"fork{i}",dict(card,slots=worst[:2],round=3+i,repair=False)


def orange_job(card,iteration):
    # Несколько локальных обменов внутри долек. Оставляем на месте
    # зелёный лист, белые перепонки, контур и все внешние цели.
    from decision_regions import variant
    from mosaic_shape import cells, front
    original = cells(card["map"])
    fixed = front(original) | {p for p,c in original.items() if c in "GW"}
    current = card
    for i in range(8):
        changed = variant(current,1910+iteration*10+i,budget=22)
        if not changed:
            continue
        moved = cells(changed["rows"])
        if any(moved[p]!=original[p] for p in fixed) or not protect(card["map"],changed["rows"]):
            continue
        current = dict(card,map=changed["rows"])
    if current["map"]!=card["map"]:
        return dict(card,variant=current["map"],slots=list(range(4)),round=5+iteration,repair=False)


def previous(base,prior,card):
    n,t = card["goal"]["level"],"EMHVT".index(card["goal"]["tier"])
    key = f"{n}-{t}"
    original = json.loads((base/"initial"/key/"input.json").read_text())
    original.pop("slots")
    a = baseline(prior,original)
    picks = json.loads((base/f"selected-{key}.json").read_text())["picks"]
    old = a.copy() if set(picks)=={"old"} else load_result(base/"confirm"/key/"trial.txt",n,t)
    assert old["card"]==[card]
    old.update(run=[],index=[],adaptive=[])
    for k,mode in enumerate(picks):
        f = base/("initial" if mode=="old" else mode)/key/"trial.txt"
        source = a if mode=="old" else read(f,n,t)
        c, = source["card"]
        assert c["layouts"][k]==card["layouts"][k] and all(c[x]==card[x] for x in ("goal","name","map","seconds"))
        old["run"].extend(runs(source,False,k+1))
        old["index"].extend(r for r in source["index"] if r[0]==k+1)
        for line in f.read_text().splitlines():
            if line.startswith("adaptive "):
                r = json.loads(line[9:])
                if r["layout"]==k+1:
                    old["adaptive"].append(r)
    return old


def fresh_stats(rows,slot):
    slots = [slot] if slot else range(1,5)
    data = [r for r in rows if r["layout"] in slots]
    result = {}
    regular = {}
    for mode,name in [("reserve5","spam"),("break5","adaptive"),("plan","plan")]:
        group = [r for r in data if r["mode"]==mode]
        expected = [(s,9400+i,tempo) for s in slots for i,tempo in enumerate(TEMPOS if mode=="plan" else [6]*10)]
        if sorted((r["layout"],r["trial"],r["interval"]) for r in group)!=expected:
            raise ValueError("Неполная контрольная серия")
        for r in group:
            key = r["layout"],r["trial"]
            if mode=="reserve5":
                regular[key] = r
            if mode=="break5" and not r["escapes"]:
                if any(r[k]!=regular[key][k] for k in ("outcome","frames")):
                    raise ValueError("Расхождение до смены колонки")
        for outcome in ("clear","overflow","timeout","limit"):
            suffix = "" if outcome=="clear" else "_"+outcome
            result["fresh_"+name+suffix] = sum(r["outcome"]==outcome for r in group)
    return result


def pick(card,options,alternatives,issues):
    from itertools import product
    from quality_pilot import score
    from select_pilot import BANDS
    def combinations():
        yield from ((card,c) for c in product(*options))
        yield from alternatives
    best = None
    tested = 0
    low,high = BANDS[card["goal"]["tier"]]
    for board,combo in combinations():
        group = [x["features"] for x in combo]
        if len(group)!=4 or len({x["signature"] for x in group})!=4:
            continue
        tested += 1
        s = score(board["goal"],group)
        s["adaptive"] = 1.25*sum(x["wins"] for x in combo)
        if best is None:
            reference = s
        repairs = sum(i in issues and x["tag"]!="old" for i,x in enumerate(combo))
        if any(s[k]>reference[k] for k in ("gap","failed")):
            continue
        if s["rate"]>max(high if repairs else 0,reference["rate"]) or s["adaptive"]>reference["adaptive"]+2.5*repairs:
            continue
        if low<=reference["rate"]<=high and s["rate"]<low:
            continue
        if s["spread"]>max(25,reference["spread"]) or s["stuck"]>reference["stuck"]+1:
            continue
        s["priority"] = (s["value"]+15*repairs-max(0,s["rate"]-high)
                         -.8*max(0,s["adaptive"]-high)-.10*s["cycles"])
        if best is None or s["priority"]>best["priority"]:
            best,chosen,selected = s,combo,board
    if best is None:
        raise ValueError("Нет решения")
    main = dict(card=[dict(selected,layouts=[x["entry"] for x in chosen])],
                run=[r for x in chosen for r in x["trials"]],
                adaptive=[r for x in chosen for r in x["adaptive"]],
                index=[r for x in chosen for r in x["index"]])
    return main,[x["tag"] for x in chosen],dict(before=reference,after=best,tested=tested)


def run_one(engine,base,prior,dest,card,rows):
    g = card["goal"]
    n,t = g["level"],"EMHVT".index(g["tier"])
    key = f"{n}-{t}"
    old = previous(base,prior,card)
    issues = [i for i,r in enumerate(rows[1:]) if int(r["after_extra_plan"])<5 or int(r["after_audit_plan_wins"])<1]
    options = [[x] for x in options_for(engine,dest,key,"old",old)]
    assert len(options)==4
    alternatives = []
    proposals = list(jobs(card,rows))
    if key=="30-3":
        proposals.extend((f"orange{i}",orange_job(card,i)) for i in range(3))
    for tag,job in proposals:
        if not job: continue
        data = job_run(engine,dest,tag,job)
        if not data: continue
        source, = data["card"]
        assert all(source[a]==card[a] for a in ("goal","name","seconds"))
        pool = options_for(engine,dest,key,tag,data)
        if "variant" in job:
            assert source["map"]==job["variant"] and protect(card["map"],source["map"])
            if len(pool)==4: alternatives.append((source,pool))
        else:
            assert source["map"]==card["map"]
            for x in pool:
                bucket = options[x["slot"]]
                if not any(x["entry"]["columns"]==y["entry"]["columns"] for y in bucket):
                    bucket.append(x)
    candidates = sum(map(len,options))+4*len(alternatives)
    # Старые контрольные темпы стали проверкой регрессий. Новая серия
    # читается только после окончательного выбора.
    for attempt in range(candidates+1):
        main,picks,details = pick(card,options,alternatives,issues)
        selected, = main["card"]
        if selected==card:
            extra = old
            break
        extra = simulate(engine,dest/("round"+str(attempt)),n,t,"confirm",selected)
        bad = [i for i,x in enumerate(picks) if x!="old" and
               any(r["layout"]==i+1 and r["mode"]=="plan" and r["outcome"]!="clear"
                   for r in extra["extra"]+extra["audit"])]
        if not bad: break
        if selected["map"]!=card["map"]:
            alternatives = [(c,p) for c,p in alternatives if c!=selected]
        else:
            for i in bad:
                options[i] = [x for x in options[i] if x["tag"]!=picks[i]]
    else:
        raise ValueError("Не удалось проверить темпы")
    write_json(dest/f"selected-{key}.json",dict(card=selected,picks=picks,**details))
    before = job_run(engine,dest,"initial",dict(card,slots=list(range(4))))
    assert before["card"]==[card]
    changed = [i for i,x in enumerate(picks) if x!="old"]
    after = [r for r in before["fresh"] if r["layout"]-1 not in changed]
    if changed:
        check = job_run(engine,dest,"final",dict(selected,slots=changed))
        assert check["card"]==[selected]
        after += check["fresh"]
    selected,stats = comparison(n,t,old,old,main,extra,picks)
    for k,row in enumerate(stats):
        for tag,log,control,fresh in (("before",old,old,before["fresh"]),("after",main,extra,after)):
            values = paired(log,control,k)
            values.update(fresh_stats(fresh,k))
            row.update({tag+"_"+a:v for a,v in values.items()})
    stats[0]["cells_changed"] = sum(a!=b for x,y in zip(card["map"],selected["map"])
                                    for a,b in zip(x,y))
    for k,row in enumerate(stats):
        for tag,log in (("before",old),("after",extra)):
            peaks = [r["peak"] for r in log["extra"] if r["mode"]=="plan"
                     and (not k or r["layout"]==k)]
            row[tag+"_slots"] = round(mean(peaks),2)
            row[tag+"_full"] = peaks.count(5)
    stats[0]["combinations"] = details["tested"]
    stats[0]["candidates"] = candidates
    for tag in ("before","after"):
        parts = dict(details[tag]["parts"],total=details[tag]["value"])
        for name,value in parts.items():
            stats[0][tag+"_quality_"+name] = round(value,3)
    print(key,picks,flush=True)
    return selected,stats


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("base","prior","dest"):
        parser.add_argument(name,type=Path)
    parser.add_argument("--godot",required=True)
    parser.add_argument("--workers",type=int,default=6)
    args = parser.parse_args()
    cards = json.loads((args.base/"cards.json").read_text())
    with (args.base/"compare.csv").open(encoding="utf-8-sig") as file:
        rows = list(csv.DictReader(file))
    if len(cards)!=25 or len(rows)!=125 or args.dest.resolve() in (args.base.resolve(),args.prior.resolve()):
        parser.error("Нужны архивы 12.4.2 и 12.4.1 и отдельный каталог")
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda i:run_one(args.godot,args.base,args.prior,args.dest,cards[i],rows[5*i:5*i+5]),range(25)))
    for a,b in zip(rows,[r for _,stats in results for r in stats]):
        for key,value in a.items():
            if key.startswith("after_"):
                v = b.get("before_"+key[6:])
                assert value==("" if v is None else str(v)), (a["name"],key,value,v)
    save(args.dest,results,"12.4.3, tools/final_pilot.py")
