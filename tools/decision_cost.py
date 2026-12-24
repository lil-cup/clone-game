"""13.4.3. Факторы успешности спама на трёх копиях. Кампания не записывается."""
import argparse
import json
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
from itertools import groupby
from pathlib import Path
from statistics import mean, median
from campaign_batch import ROOT, godot_run, write_json

MODES = ["reserve5", "break5"]
FORCES = [1, -1, -3, -5]
LEVELS = [33, 36, 39]


def charges(card, heavy):
    # Переставляем существующие заряды только внутри одного цвета.
    copy = deepcopy(card)
    for layout in copy["layouts"]:
        groups = defaultdict(list)
        for column in layout["columns"]:
            for depth, gun in enumerate(column):
                groups[gun["color"]].append((depth, gun))
        for items in groups.values():
            items.sort(key=lambda t: t[0])
            ammo = sorted([g["ammo"] for _, g in items], reverse=heavy)
            for (_, gun), value in zip(items, ammo):
                gun["ammo"] = value
    return copy


def tasks(batch):
    for record in batch:
        card = record["candidate"]
        for label, variant, modes, forces in [
            ("base", card, MODES, [0]), ("random", card, ["random"], [0]),
            ("decision", card, ["break5"], FORCES),
            ("low", charges(card, False), MODES, [0]),
            ("high", charges(card, True), MODES, [0])
        ]:
            for slot in range(4):
                for start in range(0, 50, 10):
                    yield label, dict(variant, slot=slot, begin=start, end=start+10,
                                      modes=modes, forces=forces)


def path(folder, label, job):
    return folder/label/f'{job["level"]}-{job["slot"]}-{job["begin"]}'


def simulate(engine, folder, task):
    label, job = task
    p = path(folder, label, job)
    p.mkdir(parents=True, exist_ok=True)
    write_json(p/"job.json", job)
    godot_run(engine, p, "trial", [p/"job.json"], "PASS factors",
              script="tools/decision_cost.gd")


def load(folder, batch):
    data = defaultdict(dict)
    for label, job in tasks(batch):
        p = path(folder, label, job)
        lines = (p/"trial.txt").read_text().splitlines()
        if json.loads((p/"job.json").read_text()) != job or lines[-1] != "PASS factors":
            raise ValueError(f"Неполный или устаревший замер {p}")
        expected = {(m, f, 13000+i) for m in job["modes"] for f in job["forces"]
                    for i in range(job["begin"], job["end"])}
        for line in lines:
            if not line.startswith("obs "):
                continue
            x = json.loads(line[4:])
            m, f, seed = x["mode"], x["force"], x["trial"]
            expected.remove((m, f, seed))
            data[job["level"], label, m, f][job["slot"], seed] = x
        if expected:
            raise ValueError(f"Пропущенные старты {p}")
    return data


def outcomes(games):
    return dict(Counter(x["outcome"] for x in games))


def before_full(x):
    first = next((i for i,t in enumerate(x["actions"]) if t[1]==5), len(x["actions"]))
    return [t[:9] for t in x["actions"][:first]]


def streak(x, avoidable):
    # При подсчёте серии каждый повторный запуск из запаса прерывает серию.
    def error(t):
        return not t[6] and not t[5] and (not avoidable or t[3]>0)
    return max((len(list(group)) for bad, group in groupby(x["actions"], error) if bad),
               default=0)


