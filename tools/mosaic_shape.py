"""Силуэт, видимые с четырёх сторон блоки и локальные детали пилота."""
from collections import Counter


def cells(rows):
    return {(x, y): key for y, row in enumerate(rows) for x, key in enumerate(row) if key != "."}


def front(board):
    ends = {}
    for x, y in board:
        for edge, pos, value in ((0, x, y), (1, x, -y), (2, y, x), (3, y, -x)):
            k = (edge, pos)
            if k not in ends or value < ends[k][0]:
                ends[k] = (value, (x, y))
    return {p for _, p in ends.values()}


def shape(source, rows, reason=""):
    board = cells(rows)
    # Центрируем оба силуэта, включая случаи с разными размерами поля.
    def silhouette(r):
        return {(2*x-len(r[0]), 2*y-len(r)) for x, y in cells(r)}

    changed = silhouette(source) != silhouette(rows)
    bands, layers = [], []
    for depth in range(1, 6):
        if not board:
            break
        edge = front(board)
        colors = Counter(board.pop(p) for p in edge)
        layers.append(dict(sorted(colors.items())))
        if len(edge) >= 12 and len(colors) == 1 and board:
            bands.append(depth)
    # Разрешение только для обода на самом исходном рисунке.
    if reason and reason not in ("обод колеса", "круги мишени"):
        raise ValueError(reason)
    return dict(changed=changed, layers=layers, bands=bands, reason=reason,
                valid=not changed and (not bands or bool(reason)))


def design(n, tier, rows, goal, attempt):
    board = cells(rows)
    # Открываем части рисунка с разных сторон, не меняя маску.
    if (n, tier) == (30, 2):
        for (x, y), key in board.items():
            if key == "D" and abs(x-13) < 3:
                board[x, y] = "Y"
            elif key == "Y" and abs(y-13) < 3:
                board[x, y] = "G"
        if attempt:
            # Освещённая половина плода, тень снизу и семечки вокруг сердцевины.
            for (x, y), key in board.items():
                if key in "HDG" and y < 12:
                    board[x, y] = "G" if x < 13 else "D"
                if key == "H" and y >= 12 and x < 10:
                    board[x, y] = "D"
                if key == "N":
                    board[x, y] = "W"
            for dx, dy in [(2, 5), (5, 2), (4, 4)]:
                for a in (-1, 1):
                    for b in (-1, 1):
                        board[13+a*dx, 13+b*dy] = "N"
    if n == 120:
        for (x, y), key in board.items():
            if tier == 1 and key == "P":
                if y < 9:
                    board[x, y] = "T"
                elif y > 25:
                    board[x, y] = "S"
            if tier == 2 and key in "VBT":
                board[x, y] = "T" if y < 10 else "B" if y < 21 else "V"
            if tier == 3 and key in "PTVB":
                if y < 17:
                    board[x, y] = "T" if x < 17-y//3 else "B" if x < 17+y//3 else "V"
                else:
                    board[x, y] = "V" if x < 17-(34-y)//2 else "P" if x <= 17+(34-y)//2 else "B"
    # Дробим крупные пятна изнутри. Сдвиг центра при повторе меняет
    # расположение детали, даже если исходный рисунок и палитра совпадают.
    edge = front(board)
    counts = Counter(board.values())
    cap = len(board)*goal["dominant_pct"]//100
    minimum = max(goal["colors_min"], min(goal["colors_max"], len(counts) + attempt))
    while max(counts.values()) > cap or len(counts) < minimum:
        key, total = counts.most_common(1)[0]
        color = next(k for k in "OSDGMPVBYTRHNW" if k not in counts)
        options = sorted(p for p, k in board.items() if k == key and p not in edge)
        amount = max(total-cap, total//5, 10)
        if len(options) < amount or total-amount < 10 or len(counts) >= goal["colors_max"]:
            raise ValueError("Недостаточно места для детали")
        cx, cy = options[len(options)*(1+attempt%3)//4]
        for p in sorted(options, key=lambda a: (a[0]-cx)**2+(a[1]-cy)**2)[:amount]:
            board[p] = color
        counts = Counter(board.values())
    return ["".join(board.get((x, y), ".") for x in range(len(row))) for y, row in enumerate(rows)]
