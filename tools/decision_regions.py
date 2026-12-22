"""Локальная правка стыков двух цветов. Маска, край и запас зарядов неизменны."""
from collections import Counter, defaultdict
from random import Random

from mosaic_shape import cells, front, shape


def neighbours(p):
    x, y = p
    return ((x, y-1), (x, y+1), (x-1, y), (x+1, y))


def shifts(board, edge):
    # Две стороны общей границы. Не переносим одиночные блики и мелкие детали.
    borders = defaultdict(list)
    for p, color in board.items():
        if p in edge:
            continue
        near = Counter(board.get(q) for q in neighbours(p))
        if near[color] < 2:
            continue
        for other in near:
            if other and other != color:
                borders[color, other].append(p)
    return borders


def patch(points, start, count):
    found, pending = {start}, [start]
    while pending and len(found) < count:
        for q in neighbours(pending.pop(0)):
            if q in points and q not in found:
                found.add(q)
                pending.append(q)
                if len(found) == count:
                    break
    return found


def dependency(board, ammo):
    # Быстрый прогноз по четырём сторонам. По одному срезу самого
    # доступного цвета за шаг. Конкретную стрельбу затем проверяет Godot.
    live = board.copy()
    trace, previous = [], None
    while live:
        edge = front(live)
        visible = Counter(live[p] for p in edge)
        best = max(visible, key=lambda k: (min(visible[k], ammo[k]), visible[k], k))
        trace.append((1-len(live)/len(board), previous, visible))
        previous = best
        for p in edge:
            if live[p] == best:
                del live[p]
    events = {}
    for i, (progress, _, now) in enumerate(trace):
        for _, opener, future in trace[i+1:i+4]:
            for color in future:
                if color == opener or now[color] >= ammo[color] * .5:
                    continue
                gain = min(1, future[color]/ammo[color]) - now[color]/ammo[color]
                if gain >= .25:
                    pair = (int(5*progress), opener, color)
                    events[pair] = max(events.get(pair, 0), gain)
    return events


def variant(card, seed, budget=24):
    rows = card["map"]
    board = cells(rows)
    edge = front(board)
    borders = shifts(board, edge)
    pairs = sorted((a, b) for a, b in borders if a < b and min(len(borders[a,b]), len(borders.get((b,a), []))) >= 3)
    if not pairs:
        return None
    random = Random(seed)
    ammo = Counter(g["color"] for layout in card["layouts"] for col in layout["columns"] for g in col)
    caps = {k: 4*v/ammo[k] for k, v in Counter(board.values()).items()}
    harder = card["goal"]["tier"] in "MHV"

    def score(events):
        windows = len({k[0] for k in events})
        return (windows*2 + sum(events.values())) * (1 if harder else -1)

    base = dependency(board, caps)
    best = score(base)
    result = None
    for _ in range(budget):
        a, b = random.choice(pairs)
        first, second = borders[a,b], borders[b,a]
        x, y = random.choice(first), random.choice(second)
        if abs(x[0]-y[0])+abs(x[1]-y[1]) < 5:
            continue
        count = random.randint(2, 5)
        left, right = patch(first, x, count), patch(second, y, count)
        if min(len(left), len(right)) < count:
            continue
        moved = board.copy()
        for p in left:
            moved[p] = b
        for p in right:
            moved[p] = a
        if any(not any(moved.get(q) == moved[p] for q in neighbours(p)) for p in left | right):
            continue
        events = dependency(moved, caps)
        value = score(events)
        if value <= best:
            continue
        new = ["".join(moved.get((x,y), ".") for x in range(len(row))) for y, row in enumerate(rows)]
        guard = shape(rows, new)
        if not guard["valid"] or any(max(v.values()) >= .9*sum(v.values()) for v in guard["layers"]):
            continue
        best = value
        result = dict(rows=new, before=score(base), after=value, changed=count*2)
    return result
