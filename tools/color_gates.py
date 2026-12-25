"""13.4.7. Эксперимент с зависимостями цветов на трёх копиях 13.4.5."""
import argparse
import json
from concurrent.futures import ThreadPoolExecutor
from copy import deepcopy
from pathlib import Path
from statistics import mean

from campaign_batch import ROOT, ROUNDS, difficulty, layout_key
from mosaic_pilot import validate
from mosaic_shape import cells, front
from storage_loss import MODES, RESULT, SOURCE, collect, simulate, summarize

OUTPUT = ROOT / "docs/color-gates.json"


def copy_card(source):
    """Отобранные обмены на рисунках и в очередях. Координаты отсчитываются от нуля."""
    card = deepcopy(source)
    n = card["level"]
    board = list(map(list, card["map"]))

    def exchange(x, y, a, b):
        board[y][x], board[b][a] = board[b][a], board[y][x]

    def move(k, left, right):
        q = card["layouts"][k]
        x, y = left
        a, b = right
        g, h = q["columns"][x][y], q["columns"][a][b]
        for field in ("color", "ammo"):
            g[field], h[field] = h[field], g[field]
        q.pop("attempt", None)

    if n == 33:
        # Один открытый оранжевый блок на боковой панели. Белый за оранжевым.
        exchange(0, 8, 4, 8)
        move(3, (2, 1), (3, 0))
    elif n == 36:
        # Прерываем блик под мостом. Голубая пушка уходит в глубину, оранжевая выходит вперёд.
        exchange(31, 26, 28, 26)
        move(1, (1, 2), (1, 3))
        move(2, (0, 0), (1, 5))
    elif n == 39:
        # Разделяем бирюзовую полосу на склон и фрагмент у подножия.
        for x in (2, 3):
            exchange(x, 26, x, 24)
        for y in (16, 17):
            for x in (13, 14):
                exchange(x, y, x-1, y-3)
        move(1, (0, 7), (2, 0))
        move(2, (0, 1), (0, 5))
        move(3, (0, 1), (1, 4))
    else:
        raise ValueError("Нет рецепта для этой карты")
    card["map"] = ["".join(row) for row in board]
    validate(source, card)
    if len(set(map(layout_key, card["layouts"]))) != 4:
        raise ValueError("Повтор очереди")
    return card


def peel(board, color):
    live = board.copy()
    while live:
        layer = [p for p in front(live) if live[p] == color]
        if not layer:
            break
        for p in layer:
            del live[p]
    return live


def exposure(card):
    """Геометрическая доступность при неограниченном запасе одного цвета."""
    board = cells(card["map"])
    rest = {k: peel(board, k) for k in sorted(set(board.values()))}
    load = {k: len(board)-len(t) for k, t in rest.items()}
    gains = {}
    for key, t in rest.items():
        if not load[key]:
            continue
        gains[key] = {}
        for color in rest:
            if color != key:
                gain = len(t)-len(peel(t, color))-load[color]
                if gain:
                    gains[key][color] = gain
    early = [g for q in card["layouts"] for col in q["columns"] for g in col[:2]]
    return dict(load=load, gains=gains, early=len(early),
                delayed=sum(load[g["color"]] == 0 for g in early),
                partial=sum(0 < load[g["color"]] < g["ammo"] for g in early))


def check_plans(rows, mode, goal):
    expected = sorted((k, "plan", i) for k in range(4) for i in ROUNDS[mode][1])
    if sorted(tuple(g[:3]) for g in rows) != expected or any(g[3] != "clear" for g in rows):
        raise ValueError("Неполная серия планирования или нет решения")
    scores = [difficulty(mean(g[4] for g in rows if g[0] == k)) for k in range(4)]
    value = difficulty(mean(g[4] for g in rows))
    if (max(scores)-min(scores) > 12 or max(abs(v-goal["d_target"]) for v in scores) > 7
            or not goal["d_min"] <= value <= goal["d_max"]):
        raise ValueError("D вне допуска")
    return value


def compare(old, new):
    def index(row):
        return {(g[0], g[1], g[2]): g[3] for g in row["games"]}
    a, b = index(old), index(new)
    expected = {(k, mode, 13000+i) for k in range(4) for mode in MODES for i in range(50)}
    if a.keys() != expected or b.keys() != expected or len(new["games"]) != len(expected):
        raise ValueError("Разные старты")
    for g in new["games"]:
        if g[3] not in ("clear", "overflow", "limit") or g[7] != g[8]+g[9]:
            raise ValueError("Повреждённая партия")
        if (g[3] == "overflow" and g[12] != 0) or (g[3] == "limit" and g[4] != 18000):
            raise ValueError("Неверное завершение")
    return {m: sum(a[t] != b[t] for t in a if t[1] == m) for m in MODES}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--folder", type=Path, help="Собрать логи пяти стратегий")
    parser.add_argument("--godot", help="Заново провести серию в указанной папке")
    args = parser.parse_args()
    sources = json.loads(SOURCE.read_text())
    baseline = json.loads(RESULT.read_text())
    batch = json.loads(OUTPUT.read_text())
    if not all([r["level"] for r in group] == [33, 36, 39] for group in (sources, baseline, batch)):
        raise ValueError("Ожидаются три копии")
    if args.godot:
        if not args.folder:
            parser.error("Нужна папка для партий")
        jobs = [(args.folder.resolve(), args.godot, copy_card(r["candidate"]), k, i)
                for i in range(0, 50, 10) for k in range(4) for r in sources]
        with ThreadPoolExecutor(8) as pool:
            list(pool.map(lambda job: simulate(*job), jobs))
    for src, old, r in zip(sources, baseline, batch):
        source = src["candidate"]
        card = copy_card(source)
        if r["active"] or card != r["candidate"]:
            raise ValueError("Расхождение рецепта")
        if r["series"]["level"] != r["level"] or r["reasons"] or r["repeats"]:
            raise ValueError("Нарушена проверка копии")
        if len(r["checks"]) != 4 or any(
                k != i or not balanced or proof != card["layouts"][i]["proof"]
                for i, (k, proof, balanced, _) in enumerate(r["checks"])):
            raise ValueError("Неверные заряды или решение")
        if args.folder and collect(args.folder, r) != r["series"]:
            raise ValueError("Повторный прогон отличается")
        for mode, plans in [("main", r["main"]), ("final", r["series"]["planned"])]:
            print(r["level"], mode, check_plans(plans, mode, card["goal"]))
        print("Смена исхода", compare(old, r["series"]))
        print("Доступность", exposure(card))
        print("Стратегии", summarize(r["series"]))


if __name__ == "__main__":
    main()
