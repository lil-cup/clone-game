"""Пакеты тестовых точек. Запись только во внешний каталог, без установки в игру."""
import argparse
import csv
import hashlib
import json
import os
import subprocess
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory
from time import monotonic

from mosaic_shape import cells, design, shape
from report_calibration import measure, read
from select_pilot import POINTS, render

ROOT = Path(__file__).resolve().parents[1]
RECIPES = ROOT / "docs/batch-recipes.csv"


def recipes():
    result = {}
    with RECIPES.open(encoding="utf-8-sig") as file:
        for record in csv.DictReader(file):
            key = int(record["level"]), "EMHVT".index(record["tier"])
            result[key] = dict(attempt=int(record["attempt"]), seconds=int(record["seconds"]),
                               steps=[int(record[f"step{i}"]) for i in range(1, 5)],
                               changes=[int(record[f"change{i}"]) for i in range(1, 5)])
    if set(result) != {(n, i) for n in POINTS for i in range(5)}:
        raise ValueError("Неполный список заданий")
    return result


def compact(data):
    return json.dumps(data, ensure_ascii=False, sort_keys=True, separators=(",", ":"), allow_nan=False)


def digest(data):
    return hashlib.sha256(compact(data).encode()).hexdigest()


def engine_version(godot):
    return subprocess.check_output([godot, "--version"], text=True).strip()


def fingerprint(version):
    files = [ROOT / "project.godot"]
    for folder in ("tools", "scripts", "campaign", "scenes"):
        files.extend(p for p in (ROOT / folder).rglob("*") if p.suffix in (".gd", ".tscn", ".py")
                     and p.name != "pilot_cards.gd")
    files.extend((ROOT / "docs").glob("*-3000.csv"))
    return digest([version, [(str(p.relative_to(ROOT)), hashlib.sha256(p.read_bytes()).hexdigest())
                             for p in sorted(files)]])


def godot_run(engine, folder, tag, args, marker, script="tools/batch_pilot.gd"):
    path = folder / (tag + ".txt")
    home = folder / "profile"
    home.mkdir(exist_ok=True)
    # В контроле кампании до 820 партий по 18 000 кадров плюс смены сцен.
    # Общий предел процесса не должен обрывать последнюю очередь.
    frames = 16000000 if script == "tools/campaign_batch.gd" and args[0] == "final" else 5000000
    command = [engine, "--headless", "--path", str(ROOT), "--log-file", str(folder / (tag + ".log")),
               "--fixed-fps", "60", "--quit-after", str(frames), "-s", script, "--", *map(str, args)]
    with path.open("w") as out, (folder / (tag + ".err")).open("w") as err:
        proc = subprocess.run(command, env=dict(os.environ, HOME=str(home)), stdout=out, stderr=err, timeout=1800)
    lines = path.read_text().splitlines()
    errors = (folder / (tag + ".err")).read_text()
    if "SCRIPT ERROR" in errors or "Assertion failed" in errors:
        raise RuntimeError(f"Ошибка Godot в {folder}/{tag}.err")
    if proc.returncode == 2 and lines and lines[-1].startswith("reject "):
        return lines[-1]
    if proc.returncode or not lines or lines[-1] != marker:
        raise RuntimeError(f"Неполный прогон {path}")
    return ""


def get_sources(engine, output):
    with TemporaryDirectory(dir=output) as temp:
        path = Path(temp)
        godot_run(engine, path, "sources", ["sources"], "PASS sources")
        data = [json.loads(s[7:]) for s in (path / "sources.txt").read_text().splitlines() if s.startswith("source ")]
    if [(n, i) for n, i, *_ in data] != [(n, i) for n in POINTS for i in range(5)]:
        raise ValueError("Неполный набор исходников")
    return data


def write_json(path, data):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(compact(data) + "\n")
    tmp.replace(path)


def input_job(source, attempt):
    n, i, name, rows, goal = source
    candidate = design(n, i, rows, goal, attempt)
    return dict(level=n, tier=i, name=name, goal=goal, map=candidate,
                attempt=attempt, shape=shape(rows, candidate))


def verify(job, path):
    n, i = job["level"], job["tier"]
    log = read(path / "test.txt", n, i)
    card, = log["card"]
    if any(card[k] != job[k] for k in ("name", "goal", "map")) or len(card["layouts"]) != 4:
        raise ValueError(f"Карточка не соответствует заданию {path}")
    if read(path / "generate.txt", n, i)["card"] != [card]:
        raise ValueError(f"Изменилась расстановка {path}")
    stats = [measure(log, log, slot) for slot in range(5)]
    return dict(card=card, stats=stats, signature=digest(card["map"]),
                proof=digest([(path / (tag + ".txt")).read_text() for tag in ("generate", "test")]))


