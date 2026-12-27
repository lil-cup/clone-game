"""Этапы 13.3–13.6. Подбор очередей на исходной кампании и две полные серии проверки."""
import argparse
import json
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
from itertools import product
from pathlib import Path
from statistics import mean

from campaign_batch import adaptive_gap
from spam_profile import Profiler, safe_change, unresolved

from campaign_batch import (BANDS, analyse, engine_version, fingerprint, godot_run,
                            deviation, inventory, layout_key, sample, spam_gap, validate_runs, write_json)


def search(engine, folder, n, k, offset):
    dest = folder / f"{n}-{k}-{offset}"
    dest.mkdir(parents=True, exist_ok=True)
    godot_run(engine, dest, "trial", [n,k,offset], f"PASS {n} {k}", script="tools/pressure_batch.gd")
    return [json.loads(line[7:]) for line in (dest/"trial.txt").read_text().splitlines()
            if line.startswith("option ")]


def select(source, options):
    goal = source["goal"]
    center = goal["d_target"]
    low, high = BANDS[goal["tier"]]
    # Три коротких прогона дают только ориентир. Доли побед измеряем заново.
    def cost(combo):
        scores = [v for v, _, _ in combo]
        spread = max(scores)-min(scores)
        delta = max(abs(v-center) for v in scores)
        estimate = 100*sum(w for _, _, w in combo)/12
        return (max(0,spread-12)*100 + max(0,delta-7)*100
                + abs(mean(scores)-center)*4 + delta*.35
                + max(0,estimate-high,low-estimate)*.25)
    pools = []
    for group in options:
        valid = [o for o in group if o[2]<=3 and abs(o[0]-center)<=7]
        if not valid:
            return None
        pools.append(sorted(valid,key=lambda o: (o[2],abs(o[0]-center)))[:10])
    best = min(product(*pools), key=cost)
    scores = [v for v, _, _ in best]
    if not goal["d_min"] <= mean(scores) <= goal["d_max"] or max(scores)-min(scores)>12:
        return None
    card = deepcopy(source)
    card["layouts"] = [e for _,e,_ in best]
    if len(set(map(layout_key,card["layouts"])))!=4:
        return None
    return card


def measure(engine, cache, card, mode, legacy=False):
    run = sample(engine,cache,card,mode,list(range(4)))
    if not run:
        raise ValueError(f'Не подтверждено решение №{card["level"]}')
    if legacy:
        run["run"] = [r for r in run["run"] if r[1] not in ("mixed","random")]
    return run, analyse(card,run)


