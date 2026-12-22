"""Приёмка на основной серии. Дополнительные старты для решения не используются."""
import argparse
from itertools import product
from pathlib import Path
from statistics import mean

from report_calibration import read, runs
from select_pilot import BANDS, POINTS, candidates, compact, render, select


def backups(folder, n, tier):
    card, _, options = candidates(folder, n, tier)
    group, _ = select(folder, n, tier)
    existing = read(folder / f"p10-{n}-{tier}.txt", n, tier)
    # Адресуем два наиболее рискованных слота исходной версии. Варианты
    # той же глубины можно перенести между слотами только с повторным замером.
    def risk(slot):
        sample = runs(existing, False, slot + 1)
        return (sum(x["mode"] == "plan" and x["outcome"] != "clear" for x in sample),
                sum(x["mode"] == "reserve5" and x["outcome"] == "clear" for x in sample))
    used = [entry["columns"] for entry in card["layouts"] + group["layouts"]]
    result = {}
    for slot in sorted(range(4), key=risk, reverse=True):
        if len(result) == 2:
            break
        pool = []
        for x in options:
            if x["design"] or x["entry"]["depth"] != card["layouts"][slot]["depth"]:
                continue
            if x["check"]["fast"] != "clear" or x["entry"]["columns"] in used:
                continue
            if card["seconds"] and x["slow"]["frames"] > card["seconds"] * 60:
                continue
            score = 9 * sum(r[0] == "clear" for r in x["probes"]) + x["buried"]
            score += 15 * sum(r[2] for r in x["probes"]) + 4 * (x["check"]["recovered"] is False)
            score += abs((x["d"] + x["slow"]["d"]) / 2 - card["goal"]["d_target"]) * .45
            pool.append((score, x))
        if pool:
            best = min(pool, key=lambda pair: pair[0])[1]["entry"]
            used.append(best["columns"])
            result[slot] = best
    # У единственной очереди с 0/5 на этапе 10 отдельно проверена лестница
    # через два слоя. Фиксируем номер первого прошедшего кандидата для повтора.
    if (n, tier) == (30, 3):
        result[3] = {"candidate": 123}
    return result


def group_score(card, groups):
    goal = card["goal"]
    low, high = BANDS[goal["tier"]]
    rates = []
    planned = []
    missing = 0
    blocked = 0
    times = []
    for group in groups:
        spam = [r for r in group if r["mode"] == "reserve5"]
        blocked += sum(r["outcome"] == "limit" and not r["active_useful"] and
                       not r["front_useful"] for r in spam)
        rates.append(5 * sum(r["outcome"] == "clear" for r in spam))
        wins = [r for r in group if r["mode"] == "plan" and r["outcome"] == "clear"]
        planned.append(len(wins))
        if card["seconds"]:
            times.extend(r["seconds_left"] / card["seconds"] for r in wins)
        if len(wins) != 5:
            missing += 1
    d = None
    if not missing:
        raw = mean(r["raw"] for g in groups for r in g if r["mode"] == "plan")
        d = min(100, max(0, 30 + 40 * (raw - 16.1665013130758) / (29.7359713440213 - 16.1665013130758)))
    # Штраф за неполный замер не заменяет D. Заблокированные партии
    # нельзя засчитать как преимущество новой очереди.
    gap = max(0, low - mean(rates), mean(rates) - high)
    cost = gap + .25 * (max(rates) - min(rates)) + 2 * blocked
    cost += abs(d - goal["d_target"]) if d is not None else 15 + 3 * missing
    cost += 2 * (20 - sum(planned))
    if times:
        cost += 60 * abs(mean(times) - goal["reserve"])
    return dict(cost=cost, no_target=blocked, plan=sum(planned), worst=min(planned), gap=gap,
                in_band=d is not None and goal["d_min"] <= d <= goal["d_max"])


def accept(old, candidate, backup):
    a, = old["card"]
    b, = candidate["card"]
    c, = backup["card"]
    assert a["name"] == b["name"] == c["name"] and a["goal"] == b["goal"] == c["goal"]
    assert (a["map"], a["seconds"]) == (c["map"], c["seconds"])
    logs = (old, candidate, backup)
    # Один и тот же слот сохраняет RNG. Смена картинки или секунд требует
    # проверки комплекта целиком, поэтому в таком случае смешивать нельзя.
    mix = a["map"] == b["map"] and a["seconds"] == b["seconds"]
    slots = {r["layout"] for r in backup["run"]}
    choices = list(product(*[[0] + ([1] if mix else []) + ([2] if k in slots else []) for k in range(1, 5)]))
    if not mix:
        choices.append((1,) * 4)
    baseline = group_score(a, [runs(old, False, i) for i in range(1, 5)])
    best = None
    for mask in choices:
        card = (a, b, c)[mask[0]].copy()
        card["layouts"] = [(a, b, c)[m]["layouts"][i] for i, m in enumerate(mask)]
        signatures = {tuple("".join(p["color"] for p in col) for col in layout["columns"])
                      for layout in card["layouts"]}
        if len(signatures) != 4:
            continue
        score = group_score(card, [runs(logs[m], False, i + 1) for i, m in enumerate(mask)])
        if score["no_target"] > baseline["no_target"] or score["plan"] < baseline["plan"]:
            continue
        if score["worst"] < baseline["worst"] or score["gap"] > baseline["gap"]:
            continue
        if baseline["in_band"] and not score["in_band"]:
            continue
        key = (score["cost"], sum(mask))
        if best is None or key < best[0]:
            best = (key, card, mask)
    if not best:
        raise ValueError(a["name"])
    return best[1], best[2]


def accepted(folder, n, i):
    old = read(folder / f"p10-{n}-{i}.txt", n, i)
    new = read(folder / f"s11-test-{n}-{i}.txt", n, i)
    backup = read(folder / f"s11-back-{n}-{i}.txt", n, i)
    card, mask = accept(old, new, backup)
    log = dict(card=[card], run=[], index=[])
    for slot, m in enumerate(mask, 1):
        chosen = (old, new, backup)[m]
        log["run"].extend(runs(chosen, False, slot))
        log["index"].extend(x for x in chosen["index"] if x[0] == slot)
    return log, mask


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--backups", action="store_true", help="Подготовить запасные варианты перед приёмкой")
    args = parser.parse_args()
    if args.backups:
        for n in POINTS:
            for i in range(5):
                entries = backups(args.folder, n, i)
                (args.output / f"back-{n}-{i}.json").write_text(compact(entries))
        raise SystemExit
    cards = {n: [] for n in POINTS}
    for n in POINTS:
        for i in range(5):
            log, mask = accepted(args.folder, n, i)
            card, = log["card"]
            lines = [f"{tag} {compact(v)}" for tag in log for v in log[tag]]
            lines.append(f"PASS {n} {i}")
            (args.folder / f"s11-kept-{n}-{i}.txt").write_text("\n".join(lines) + "\n")
            cards[n].append(card)
            print(n, card["name"], compact(mask))
    args.output.write_text(render(cards))
