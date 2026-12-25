"""13.4.8. Проверка переработанных мозаик отдельно от пакетов кампании."""
import argparse
import json
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
from pathlib import Path

from campaign_batch import ROOT, layout_key
from color_gates import OUTPUT as BASE, check_plans, compare
from mosaic_pilot import validate
from storage_loss import collect, simulate, summarize

OUTPUT = ROOT / "docs/mosaic-trial.json"


def redesign(source):
    c = deepcopy(source)
    n = c["level"]
    board = list(map(list, c["map"]))

    def trade(x, y, a, b, width, height):
        for j in range(height):
            for i in range(width):
                left, right = board[y+j], board[b+j]
                left[x+i], right[a+i] = right[a+i], left[x+i]

    def move(k, x, y, a, b, proof=0):
        q = c["layouts"][k]
        left, right = q["columns"][x][y], q["columns"][a][b]
        for field in ("color", "ammo"):
            left[field], right[field] = right[field], left[field]
        q["proof"] = proof
        q.pop("attempt", None)

    if n == 33:
        for row in board[8:15]:
            row[1:21] = reversed(row[1:21])
        trade(7, 6, 7, 12, 8, 1)
        trade(7, 16, 7, 13, 8, 1)
        move(0, 0, 3, 1, 0)
        move(1, 2, 2, 2, 3, 1)
    elif n == 36:
        for row in board[:12]:
            row.reverse()
        trade(14, 6, 18, 8, 4, 2)
        move(3, 1, 2, 1, 3)
    elif n == 39:
        for row in board:
            row.reverse()
        for row in board[8:15]:
            row[9:] = sorted(row[9:], key="TPBWV".index)
        trade(11, 5, 14, 3, 3, 2)
    else:
        raise ValueError("Неизвестная копия")
    c["map"] = ["".join(row) for row in board]
    validate(source, c)
    if len(set(map(layout_key, c["layouts"]))) != 4:
        raise ValueError("Повтор очереди")
    return c


def verify(old, new):
    card = redesign(old["candidate"])
    if new["active"] or card != new["candidate"] or new["series"]["level"] != card["level"]:
        raise ValueError("Расхождение рецепта")
    if len(new["checks"]) != 4 or new["reasons"] or new["repeats"]:
        raise ValueError("Проверить очереди и повторы")
    for k, (slot, proof, balanced, _) in enumerate(new["checks"]):
        if slot != k or proof != card["layouts"][k]["proof"] or not balanced:
            raise ValueError("Нет решения или нарушен баланс зарядов")
    for mode, plans in [("main", new["main"]), ("final", new["series"]["planned"])]:
        print(card["level"], mode, check_plans(plans, mode, card["goal"]))
    print("Смена исхода", compare(old["series"], new["series"]))
    print("Стратегии", summarize(new["series"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--folder", type=Path, help="Сверить сохранённые логи Godot")
    parser.add_argument("--godot", help="Заново провести контрольную серию в указанной папке")
    args = parser.parse_args()
    baseline = json.loads(BASE.read_text())
    batch = json.loads(OUTPUT.read_text())
    for group in (baseline, batch):
        if [r["level"] for r in group] != [33, 36, 39]:
            raise ValueError("Ожидаются три копии")
    for old, new in zip(baseline, batch):
        verify(old, new)
    if args.godot:
        if not args.folder:
            parser.error("Нужна папка для партий")
        jobs = [(args.folder.resolve(), args.godot, r["candidate"], k, i)
                for i in range(0, 50, 10) for k in range(4) for r in batch]
        with ThreadPoolExecutor(8) as pool:
            list(pool.map(lambda job: simulate(*job), jobs))
    if args.folder:
        for r in batch:
            if collect(args.folder, r) != r["series"]:
                raise ValueError("Повторный прогон отличается")


if __name__ == "__main__":
    main()