def combine(source, pools, profiler=None):
    """Каждый вариант содержит метку, очередь и два замера с тем же индексом.

    Боты начинают каждую партию с чистого профиля. При перестановке очереди
    на другой индекс замеры недействительны, так как изменится seed.
    """
    goal = source["goal"]
    if len(pools)!=4 or not all(pools):
        raise ValueError("Нужны замеры всех четырёх очередей")
    def score(records):
        stats = [r["stats"] for r in records]
        structural = sum(len(set(r["reasons"])-{"спам","D","разброс D","планирование"})
                         for r in records)
        primary = stats[0]
        # Контроль отсеивает непроходимые варианты и выбросы D.
        # Красные карты дополнительно проверяем против исходных серий.
        return (sum(s["lost"] for s in stats), structural,
                sum(deviation(goal,s["d"]) for s in stats),
                sum("разброс D" in r["reasons"] for r in records),
                sum(spam_gap(goal,s) for s in stats),
                .55*primary["adaptive"]
                + .45*abs((primary["d"] or 0)-goal["d_target"]))

    best = None
    baseline = None
    # В каждом пуле первым идёт исходный вариант с замерами.
    # Архив 13.4.2 собирает один фиксированный набор без нового подбора.
    selecting = any(len(pool) > 1 for pool in pools)
    if selecting and profiler is None:
        raise ValueError("Для подбора нужен профиль спама")
    if selecting and [pool[0][1] for pool in pools] != source["layouts"]:
        raise ValueError("Нет исходных очередей для сравнения")
    for rows in product(*pools):
        card = dict(source,layouts=[x[1] for x in rows])
        runs = []
        for i in range(2):
            checks = [x[2][i]["checked"][k] for k,x in enumerate(rows)]
            games = [r for k,x in enumerate(rows) for r in x[2][i]["run"] if r[0]==k]
            runs.append(dict(checked=checks,run=games))
        records = [analyse(card,run) for run in runs]
        key = score(records)
        if baseline is None:
            baseline = key, records
        if key[:4] > baseline[0][:4] or (best and key[:4] > best[0][:4]):
            continue
        if records is not baseline[1] and any(adaptive_gap(goal,new["stats"],old["stats"])
                 for old,new in zip(baseline[1],records)):
            continue
        if key[:4] == baseline[0][:4] and records is not baseline[1] and not safe_change(baseline[1], records, goal):
            continue
        if profiler is not None and not any(key[:4]):
            stats = records[0]["stats"]
            extra = unresolved(stats, "spam") + .55*unresolved(stats, "adaptive")
            key = (*key[:5], key[5] + extra + .1*profiler(card)["penalty"])
        if best is None or key<best[0]:
            best = key,card,runs,records,[x[0] for x in rows]
    for mode,run in zip(("main","final"),best[2]):
        validate_runs(run["run"],mode,list(range(4)))
    return best


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--workers",type=int,default=4)
    parser.add_argument("--snapshot",type=Path,help="Повторить обе серии по снимку вместо подбора")
    parser.add_argument("--start",type=int,choices=(21,31,41,51),default=21,
                        help="Первый номер партии для нового подбора")
    args = parser.parse_args()
    folder = args.folder.resolve()
    cache = folder/"cache"/fingerprint(engine_version(args.godot))
    cards,_ = inventory(args.godot,cache)
    entries = json.loads(args.snapshot.read_text()) if args.snapshot else None
    start = args.start
    if entries is not None:
        if len(entries)!=10 or entries[0]["level"] not in (21,31,41,51):
            raise ValueError("Ожидается снимок десяти уровней начиная с №21, №31, №41 или №51")
        start = entries[0]["level"]
        if [r["level"] for r in entries]!=list(range(start,start+10)):
            raise ValueError("Нарушена последовательность уровней")
    def check(n):
        card = cards[n-1]
        if entries is not None:
            row = entries[n-start]
            versions = [row["source"],row["candidate"]]
            if card not in versions:
                raise ValueError(f"Другая версия карты №{n}")
        else:
            groups = []
            for slot in range(4):
                opts = search(args.godot,cache,n,slot,0)
                if card["goal"]["tier"]!="E":
                    opts += search(args.godot,cache,n,slot,1000)
                if n==22:
                    opts += search(args.godot,cache,n,slot,311)
                if card["goal"]["tier"]=="E" or not any(w<=1 for _,_,w in opts):
                    opts += search(args.godot,cache,n,slot,2000)
                    opts += search(args.godot,cache,n,slot,2200)
                if n==29:
                    opts += search(args.godot,cache,n,slot,3000)
                if n==25 and slot==0:
                    for offset in range(5000,5400,100):
                        opts += search(args.godot,cache,n,slot,offset)
                groups.append(opts)
            chosen = select(card,groups)
            if chosen is None:
                print(n,"нужен дополнительный подбор",flush=True)
                return
            versions = [card,chosen]
        result = dict(level=n,source=versions[0],candidate=versions[1])
        runs = []
        for version, keys in zip(versions,[("before","control_before"),("after","final")]):
            runs.append([])
            for mode,key in zip(("main","final"),keys):
                legacy = entries is not None and "mixed" not in row[key]["stats"]
                run,result[key] = measure(args.godot,cache,version,mode,legacy)
                runs[-1].append(run)
                if entries is not None and result[key]!=row[key]:
                    raise ValueError(f"Расхождение №{n} в серии {key}")
        if entries is None:
            pools = [[(i,card["layouts"][k],runs[i]) for i,card in enumerate(versions)] for k in range(4)]
            profiler = Profiler(args.godot, cache)
            key,result["candidate"],_,records,_ = combine(versions[0],pools,profiler)
            if not any(key[:4]):
                result["profiles"] = {name: profiler(result[name]) for name in ("source", "candidate")}
            result["after"],result["final"] = records
        write_json(folder/f"{n}.json",result)
        print(n,result["final"]["stats"],flush=True)
    with ThreadPoolExecutor(args.workers) as pool:
        list(pool.map(check,range(start,start+10)))


if __name__=="__main__":
    main()
