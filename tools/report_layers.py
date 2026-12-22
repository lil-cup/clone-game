"""Сравнение игры и сходства очередей на пяти изолированных испытаниях."""

import argparse
import csv
import json
from difflib import SequenceMatcher
from itertools import combinations
from pathlib import Path
from statistics import mean

from report_mechanics import verified
from report_phase_balance import MAPS, TEMPOS, read, review, summarize

# Порядок E, M, H, V, T. Таймер рассматриваем отдельно.
WAVES = [(1, 2), (2, 3), (3, 4), (4, 5), (1, 5)]
TARGET_D = [34.8, 54.2, 75.0, 86.6, 51.5]
FRONT = [(2, 3), (1, 2), (0, 1), (0, 1), (0, 5)]


def score(raw):
    normal, hard = 16.1665013130758, 29.7359713440213
    return round(max(0, min(100, 30 + 40 * (raw - normal) / (hard - normal))), 2)


def mean_by_third(plans, key):
    result = []
    for phase in range(3):
        parts = [r["trace"]["thirds"][phase] for r in plans]
        count = sum(p["moves"] for p in parts)
        result.append(round(sum(p[key] for p in parts) / count, 2) if count else None)
    return result


def compare_paths(plans, a, b):
    # Перестановка колонок не создаёт новое решение.
    equal = sorted(plans[a, 25]["columns"]) == sorted(plans[b, 25]["columns"])
    matches = []
    for interval in TEMPOS:
        x, y = [plans[k, interval]["trace"]["hits"] for k in (a, b)]
        matches.append(SequenceMatcher(None, x, y, autojunk=False).ratio())
    return equal, round(mean(matches), 3)


def analyze(name, runs, checks):
    if len(checks) != 100:
        raise ValueError("Нужно 100 проверок модели")
    print(name, summarize(runs.values()))
    for i, card in enumerate(MAPS):
        local = {(slot, tempo): row for (idx, slot, tempo), row in checks.items() if idx == i}
        flags = {slot: [] for slot in range(1, 5)}
        similarity = {slot: 0.0 for slot in flags}
        for a, b in combinations(flags, 2):
            equal, ratio = compare_paths(local, a, b)
            for x, y in ((a, b), (b, a)):
                similarity[x] = max(similarity[x], ratio)
                if equal or ratio >= 0.80:
                    flags[x].append(f"repeat_{y}")
        for slot in flags:
            rows = [r for r in runs.values() if r["id"] == i and r["layout"] == slot]
            plans = [local[slot, t] for t in TEMPOS]
            for j, check in enumerate(plans):
                row = runs[i, slot, "plan", j, -1]
                if any(row[k] != check[k] for k in ("outcome", "frames", "launches")):
                    raise ValueError(f"Модель расходится с контролем {name}/{card}/{slot}/{j}")
            info = summarize(rows)
            front = plans[0]["front"]
            waves = mean(p["waves"] for p in plans)
            if not FRONT[i][0] <= front <= FRONT[i][1]:
                flags[slot].append("front")
            if not WAVES[i][0] <= waves <= WAVES[i][1]:
                flags[slot].append("waves")
            if any(r["mode"] == "reserve5" and r["outcome"] == "limit"
                   and not r["front_useful"] and not r["active_useful"] for r in rows):
                flags[slot].append("no_target_at_limit")
            issues = review(rows, i)
            if issues != "ok":
                flags[slot].append(issues)
            clear = [p for p in plans if p["outcome"] == "clear"]
            difficulty = score(mean(p["raw"] for p in clear)) if len(clear) == 5 else ""
            if difficulty != "" and abs(difficulty - TARGET_D[i]) > 3:
                flags[slot].append("D")
            seconds = [p["seconds_left"] for p in clear if "seconds_left" in p]
            if seconds and min(seconds) < 30:
                flags[slot].append("timer_reserve")
            thirds = [mean_by_third(plans, k) for k in ("colors", "depth", "busy", "blank")]
            first = plans[2]["trace"]["first"]
            yield [card, slot, name, *info, front, plans[0]["depth"], round(waves, 2),
                   difficulty,
                   round(min(seconds), 2) if seconds else "", similarity[slot],
                   "".join(sorted(first, key=first.get)), plans[2]["trace"]["hits"][:10],
                   *(v for values in thirds for v in values),
                   *(max(r["trace"]["thirds"][j]["peak"] for r in plans) for j in range(3)),
                   "|".join(flags[slot]) or "ok"]


def mask(d):
    rows = d["after"]
    return {(x-len(row)//2, y-len(rows)//2) for y, row in enumerate(rows)
            for x, c in enumerate(row) if c != "."}


def compare_designs(path):
    lines = path.read_text(encoding="utf-8").splitlines()
    designs = [json.loads(s[7:]) for s in lines if s.startswith("design ")]
    if "PASS layers" not in lines or [d["id"] for d in designs] != list(range(5)):
        raise ValueError("Нет проверенных масок для всех пяти карт")
    for item in designs:
        before, after = item["before"], item["after"]
        if mask({"after": before}) != mask(item) or set("".join(before)) != set("".join(after)):
            raise ValueError("Изменён силуэт или палитра")
    for a, b in combinations(designs, 2):
        x, y = mask(a), mask(b)
        pa, pb = (set("".join(d["after"])) - {"."} for d in (a, b))
        print("art", MAPS[a["id"]], MAPS[b["id"]], round(len(x & y)/len(x | y), 3),
              round(len(pa & pb)/len(pa | pb), 3))


def report(args):
    if args.designs:
        compare_designs(args.designs)
    with args.out.open("w", encoding="utf-8-sig", newline="") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["map", "layout", "series", "spam", "clear", "overflow", "timeout",
                         "limit", "stalled_30s", "front_available", "plans", "plan_clear",
                         "early", "middle", "late", "all_three", "mistakes", "wrong_parked",
                         "recovered", "front", "depth", "waves", "D", "seconds_min",
                         "similarity", "opening", "useful_start",
                         *(f"{k}_{j}" for k in ("colors", "depth", "busy", "blank")
                           for j in (1, 2, 3)), "peak_1", "peak_2", "peak_3", "review"])
        for name, paths, audit in [("before", args.before, args.old), ("after", args.after, args.new)]:
            runs, _ = read(paths, False)
            rows = list(analyze(name, runs, verified(audit)))
            writer.writerows(rows)
            for card in MAPS:
                group = [r for r in rows if r[0] == card]
                print(card, [r[4] for r in group], [r[11] for r in group],
                      [r[22] for r in group], [r[21] for r in group])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for field in ("before", "after", "old", "new"):
        parser.add_argument("--"+field, type=Path, nargs="+", required=True)
    parser.add_argument("--designs", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    report(parser.parse_args())
