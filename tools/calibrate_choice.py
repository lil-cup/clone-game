"""13.4.9. Сравнение критериев на копиях. Не изменяет правила отбора кампании."""
import argparse
import json
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from math import sqrt
from pathlib import Path

from campaign_batch import BANDS, ROOT, godot_run, write_json
from color_gates import check_plans
from mosaic_trial import OUTPUT as SOURCE
from storage_loss import MODES

OUTPUT = ROOT / "docs/choice-calibration.json"
GRID = ("p0", "p10", "p25", "mixed", "p75")
STRATEGIES = GRID + ("reserve5", "random", "break5")
STARTS = range(1000, 1050, 10)


def jobs(card):
    for k in range(4):
        for i in STARTS:
            yield dict(card, slot=k, begin=i, end=i+10, modes=list(STRATEGIES))


def run_job(folder, engine, job):
    path = folder / f"{job['level']}-{job['slot']}-{job['begin']}"
    if engine:
        path.mkdir(parents=True, exist_ok=True)
        write_json(path/"job.json", job)
        godot_run(engine, path, "trial", [path/"job.json"], "PASS slots",
                  script="tools/calibrate_choice.gd")
    lines = (path/"trial.txt").read_text().splitlines()
    if not lines or lines[-1] != "PASS slots" or json.loads((path/"job.json").read_text()) != job:
        raise ValueError(f"Другая копия или незавершённый прогон {path}")
    return [json.loads(s[4:]) for s in lines if s.startswith("obs ")]


def validate(games):
    expected = {(k, mode, i) for k in range(4) for mode in STRATEGIES
                for i in range(14000, 14050)}
    for g in games:
        k, mode, seed, outcome, frames, tail, reached, taps, new, reused, both, picks, free = g
        if (k, mode, seed) not in expected:
            raise ValueError("Повторная или неизвестная партия")
        expected.remove((k, mode, seed))
        if outcome not in ("clear", "overflow", "limit") or not 0 <= tail <= frames <= 18000:
            raise ValueError("Некорректный исход")
        if (outcome == "overflow" and free != 0) or (outcome == "limit" and frames != 18000):
            raise ValueError("Нарушение условий завершения")
        if (taps != new+reused or not 0 <= picks <= both <= taps or picks > new
                or (taps and not reached) or (mode == "p0" and picks)):
            raise ValueError("Ошибка счётчиков")
    if expected:
        raise ValueError("Пропущенные старты")


def rates(games, mode):
    group = [g for g in games if g[1] == mode]
    c = Counter(g[3] for g in group)
    n = len(group)
    return dict(n=n, wins=c["clear"], losses=c["overflow"], limits=c["limit"],
                pct=100*c["clear"]/n, upper=100*(n-c["overflow"])/n,
                slots=[sum(g[0]==k and g[3]=="clear" for g in group) for k in range(4)])


def wilson(wins, n):
    z = 1.96
    mid = (wins+z*z/2)/(n+z*z)
    half = z*sqrt(wins*(1-wins/n)+z*z/4)/(n+z*z)
    return [max(0, 100*(mid-half)), min(100, 100*(mid+half))]


def verdict(stats, band):
    low, high = band
    if stats["pct"] > high:
        return "выше"
    if stats["upper"] < low:
        return "ниже"
    if low <= stats["pct"] and stats["upper"] <= high:
        return "в диапазоне"
    return "неопределённо из-за лимитов"


def assessment(row, games):
    validate(games)
    goal = row["candidate"]["goal"]
    band = list(BANDS[goal["tier"]])
    result = dict(level=row["level"], band=band)
    for mode, plans in [("main", row["main"]), ("final", row["series"]["planned"])]:
        result[mode] = check_plans(plans, mode, goal)
    old = row["series"]["games"]
    result["control"] = {m: rates(old, m) for m in MODES}
    result["fresh"] = {m: rates(games, m) for m in STRATEGIES}
    for mode in ("mixed", "reserve5"):
        pooled = rates(old + games, mode)
        pooled["status"] = verdict(pooled, band)
        pooled["interval"] = wilson(pooled["wins"], pooled["n"])
        result[mode] = pooled
    return result


def player_log(path):
    rows = [json.loads(s) for s in path.read_text().splitlines()]
    if not rows or rows[0][0] not in (33, 36, 39) or rows[0][1] not in range(1, 5):
        raise ValueError("Неверная копия")
    for row in rows:
        n, k, total, choices, new, full, picks, outcome = row
        if (outcome not in ("unfinished", "clear", "overflow") or row[:2] != rows[0][:2]
                or not 0 <= picks <= full <= choices <= total or not 0 <= new-picks <= choices-full):
            raise ValueError("Ожидается журнал ручной игры")
    return dict(level=n, slot=k, outcome=outcome, decisions=full, picked=picks,
                full_pct=100*picks/full if full else None,
                other_pct=100*(new-picks)/(choices-full) if choices>full else None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--folder", type=Path)
    parser.add_argument("--godot")
    parser.add_argument("--player", type=Path, nargs="+")
    args = parser.parse_args()
    if args.player:
        for path in args.player:
            print(player_log(path))
        return
    if args.godot and not args.folder:
        parser.error("Нужна папка для замеров")
    source = json.loads(SOURCE.read_text())
    if args.folder:
        with ThreadPoolExecutor(8) as pool:
            chunks = iter(pool.map(lambda job: run_job(args.folder.resolve(), args.godot, job),
                                   [j for row in source for j in jobs(row["candidate"])]))
            batch = [dict(level=row["level"], games=[g for _ in jobs(row["candidate"])
                                                    for g in next(chunks)]) for row in source]
    else:
        batch = json.loads(OUTPUT.read_text())
    if any([r["level"] for r in group] != [33, 36, 39] for group in (source, batch)):
        raise ValueError("Другая партия карт")
    for old, new in zip(source, batch):
        report = assessment(old, new["games"])
        if not args.folder and report != new["report"]:
            raise ValueError("Расхождение отчёта")
        new["report"] = report
        print(new["level"], report["mixed"], report["reserve5"])
    if args.folder:
        write_json(args.folder/OUTPUT.name, batch)


if __name__ == "__main__":
    main()
