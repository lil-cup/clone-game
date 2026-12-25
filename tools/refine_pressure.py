"""13.3.1. Сравнение очередей на неизменном поле с четырьмя видами спама."""
import argparse
import json
from concurrent.futures import ThreadPoolExecutor
from itertools import product
from pathlib import Path

from campaign_batch import (analyse, compare_openings, engine_version, fingerprint,
                            godot_run, inventory, sample, spam_gap, validate_runs, write_json)
from campaign_report import report
from spam_profile import Profiler, safe_change, unresolved

MODES = ("main", "final")


def select_queues(card, original, offers, profiler):
    """Место очереди фиксировано, поскольку от него зависит последовательность ходов."""
    before = [analyse(card, run) for run in original]
    pools = [[(layout, original)] for layout in card["layouts"]]
    for slot, layout, runs in offers:
        for mode, run in zip(MODES, runs):
            validate_runs(run["run"], mode, [slot])
        if layout not in [item[0] for item in pools[slot]]:
            pools[slot].append((layout, runs))

    initial = profiler(card)
    goal = card["goal"]
    best_score = (0, 0)
    best = card, before
    for combination in product(*pools):
        chosen = dict(card, layouts=[pair[0] for pair in combination])
        if chosen == card:
            continue
        records = []
        gain = 0
        for i, mode in enumerate(MODES):
            checks, games = [], []
            for slot, (_, runs) in enumerate(combination):
                run = runs[i]
                checks.append(run["checked"][slot])
                games.extend(row for row in run["run"] if row[0]==slot)
            validate_runs(games, mode, list(range(4)))
            record = analyse(chosen, dict(checked=checks, run=games))
            if set(record["reasons"])-{"спам"}:
                break
            records.append(record)
        if len(records) != 2 or not safe_change(before, records, goal):
            continue
        for old, new in zip(before, records):
            for strategy in ("adaptive", "random") if "mixed" in old["stats"] else ("spam", "adaptive"):
                a, b = old["stats"], new["stats"]
                gain += a[strategy] - b[strategy] + unresolved(a, strategy) - unresolved(b, strategy)
        gain = gain/4 + .1*(initial["penalty"] - profiler(chosen)["penalty"])
        score = (sum(spam_gap(goal,a["stats"])-spam_gap(goal,b["stats"]) for a,b in zip(before,records)), gain)
        if score > best_score:
            best_score = score
            best = chosen, records
    chosen, (after, final) = best
    count = sum(x!=y for x,y in zip(card["layouts"], chosen["layouts"]))
    return dict(level=card["level"], stage="13.4.4", profiles=dict(source=initial, candidate=profiler(chosen)),
                 source=card, candidate=chosen,
                action="очереди" if count else "сохранено", tried=count,
                before=before[0], control_before=before[1], after=after, final=final,
                reasons=list(dict.fromkeys(after["reasons"]+final["reasons"])),
                screen_only=False, active=False)


def generate(engine, cache, card, slot, donor, offset):
    n = card["level"]
    path = cache/"search"/f"{n}-{slot}-{offset+donor}"
    path.mkdir(parents=True, exist_ok=True)
    godot_run(engine, path, "trial", [n,slot,offset+donor], f"PASS {n} {slot}",
              script="tools/pressure_batch.gd")
    for line in (path/"trial.txt").read_text().splitlines():
        if line.startswith("candidate "):
            yield json.loads(line[10:])[1]


def refine(engine, cache, card):
    runs = [sample(engine,cache,card,m,list(range(4))) for m in MODES]
    slots = analyse(card,runs[0])["slots"]
    donor = min(range(4), key=lambda k: (spam_gap(card["goal"],slots[k]), slots[k]["adaptive"]))
    offers = []
    for slot in range(4):
        seen = set()
        for offset in (10000,11000,11300):
            for entry in generate(engine, cache, card, slot, donor, offset):
                key = json.dumps(entry, sort_keys=True)
                if key in seen:
                    continue
                seen.add(key)
                layouts = card["layouts"].copy()
                layouts[slot] = entry
                copy = dict(card,layouts=layouts)
                tests = [sample(engine,cache,copy,m,[slot]) for m in MODES]
                if all(tests):
                    offers.append((slot,entry,tests))
    return select_queues(card,runs,offers,Profiler(engine,cache))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--workers",type=int,default=4)
    args = parser.parse_args()
    folder = args.folder.resolve()
    cache = folder/"cache"/fingerprint(engine_version(args.godot))
    cards,palette = inventory(args.godot,cache)
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda c: refine(args.godot,cache,c),cards[20:30]))
    compare_openings(cards,results)
    write_json(folder/"results.json",results)
    report(folder,results,palette)


if __name__=="__main__":
    main()
