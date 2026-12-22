"""Проверка одинаковых стартов, отдельных очередей и веток с одной ошибкой."""

import argparse
import csv
import json
from collections import Counter
from pathlib import Path

from report_strategies import MAPS, OUTCOMES, TEMPOS


# В 20 контрольных стартах на очередь это интервалы из Reserve.BANDS.
WIN_RANGES = ((6, 8), (3, 5), (1, 2), (0, 1), (2, 4))


def review(rows, card):
    """Диагностика конкретной очереди. Контрольные старты не участвуют в поиске."""
    flags = []
    wins = sum(r["outcome"] == "clear" for r in rows if r["mode"] == "reserve5")
    low, high = WIN_RANGES[card]
    if wins > high:
        flags.append("high_spam")
    if wins < low:
        flags.append("low_spam")
    plans = [r for r in rows if r["mode"] == "plan"]
    if any(r["outcome"] != "clear" for r in plans):
        flags.append("plan_loss")
    if not any(all(r["windows"]) for r in plans):
        flags.append("missing_phase")
    errors = [r for r in rows if r["mode"] == "mistake"]
    if any(r["outcome"] != "clear" for r in errors):
        flags.append("failed_recovery")
    if not any(r["parked_wrong"] for r in errors):
        flags.append("no_pressure")
    return "|".join(flags) or "ok"


def read(paths, tuned):
    runs, picks = {}, {}
    for path in paths:
        lines = path.read_text(encoding="utf-8").splitlines()
        done = [line for line in lines if line.startswith("PASS ")]
        if len(done) != 1 or any(line.startswith(("SCRIPT ERROR", "ERROR:"))
                                 and "ret != noErr" not in line for line in lines):
            raise ValueError(f"Ошибка запуска {path}")
        card = int(done[0].split()[1])
        for line in lines:
            if line.startswith("pick "):
                pick = json.loads(line[5:])
                key = card, pick["slot"]
                score = pick["score"]
                if key in picks or (pick["step"] >= 0 and
                                    (score["failed"] or score["losses"] or score["trials"] != 8)):
                    raise ValueError(f"Непроверенный выбор {key}")
                if pick["step"] >= 0:
                    if pick["verified"] != [[n, "clear"] for n in (22, 24, 26, 28, 32, 34, 36, 38)]:
                        raise ValueError(f"Нет независимой проверки темпов {key}")
                picks[key] = pick
            if not line.startswith("run "):
                continue
            row = json.loads(line[4:])
            trial = row["trial"] - 500
            phase = row.get("phase", -1)
            key = card, row["layout"], row["mode"], trial, phase
            interval = 6 if row["mode"] == "reserve5" else TEMPOS[trial]
            if key in runs or row["id"] != card or row["interval"] != interval:
                raise ValueError(f"Неверный старт {key}")
            if row["outcome"] not in OUTCOMES or (row["outcome"] == "clear") != (row["left"] == 0):
                raise ValueError(f"Неверный исход {key}")
            if row["mode"] == "plan":
                phases = [i for i, count in enumerate(row["windows"]) if count]
                if len(row["windows"]) != 3 or phases != [e["phase"] for e in row["choices"]]:
                    raise ValueError(f"Неверные фазы {key}")
            runs[key] = row
    slots = {(i, layout) for i in range(5) for layout in range(1, 5)}
    if picks.keys() != (slots if tuned else set()):
        raise ValueError("Неверное число решений по очередям")
    keys = {(i, layout, mode, trial, -1) for i, layout in slots
            for mode in ("reserve5", "plan") for trial in range(20 if mode == "reserve5" else 5)}
    for i, layout in slots:
        for event in runs[i, layout, "plan", 2, -1]["choices"]:
            keys.add((i, layout, "mistake", 2, event["phase"]))
    if keys != runs.keys():
        raise ValueError(f"Расхождение выборок {list(keys ^ runs.keys())[:5]}")
    return runs, picks


def summarize(rows):
    spam = [r for r in rows if r["mode"] == "reserve5"]
    counts = Counter(r["outcome"] for r in spam)
    plans = [r for r in rows if r["mode"] == "plan"]
    errors = [r for r in rows if r["mode"] == "mistake"]
    stalled = [r for r in spam if not r.get("active_useful", True) and r["tail"] >= 1800]
    return [len(spam), *(counts[o] for o in OUTCOMES), len(stalled), sum(r["front_useful"] for r in stalled),
            len(plans), sum(r["outcome"] == "clear" for r in plans),
            *(sum(r["windows"][i] > 0 for r in plans) for i in range(3)),
            sum(all(r["windows"]) for r in plans), len(errors), sum(r["parked_wrong"] for r in errors),
            sum(r["outcome"] == "clear" for r in errors)]


def compare(before, after, picks, out):
    out.mkdir(exist_ok=True, parents=True)
    for key in before.keys() | after.keys():
        if picks[key[:2]]["step"] == -1 and before.get(key) != after.get(key):
            raise ValueError(f"Изменилась сохранённая очередь {key}")
    with (out / "phase-runs.csv").open("w", newline="", encoding="utf-8-sig") as file:
        fields = sorted(set().union(*(row.keys() for row in [*before.values(), *after.values()])))
        writer = csv.DictWriter(file, fieldnames=["map", "series", "paired", *fields])
        writer.writeheader()
        for key in sorted(before.keys() | after.keys()):
            for name, rows in (("before", before), ("after", after)):
                if key in rows:
                    row = dict(rows[key], map=MAPS[key[0]], series=name, paired=int(key in before and key in after))
                    for field in ("windows", "choices"):
                        if field in row:
                            row[field] = json.dumps(row[field], ensure_ascii=False)
                    writer.writerow(row)
    with (out / "phases-120.csv").open("w", newline="", encoding="utf-8-sig") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["map", "layout", "series", "step", "spam", *OUTCOMES, "stalled_30s",
                         "front_available", "plans", "plan_clear", "early", "middle", "late",
                         "all_three", "mistakes", "wrong_parked", "recovered", "review"])
        for i in [None, *range(5)]:
            for slot in ([None] if i is None else [None, 1, 2, 3, 4]):
                for name, rows in (("before", before), ("after", after)):
                    batch = [r for r in rows.values() if (i is None or r["id"] == i)
                             and (slot is None or r["layout"] == slot)]
                    step = picks[i, slot]["step"] if slot and name == "after" else ""
                    metrics = summarize(batch)
                    verdict = ""
                    if slot:
                        verdict = review(batch, i)
                    elif i is not None:
                        verdict = "ok" if all(review([r for r in batch if r["layout"] == k], i) == "ok"
                                              for k in range(1, 5)) else "review"
                    writer.writerow([MAPS[i] if i is not None else "Все", slot or "Все", name, step,
                                     *metrics, verdict])
                    if i is None:
                        print(name, *metrics)
    print("PASS 500 пар, веток с ошибкой", len(before)+len(after)-1000,
          "заменено очередей", sum(p["step"] >= 0 for p in picks.values()))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", nargs="+", type=Path, required=True)
    parser.add_argument("--after", nargs="+", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    old, _ = read(args.before, False)
    new, selected = read(args.after, True)
    compare(old, new, selected, args.out)
