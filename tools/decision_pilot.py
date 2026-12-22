"""Этап 12.1. Сравнение на основных стартах, отдельное подтверждение после выбора."""
import argparse
import csv
import json
from functools import lru_cache
from concurrent.futures import ThreadPoolExecutor
from itertools import product
from pathlib import Path
from statistics import mean

from batch_pilot import ROOT, compact, digest, engine_version, fingerprint, godot_run, recipes, write_json
from decision_regions import variant
from mosaic_shape import shape
from report_calibration import compare_logs, difficulty, read, runs
from select_pilot import BANDS, POINTS, render

# Дополнительные эксперименты сверх обязательного прогона всех 100 очередей.
# Номера вариантов в плане от 1 до 4, индексы слотов Godot от 0 до 3.
ART = {"120-0", "120-1", "30-4", "500-2", "1500-2", "500-0", "1500-0", "1500-4", "500-4", "3000-3"}
EXTENDED = {"30-0":"34", "30-3":"14", "500-3":"134", "120-2":"234", "1500-0":"234",
            "3000-3":"23", "500-2":"1234", "1500-2":"34", "500-0":"14"}


RECHECK = {"30-0":"3", "30-1":"12", "30-3":"14", "30-4":"23", "120-0":"13",
           "120-1":"34", "120-2":"13", "500-1":"3", "500-2":"23", "500-3":"24",
           "500-4":"14", "1500-2":"23", "1500-4":"14", "3000-2":"3", "3000-3":"2"}


def jobs(card, n, tier):
    key = f"{n}-{tier}"
    yield "pick0", card
    if key in ART:
        change = variant(card, n*10+tier)
        if change:
            yield "pick1", dict(card, variant=change["rows"])
    if key in RECHECK:
        yield "pick3", dict(card, slots=[int(k)-1 for k in RECHECK[key]])
    if key in EXTENDED:
        yield "pick2", dict(card, slots=[int(k)-1 for k in EXTENDED[key]])


@lru_cache(maxsize=4096)
def count_peaks(profile):
    # То же определение, что в decision_pilot.gd. Исключаем повторы на плато.
    last, count = -2, 0
    for i, v in enumerate(profile):
        left = profile[i-1] if i else 0
        right = profile[i+1] if i+1 < len(profile) else 0
        if v >= left and v > right and v >= .8*mean(profile) and i-last >= 2:
            last, count = i, count+1
    return count


def quality(goal, trials):
    plan = [r for r in trials if r["mode"] == "plan"]
    if len(plan) != 20 or any(r["outcome"] != "clear" for r in plan):
        return None
    spam = [r for r in trials if r["mode"] == "reserve5"]
    wins = sum(r["outcome"] == "clear" for r in spam)
    raw = mean(r["raw"] for r in plan)
    d = difficulty(raw)
    gap = max(0, goal["d_min"]-d, d-goal["d_max"])
    peaks = mean(count_peaks(tuple(r["profile"])) for r in plan)
    desired = dict(E=1, M=2, H=3, V=4, T=2)[goal["tier"]]
    lack = max(0, desired-peaks)
    excess = max(0, wins-.8*BANDS[goal["tier"]][1])
    stuck = sum(r["outcome"] == "limit" and not r["front_useful"] and not r["active_useful"] for r in spam)
    return dict(d=d, gap=gap, wins=wins, peaks=peaks, stuck=stuck,
                cost=gap+0.55*excess+2*lack+0.45*stuck+5*(gap > 0))


