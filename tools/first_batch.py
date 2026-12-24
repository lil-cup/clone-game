"""Этап 13.1. Подбор на копиях с сохранением рисунков и учебных ходов."""
import argparse
import json
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
from pathlib import Path

from campaign_batch import (analyse, compare_openings, engine_version, fingerprint, godot_run,
                            inventory, metrics, sample, write_json)
from campaign_report import report


def options(engine, folder, n, k, mode):
    path = folder / mode / f"{n}-{k}"
    path.mkdir(parents=True, exist_ok=True)
    file = path / "trial.txt"
    marker = f"PASS {n} {k}"
    if not (path/"complete").exists() or not file.exists() or not file.read_text().rstrip().endswith(marker):
        extra = {"search": [], "deep": ["deep"], "group": ["deep", "group"]}[mode]
        godot_run(engine, path, "trial", [n, k, *extra], marker, script="tools/first_batch.gd")
        (path/"complete").touch()
    return [json.loads(line[7:]) for line in file.read_text().splitlines() if line.startswith("option ")]


def choose(engine, cache, folder, source, k):
    n = source["level"]
    target = source["goal"]["d_target"]
    modes = ["search"]
    if n == 10 or (n == 7 and k != 3):
        modes.append("deep")
    if n == 7 and k == 3:
        modes.append("group")
    choices = []
    for mode in modes:
        pool = options(engine, folder, n, k, mode)
        pool.sort(key=lambda pair: abs(pair[0]-target))
        for _, entry in pool[:3 if mode=="search" else 1]:
            if len({col[0]["color"] for col in entry["columns"]}) < 2:
                continue
            card = deepcopy(source)
            card["layouts"][k] = entry
            run = sample(engine, cache, card, "main", [k])
            if not run or not run["checked"][k][2]:
                continue
            score = metrics(run["run"])
            if not score["lost"]:
                choices.append((abs(score["d"]-target), entry))
    if not choices:
        raise ValueError(f"Нет проверенных вариантов №{n}, очередь {k+1}")
    return min(choices, key=lambda x:x[0])[1], len(choices)


def process(engine, cache, folder, source):
    n = source["level"]
    slots = list(range(len(source["layouts"])))
    def measure(card, mode):
        return analyse(card, sample(engine, cache, card, mode, slots))

    before = measure(source, "main")
    c = deepcopy(source)
    tried = 0
    for k, s in enumerate(before["slots"]):
        if n <= 3 or abs(s["d"]-c["goal"]["d_target"]) <= 3:
            continue
        entry, count = choose(engine, cache, folder, source, k)
        old = source["layouts"][k]
        for a,b in zip(old["columns"],entry["columns"]):
            if [x["hide"] for x in a] != [x["hide"] for x in b] or (c["plan"]["lesson"] and a[0]!=b[0]):
                raise ValueError(f"Изменён урок или скрытая позиция №{n}")
        c["layouts"][k] = entry
        tried += count
    after = measure(c, "main")
    final = measure(c, "final")
    reasons = list(dict.fromkeys(after["reasons"] + final["reasons"]))
    print(n, [x["stats"]["d"] for x in (before,after,final)], reasons, flush=True)
    return dict(level=n,source=source,candidate=c,action="очереди" if tried else "исходный",
                tried=tried,before=before,after=after,control_before=measure(source,"final"),
                final=final,reasons=reasons,screen_only=False)


def publish(engine, folder, results, palette):
    write_json(folder/"results.json",results)
    godot_run(engine,folder,"indices",["index",folder/"results.json"],"PASS index",
              script="tools/first_batch.gd")
    for line in (folder/"indices.txt").read_text().splitlines():
        if line.startswith("index "):
            n,version,wins,count = json.loads(line[6:])
            results[n-1].setdefault("indices",{})[version] = dict(
                wins=wins, runs=count, value=100*(1-(wins[0]+2*wins[1])/(3*count)))
    for r in results:
        if set(r["indices"])!={"source","candidate"}:
            raise ValueError("Неполная проверка индекса")
    write_json(folder/"results.json",results)
    report(folder,results,palette)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder",type=Path)
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--workers",type=int,default=4)
    args = parser.parse_args()
    folder = args.folder.resolve()
    cache = folder/"cache"/fingerprint(engine_version(args.godot))
    cards,palette = inventory(args.godot,cache)
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda c: process(args.godot,cache,cache,c),cards[:10]))
    compare_openings(cards,results)
    publish(args.godot,folder,results,palette)


if __name__=="__main__":
    main()
