"""Этап 13.4.6. Диагностика пяти стратегий на копиях 13.4.5."""
import argparse
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from campaign_batch import ROOT, godot_run, write_json

MODES = ("random", "mixed", "reserve5", "break5")
SOURCE = ROOT/"docs/queues-033-036-039.json"
RESULT = ROOT/"docs/storage-loss.json"


def simulate(folder, engine, card, k, i):
    path = folder/f"{card['level']}-{k}-{i}"
    path.mkdir(parents=True, exist_ok=True)
    job = dict(card, slot=k, begin=i, end=i+10, modes=MODES)
    write_json(path/"job.json", job)
    godot_run(engine, path, "trial", [path/"job.json"], "PASS slots",
              script="tools/storage_loss.gd")


def collect(folder, row):
    games, planned = [], []
    card = row["candidate"]
    for k in range(4):
        for i in range(0, 50, 10):
            path = folder/f"{card['level']}-{k}-{i}"
            job = dict(card, slot=k, begin=i, end=i+10, modes=list(MODES))
            lines = (path/"trial.txt").read_text().splitlines()
            if json.loads((path/"job.json").read_text()) != job or lines[-1] != "PASS slots":
                raise ValueError(f"Другая карта или незаконченная серия {path}")
            games.extend(json.loads(s[4:]) for s in lines if s.startswith("obs "))
            planned.extend(json.loads(s[5:]) for s in lines if s.startswith("plan "))
    return dict(level=card["level"], games=games, planned=planned)


def verify(row, data):
    if data["level"] != row["level"] or row["active"]:
        raise ValueError("Ожидалась копия 13.4.5")
    expected = {(k, mode, 13000+i) for k in range(4) for mode in MODES for i in range(50)}
    old = {}
    for k, entries in enumerate(row["queues"]):
        selected = next(e for e in entries if e["id"] == row["ids"][k])
        if selected["layout"] != row["candidate"]["layouts"][k]:
            raise ValueError("Другая очередь")
        for game in selected["final"]:
            old[tuple(game[:3])] = game
    if sorted(data["planned"]) != sorted(x for x in old.values() if x[1] == "plan"):
        raise ValueError("Расхождение при планировании")
    for game in data["games"]:
        k, mode, seed, outcome, frames, tail, reached, taps, new, reused, both, picks, free = game
        expected.remove((k, mode, seed))
        if outcome not in ("clear", "overflow", "limit") or not 0 <= tail <= frames <= 18000:
            raise ValueError("Некорректный исход")
        if outcome == "overflow" and free != 0 or outcome == "limit" and frames != 18000:
            raise ValueError("Расхождение с условиями завершения")
        if taps != new+reused or not 0 <= picks <= both <= taps or (taps and not reached):
            raise ValueError("Нарушен подсчёт нажатий")
        if mode in ("reserve5", "break5") and old[k, mode, seed-13000][3:5] != [outcome, frames]:
            raise ValueError(f"Расхождение с 13.4.5 в партии {game[:3]}")
    if expected:
        raise ValueError("Неполная серия")


def summarize(data):
    summary = {}
    for mode in MODES:
        games = [g for g in data["games"] if g[1] == mode]
        losses = [g for g in games if g[3] == "overflow"]
        summary[mode] = dict(wins=sum(g[3] == "clear" for g in games), losses=len(losses),
                             limits=sum(g[3] == "limit" for g in games),
                             stalled=sum(g[3] == "limit" and g[5] >= 9000 for g in games),
                             reached=sum(g[6] for g in games),
                             column_games=sum(g[8] > 0 for g in games),
                             losses_with_column=sum(g[8] > 0 for g in losses),
                             full_taps=sum(g[7] for g in games), column_taps=sum(g[8] for g in games))
    summary["plan"] = dict(wins=sum(g[3] == "clear" for g in data["planned"]),
                           runs=len(data["planned"]))
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--folder", type=Path, help="Собрать результаты из логов в указанной папке")
    parser.add_argument("--godot", help="Заново провести партии в указанной папке")
    args = parser.parse_args()
    baseline = json.loads(SOURCE.read_text())
    if args.godot:
        if not args.folder:
            parser.error("Нужна папка для замеров")
        jobs = [(args.folder.resolve(), args.godot, r["candidate"], k, i)
                for i in range(0, 50, 10) for k in range(4) for r in baseline]
        with ThreadPoolExecutor(6) as pool:
            list(pool.map(lambda job: simulate(*job), jobs))
    batch = ([collect(args.folder, r) for r in baseline] if args.folder
             else json.loads(RESULT.read_text()))
    if [r["level"] for r in batch] != [33, 36, 39]:
        raise ValueError("Нужны три копии")
    for row, data in zip(baseline, batch):
        verify(row, data)
        print(data["level"], summarize(data))
    if args.folder:
        write_json(args.folder/"storage-loss.json", batch)


if __name__ == "__main__":
    main()