def describe(games):
    entries = [t for x in games for t in x["actions"] if not t[6]]
    completed = [t for t in entries if t[7]==t[10]]
    blind = [t for t in completed if t[5]==0]
    waits = [w for x in games for w in x["waits"]]
    full = [x for x in games if x["full"]]
    taps = [t for x in games for t in x["actions"] if t[1]==5]
    limits = [x for x in games if x["outcome"]=="limit"]
    runs = {}
    for avoidable in (True, False):
        seq = [(streak(x, avoidable), x["outcome"]) for x in games]
        runs["avoidable" if avoidable else "blind"] = {
            str(k): dict(Counter(out for count,out in seq if count>=k))
            for k in range(1, max(t[0] for t in seq)+1)}
    return dict(outcomes=outcomes(games), initial=games[0]["initial"],
                colors=mean(t[2] for t in entries), launches=len(entries),
                useful=sum(t[5] for t in entries), completed=len(completed),
                positive=sum(t[9]>0 for t in completed), blind_done=len(blind), blind_hit=sum(t[9]>0 for t in blind),
                reached_full=outcomes(full), full_taps=len(taps),
                full_reserve=sum(t[6] for t in taps), releases=len(waits),
                median_frames=median(waits) if waits else None,
                within_half_second=sum(w<=30 for w in waits), streaks=runs,
                stalled_150s=sum(x["tail"]>=9000 for x in limits),
                escape_games=sum(x["escapes"]>0 for x in games))


def paired(first, second):
    if first.keys()!=second.keys():
        raise ValueError("Разные старты")
    both = Counter((x["outcome"]=="clear", second[k]["outcome"]=="clear")
                   for k,x in first.items())
    return dict(first_only=both[True,False], second_only=both[False,True],
                both=both[True,True], neither=both[False,False])


def analyse_factors(record, data):
    card = record["candidate"]
    n = card["level"]
    base, adaptive = [data[n,"base",mode,0] for mode in MODES]
    random = data[n,"random","random",0]
    for key, x in base.items():
        if before_full(x) != before_full(random[key]):
            raise ValueError(f"Расхождение до заполнения №{n}, {key}")
    stats = record["final"]["stats"]
    result = dict(level=n, name=card["name"], colors=len(set("".join(card["map"]))-{"."}),
                  d=stats["d"], random=describe(list(random.values())),
                  priority=paired(base,random), adaptive_change=paired(base,adaptive))
    for mode,group,prefix in zip(MODES,[base,adaptive],["spam","adaptive"]):
        summary = describe(list(group.values()))
        for outcome,suffix in [("clear","_wins"),("limit","_limit")]:
            if summary["outcomes"].get(outcome,0) != stats[prefix+suffix]:
                raise ValueError(f"Не совпал контроль №{n}, {mode}")
        result[mode] = summary
    result["ammo"] = {}
    for label,variant in [("low",charges(card,False)),("base",card),("high",charges(card,True))]:
        front = [col[0]["ammo"] for layout in variant["layouts"] for col in layout["columns"]]
        result["ammo"][label] = dict(front=mean(front))
        for mode in MODES:
            group = data[n,label,mode,0]
            result["ammo"][label][mode] = outcomes(group.values())
    result["ammo_pairs"] = {m:paired(data[n,"low",m,0], data[n,"high",m,0]) for m in MODES}
    good, bad = data[n,"decision","break5",1], data[n,"decision","break5",-1]
    result["decision"] = {}
    for key,x in good.items():
        if x["changes"]!=bad[key]["changes"]:
            raise ValueError("Разные точки первого выбора")
    for force in FORCES:
        series = data[n,"decision","break5",force]
        completed = [x for x in series.values() if len(x["changes"])==abs(force)]
        result["decision"][str(force)] = dict(all=outcomes(series.values()),
                                              complete=outcomes(completed), count=len(completed))
    changed = {k:x for k,x in good.items() if x["changes"]}
    result["single_pair"] = paired(changed,{k:bad[k] for k in changed})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--workers",type=int,default=6)
    parser.add_argument("--reuse",action="store_true",help="Прочитать завершённые прогоны")
    args = parser.parse_args()
    folder = args.folder.resolve()
    batch = json.loads((ROOT/"docs/mosaic-033-036-039.json").read_text())
    if [r["level"] for r in batch]!=LEVELS:
        raise ValueError("Ожидаются копии 33, 36, 39")
    if not args.reuse:
        with ThreadPoolExecutor(args.workers) as pool:
            list(pool.map(lambda task:simulate(args.godot,folder,task), tasks(batch)))
    data = load(folder,batch)
    result = [analyse_factors(r,data) for r in batch]
    write_json(folder/"factors.json",result)


if __name__ == "__main__":
    main()
