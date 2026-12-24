"""Этап 13.4.1. Проверка рисунка на копиях с фиксированными очередями."""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from itertools import combinations
from pathlib import Path
import json

from campaign_batch import (BANDS, analyse, engine_version, fingerprint, inventory,
                            metrics, sample, write_json)
from mosaic_shape import cells, front, shape


def exposure(rows):
    board = cells(rows)
    visible = Counter(board[p] for p in front(board))
    stock = Counter(board.values())
    return {c: (visible[c], stock[c]) for c in sorted(stock)}


def variants(rows, limit=3, reverse=False, cap=None):
    """Сместить границу двух цветов, сохранив силуэт, палитру и запас зарядов."""
    board = cells(rows)
    edge = front(board)
    colors = exposure(rows)
    pairs = []
    for a, b in combinations(colors, 2):
        for outer, inner in ((a, b), (b, a)):
            def border(c, other, outside):
                return [p for p, color in board.items()
                        if color == c and (p in edge) == outside and
                        any(board.get((p[0]+x, p[1]+y)) == other
                            for x, y in ((1,0),(-1,0),(0,1),(0,-1)))]
            left = border(outer, inner, True)
            right = border(inner, outer, False)
            if reverse:
                left.reverse()
                right.reverse()
            size = min(len(left), len(right), len(board)//40)
            if cap is not None:
                size = min(size, cap)
            if size < 1 or (cap is None and size < 2):
                continue
            # Меняем участки на разных концах границы, без новой рамки.
            nxt = board.copy()
            for p, q in zip(left[:size], right[::-1][:size]):
                nxt[p], nxt[q] = nxt[q], nxt[p]
            new = ["".join(nxt.get((x,y), ".") for x in range(len(row)))
                   for y, row in enumerate(rows)]
            guard = shape(rows, new)
            if guard["valid"] and all(max(v.values()) < .9*sum(v.values())
                                      for v in guard["layers"] if v):
                pairs.append((size, outer, inner, new))
    return sorted(pairs, reverse=True)[:limit]


def experiment(engine, cache, card):
    # Пробы не заменяют полных замеров сложности и не записывают карты в игру.
    def trial(rows):
        run = sample(engine, cache, dict(card, map=rows), "quick", list(range(4)))
        if not run or not all(item[2] for item in run["checked"]):
            return None
        return metrics(run["run"])
    original = trial(card["map"])
    if original is None:
        raise ValueError(f'Нет исходного замера №{card["level"]}')
    probes = []
    # Если граница пересекает накладку, пробуем другой конец и меньший участок.
    alternatives = [variants(card["map"], limit=500, reverse=reverse, cap=cap)
                    for cap in (None, 2, 1) for reverse in (False, True)]
    for size, outer, inner, rows in alternatives[0][:3]:
        stats = trial(rows)
        seen = {tuple(rows)}
        for group in alternatives[1:]:
            if stats is not None:
                break
            for count, a, b, other in group:
                if (a, b) == (outer, inner) and tuple(other) not in seen:
                    size, rows = count, other
                    seen.add(tuple(rows))
                    stats = trial(rows)
                    break
        probes.append(dict(changed=2*size, outer=outer, inner=inner,
                           rows=rows, stats=stats))
    return dict(level=card["level"], map=card["map"], layouts=card["layouts"],
                exposure=exposure(card["map"]),
                original=original, probes=probes)


def assessment(card, main, control, experiment):
    """Отделяем разброс результатов очередей от эффекта пробной правки рисунка."""
    if card["level"] != experiment["level"] or card["map"] != experiment["map"]:
        raise ValueError("Разные карты в пробе и отчёте")
    if card["layouts"] != experiment["layouts"]:
        raise ValueError("Разные очереди в пробе и отчёте")
    low, high = BANDS[card["goal"]["tier"]]
    result = {"band": [low, high]}
    for strategy in ("spam", "adaptive"):
        values = [slot[strategy] for slot in control["slots"]]
        result[strategy] = [min(values), max(values)]
    result["above_all"] = all(slot["spam"] > high for series in (main, control)
                              for slot in series["slots"])
    original = experiment["original"]
    valid = []
    for trial in experiment["probes"]:
        stats = trial["stats"]
        if not stats or stats["lost"] or original["lost"]:
            continue
        if any(original[k] != stats[k] for k in ("planned", "spam_runs", "adaptive_runs")):
            raise ValueError("Разные размеры выборок")
        valid.append({k: original[k+"_wins"] - stats[k+"_wins"]
                      for k in ("spam", "adaptive")})
    result["deltas"] = valid
    # Это повод для полного теста рисунка, а не основание применять его.
    result["probe_signal"] = any(min(x.values()) >= 0 and sum(x.values()) > 0
                                 for x in valid)
    return result


def confirm(engine, cache, card, probe):
    """Проверяем выбранный рисунок на полных сериях без замены очередей."""
    candidate = dict(card, map=probe["rows"])
    result = {}
    for mode in ("main", "final"):
        run = sample(engine, cache, candidate, mode, list(range(4)))
        if not run:
            raise ValueError(f'Пробная карта №{card["level"]} отклонена')
        result[mode] = analyse(candidate, run)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--snapshot", type=Path,
                        help="Проверить исходные карты из снимка этапа")
    parser.add_argument("--confirm", type=int, nargs="*", default=[],
                        help="Для указанных номеров проверить лучший вариант двумя полными сериями")
    args = parser.parse_args()
    folder = args.folder.resolve()
    cache = folder/"cache"/fingerprint(engine_version(args.godot))
    cards, _ = inventory(args.godot, cache)
    selected = cards[30:40]
    if args.snapshot:
        records = json.loads(args.snapshot.read_text())
        selected = [r["source"] for r in records]
        if [c["level"] for c in selected] != list(range(31, 41)):
            raise ValueError("Нужны уровни 31–40")
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda c: experiment(args.godot, cache, c), selected))
    if args.snapshot:
        for record, test in zip(records, results):
            test["assessment"] = assessment(record["source"], record["before"],
                                            record["control_before"], test)
    for card, test in zip(selected, results):
        if card["level"] not in args.confirm:
            continue
        base = test["original"]
        eligible = [p for p in test["probes"] if p["stats"] and not p["stats"]["lost"]
                    and not base["lost"]
                    and p["stats"]["spam"] <= base["spam"]
                    and p["stats"]["adaptive"] <= base["adaptive"]
                    and (p["stats"]["spam"] < base["spam"]
                         or p["stats"]["adaptive"] < base["adaptive"])]
        if eligible:
            best = min(eligible, key=lambda p: p["stats"]["spam"] + p["stats"]["adaptive"])
            best["confirmation"] = confirm(args.godot, cache, card, best)
    write_json(folder/"probes.json", results)


if __name__ == "__main__":
    main()
