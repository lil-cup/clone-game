"""Повтор отбора 13.4.5 по сохранённым партиям, без записи в кампанию."""
import json
from math import prod

from campaign_batch import ROOT, metrics, validate_runs
from mosaic_pilot import validate
from pressure_batch import combine
from spam_profile import profile


def replay(old, data):
    card = old["candidate"]
    pools = []
    for k, entries in enumerate(data["queues"]):
        pool = []
        for entry in entries:
            layout = entry["layout"]
            layouts = card["layouts"].copy()
            layouts[k] = layout
            validate(old["source"], dict(card, layouts=layouts))
            runs = []
            for mode in ("main", "final"):
                rows = entry[mode]
                validate_runs(rows, mode, [k])
                checked = [None]*4
                checked[k] = entry["checked"]
                if checked[k][0] != k:
                    raise ValueError("Неверная позиция очереди")
                runs.append(dict(checked=checked, run=rows))
            pool.append((entry["id"], layout, runs))
        pools.append(pool)

    def assess(candidate):
        counts = [next(e["counts"] for e in entries if e["layout"] == layout)
                  for entries, layout in zip(data["queues"], candidate["layouts"])]
        return profile(candidate, counts)

    base = combine(card, [[pool[0]] for pool in pools])
    if base[1] != card or base[3] != [old["after"], old["final"]]:
        raise ValueError("Исходные серии расходятся с 13.4.2")
    key, chosen, _, records, ids = combine(card, pools, assess)
    if any(key[:4]) or ids != data["ids"] or chosen != data["candidate"]:
        raise ValueError("Изменился выбор очередей")
    if records != [data["after"], data["final"]]:
        raise ValueError("Изменились результаты")
    if any(assess(data[name]) != data["profiles"][name] for name in ("source", "candidate")):
        raise ValueError("Расхождение профилей")
    if data["source"] != card or data["active"] or data["level"] != card["level"]:
        raise ValueError("Неверный снимок")
    for key in ("fresh_before", "fresh_after"):
        games = data[key + "_games"]
        expected = [(k, "plan", t) for k in range(4) for t in (23, 27, 31)]
        expected += [(k, mode, i) for k in range(4) for mode in ("reserve5", "break5")
                     for i in range(5)]
        if sorted(tuple(g[:3]) for g in games) != sorted(expected) or metrics(games) != data[key]:
            raise ValueError("Расхождение независимой серии")
    if data["fresh_before"] != old["fresh_after"]:
        raise ValueError("Не воспроизведён независимый замер исходной карты")
    validate(old["source"], chosen)
    print(card["level"], prod(map(len, pools)), ids, records[1]["stats"])


if __name__ == "__main__":
    baseline = json.loads((ROOT/"docs/mosaic-033-036-039.json").read_text())
    batch = json.loads((ROOT/"docs/queues-033-036-039.json").read_text())
    if [r["level"] for r in batch] != [33, 36, 39]:
        raise ValueError("Ожидаются три копии")
    for old, data in zip(baseline, batch):
        replay(old, data)
