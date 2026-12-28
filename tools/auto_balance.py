"""13.9.5. Подбор очередей на копиях. Все результаты остаются вне проекта."""
import argparse
import hashlib
import fcntl
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import campaign_batch as cb
from campaign_report import report

MODES = ("main", "final")
MAC = "/Applications/Godot.app/Contents/MacOS/Godot"


def runtime_key(engine):
    # Содержимое конкретной карты входит в ключ отдельно, после инвентаризации.
    paths = [cb.ROOT / "project.godot"]
    for folder in ("scripts", "tools", "scenes"):
        paths.extend(p for p in (cb.ROOT / folder).rglob("*")
                     if p.suffix in (".gd", ".tscn", ".tres"))
    return cb.digest([cb.engine_version(engine), cb.ROUNDS,
                      [(str(p.relative_to(cb.ROOT)), hashlib.sha256(p.read_bytes()).hexdigest())
                       for p in sorted(paths)]])


def combine(card, mode, parts):
    rows = sorted((row for part in parts for row in part["run"]), key=lambda r: r[0])
    cb.validate_runs(rows, mode, list(range(len(card["layouts"]))), full=True)
    return dict(run=rows, checked=parts[0]["checked"])


def assess(card, runs):
    return [cb.analyse(card, run) for run in runs]


# Максимальная разница процентов побед между очередями, в процентных пунктах.
SPREAD_LIMITS = {"mixed": 20, "reserve5": 35, "adaptive": 35, "random": 35}


def spam_spread(record, mode):
    """Отдельно для каждой серии. Лимиты симуляции остаются в исходной статистике."""
    result = {}
    slots = record["slots"]
    if len(slots) < 2:
        return result
    for name, threshold in SPREAD_LIMITS.items():
        rates = [s[name] for s in slots]
        # Основная серия использует 20 попыток на очередь, контрольная — 50.
        limit = threshold + (10 if mode == "main" else 0)
        gap = max(rates) - min(rates)
        result[name] = dict(gap=gap, limit=limit, excess=max(0, gap-limit),
                            high=[i+1 for i, v in enumerate(rates) if v == max(rates)],
                            low=[i+1 for i, v in enumerate(rates) if v == min(rates)])
    return result


def spread_cost(records):
    return sum(x["excess"] for mode, r in zip(MODES, records)
               for x in spam_spread(r, mode).values())


def priority(goal, records, k):
    value = sum(cb.cost(goal, r["slots"][k]) for r in records)
    for mode, r in zip(MODES, records):
        for x in spam_spread(r, mode).values():
            if k+1 in x["high"]:
                value += x["excess"]
    return value


def score(goal, records):
    ranks = [cb.rank(goal, r) for r in records]
    return (sum(r["stats"]["lost"] for r in records),
            sum(len(r["reasons"]) for r in records),
            spread_cost(records), max(ranks), sum(r[-1] for r in ranks))


def acceptable(goal, original, current, trial):
    for base, prev, new in zip(original, current, trial):
        if new["stats"]["lost"] > prev["stats"]["lost"]:
            return False
        if not prev["reasons"] and new["reasons"]:
            return False
        if goal["tier"] == "V" and new["stats"]["adaptive"] > base["stats"]["adaptive"]:
            return False
    # Когда базовые критерии уже выполнены, не выравниваем очереди
    # увеличением среднего процента побед проблемного бота.
    if not any(r["reasons"] for r in current):
        for mode, prev, new in zip(MODES, current, trial):
            for name, item in spam_spread(prev, mode).items():
                if item["excess"] and new["stats"][name] > prev["stats"][name]:
                    return False
    return score(goal, trial) < score(goal, current)


