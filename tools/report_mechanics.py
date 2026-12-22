"""Сверка контрольных серий этапов 7 и 8 по каждой очереди №120."""

import argparse
import csv
import json
from pathlib import Path
from statistics import mean

from report_phase_balance import MAPS, TEMPOS, read, summarize


def verified(paths):
    records = {}
    for path in paths:
        lines = path.read_text(encoding="utf-8").splitlines()
        done = [s for s in lines if s.startswith("PASS ")]
        if len(done) != 1 or any(s.startswith(("SCRIPT ERROR", "ERROR:"))
                                 and "ret != noErr" not in s for s in lines):
            raise ValueError(f"Ошибка запуска {path}")
        for line in lines:
            if not line.startswith("verified "):
                continue
            row = json.loads(line[9:])
            key = row["id"], row["layout"], row["interval"]
            if key in records or row["id"] != int(done[0].split()[1]):
                raise ValueError(f"Неверный повтор {key}")
            records[key] = row
    return records


def compare(trials, model, out):
    runs, _ = read(trials, False)
    checks = verified(model)
    if len(checks) != 100:
        raise ValueError("Нужно 100 контрольных замеров")
    previous = Path(__file__).resolve().parents[1] / "docs" / "phases-120.csv"
    with previous.open(encoding="utf-8-sig") as file:
        baseline = {(r[0], int(r[1])): list(map(int, r[4:-1])) for r in csv.reader(file)
                    if r[2] == "after" and r[1].isdigit()}
    rows = []
    for i, name in enumerate(MAPS):
        for slot in range(1, 5):
            batch = [r for r in runs.values() if r["id"] == i and r["layout"] == slot]
            metrics = summarize(batch)
            if baseline[name, slot] != metrics:
                raise ValueError(f"Расхождение с этапом 7 на {name} №{slot}")
            plans = []
            for j, interval in enumerate(TEMPOS):
                normal = runs[i, slot, "plan", j, -1]
                replay = checks[i, slot, interval]
                if any(normal[k] != replay[k] for k in ("outcome", "frames", "launches")):
                    raise ValueError(f"Расхождение модели на {name} №{slot}, интервал {interval}")
                if ("seconds_left" in replay) != (i == 4):
                    raise ValueError(f"Неверная проверка таймера на {name}")
                plans.append(replay)
            times = [r["seconds_left"] for r in plans if "seconds_left" in r]
            rows.append([name, slot, *metrics[:5], *metrics[7:9], *metrics[-3:],
                         sum(r["returns"] for r in plans), round(mean(r["raw"] for r in plans), 3),
                         round(min(times), 2) if times else "", round(mean(times), 2) if times else ""])
    with out.open("w", encoding="utf-8-sig", newline="") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["map", "layout", "spam", "clear", "overflow", "timeout", "limit",
                         "plans", "plan_clear", "mistakes", "wrong_parked", "recovered",
                         "plan_returns", "plan_raw_mean", "seconds_left_min", "seconds_left_mean"])
        writer.writerows(rows)
    print("PASS", len(rows), "очередей,", len(runs), "партий,", len(checks), "проверок модели")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--trials", type=Path, nargs="+", required=True)
    parser.add_argument("--model", type=Path, nargs="+", required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    compare(args.trials, args.model, args.out)
