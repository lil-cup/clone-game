"""Этап 12.2. Подбор очередей на неизменном поле с отдельной проверкой запаса."""
import argparse
import csv
import json
from concurrent.futures import ThreadPoolExecutor
from itertools import product
from pathlib import Path
from statistics import mean

from batch_pilot import ROOT, compact, digest, engine_version, fingerprint, godot_run, write_json
from decision_pilot import POINTS, count_peaks, quality
from report_calibration import compare_logs, measure, read, runs
from select_pilot import render

# Повторный поиск на проблемных картах пилота. Для прочих проверяем по
# одному кандидату на двух самых рискованных позициях.
REPEAT = {"30-3","30-4","120-1","120-3","120-4","500-0","500-3",
          "1500-2","1500-3","1500-4","3000-3","3000-4"}


def priority(log):
    goal = log["card"][0]["goal"]
    def risk(slot):
        row = measure(log, log, slot+1)
        return (15*(row["extra_plan"] < 5)+row["spam"]+2*row["no_target"]
                + .12*abs(row["d"]-goal["d_target"]))
    return sorted(range(4), key=risk, reverse=True)[:2]


def storage(rows):
    spam = [r for r in rows if r["mode"] == "reserve5"]
    rates = [sum(t["outcome"] == "clear" for t in spam if t["layout"] == s)*5
             for s in sorted({r["layout"] for r in spam})]
    stopped = [r for r in spam if r["outcome"] == "limit"]
    cycles = [r for r in stopped if min(r["tail"], r["no_new"]) >= 30*60 and r["empty_returns"]]
    return dict(spread=max(rates)-min(rates), cycles=len(cycles),
                available=sum(r["front_useful"] and not r["active_useful"] for r in cycles),
                blanks=sum(r["empty_returns"] for r in spam))


def rank(goal, log, probes):
    result = quality(goal, log["run"])
    if not result:
        return None
    result.update(storage(log["run"]))
    result["failed"] = sum(r["failures"] for r in probes)
    lost = sum(r["errors"]-r["recovered"] for r in probes)
    result["lost"] = lost
    result["cost"] = (result["gap"] + 0.6*result["wins"] + .35*result["spread"]
                      + 2.5*result["stuck"] + 0.10*result["cycles"]
                      + 5*lost + 0.4*sum(r["full"] for r in probes))
    return result


def choose(old, proposals):
    base, = old["card"]
    candidates = [[("base",old)] for _ in range(4)]
    prior = {}
    for mode, data in proposals:
        card, = data["card"]
        if any(card[k] != base[k] for k in ("map","seconds","goal","name")):
            raise ValueError("Разные задания")
        for slot, sample in data["prior"].items():
            if prior.setdefault(slot,sample) != sample:
                raise ValueError("Расхождение начальных проб")
            if card["layouts"][slot] != base["layouts"][slot]:
                candidates[slot].append((mode,data))
    best = None
    for combo in product(*candidates):
        layouts = [log["card"][0]["layouts"][k] for k, (_,log) in enumerate(combo)]
        if len({compact([[g["color"] for g in c] for c in l["columns"]]) for l in layouts}) != 4:
            continue
        main = dict(card=[dict(base, layouts=layouts)], index=[], run=[])
        probes = []
        for k, (tag, log) in enumerate(combo):
            if k in prior:
                probes.append(prior[k] if tag == "base" else log["proposed"][k])
            main["run"].extend(runs(log,False,k+1))
            main["index"].extend(r for r in log["index"] if r[0] == k+1)
        score = rank(base["goal"], main, probes)
        if best is None:
            if not score:
                raise ValueError("В исходной карте нет полного замера")
            reference = score
        elif (not score or score["spread"] > reference["spread"] or score["wins"] > reference["wins"]
              or score["stuck"] > reference["stuck"] or score["lost"] > reference["lost"]
              or score["gap"] > reference["gap"] or
              (score["failed"],score["cost"]) >= (best[0]["failed"],best[0]["cost"])):
            continue
        best = score, main, [tag for tag, _ in combo]
    if best is None:
        raise ValueError("Нет уникальных очередей")
    return best


def load_result(path, n, tier):
    data = read(path,n,tier)
    data.update(prior={},proposed={},audit=[])
    for line in path.read_text().splitlines():
        key, _, raw = line.partition(" ")
        if key == "audit":
            data[key].append(json.loads(raw))
        elif key in ("prior","proposed"):
            row = json.loads(raw)
            data[key][row["slot"]] = row
    return data


def simulate(engine, dest, n, tier, mode, job):
    folder = dest/mode/f"{n}-{tier}"
    folder.mkdir(exist_ok=True,parents=True)
    src, result = folder/"input.json", folder/"trial.txt"
    if not (result.exists() and src.exists() and json.loads(src.read_text()) == job
            and result.read_text().rstrip().endswith(f"PASS {n} {tier}")
            and "SCRIPT ERROR" not in (folder/"trial.err").read_text()):
        result.unlink(missing_ok=True)
        write_json(src,job)
        script = "tools/batch_pilot.gd" if mode == "base" else "tools/storage_pilot.gd"
        godot_run(engine,folder,"trial",[n,tier,"test" if mode=="base" else mode,src],
                  f"PASS {n} {tier}",script=script)
    log = load_result(result,n,tier)
    if mode.startswith(("tune","adjust")):
        if sorted(log["prior"]) != sorted(job["slots"]) or sorted(log["proposed"]) != sorted(job["slots"]):
            raise ValueError("Не все слоты проверены")
    elif log["card"] != [job]:
        raise ValueError(f"Расхождение загруженной карты {folder}")
    return log


