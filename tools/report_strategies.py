"""Проверка журналов measure_strategies и сводка по испытаниям №120."""

import argparse
import csv
import json
from collections import Counter
from pathlib import Path
from statistics import mean

MAPS = ("Маяк", "Бабочка", "Лиса", "Рубин", "Будильник")
TEMPOS = (20, 23, 25, 31, 40)
MODES = ("spam", "reserve2", "reserve", "reserve4", "reserve5", "slow5", "break",
         "color", "careful", "plan", "search")
DETERMINISTIC = ("careful", "plan", "search", "recover")
OUTCOMES = ("clear", "overflow", "timeout", "limit")


def load(paths, modes=MODES):
    rows = {}
    for path in paths:
        finished = False
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.startswith("PASS "):
                finished = True
            if line.startswith(("SCRIPT ERROR", "ERROR:")) and "ret != noErr" not in line:
                raise ValueError(f"Ошибка движка в {path}")
            if not line.startswith("run "):
                continue
            row = json.loads(line[4:])
            mode = row["mode"]
            if mode in ("replay", "old_plan"):
                continue
            key = mode, row["id"], row["layout"], row["trial"]
            interval = (TEMPOS[(row["trial"] - 500) % 5]
                        if mode in DETERMINISTIC or mode == "color" else 6)
            if mode == "slow5":
                interval = 30
            if key in rows or row["interval"] != interval or row["outcome"] not in OUTCOMES:
                raise ValueError(f"Дубль, неверный темп или исход {key}")
            if (row["outcome"] == "clear") != (row["left"] == 0):
                raise ValueError(f"Неверный остаток {key}")
            if not 0 <= row["preferred"] <= row["parked"] <= row["launches"] or not 0 <= row["peak"] <= 5:
                raise ValueError(f"Неверные счётчики {key}")
            rows[key] = row
        if not finished:
            raise ValueError(f"Нет отметки PASS в {path}")
    expected = {(mode, i, layout, 500 + t) for mode in modes
                for i in range(5) for layout in range(1, 5)
                for t in range(5 if mode in DETERMINISTIC else 20)}
    if rows.keys() != expected:
        raise ValueError(f"Несовпадение выборки {list(expected ^ rows.keys())[:5]}")
    for (mode, i, layout, trial), row in rows.items():
        if mode != "search":
            continue
        first = rows["plan", i, layout, trial]
        if first["outcome"] == "clear" and (row["attempts"] != 1 or row["outcome"] != "clear"):
            raise ValueError("Поиск не повторил победный путь")
        if not 1 <= row["attempts"] <= 7 or row["total_frames"] < first["frames"]:
            raise ValueError("Ошибка учёта повторов поиска")
    return list(rows.values())


def summarize(batch):
    counts = Counter(r["outcome"] for r in batch)
    wins = [r for r in batch if r["outcome"] == "clear"]
    stalls = sum(r["outcome"] in ("timeout", "limit") and r["tail"] >= 1800 for r in batch)
    total = sum(r.get("attempts", 1) for r in batch)
    seconds = mean(r.get("total_frames", r["frames"]) for r in batch) / 60
    launches = mean(r.get("total_launches", r["launches"]) for r in batch)
    win_time = round(mean(r["frames"] for r in wins) / 60, 2) if wins else ""
    return [len(batch), *(counts[o] for o in OUTCOMES), stalls, total,
            round(seconds, 2), round(launches, 2), win_time]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    rows = load(args.logs)
    args.out.mkdir(exist_ok=True, parents=True)
    fields = sorted(set().union(*(row.keys() for row in rows)))
    with (args.out / "strategy-runs.csv").open("w", newline="", encoding="utf-8-sig") as file:
        writer = csv.DictWriter(file, fieldnames=["map", "seed"] + fields)
        writer.writeheader()
        for row in rows:
            seed = 310019 + row["id"] * 100 + row["layout"] - 1 + row["trial"] * 100000
            writer.writerow(dict(row, map=MAPS[row["id"]], seed=seed if row["mode"] not in DETERMINISTIC else ""))
    with (args.out / "strategy-summary.csv").open("w", newline="", encoding="utf-8-sig") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["map", "layout", "mode", "runs", *OUTCOMES, "stalled_30s",
                         "attempts", "mean_seconds", "mean_launches", "mean_clear_seconds"])
        for i in [None, *range(5)]:
            for layout in ([None] if i is None else [None, 1, 2, 3, 4]):
                section = [r for r in rows if (i is None or r["id"] == i)
                           and (layout is None or r["layout"] == layout)]
                for mode in MODES:
                    stats = summarize([r for r in section if r["mode"] == mode])
                    writer.writerow([MAPS[i] if i is not None else "Все", layout or "Все", mode, *stats])
                    if i is None:
                        print(mode, *stats)
    print(f"PASS {len(rows)} результатов по 20 раскладкам")


if __name__ == "__main__":
    main()
