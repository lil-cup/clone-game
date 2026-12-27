"""13.4.4. Дополнительная оценка очередей по парным партиям на одном поле."""
import json
from collections import Counter
from statistics import mean

from campaign_batch import adaptive_gap, digest, spam_gap, write_json
from decision_cost import FORCES, path, simulate

# Экспериментальные ориентиры, не критерии приёмки.
HITS = {"E": (75, 90), "M": (60, 75), "H": (45, 60), "V": (30, 45)}
PRICE = {"E": (5, 10), "M": (10, 20), "H": (20, 30), "V": (30, 45)}


def counts(base, decisions):
    """Суммируем события, чтобы длинные очереди не теряли вес при объединении."""
    if not base or any(decisions[f].keys() != base.keys() for f in FORCES):
        raise ValueError("Разные старты")
    c = Counter(games=len(base))
    for key, game in base.items():
        for t in game["actions"]:
            if t[6]:
                continue
            c["launches"] += 1
            c["colors"] += t[2]
            if t[7] == t[10]:
                c["completed"] += 1
                c["hits"] += t[9] > 0
        c[game["outcome"]] += 1
        c["stalled"] += game["outcome"] == "limit" and game["tail"] >= 9000
        good, bad = (decisions[f][key] for f in (1, -1))
        if good["changes"] != bad["changes"]:
            raise ValueError("Разные точки первого выбора")
        if good["changes"]:
            c["pairs"] += 1
            c["delta"] += (good["outcome"] == "clear") - (bad["outcome"] == "clear")
            c["bad_limits"] += bad["outcome"] == "limit"
        for n in (1, 3, 5):
            x = decisions[-n][key]
            c[f"wins{n}"] += x["outcome"] == "clear"
            c[f"limits{n}"] += x["outcome"] == "limit"
            c[f"complete{n}"] += len(x["changes"]) == n
    return c


def profile(card, slots):
    c = Counter()
    for slot in slots:
        c.update(slot)
    tier = card["goal"]["tier"]
    palette = len(set("".join(card["map"])) - {"."})
    if not c["completed"] or not palette:
        raise ValueError("Нет завершённых запусков или палитры")
    colors = c["colors"] / c["launches"]
    hits = 100*c["hits"]/c["completed"]
    price = 100*c["delta"]/c["pairs"] if c["pairs"] else None
    recovery = {str(n): 100*c[f"wins{n}"]/c["games"] for n in (1, 3, 5)}
    # Лимит в ветке ошибки не даёт бонуса за цену выбора или низкую выживаемость.
    risk = mean(recovery[str(n)] + 100*c[f"limits{n}"]/c["games"] for n in (3, 5))
    terms = dict(colors=100*colors/palette, recovery=risk,
                 stalls=100*c["stalled"]/c["games"])
    conservative = 100*(c["delta"]-c["bad_limits"])/c["games"]
    if tier in HITS:
        lo, hi = HITS[tier]
        terms["hits"] = max(0, lo-hits, hits-hi)
        lo, hi = PRICE[tier]
        terms["price"] = max(0, lo-conservative, conservative-hi)
    else:
        # Для таймера нет отдельных диапазонов. Оставляем прямые показатели.
        terms.update(hits=hits, price=(100-conservative)/2)
    return dict(counts=dict(c), colors=colors, hits=hits, price=price,
                recovery=recovery, terms=terms, penalty=mean(terms.values()))


def unresolved(stats, strategy):
    return 100*stats[strategy+"_limit"]/stats[strategy+"_runs"]


def read_trials(folder, task):
    label, job = task
    p = path(folder, label, job)
    lines = (p/"trial.txt").read_text().splitlines()
    if not lines or lines[-1] != "PASS factors" or json.loads((p/"job.json").read_text()) != job:
        raise ValueError("Неполный замер профиля")
    expected = {(f, 13000+i) for f in job["forces"] for i in range(job["begin"], job["end"])}
    result = {f: {} for f in job["forces"]}
    for line in lines:
        if line.startswith("obs "):
            x = json.loads(line[4:])
            key = x["force"], x["trial"]
            if x["mode"] != job["modes"][0] or key not in expected:
                raise ValueError("Неверная или повторная партия")
            expected.remove(key)
            result[key[0]][key[1]] = x
    if expected:
        raise ValueError("Пропущенные партии")
    return result


class Profiler:
    """cache уже включает отпечаток движка и исходников. Соседние слоты не играют."""
    def __init__(self, engine, cache, trials=5):
        if trials < 1:
            raise ValueError("Нужен хотя бы один старт")
        self.engine, self.cache, self.trials = engine, cache, trials
        self.memo = {}

    def slot(self, card, k):
        key = digest([card["level"], card["signature"], card["map"], k,
                      card["layouts"][k], self.trials])
        if key in self.memo:
            return self.memo[key]
        folder = self.cache/"profile1344"/key
        file = folder/"counts.json"
        if not file.exists():
            results = []
            for label, mode, forces in (("base", "reserve5", [0]), ("decision", "break5", FORCES)):
                # Отдельные старты, не используем контрольные 13000–13049.
                task = label, dict(card, slot=k, begin=100, end=100+self.trials,
                                   modes=[mode], forces=forces)
                simulate(self.engine, folder, task)
                results.append(read_trials(folder, task))
            write_json(file, counts(results[0][0], results[1]))
        self.memo[key] = json.loads(file.read_text())
        return self.memo[key]

    def __call__(self, card):
        return profile(card, [self.slot(card, k) for k in range(len(card["layouts"]))])


def safe_change(before, after, goal=None):
    """В обеих сериях держим коридор смешанного спама. Для архивов действует прежний фильтр."""
    for old, new in zip(before, after):
        a, b = old["stats"], new["stats"]
        if "mixed" in a or "mixed" in b:
            if goal is None or "mixed" not in a or "mixed" not in b:
                raise ValueError("Для сравнения нужны цель и две серии смешанного спама")
            if adaptive_gap(goal,b,a):
                return False
            if spam_gap(goal,b) > spam_gap(goal,a) or unresolved(b,"spam") > unresolved(a,"spam"):
                return False
            continue
        for strategy in ("spam", "adaptive"):
            if b[strategy] > a[strategy]:
                return False
            if b[strategy]+unresolved(b, strategy) > a[strategy]+unresolved(a, strategy)+1e-9:
                return False
    return True
