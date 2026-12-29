"""Проверка очередей в игровой сцене без прогноза хода. Кампания не записывается."""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from itertools import product
from pathlib import Path

import campaign_batch as cb

INTERVALS = (6, 18, 36)  # в кадрах при 60 Гц
SEEDS = (11000, 61000)
REPEATS = 5
# Предварительный порог проверки. Не меняет D, I и цели смешанного спама.
MIN_WINS = 4
MODES = ("random", "reserve5", "sight", "first_edge")
OUTCOMES = ("clear", "overflow", "timeout", "limit")


def required(card):
    stage = card.get("stage", {})
    return (stage.get("seconds", 0) > 0 or stage.get("difficulty") in ("H", "V", "T")
            or card["goal"]["tier"] in ("H", "V", "T") or card.get("plan", {}).get("tier") == "T")


def series(engine, root, card, slot, seed):
    job = {k: card[k] for k in ("level", "map", "layouts", "signature")}
    job.update(slots=[slot], seed=seed, intervals=list(INTERVALS), repeats=REPEATS)
    data = cb.execute(engine, root, "no_plan", job)
    checks = data.get("checked", [])
    if ("rejected" in data or [r[0] for r in checks] != list(range(len(card["layouts"])))
            or not all(r[2] for r in checks)):
        raise ValueError(f"№{card['level']}: неверная раскладка или заряды")
    return data["run"]


def summarize(rows, slot, seed):
    expected = {(mode, pace, seed + i) for mode, pace in product(MODES, INTERVALS)
                for i in range(1 if mode == "first_edge" else REPEATS)}
    counts = Counter()
    for pos, mode, pace, trial, outcome, frames, launches in rows:
        key = mode, pace, trial
        if pos != slot or key not in expected or outcome not in OUTCOMES or frames <= 0 or launches < 0:
            raise ValueError(f"Некорректная или повторная партия {pos}, {key}")
        expected.remove(key)
        counts[mode, pace, outcome] += 1
    if expected:
        raise ValueError(f"Неполная серия в очереди {slot + 1}")
    return counts


def assess(card, results):
    # Не смешиваем разные очереди, режимы и скорости при проверке повторяемости.
    detail = []
    stable, unresolved = [], []
    for slot in range(len(card["layouts"])):
        batches = [summarize(results[slot, seed], slot, seed) for seed in SEEDS]
        for mode, pace in product(MODES, INTERVALS):
            counts = [{k: b[mode, pace, k] for k in OUTCOMES} for b in batches]
            key = [slot + 1, mode, pace]
            if mode == "first_edge":
                # Повтор детерминированного маршрута — проверка воспроизводимости.
                if counts[0] != counts[1]:
                    unresolved.append(key)
                counts = counts[:1]
            detail.append(dict(queue=slot + 1, mode=mode, interval=pace, batches=counts))
            if key in unresolved:
                continue
            threshold = 1 if mode == "first_edge" else MIN_WINS
            if all(c["clear"] >= threshold for c in counts):
                stable.append(key)
            elif all(c["clear"] + c["limit"] >= threshold for c in counts):
                unresolved.append(key)
    return dict(required=required(card), stable=stable, unresolved=unresolved, detail=detail)


def measure(engine, root, card):
    runs = {(slot, seed): series(engine, root, card, slot, seed)
            for slot in range(len(card["layouts"])) for seed in SEEDS}
    return assess(card, runs)


def reasons(report):
    if not report["required"]:
        return []
    flags = []
    if report["stable"]:
        flags.append("no-plan")
    if report["unresolved"]:
        flags.append("no-plan-unresolved")
    return flags


def main():
    from auto_balance import runtime_key
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    cli.add_argument("--engine", default="godot")
    cli.add_argument("--levels", nargs="+", type=int, required=True)
    cli.add_argument("--workers", type=int, default=4)
    args = cli.parse_args()
    folder = args.output.resolve()
    if folder == cb.ROOT or cb.ROOT in folder.parents:
        cli.error("Укажи папку вне проекта")
    root = folder / runtime_key(args.engine)
    cards, _ = cb.inventory(args.engine, root)
    if any(n < 1 or n > len(cards) for n in args.levels):
        cli.error("Нет такого уровня")

    def check(n):
        info = measure(args.engine, root, cards[n - 1])
        cb.write_json(folder / f"{n}-no-plan.json", dict(level=n, review=reasons(info), **info))
        print(n, reasons(info), flush=True)

    with ThreadPoolExecutor(args.workers) as pool:
        list(pool.map(check, dict.fromkeys(args.levels)))


if __name__ == "__main__":
    main()
