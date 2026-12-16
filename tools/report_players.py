"""Проверка контрольной серии этапа 2 и сводка новых прогонов без изменения игры."""

import csv
import sys
from collections import defaultdict
from pathlib import Path
from statistics import mean

BASE = Path(__file__).resolve().parents[1] / 'docs' / 'baseline-80'
MODES = ('random', 'beginner', 'experienced', 'planner')


def records(path):
    for line in path.read_text().splitlines():
        if 'ERROR' in line:
            raise ValueError(line)
        if line.startswith(('control,', 'sample,', 'scene,')):
            yield line.split(',')


def save(path, header, rows):
    with path.open('w', newline='') as stream:
        writer = csv.writer(stream, lineterminator='\n')
        writer.writerow(header.split())
        writer.writerows(rows)


def main(logs, output):
    with (BASE / 'runs.csv').open() as stream:
        control = list(csv.reader(stream))[1:]
    with (BASE / 'layouts.csv').open() as stream:
        maps = list(csv.DictReader(stream))
    actual = []
    samples = defaultdict(dict)
    scenes = {}
    for path in logs:
        for kind, n, v, *data in records(path):
            key = int(n), int(v)
            if kind == 'control':
                actual.append([n, v, *data[:-1]])
            elif kind == 'sample':
                mode, seed, win, steps, peak, empty, result = data
                assert (mode, seed) not in samples[key]
                assert int(win) == (result == 'clear') and int(steps) >= int(empty)
                samples[key][mode, seed] = (int(win), int(steps), int(peak), int(empty), result)
            else:
                enabled, used, result, frames, steps, peak, left = data
                assert (key, int(enabled)) not in scenes
                assert int(used) <= int(enabled) and (result == 'clear') == (int(left) == 0)
                scenes[key, int(enabled)] = (int(used), result, int(frames), int(steps), int(peak), int(left))
    assert sorted(actual) == sorted(control), 'Изменились результаты контрольных прогонов'
    keys = [(int(m['level']), int(m['variant'])) for m in maps]
    assert set(keys) == set(samples)
    assert set(scenes) == {(k, enabled) for k in keys for enabled in range(1 + int(k[0] >= 20))}
    trials = set(samples[keys[0]])
    seeds = {seed for mode, seed in trials}
    assert len(seeds) == 8 and trials == {(mode, seed) for mode in MODES for seed in seeds}
    assert all(set(s) == trials for s in samples.values())
    output.mkdir(parents=True, exist_ok=True)
    save(output / 'runs.csv', 'level variant mode seed win launches peak_needed empty_launches outcome',
         ((*key, *trial, *samples[key][trial]) for key in keys for trial in sorted(trials)))
    save(output / 'scene.csv', 'level variant allow_pick used outcome frames launches peak remaining',
         ((*key, enabled, *scenes[key, enabled]) for key, enabled in sorted(scenes)))
    rows = []
    for key, m in zip(keys, maps):
        wins = [sum(samples[key][mode, seed][0] for seed in seeds) for mode in MODES]
        index = 100 * (1 - (wins[0] + 2 * wins[1]) / (3 * len(seeds)))
        rows.append([*key, m['tier'], *wins, round(index, 4), scenes[key, 0][1]])
    save(output / 'layouts.csv', 'level variant tier random beginner experienced planner index scene', rows)
    print('PASS', len(actual), 'контрольных,', len(keys)*len(trials), 'новых,', len(scenes), 'в сцене')
    for i, mode in enumerate(MODES, 3):
        print(mode, sum(row[i] for row in rows))
    for lo, hi in [(1, 10), (11, 20), (21, 40), (41, 60), (61, 80)]:
        per_level = defaultdict(list)
        for row in rows:
            if lo <= row[0] <= hi and row[2] == 'E':
                per_level[row[0]].append(row[-2])
        print(lo, hi, round(mean(map(mean, per_level.values())), 1))


if __name__ == '__main__':
    main([Path(p) for p in sys.argv[2:]], Path(sys.argv[1]))