def audit(rows, slot):
    data = [r for r in rows if not slot or r["layout"] == slot]
    result = {}
    for mode in ("reserve5","break5","plan","mistake","double"):
        group = [r for r in data if r["mode"] == mode]
        if mode in ("reserve5","break5","plan"):
            seeds = [8750] if mode=="plan" else [8700,8701,8702]
            expected = [(s,t) for s in ([slot] if slot else range(1,5)) for t in seeds]
            if sorted((r["layout"],r["trial"]) for r in group) != expected:
                raise ValueError("Неполная проверка запаса")
        result[mode+"_runs"] = len(group)
        result[mode+"_wins"] = sum(r["outcome"] == "clear" for r in group)
        result[mode+"_overflow"] = sum(r["outcome"] == "overflow" for r in group)
    baseline = {(r["layout"],r["trial"]):r for r in data if r["mode"] == "reserve5"}
    escaped = [r for r in data if r["mode"] == "break5"]
    result["intervened"] = sum(r["escapes"] > 0 for r in escaped)
    for r in escaped:
        prior = baseline[r["layout"],r["trial"]]
        if not r["escapes"] and (r["frames"],r["outcome"]) != (prior["frames"],prior["outcome"]):
            raise ValueError("Разные результаты при одинаковых действиях")
    for outcome in ("clear","overflow"):
        result["from_limit_"+outcome] = sum(baseline[r["layout"],r["trial"]]["outcome"] == "limit"
                                            and r["outcome"] == outcome for r in escaped)
    if result["mistake_runs"] > result["plan_wins"]:
        raise ValueError("Лишние пробы ошибки")
    if result["double_runs"] + sum(r["mode"] == "skipped" for r in data) != result["mistake_runs"]:
        raise ValueError("Неполная проверка второй ошибки")
    return result


def run_one(engine, dest, card):
    n, tier = card["goal"]["level"], "EMHVT".index(card["goal"]["tier"])
    key = f"{n}-{tier}"
    old = simulate(engine,dest,n,tier,"base",card)
    before = simulate(engine,dest,n,tier,"audit",card)
    slots = priority(old)
    proposals = []
    modes = ["tune0"]
    if key in REPEAT:
        modes.append("tune1")
    if storage(old["run"])["spread"] >= 55:
        modes.append("tune2")
    if measure(old,old,slots[0]+1)["extra_plan"] < 5:
        modes.extend(f"adjust{k}" for k in range(4))
    for mode in modes:
        job = dict(card,slots=slots if mode in ("tune0","tune2") else slots[:1])
        proposals.append((mode,simulate(engine,dest,n,tier,mode,job)))
    score, main, picks = choose(old,proposals)
    selected, = main["card"]
    write_json(dest/f"selected-{key}.json",dict(card=selected,picks=picks,score=score))
    extra = simulate(engine,dest,n,tier,"confirm",selected)
    return comparison(n,tier,old,before,main,extra,picks)


def comparison(n,tier,old,before,main,extra,picks):
    card, = old["card"]
    selected, = main["card"]
    stats = list(compare_logs(n,tier,old,old,main,extra))
    for k,row in enumerate(stats):
        row["source"] = picks[k-1] if k else " ".join(picks)
        row["d_min"],row["d_max"] = card["goal"]["d_min"],card["goal"]["d_max"]
        for tag,log,control in [("before",old,before),("after",main,extra)]:
            attempts = [r for r in log["run"] if not k or r["layout"]==k]
            values = storage(attempts)
            values.update({"audit_"+name: value for name,value in audit(control["audit"],k).items()})
            values["peaks"] = round(mean(count_peaks(tuple(r["profile"])) for r in attempts if r["mode"]=="plan"),2)
            row.update({tag+"_"+field:value for field,value in values.items()})
    return selected,stats


def save(folder, results, source="12.2, tools/storage_pilot.py"):
    cards = {n: [] for n in POINTS}
    rows = []
    for card, stats in results:
        cards[card["goal"]["level"]].append(card)
        rows.extend(stats)
    if any([c["goal"]["tier"] for c in group] != list("EMHVT") for group in cards.values()):
        raise ValueError("Неполный набор")
    with (folder/"compare.csv").open("w",encoding="utf-8-sig",newline="") as stream:
        writer = csv.DictWriter(stream,fieldnames=rows[0],lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    write_json(folder/"cards.json",[c for group in cards.values() for c in group])
    (folder/"pilot_cards.gd").write_text(render(cards).replace("11.1, tools/select_pilot.py",source))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline",type=Path,help="cards.json этапа 12.1")
    parser.add_argument("output",type=Path)
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--workers",type=int,default=4)
    args = parser.parse_args()
    output = args.output.resolve()
    if output == ROOT or ROOT in output.parents or args.workers < 1:
        parser.error("Нужны внешний каталог и положительное число процессов")
    cards = json.loads(args.baseline.read_text())
    if [(c["goal"]["level"],c["goal"]["tier"]) for c in cards] != [(n,t) for n in POINTS for t in "EMHVT"]:
        parser.error("Нужны все 25 карт в порядке пилота")
    dest = output/fingerprint(engine_version(args.godot))/digest(cards)
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda c: run_one(args.godot,dest,c),cards))
    save(dest,results)
    print(dest)
