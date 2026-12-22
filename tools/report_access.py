"""Сверка двух независимых серий №120. Сводка в CSV, исходные сцены только читаются."""

import argparse
import csv
import json
import sys
from pathlib import Path
from statistics import median


def load(path):
    runs = {}
    finished = False
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("PASS access 100 runs / 1000 snapshots"):
            finished = True
        if not line.startswith("access "):
            continue
        r = json.loads(line[7:])
        key = (r["id"], r["layout"], r["interval"])
        if key in runs:
            raise ValueError(f"Дубль {key}")
        runs[key] = r
    expected = {(i, layout, delay) for i in range(1, 6)
                for layout in range(1, 5) for delay in (21, 26, 30, 34, 39)}
    if not finished or set(runs) != expected:
        raise ValueError(f"Неполная серия {path}")
    return runs


def validate(key, r):
    total = r["total"]
    if len(r["samples"]) != 10 or not r["moves"]:
        raise ValueError(f"Нет десяти срезов или запусков {key}")
    for color, h in r["colors"].items():
        if not h["opens"] or h["first"] != h["opens"][0][0] or len(h["opens"]) != len(h["closes"]):
            raise ValueError(f"Появления {key} {color}")
        pairs = list(zip(h["opens"], h["closes"]))
        if sum(b[1] - a[1] for a, b in pairs) != h["frames"]:
            raise ValueError(f"Длительность {key} {color}")
        last = -1
        for a, b in pairs:
            if not last < a[1] < b[1] <= r["frames"]:
                raise ValueError(f"Нарушена хронология {key} {color}")
            last = b[1]
    for j, s in enumerate(r["samples"]):
        if j != s["band"] or s["removed"] * 10 // total != j:
            raise ValueError(f"Отрезок {key} {j}")
        if sum(s["remaining"].values()) + s["removed"] != total:
            raise ValueError(f"Остаток {key} {j}")
        if set(s["visible"]) != set(s["sides"]):
            raise ValueError(f"Направления {key} {j}")
        for color, h in r["colors"].items():
            active = any(a[1] <= s["frame"] < b[1] for a, b in zip(h["opens"], h["closes"]))
            count = s["visible"].get(color, 0)
            if active != bool(count) or count > min(h["peak"], s["remaining"].get(color, 0)):
                raise ValueError(f"Доступность {key} {j} {color}")


def last_new(r):
    return 100 * max(h["first"] for h in r["colors"].values()) / r["total"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("first", type=Path)
    parser.add_argument("repeat", type=Path)
    args = parser.parse_args()
    runs, repeat = load(args.first), load(args.repeat)
    for key, r in runs.items():
        validate(key, r)
        if r != repeat[key]:
            raise ValueError(f"Различие при повторе {key}")
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(["trial", "name", "layout", "interval_frames", "total", "colors", "open_start",
                     "last_new_pct", "returns", "launches", "order"] +
                    [f"open_{i}pct" for i in range(0, 100, 10)])
    for i in range(1, 6):
        group = [r for key, r in sorted(runs.items()) if key[0] == i]
        orders = {"".join(m[0] for m in r["moves"]) for r in group}
        paths = {tuple(tuple(s["visible"].items()) for s in r["samples"]) for r in group}
        if len(orders) < 2 or len(paths) < 2:
            raise ValueError(f"Нет разных путей на карте {i}")
        for r in group:
            writer.writerow([i, r["name"], r["layout"], r["interval"], r["total"],
                             len(r["colors"]), len(r["samples"][0]["visible"]), round(last_new(r), 3),
                             sum(len(h["opens"]) - 1 for h in r["colors"].values()),
                             len(r["moves"]), "".join(m[0] for m in r["moves"])] +
                            [len(s["visible"]) for s in r["samples"]])
        print(i, "orders", len(orders), "paths", len(paths),
              "median", round(median(map(last_new, group)), 2), file=sys.stderr)
    print("PASS 100 пар прохождений / 1000 пар срезов", file=sys.stderr)


if __name__ == "__main__":
    main()
