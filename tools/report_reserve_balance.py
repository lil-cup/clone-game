"""Парное сравнение двух журналов проверки пяти ячеек на №120."""

import argparse
import csv
import json
from pathlib import Path

from report_strategies import MAPS, OUTCOMES, load, summarize

MODES = ("reserve5", "plan")


def read(paths):
    rows = load(paths, MODES)
    return {(r["id"], r["layout"], r["mode"], r["trial"]): r for r in rows}


def selections(paths):
    picks = {}
    for path in paths:
        lines = path.read_text(encoding="utf-8").splitlines()
        index = int(next(line for line in lines if line.startswith("PASS ")).split()[1])
        for line in lines:
            if not line.startswith("pick "):
                continue
            _, slot, details = line.split(" ", 2)
            result = json.loads(details)["score"]
            if result["step"] >= 0 and (result["failed"] or result["count"] != 8):
                raise ValueError(f"Нет проверки победителя {index}, {slot}")
            key = index, int(slot) + 1
            if key in picks:
                raise ValueError(f"Дубль {key}")
            picks[key] = result["step"]
    if len(picks) != 20:
        raise ValueError("Нужны решения по всем 20 очередям")
    return picks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", nargs="+", type=Path, required=True)
    parser.add_argument("--after", nargs="+", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    before = read(args.before)
    after = read(args.after)
    picks = selections(args.after)
    args.out.mkdir(exist_ok=True, parents=True)
    with (args.out / "reserve-runs.csv").open("w", newline="", encoding="utf-8-sig") as file:
        fields = sorted(set().union(*(row.keys() for row in [*before.values(), *after.values()])))
        writer = csv.DictWriter(file, fieldnames=["map", "series", "step"] + fields)
        writer.writeheader()
        for key in sorted(before):
            i, layout = key[:2]
            if picks[i, layout] == -1 and before[key] != after[key]:
                raise ValueError(f"Изменилась контрольная очередь {key}")
            for name, rows in (("before", before), ("after", after)):
                step = -1 if name == "before" else picks[i, layout]
                writer.writerow(dict(rows[key], map=MAPS[i], series=name, step=step))
    with (args.out / "reserve-120.csv").open("w", newline="", encoding="utf-8-sig") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["map", "layout", "step", "mode", "series", "runs", *OUTCOMES,
                         "stalled_30s", "attempts", "mean_seconds", "mean_launches",
                         "mean_clear_seconds", "no_target_30s", "front_available_30s"])
        for i in [None, *range(5)]:
            for layout in ([None] if i is None else [None, 1, 2, 3, 4]):
                for mode in MODES:
                    for name, rows in (("before", before), ("after", after)):
                        batch = [r for (card, variant, strategy, _), r in rows.items()
                                 if (i is None or card == i) and strategy == mode
                                 and (layout is None or layout == variant)]
                        stuck = [r for r in batch if r["tail"] >= 1800 and not r.get("active_useful", True)]
                        stats = [*summarize(batch), len(stuck), sum(r["front_useful"] for r in stuck)]
                        card = "Все" if i is None else MAPS[i]
                        step = picks.get((i, layout), "") if name == "after" else ""
                        writer.writerow([card, layout or "Все", step, mode, name, *stats])
                        if i is None:
                            print(mode, name, *stats)
    print("PASS 500 пар, заменено очередей", sum(k >= 0 for k in picks.values()))


if __name__ == "__main__":
    main()