def attempt_job(engine, folder, job):
    folder.mkdir(exist_ok=True, parents=True)
    n, i = job["level"], job["tier"]
    marker = f"PASS {n} {i}"
    manifest = folder / "result.json"
    if manifest.exists():
        result = json.loads(manifest.read_text())
        if result["job"] != job:
            raise ValueError(f"Изменились входы {folder}")
        if not result["reject"] and result["checked"] != verify(job, folder):
            raise ValueError(f"Повреждены результаты {folder}")
        print("cached", n, i, job["attempt"], flush=True)
        return result
    start = monotonic()
    write_json(folder / "job.json", job)
    counts = Counter(cells(job["map"]).values())
    reason = ""
    if not job["shape"]["valid"] or min(counts.values()) < 10:
        reason = "shape or ammo"
    else:
        reason = godot_run(engine, folder, "generate", [n, i, "generate", folder / "job.json"], marker)
    result = dict(job=job, reject=reason)
    if not reason:
        card, = read(folder / "generate.txt", n, i)["card"]
        write_json(folder / "card.json", card)
        if godot_run(engine, folder, "test", [n, i, "test", folder / "card.json"], marker):
            raise ValueError(f"Ошибка повторной загрузки {folder}")
        result["checked"] = verify(job, folder)
        if any(s["plan"] == 0 for s in result["checked"]["stats"]):
            result["reject"] = "no confirmed route"
    result["seconds"] = round(monotonic()-start, 2)
    write_json(manifest, result)
    print("checked", n, i, job["attempt"], result["reject"], flush=True)
    return result


def generate(source, engine, root, picks):
    n, i = source[:2]
    recipe = picks.get((n, i), {})
    first = recipe.get("attempt", 0)
    failures = []
    for attempt in range(first, first+(1 if recipe else 3)):
        try:
            job = input_job(source, attempt)
            job.update(recipe)
        except ValueError as exc:
            failures.append([n, i, attempt, str(exc)])
            continue
        result = attempt_job(engine, root / f"{n}-{i}-{attempt}", job)
        if not result["reject"]:
            return result, failures
        failures.append([n, i, attempt, result["reject"]])
    return None, failures


def export(results, folder):
    folder.mkdir(parents=True, exist_ok=True)
    rejects = [r for _, errors in results for r in errors]
    cards, signatures = [], set()
    rows = []
    for result, _ in results:
        if not result:
            continue
        checked, job = result["checked"], result["job"]
        n, i = job["level"], job["tier"]
        if checked["signature"] in signatures:
            rejects.append([n, i, job["attempt"], "duplicate"])
            continue
        signatures.add(checked["signature"])
        cards.append(checked["card"])
        for slot, stat in enumerate(checked["stats"]):
            rows.append(dict(level=n, tier="EMHVT"[i], layout=slot, attempt=job["attempt"],
                             signature=checked["signature"], **stat))
    write_json(folder / "rejects.json", rejects)
    if len(cards) != len(results):
        raise ValueError(f"Не все задания прошли проверку. См. {folder}/rejects.json")
    with (folder / "stats.csv").open("w", encoding="utf-8-sig", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    write_json(folder / "cards.json", cards)
    if len(cards) == 25:
        grouped = {n: [c for c in cards if c["goal"]["level"] == n] for n in POINTS}
        text = render(grouped).replace("11.1, tools/select_pilot.py", "12, tools/batch_pilot.py")
        (folder / "pilot_cards.gd").write_text(text)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--start", type=int, default=30)
    parser.add_argument("--end", type=int, default=3000)
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--search", action="store_true", help="Подбирать заново без принятых рецептов")
    args = parser.parse_args()
    output = args.out.resolve()
    if ROOT == output or ROOT in output.parents or not 1 <= args.start <= args.end <= 3000 or args.workers < 1:
        parser.error("Нужен внешний каталог, диапазон 1–3000 и положительное число процессов")
    output.mkdir(parents=True, exist_ok=True)
    sources = [s for s in get_sources(args.godot, output) if args.start <= s[0] <= args.end]
    if not sources:
        parser.error("В диапазоне нет контрольных точек")
    picks = {} if args.search else recipes()
    key = "search" if args.search else digest(RECIPES.read_text())
    root = output / fingerprint(engine_version(args.godot)) / key
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda s: generate(s, args.godot, root, picks), sources))
    export(results, root / f"range-{args.start}-{args.end}")
    print(root, len(results))