def optimize(engine, cache, source, runs, attempts):
    original = records = assess(source, runs)
    best, goal = source, source["goal"]
    protected = source["level"] <= 3 or bool(source["plan"]["lesson"])
    tried = 0
    for attempt in range(0 if protected else attempts):
        if not any(r["reasons"] for r in records) and not spread_cost(records):
            break
        order = sorted(range(len(best["layouts"])), reverse=True,
                       key=lambda k: priority(goal, records, k))
        slot = order[attempt % len(order)]
        card = cb.rearrange(best, slot, attempt)
        if not card:
            continue
        tried += 1
        main = cb.candidate_run(engine, cache, card, [slot], runs[0])
        if not main:
            continue
        first = cb.analyse(card, main)
        if first["stats"]["lost"] > records[0]["stats"]["lost"]:
            continue
        final = cb.sample(engine, cache, card, "final", [slot])
        if not final:
            continue
        unchanged = dict(run=[r for r in runs[1]["run"] if r[0] != slot])
        control = combine(card, "final", [final, unchanged])
        trial = [first, cb.analyse(card, control)]
        if acceptable(goal, original, records, trial):
            best, runs, records = card, [main, control], trial
    reasons = list(dict.fromkeys(x for r in records for x in r["reasons"]))
    spreads = {m: spam_spread(r, m) for m, r in zip(MODES, records)}
    for m, values in spreads.items():
        for name, item in values.items():
            if item["excess"]:
                high = ",".join(map(str, item["high"]))
                reasons.append(f"разброс {name} ({m}) {item['gap']:g} > {item['limit']} п.п., максимум №{high}")
    if protected:
        reasons.append("проверить обучение")
    return dict(stage="13.9.5", spreads=spreads, level=source["level"], source=source, candidate=best,
                before=original[0], control_before=original[1], after=records[0],
                final=records[1], reasons=reasons, tried=tried, screen_only=False,
                action="исходный" if best == source else "копия с новыми очередями")


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("first", type=int)
    parser.add_argument("last", type=int)
    parser.add_argument("output", type=Path)
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--attempts", type=int, default=8)
    parser.add_argument("--godot", default=MAC if Path(MAC).exists() else "godot")
    args = parser.parse_args()
    root = args.output.resolve()
    if root == cb.ROOT or cb.ROOT in root.parents:
        parser.error("Нужна внешняя папка")
    if not 1 <= args.first <= args.last <= 200 or args.workers < 1 or args.attempts < 0:
        parser.error("Уровни 1–200, workers ≥ 1, attempts ≥ 0")
    root.mkdir(exist_ok=True, parents=True)
    with (root / ".balance.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            parser.error("В этой папке уже идёт расчёт")
        batch(args, root)


def batch(args, root):
    engine = args.godot
    inventory_key = cb.fingerprint(cb.engine_version(engine))
    cards, palette = cb.inventory(engine, root / "inventory" / inventory_key)
    selected = cards[args.first-1:args.last]
    cache = root / "samples" / runtime_key(engine)
    folders = {c["level"]: cache / cb.digest(c) for c in selected}

    def count():
        return sum(1 for path in folders.values() for _ in path.glob("*/*/result.json"))

    initial = count()
    def sample(job):
        c, mode, k = job
        part = cb.sample(engine, folders[c["level"]], c, mode, [k])
        if not part:
            raise ValueError(f'Нет решения №{c["level"]}, очередь {k+1}')
        return part

    jobs = [(c, mode, k) for c in selected for mode in MODES for k in range(len(c["layouts"]))]
    with ThreadPoolExecutor(args.workers) as pool:
        parts = iter(list(pool.map(sample, jobs)))
        def task(c):
            runs = [combine(c, m, [next(parts) for _ in c["layouts"]]) for m in MODES]
            return pool.submit(optimize, engine, folders[c["level"]], c, runs, args.attempts)
        futures = [task(c) for c in selected]
        results = [f.result() for f in futures]
    cb.compare_openings(cards, results)
    folder = root / f"{args.first:03}-{args.last:03}-{args.attempts}-{inventory_key[:10]}"
    folder.mkdir(parents=True, exist_ok=True)
    summarize(cards, results, folder, count()-initial)
    cb.write_json(folder / "results.json", results)
    report(folder, results, palette)


def features(rows):
    # Индекс из аудита 13.8.6. Битовые маски ускоряют сравнение сеток 100×100.
    from collections import Counter
    size = max(len(rows), len(rows[0]))
    def offsets(n):
        return [int((i + .5) * size // 100) - (size - n)//2 for i in range(100)]
    ys, xs = offsets(len(rows)), offsets(len(rows[0]))
    pixels = "".join(rows[y][x] if 0 <= y < len(rows) and 0 <= x < len(rows[0]) else "."
                     for y in ys for x in xs)
    masks = {v: int("".join("1" if p == v else "0" for p in pixels), 2)
             for v in set(pixels) - {"."}}
    lines = [*rows, *map("".join, zip(*rows))]
    edge = [s.strip(".")[0] for line in lines for s in (line, line[::-1]) if s.strip(".")]
    def distribution(seq):
        return {k: v / len(seq) for k, v in Counter(seq).items()}
    return sum(masks.values()), masks, distribution("".join(rows).replace(".", "")), distribution(edge)


def similarity(a, b):
    count = getattr(int, "bit_count", lambda v: bin(v).count("1"))
    area = count(a[0] | b[0])
    silhouette = count(a[0] & b[0]) / area
    colors = sum(count(v & b[1].get(k, 0)) for k, v in a[1].items()) / area
    def overlap(i):
        return sum(min(v, b[i].get(k, 0)) for k, v in a[i].items())
    return round(30*silhouette + 35*colors + 20*overlap(2) + 15*overlap(3))


def summarize(cards, results, folder, fresh):
    maps = {c["level"]: features(c["map"]) for c in cards[:results[-1]["level"]]}
    lines = ["№ Цель D_до→после Ум% Случ% Смеш% Запас% Адапт% Похоже №/% Итог"]
    def fmt(x):
        return "—" if x is None else f"{x:.2f}"
    for r in results:
        n = r["level"]
        pairs = sorted(((similarity(maps[n], v), i) for i, v in maps.items() if i != n),
                       reverse=True)
        r["similar"] = pairs[:3]
        sim = f"{pairs[0][1]}/{pairs[0][0]}" if pairs else "—"
        s = r["final"]["stats"]
        before = r["control_before"]["stats"]
        r["review"] = []
        if pairs and pairs[0][0] >= 70:
            r["review"].append("сравнить рисунки")
        if s["reserve5"] >= 95 or s["adaptive"] >= 95:
            r["review"].append("проверить запас")
        if r["source"]["goal"]["tier"] == "V" and any(x["adaptive"] > 40 for x in r["final"]["slots"]):
            r["review"].append("проверить отдельные очереди")
        rates = [100*(1-s["lost"]/s["planned"])] + [s[k] for k in ("random","mixed","reserve5","adaptive")]
        status = "правки" if r["candidate"] != r["source"] else "исходный"
        lines.append(" ".join([str(n), str(r["source"]["goal"]["d_target"]),
                               fmt(before["d"])+"→"+fmt(s["d"]), *(f"{x:.1f}" for x in rates),
                               sim, status, ", ".join(r["reasons"] or ["OK"]), *r["review"]]))
    lines.append(f"Новых замеров Godot: {fresh}. Контроль в таблице, итог по обеим сериям.")
    summary = "\n".join(lines)
    (folder / "summary.txt").write_text(summary+"\n", encoding="utf-8")
    print(summary, folder, sep="\n")


if __name__ == "__main__":
    run()
