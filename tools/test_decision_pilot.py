"""Инварианты подбора этапа 12.1 без игровой сцены."""
import unittest
from collections import Counter
from copy import deepcopy

from decision_pilot import count_peaks, quality, select
from decision_regions import dependency, variant
from mosaic_shape import cells, front, shape


def example():
    return ["AAABBBBBBBBB", "AAAABBBBBBBB", "AAAAABBBBBBB", "AAAAAABBBBBB",
            "AABBBBCCCCBB", "AABBBBCCCCBB", "AAAABBCCCCBB", "AAAAABCCCCBB",
            "AAAAAABBBBBB", "AAAAAAABBBBB", "AAAAAAAABBBB", "AAAAAAAAABBB"]


def trial(raw, wins):
    goal = dict(level=30, tier="M", d_min=41, d_max=47, d_target=44)
    layouts = [dict(columns=[[dict(color=str(k), ammo=15, hide=False)]]) for k in range(4)]
    result = dict(card=[dict(goal=goal, name="Test", seconds=0, map=example(), layouts=layouts)], run=[], index=[])
    for k in range(1, 5):
        for i, t in enumerate([20, 23, 25, 31, 40]):
            result["run"].append(dict(mode="plan", trial=500+i, layout=k, interval=t,
                                      raw=raw, profile=[8, 15, 8, 15, 8], outcome="clear"))
        for i in range(20):
            result["run"].append(dict(mode="reserve5", trial=500+i, layout=k, interval=6, active_useful=True,
                                      front_useful=False, outcome="clear" if i < wins else "limit"))
    return result


class Decisions(unittest.TestCase):
    def test_dependency(self):
        board = cells(["RRRRR", "RBBBR", "RBBBR", "RBBBR", "RRRRR"])
        self.assertIn((0, "R", "B"), dependency(board, {"R":12, "B":8}))
        self.assertEqual(len(board), 25)

    def test_boundary(self):
        rows = example()
        card = dict(map=rows, goal={"tier":"H"}, layouts=[dict(columns=[[dict(color=k) for k in "AAAABBBBCC"]])]*4)
        variants = [variant(card, seed, 10) for seed in range(12)]
        self.assertTrue(any(variants))
        for change in filter(None, variants):
            before, after = cells(rows), cells(change["rows"])
            self.assertTrue(shape(rows, change["rows"])["valid"])
            self.assertEqual(Counter(before.values()), Counter(after.values()))
            self.assertTrue(all(before[p] == after[p] for p in front(before)))
            self.assertGreater(change["after"], change["before"])

    def test_peaks(self):
        self.assertEqual(count_peaks((1, 4, 4, 1, 3, 1)), 2)
        self.assertEqual(count_peaks((3,)*10), 1)

    def test_control_only(self):
        old = trial(16, 10)
        good = trial(21, 4)
        good["extra"] = [{"outcome":"overflow"}]
        score, _, picks = select(old, [("pick", good)])
        self.assertEqual(score["gap"], 0)
        self.assertEqual(picks, ["pick"]*4)
        unsafe = deepcopy(good)
        for r in unsafe["run"]:
            if r["mode"] == "plan":
                r["outcome"] = "overflow"
        self.assertIsNone(quality(old["card"][0]["goal"], unsafe["run"]))
        self.assertEqual(select(old, [("bad", unsafe), ("spam", trial(21, 15))])[2], ["base"]*4)


if __name__ == "__main__":
    unittest.main()
