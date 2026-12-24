"""13.4.2. Повторный замер трёх копий в игровых сценах без записи в кампанию."""
import argparse
import json
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from campaign_batch import (ROOT, ROUNDS, analyse, engine_version, fingerprint,
                            godot_run, inventory, metrics, sample, validate_runs, write_json)
from mosaic_shape import shape

LEVELS = [33, 36, 39]


def validate(source, candidate):
    old, new = source["map"], candidate["map"]
    guard = shape(old, new)
    if not guard["valid"] or old == new or Counter("".join(old)) != Counter("".join(new)):
        raise ValueError("Проверить силуэт, кольца и число блоков каждого цвета")
    if dict(source, map=new, layouts=candidate["layouts"]) != candidate:
        raise ValueError("Изменены параметры карты")
    if len(candidate["layouts"]) != 4:
        raise ValueError("Ожидаются четыре очереди")

    def payload(layout):
        guns = [gun for col in layout["columns"] for gun in col]
        mask = [[{k:v for k,v in g.items() if k not in ("color", "ammo")}
                 for g in col] for col in layout["columns"]]
        return sorted((g["color"], g["ammo"]) for g in guns), mask

    for a, b in zip(source["layouts"], candidate["layouts"]):
        if payload(a) != payload(b):
            raise ValueError("Изменились заряды, связки или скрытые позиции")
    return sum(a != b for a,b in zip("".join(old), "".join(new)))


def fresh(engine, folder, batch):
    # Отдельный набор стартов для повторной проверки после выбора.
    ROUNDS["fresh"] = (5, [23,27,31])
    folder.mkdir(exist_ok=True, parents=True)
    script = folder/"fresh.gd"
    src = (ROOT/"tools/campaign_batch.gd").read_text()
    script.write_text(src.replace("const ROUNDS := {",
                                  'const ROUNDS := {"fresh":[5,28000,[23,27,31]],', 1))

    def test(item):
        row, key = item
        card = row[key]
        path = folder/f'{card["level"]}-{key}'
        path.mkdir(exist_ok=True)
        data = {field:card[field] for field in ("level","map","layouts","signature")}
        write_json(path/"job.json", dict(data, slots=list(range(4))))
        godot_run(engine, path, "trial", ["fresh",path/"job.json"], "PASS fresh",
                  script=str(script))
        lines = (path/"trial.txt").read_text().splitlines()
        games = [json.loads(line[4:]) for line in lines if line.startswith("run ")]
        validate_runs(games, "fresh", list(range(4)))
        row["fresh_before" if key=="source" else "fresh_after"] = metrics(games)

    with ThreadPoolExecutor(6) as pool:
        list(pool.map(test, [(row,key) for row in batch for key in ("source","candidate")]))


def indices(engine, folder, batch):
    # В штатной проверке обе версии используют рисунок кампании.
    # Здесь для каждой версии загружаем свою мозаику и исходные механики.
    script = folder/"copy_index.gd"
    point = 'for version in ["source","candidate"]:'
    src = (ROOT/"tools/first_batch.gd").read_text()
    if src.count(point) != 1:
        raise ValueError("Проверить загрузку карт в first_batch.gd")
    script.write_text(src.replace(point, point + """
			var data: Dictionary = packs._maps[r.level].duplicate(true)
			data.map = r[version].map
			board = Packs.new(func(_first): return {r.level:data}).open(r.level)
			assert(board != null)
			board.cache_lane_fronts()"""))
    write_json(folder/"copies.json", batch)
    godot_run(engine, folder, "index", ["index",folder/"copies.json"],
              "PASS index", script=str(script))
    for line in (folder/"index.txt").read_text().splitlines():
        if line.startswith("index "):
            n, key, wins, runs = json.loads(line[6:])
            row = next(r for r in batch if r["level"] == n)
            value = 100*(1-(wins[0]+2*wins[1])/(3*runs))
            row.setdefault("indices", {})[key] = dict(wins=wins,runs=runs,value=value)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--snapshot",type=Path,default=ROOT/"docs/mosaic-033-036-039.json")
    args = parser.parse_args()
    folder = args.folder.resolve()
    cache = folder/"cache"/fingerprint(engine_version(args.godot))
    batch = json.loads(args.snapshot.read_text())
    cards, _ = inventory(args.godot, cache)
    if [r["level"] for r in batch] != LEVELS:
        raise ValueError("Ожидаются уровни 33, 36 и 39")
    for row in batch:
        if row["source"] != cards[row["level"]-1]:
            raise ValueError("Исходный уровень изменился")
        validate(row["source"],row["candidate"])

    def compare(item):
        row, key = item
        card = row[key]
        fields = ("before","control_before") if key=="source" else ("after","final")
        for mode, field in zip(("main","final"),fields):
            run = sample(args.godot,cache,card,mode,list(range(4)))
            if not run or analyse(card,run) != row[field]:
                raise ValueError(f'Расхождение №{row["level"]} {field}')

    with ThreadPoolExecutor(6) as pool:
        list(pool.map(compare, [(row,key) for row in batch for key in ("source","candidate")]))
    fresh(args.godot,folder/"holdout",batch)
    indices(args.godot,folder,batch)
    if batch != json.loads(args.snapshot.read_text()):
        raise ValueError("Расхождение на независимых стартах")
    print("PASS 13.4.2")


if __name__ == "__main__":
    main()
