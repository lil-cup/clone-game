"""Выбор четырёх очередей по журналам подбора. Контрольные старты сюда не входят."""
from collections import Counter
from itertools import combinations
import argparse
import json
import math
from pathlib import Path
from statistics import mean

POINTS = (30, 120, 500, 1500, 3000)
# Пробные коридоры побед reserve5. Для остальных точек проверяем гипотезу №120.
BANDS = {"E": (30, 40), "M": (15, 25), "H": (5, 10), "V": (0, 5), "T": (10, 20)}
VERSION = "11.1"


def records(path, point, tier):
    lines = path.read_text().splitlines()
    if not lines or lines[-1] != f"PASS {point} {tier}":
        raise ValueError(f"Неполный журнал {path}")
    for line in lines:
        tag, _, data = line.partition(" ")
        if tag in {"card", "design", "option", "recovery"}:
            yield tag, json.loads(data)


def timer(group, reserve):
    if not reserve:
        return 0
    frames = [n for x in group for n in (x["frames"], x["slow"]["frames"], x["check"]["frames"])]
    # Цель для среднего победного времени, минимум 4% запаса для худшего старта.
    return 5 * math.ceil(max(mean(frames) / (1 - reserve), max(frames) / .96) / 300)


def spread(values):
    return max(values) - min(values)


def evaluate(group, goal):
    seconds = timer(group, goal["reserve"])
    if seconds >= 300:
        return None
    d = [(x["d"] + x["slow"]["d"]) / 2 for x in group]
    wins = [25 * sum(reason == "clear" and (not seconds or frames < seconds * 60)
                     for reason, frames, _ in x["probes"]) for x in group]
    blocked = sum(block for x in group for _, _, block in x["probes"])
    lost = sum(x["check"]["recovered"] is False for x in group)
    blind = sum(not any(x["check"]["windows"]) for x in group)
    low, high = BANDS[goal["tier"]]
    # Оцениваем карту целиком и хвост распределения, чтобы простая очередь
    # не компенсировала непроходимую. Учитываем шум четырёх стартов на очередь.
    cost = 1.4 * abs(mean(d) - goal["d_target"]) + .45 * mean(abs(q - goal["d_target"]) for q in d)
    cost += .4 * max(0, spread(d) - 12) + .2 * mean(abs(x["d"] - x["slow"]["d"]) for x in group)
    cost += .95 * max(0, mean(wins) - high) + .4 * max(0, low - mean(wins))
    cost += .22 * max(0, spread(wins) - 25) + .22 * max(0, max(wins) - high - 15)
    cost += 5 * lost + 2 * blind + .5 * sum(x["buried"] for x in group)
    # Сначала избегаем полей без доступной цели, затем сравниваем отклонения.
    return (blocked, cost), seconds, d, wins


def candidates(folder, point, tier):
    def source(tag):
        return records(folder / f"s11-{tag}-{point}-{tier}.txt", point, tier)

    designs = {}
    options = []
    card = None
    for series, audit in (("train", "audit"), ("chains", "repeat")):
        group = []
        for tag, value in source(series):
            if tag == "card":
                if card and card != value:
                    raise ValueError(f"Исходные карты различаются {point}/{tier}")
                card = value
            elif tag == "design":
                if designs.setdefault(value[0], value[1]) != value[1]:
                    raise ValueError(f"Мозаики различаются {point}/{tier}")
            elif tag == "option":
                group.append(value)
        checks = [v for tag, v in source(audit) if tag == "recovery"]
        if len(group) != len(checks):
            raise ValueError((point, tier, "Не совпали проверки"))
        for number, (option, check) in enumerate(zip(group, checks)):
            assert number == check["option"] and len(option["probes"]) == 4
            option["check"] = check
            options.append(option)
    assert card["goal"]["level"] == point and card["goal"]["tier"] == "EMHVT"[tier]
    return card, designs, options


def select(folder, point, tier):
    card, designs, options = candidates(folder, point, tier)
    depths = [entry["depth"] for entry in card["layouts"]]
    best = None
    for design, rows in designs.items():
        valid = [x for x in options if x["design"] == design and x["check"]["fast"] == "clear"]
        for group in combinations(valid, 4):
            if Counter(x["entry"]["depth"] for x in group) != Counter(depths):
                continue
            signatures = {tuple("".join(p["color"] for p in col) for col in x["entry"]["columns"])
                          for x in group}
            if len(signatures) < 4:
                continue
            result = evaluate(group, card["goal"])
            if result is None:
                continue
            key, seconds, d, wins = result
            if best is None or key < best[0]:
                best = (key, design, group, seconds, d, wins)
    if best is None:
        raise ValueError((point, tier, "Нет четырёх проверенных очередей"))
    key, design, group, seconds, d, wins = best
    group = sorted(group, key=lambda x: depths.index(x["entry"]["depth"]))
    assert [x["entry"]["depth"] for x in group] == depths
    report = dict(point=point, tier=tier, design=design, options=len(options), blocked=key[0],
                  choices=[[x["origin"], x["step"]] for x in group], seconds=seconds,
                  d=round(mean(d), 2), spam=mean(wins), recovered=[x["check"]["recovered"] for x in group])
    return dict(name=card["name"], seconds=seconds, map=designs[design],
                layouts=[x["entry"] for x in group]), report


def compact(data):
    return json.dumps(data, ensure_ascii=False, separators=(",", ":"))


def render(cards):
    lines = ["extends RefCounted", "", f"# Пилот {VERSION}, tools/select_pilot.py. Порядок E, M, H, V, T.",
             "const CARDS := {"]
    for point in POINTS:
        lines.append(f"\t{point}:[")
        for card in cards[point]:
            lines.append('\t\t{"name":%s,"seconds":%d,"map":[' % (compact(card["name"]), card["seconds"]))
            lines.extend("\t\t\t" + compact(row) + "," for row in card["map"])
            lines.append('\t\t],"layouts":[')
            for entry in card["layouts"]:
                layout = {key: int(value) if key in ("proof", "attempt", "depth") else value
                          for key, value in entry.items()}
                lines.append("\t\t\t" + compact(layout) + ",")
            lines.append("\t\t]},")
        lines.append("\t],")
    return "\n".join(lines + ["}", ""])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    cards = {n: [] for n in POINTS}
    for n in POINTS:
        for i in range(5):
            card, report = select(args.folder, n, i)
            cards[n].append(card)
            (args.folder / f"option-{n}-{i}.json").write_text(compact(card))
            print(compact(report))
    args.output.write_text(render(cards))
