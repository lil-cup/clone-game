"""Run five strategies on chapter trials, caching each layout independently."""
import argparse
import hashlib
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory

import campaign_batch as cb

CARDS = cb.ROOT / 'scripts/chapter_trials.gd'
cb.ROUNDS['pilot'] = (5, [21, 27, 39])


def runtime(engine):
    files = [cb.ROOT / 'project.godot', Path(__file__)]
    for folder in ('scripts', 'tools', 'scenes'):
        files.extend(p for p in (cb.ROOT / folder).rglob('*')
                     if p != CARDS and p.suffix in ('.gd', '.tscn', '.tres'))
    return cb.digest([cb.engine_version(engine), cb.ROUNDS['pilot'],
                      [(str(p.relative_to(cb.ROOT)), hashlib.sha256(p.read_bytes()).hexdigest())
                       for p in sorted(files)]])


def check(idx, card, key, cache, engine):
    base = {k: v for k, v in card.items() if k != 'layouts'}
    assert len(card['layouts']) == 4
    paths = [cache / (cb.digest([key, idx, base, s, entry]) + '.json')
             for s, entry in enumerate(card['layouts'])]
    missing = [s for s, path in enumerate(paths) if not path.exists()]
    if missing:
        with TemporaryDirectory(dir=cache) as tmp:
            folder = Path(tmp)
            cb.godot_run(engine, folder, 'trial', [idx, ','.join(map(str, missing))],
                         'PASS', script='tools/test_chapter_trials.gd')
            rows = [json.loads(l[4:]) for l in (folder / 'trial.txt').read_text().splitlines()
                    if l.startswith('run ')]
            cb.validate_runs(rows, 'pilot', missing, full=True)
            for s in missing:
                part = folder / 'part.json'
                cb.write_json(part, [r for r in rows if r[0] == s])
                part.replace(paths[s])
    rows = [r for path in paths for r in json.loads(path.read_text())]
    cb.validate_runs(rows, 'pilot', list(range(4)), full=True)
    adaptive = [r for r in rows if r[1] == 'break5']
    return dict(test=idx + 1, fresh=len(missing), metrics=cb.metrics(rows),
                interventions=sum(r[5] for r in adaptive),
                adapted=sum(r[5] > 0 for r in adaptive),
                limits=sum(r[3] == 'limit' for r in rows), run=rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--engine', default='godot')
    parser.add_argument('--workers', type=int, default=4)
    args = parser.parse_args()
    cards = json.loads(CARDS.read_text().split('const CARDS :=', 1)[1])
    key = runtime(args.engine)
    cache = args.output.resolve() / 'cache'
    cache.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(args.workers) as pool:
        results = list(pool.map(lambda i: check(i, cards[i], key, cache, args.engine), range(len(cards))))
    cb.write_json(args.output / 'results.json', results)
    print('Новых расстановок:', sum(r['fresh'] for r in results), 'из', len(cards)*4)
    print('Тест | 5 ячеек % | адаптивный % | с адаптацией | лимиты')
    for r in results:
        print(r['test'], r['metrics']['reserve5'], r['metrics']['adaptive'], r['adapted'], r['limits'])


if __name__ == '__main__':
    main()