def select(old, options):
    # Внутри одной мозаики можно менять отдельные очереди. Новое поле
    # принимаем только целиком со своими прогонами всех четырёх вариантов.
    base, = old["card"]
    goal = base["goal"]
    groups = {}
    for tag, log in [("base", old), *options]:
        card, = log["card"]
        if any(card[k] != base[k] for k in ("name", "seconds", "goal")) or not shape(base["map"], card["map"])["valid"]:
            raise ValueError(f"Несопоставимая карта {tag}")
        pool = groups.setdefault(tuple(card["map"]), [[], [], [], []])
        for k in sorted({r["layout"] for r in log["run"]}):
            runs(log, False, k)
            pool[k-1].append((tag, log))
    best = None
    for rows, pool in groups.items():
        for combo in product(*pool):
            layouts = [log["card"][0]["layouts"][k] for k, (_, log) in enumerate(combo)]
            if len({compact([[g["color"] for g in c] for c in l["columns"]]) for l in layouts}) != 4:
                continue
            main = dict(card=[dict(base, map=list(rows), layouts=layouts)], index=[], run=[])
            for slot, (_, log) in enumerate(combo, 1):
                main["index"].extend(x for x in log["index"] if x[0] == slot)
                main["run"].extend(runs(log, False, slot))
            score = quality(goal, main["run"])
            if not best:
                if not score:
                    raise ValueError("У исходной карты нет полного замера")
                reference = score
            elif (not score or score["wins"] > reference["wins"] or score["gap"] > reference["gap"]
                  or score["cost"] >= best[0]["cost"]):
                continue
            best = score, main, [tag for tag, _ in combo]
    if not best:
        raise ValueError("Нет четырёх различных очередей")
    return best


def simulate(engine, folder, n, tier, mode, card):
    key = f"{n}-{tier}"
    path = folder / mode / key
    path.mkdir(parents=True, exist_ok=True)
    job = path / "input.json"
    result = path / "trial.txt"
    if not (job.exists() and json.loads(job.read_text()) == card and result.exists()
            and result.read_text().strip().endswith(f"PASS {n} {tier}")
            and "SCRIPT ERROR" not in (path / "trial.err").read_text()):
        result.unlink(missing_ok=True)
        write_json(job, card)
        rejection = godot_run(engine, path, "trial", [n, tier, mode, job], f"PASS {n} {tier}",
                              script="tools/decision_pilot.gd")
        if rejection:
            return None
    return read(result, n, tier)


def run_one(engine, base, folder, n, tier):
    attempt = recipes()[n, tier]["attempt"]
    old = read(base / f"{n}-{tier}-{attempt}" / "test.txt", n, tier)
    card, = old["card"]
    options = []
    for mode, job in jobs(card, n, tier):
        log = simulate(engine, folder, n, tier, mode, job)
        if log:
            options.append((mode, log))
    score, main, picks = select(old, options)
    frozen, = main["card"]
    write_json(folder / f"selected-{n}-{tier}.json", dict(picks=picks, score=score, card=frozen))
    extra = simulate(engine, folder, n, tier, "confirm", frozen)
    stats = list(compare_logs(n, tier, old, old, main, extra))
    for k, row in enumerate(stats):
        row["d_min"], row["d_max"] = card["goal"]["d_min"], card["goal"]["d_max"]
        for tag, log in [("before", old), ("after", main)]:
            routes = [r for r in log["run"] if r["mode"] == "plan" and (k == 0 or r["layout"] == k)]
            row[tag+"_peaks"] = round(mean(count_peaks(tuple(r["profile"])) for r in routes), 2)
    return frozen, picks, stats


def save(folder, results):
    cards = {n: [] for n in POINTS}
    rows = []
    for card, picks, stats in results:
        cards[card["goal"]["level"]].append(card)
        for k, row in enumerate(stats):
            row["source"] = picks[k-1] if k else " ".join(picks)
            rows.append(row)
    if any(len(group) != 5 for group in cards.values()) or len({digest(c["map"]) for group in cards.values() for c in group}) != 25:
        raise ValueError("Неполный набор или повтор карты")
    with (folder / "compare.csv").open("w", encoding="utf-8-sig", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    write_json(folder / "cards.json", [c for group in cards.values() for c in group])
    (folder / "pilot_cards.gd").write_text(render(cards).replace("11.1, tools/select_pilot.py", "12.1, tools/decision_pilot.py"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path, help="Каталог этапа 12, содержащий range-30-3000")
    parser.add_argument("output", type=Path)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--workers", type=int, default=4)
    args = parser.parse_args()
    output = args.output.resolve()
    if output == ROOT or ROOT in output.parents or args.workers < 1:
        parser.error("Нужны внешний каталог и положительное число процессов")
    dest = output / fingerprint(engine_version(args.godot))
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda p: run_one(args.godot, args.baseline.resolve(), dest, *p),
                                [(n, i) for n in POINTS for i in range(5)]))
    save(dest, results)
    print(dest)
