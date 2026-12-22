"""Сводка этапа 11. Каждая пара измерений сверяется до агрегирования."""
import argparse
import csv
import json
from statistics import mean
from pathlib import Path

from select_pilot import BANDS, POINTS


def read(path, n, tier):
    lines = path.read_text().splitlines()
    if not lines or lines[-1] != f"PASS {n} {tier}" or any("SCRIPT ERROR" in line for line in lines):
        raise ValueError(f"Неполный прогон {path}")
    tags = {key: [] for key in ["card", "run", "extra", "index", "mistake"]}
    for line in lines:
        tag, _, raw = line.partition(" ")
        if tag in tags:
            tags[tag].append(json.loads(raw))
    return tags


def runs(log, check, slot):
    data = log["extra" if check else "run"]
    tempo = [21, 26, 29, 34, 39] if check else [20, 23, 25, 31, 40]
    seed = 7600 if check else 500
    expected = [("plan", seed + i, t) for i, t in enumerate(tempo)]
    expected += [("reserve5", seed + i, 6) for i in range(5 if check else 20)]
    chosen = [r for r in data if r["layout"] == slot]
    assert sorted((r["mode"], r["trial"], r["interval"]) for r in chosen) == expected
    return chosen


def difficulty(raw):
    return min(100, max(0, 30 + 40 * (raw - 16.1665013130758) / (29.7359713440213 - 16.1665013130758)))


def measure(main, extra, slot):
    assert main["card"] == extra["card"]
    card, = main["card"]
    g = card["goal"]
    slot_ids = [slot] if slot else range(1, 5)
    control = [r for k in slot_ids for r in runs(main, False, k)]
    hold = [r for k in slot_ids for r in runs(extra, True, k)]
    mistakes = [r for r in extra["mistake"] if r["layout"] in slot_ids]
    assert len({(a["layout"], a["phase"]) for a in mistakes}) == len(mistakes)
    ix = [r for r in main["index"] if r[0] in slot_ids]
    assert len(set(tuple(a[:3]) for a in ix)) == len(ix) == 16 * len(slot_ids)
    index = 100 * (1 - sum((2 if a[1] == "beginner" else 1) * a[3] for a in ix) / (24 * len(slot_ids)))
    spam = [r for r in control if r["mode"] == "reserve5"]
    plan = [r for r in control if r["mode"] == "plan"]
    wins = [r for r in plan if r["outcome"] == "clear"]
    d = None
    if len(wins) == len(plan):
        raw = mean(r["raw"] for r in wins)
        d = difficulty(raw)
    reserve = [100 * r["seconds_left"] / card["seconds"] for r in wins if card["seconds"]]
    rates = [sum(r["layout"] == k and r["outcome"] == "clear" for r in spam) * 5 for k in slot_ids]
    low, high = BANDS[g["tier"]]
    result = dict(spam=sum(r["outcome"] == "clear" for r in spam),
                  spam_in_band=int(low <= mean(rates) <= high), spread=max(rates) - min(rates),
                  limit=sum(r["outcome"] == "limit" for r in spam),
                  no_target=sum(r["outcome"] == "limit" and not r["active_useful"] and
                                not r["front_useful"] for r in spam),
                  timeout=sum(r["outcome"] == "timeout" for r in spam),
                  overflow=sum(r["outcome"] == "overflow" for r in spam),
                  plan=len(wins), plan_overflow=sum(r["outcome"] == "overflow" for r in plan),
                  plan_timeout=sum(r["outcome"] == "timeout" for r in plan),
                  plan_limit=sum(r["outcome"] == "limit" for r in plan),
                  d=round(d, 2) if d is not None else None,
                  within=int(g["d_min"] <= d <= g["d_max"]) if d is not None else None,
                  index=round(index, 2), seconds=card["seconds"],
                  reserve=round(mean(reserve), 2) if reserve else None,
                  min_reserve=round(min(reserve), 2) if reserve else None,
                  extra_spam=sum(r["outcome"] == "clear" and r["mode"] == "reserve5" for r in hold),
                  extra_plan=sum(r["outcome"] == "clear" and r["mode"] == "plan" for r in hold),
                  mistakes=len(mistakes), recovered=sum(r["outcome"] == "clear" for r in mistakes))
    assert sum(result[k] for k in ("spam", "limit", "timeout", "overflow")) == len(spam)
    assert sum(result[k] for k in ("plan", "plan_overflow", "plan_timeout", "plan_limit")) == len(plan)
    return result


def compare(folder, n, tier):
    def log(tag):
        return read(folder / f"{tag}-{n}-{tier}.txt", n, tier)

    old, before = log("p10"), log("s11-before")
    current, after = log("s11-kept"), log("s11-after")
    yield from compare_logs(n, tier, old, before, current, after)


def compare_logs(n, tier, old, before, current, after):
    a, = old["card"]
    b, = current["card"]
    assert a["goal"] == b["goal"] and a["name"] == b["name"]
    assert old["index"] and {tuple(x[:3]) for x in old["index"]} == {tuple(x[:3]) for x in current["index"]}
    g = a["goal"]
    assert g["level"] == n and g["tier"] == "EMHVT"[tier]
    low, high = BANDS[g["tier"]]
    for slot in range(5):
        row = dict(level=n, tier=g["tier"], name=a["name"], layout=slot, map_changed=int(a["map"] != b["map"]),
                   spam_low=low, spam_high=high, plan_target=round(g["planner_win"] * 100, 2),
                   d_target=g["d_target"], index_target=round(g["index"], 2), reserve_target=round(g["reserve"] * 100, 2))
        for tag, values in [("before", measure(old, before, slot)), ("after", measure(current, after, slot))]:
            row.update({tag + "_" + k: v for k, v in values.items()})
        yield row


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    rows = [r for n in POINTS for tier in range(5) for r in compare(args.folder, n, tier)]
    with args.output.open("w", encoding="utf-8-sig", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=rows[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
