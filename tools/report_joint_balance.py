"""Сравнение рисунков и очередей на пяти испытаниях №120."""

import argparse
import csv
import json
from pathlib import Path

from report_strategies import MAPS, OUTCOMES, load, summarize

MODES = ("reserve5", "plan", "recover")


def read(paths):
    rows = load(paths, MODES)
    for row in rows:
        if row["mode"] == "recover":
            move = row["mistake"]
            if move and not (0 <= move["occupied"] < 5 and 0 <= move["at"] < row["launches"]):
                raise ValueError(f"Нет проверяемой ошибки до заполнения запаса {row}")
    return {(r["id"], r["layout"], r["mode"], r["trial"]): r for r in rows}


def selections(paths):
    result = {}
    for path in paths:
        lines = path.read_text(encoding="utf-8").splitlines()
        index = int(next(line for line in lines if line.startswith("PASS ")).split()[1])
        pick, = [json.loads(line[6:]) for line in lines if line.startswith("joint ")]
        if index in result or (pick["changed"] and
                              (len(pick["steps"]) != 4 or round(pick["cost"], 6) > round(pick["initial"], 6))):
            raise ValueError(f"Неверный результат подбора {path}")
        for slot, step in enumerate(pick["steps"]):
            if not any(record.get("changed") == pick["changed"] and record["slot"] == slot
                       and record["step"] == step and not record["score"]["failed"]
                       and record["score"]["count"] == 5 for record in pick["log"]):
                raise ValueError(f"Нет проверки выбранной очереди {index}, {slot}")
        result[index] = pick
    if set(result) != set(range(5)):
        raise ValueError("Нужны решения по всем пяти рисункам")
    return result


def compare(before, after, picks, out):
    skipped = {key for key, row in before.items() if row["mode"] == "recover"
               and not (row["mistake"] and after[key]["mistake"])}
    out.mkdir(exist_ok=True, parents=True)
    with (out / "joint-runs.csv").open("w", newline="", encoding="utf-8-sig") as file:
        fields = sorted(set().union(*(row.keys() for row in [*before.values(), *after.values()])) - {"mistake"})
        writer = csv.DictWriter(file, fieldnames=["map", "series", "paired", *fields, "at", "occupied", "column", "color"])
        writer.writeheader()
        for key in sorted(before):
            i = key[0]
            if not picks[i]["changed"] and before[key] != after[key]:
                raise ValueError(f"Расхождение на исходной карте {key}")
            for name, rows in (("before", before), ("after", after)):
                row = dict(rows[key], map=MAPS[i], series=name, paired=int(key not in skipped))
                row.update(row.pop("mistake", {}))
                writer.writerow(row)
    with (out / "joint-120.csv").open("w", newline="", encoding="utf-8-sig") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["map", "layout", "mode", "series", "changed_cells", "step", "runs", *OUTCOMES,
                         "stalled_30s", "attempts", "mean_seconds", "mean_launches",
                         "mean_clear_seconds", "no_target_30s", "front_available_30s"])
        for i in [None, *range(5)]:
            for layout in ([None] if i is None else [None, 1, 2, 3, 4]):
                for mode in MODES:
                    for name, rows in (("before", before), ("after", after)):
                        batch = [r for (card, variant, strategy, trial), r in rows.items()
                                 if (i is None or card == i) and strategy == mode
                                 and (layout is None or layout == variant)
                                 and (card, variant, strategy, trial) not in skipped]
                        stuck = [r for r in batch if r["tail"] >= 1800 and not r.get("active_useful", True)]
                        stats = ([*summarize(batch), len(stuck), sum(r["front_useful"] for r in stuck)]
                                 if batch else [0] + [""] * 11)
                        card = "Все" if i is None else MAPS[i]
                        edits = picks[i]["changed"] if name == "after" and i is not None else ""
                        step = picks[i]["steps"][layout-1] if edits and layout else ""
                        writer.writerow([card, layout or "Все", mode, name, edits, step, *stats])
                        if i is None:
                            print(mode, name, *stats)
    print("PASS", 600 - len(skipped), "сопоставимых пар, новых рисунков", sum(bool(p["changed"]) for p in picks.values()))


def rescue(paths, out):
    rows = {}
    for path in paths:
        lines = path.read_text(encoding="utf-8").splitlines()
        if not any(line.startswith("PASS ") for line in lines):
            raise ValueError(f"Нет отметки PASS в {path}")
        for line in lines:
            if not line.startswith("rescue "):
                continue
            row = json.loads(line[7:])
            key = row["id"], row["layout"], row["trial"], row["series"]
            if key in rows or row["interval"] != 6 or row["outcome"] not in OUTCOMES:
                raise ValueError(f"Неверные данные смены стратегии {key}")
            rows[key] = row
    expected = {(i, slot, trial, tag) for i in range(5) for slot in range(1, 5)
                for trial in range(500, 505) for tag in ("before", "after")}
    if rows.keys() != expected:
        raise ValueError("Ожидались 100 пар попыток смены стратегии")
    pairs = {(i, slot, trial) for i, slot, trial, _ in rows
             if all(rows[i, slot, trial, tag]["switch"].get("occupied") == 4
                    for tag in ("before", "after"))}
    with (out / "joint-rescue.csv").open("w", newline="", encoding="utf-8-sig") as file:
        fields = ["id", "layout", "trial", "series", "outcome", "frames", "left", "launches"]
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["map", *fields, "paired", "occupied", "riding", "at", "blocks_at_switch"])
        for key, row in sorted(rows.items()):
            switch = row["switch"]
            writer.writerow([MAPS[key[0]], *(row[f] for f in fields), int(key[:3] in pairs),
                             *(switch.get(k, "") for k in ("occupied", "riding", "at", "left"))])
    for tag in ("before", "after"):
        batch = [rows[(*key, tag)] for key in pairs]
        print("rescue", tag, summarize(batch) if batch else [0])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", nargs="+", type=Path, required=True)
    parser.add_argument("--after", nargs="+", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--rescue", nargs="+", type=Path)
    args = parser.parse_args()
    compare(read(args.before), read(args.after), selections(args.after), args.out)
    if args.rescue:
        rescue(args.rescue, args.out)
