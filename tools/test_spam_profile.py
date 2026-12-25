import json
import unittest
from copy import deepcopy

from campaign_batch import ROOT, ROUNDS
from pressure_batch import combine
from refine_pressure import select_queues
from spam_profile import FORCES, counts, profile, safe_change


class ProfileTest(unittest.TestCase):
    def setUp(self):
        self.card = dict(map=["RG.."], goal=dict(tier="V"))
        # Один результативный слепой запуск, незавершённый полёт и возврат из запаса.
        self.base = {1: dict(outcome="limit", tail=9000, actions=[
            [0,0,1,1,2,0,0,1,3,1,1], [1,0,2,1,2,1,0,2,4,0,1],
            [2,5,2,1,2,1,1,1,3,0,1]])}
        self.decisions = {f: {1: dict(changes=[[0]], outcome="clear" if f>0 else "overflow")}
                          for f in FORCES}

    def test_events(self):
        c = counts(self.base, self.decisions)
        p = profile(self.card, [c, c])
        self.assertEqual((p["hits"], p["colors"], p["price"]), (100, 1.5, 100))
        self.assertEqual(p["counts"]["stalled"], 2)
        self.assertEqual(p["counts"]["complete5"], 0)
        self.assertEqual(p["terms"]["recovery"], 0)

    def test_no_choice(self):
        for series in self.decisions.values():
            series[1]["changes"] = []
        self.assertIsNone(profile(self.card,[counts(self.base,self.decisions)])["price"])

    def test_bad_pair(self):
        self.decisions[1][1]["changes"] = [[2]]
        with self.assertRaises(ValueError):
            counts(self.base, self.decisions)
        self.decisions[-3].clear()
        with self.assertRaises(ValueError):
            counts(self.base, self.decisions)

    def test_limit_is_unresolved(self):
        for f in (-1, -3, -5):
            self.decisions[f][1]["outcome"] = "limit"
        p = profile(self.card, [counts(self.base, self.decisions)])
        self.assertEqual(p["terms"]["recovery"], 100)
        self.assertEqual(p["terms"]["price"], 30)
        stats = dict(spam=20, spam_limit=0, spam_runs=10,
                     adaptive=30, adaptive_limit=0, adaptive_runs=10)
        before = dict(stats=stats)
        for change in (dict(spam=10,spam_limit=2), dict(adaptive=40)):
            self.assertFalse(safe_change([before,before],[before,dict(stats=dict(stats,**change))]))


class SelectionTest(unittest.TestCase):
    def setUp(self):
        self.card = json.loads((ROOT/"docs/mosaic-033-036-039.json").read_text())[0]["candidate"]
        self.alt = deepcopy(self.card["layouts"][0])
        self.alt["columns"].reverse()
        self.runs = []
        for mode in ("main","final"):
            n, tempos = ROUNDS[mode]
            rows = [(k,"plan",i,"clear",34,0) for k in range(4) for i in tempos]
            rows += [(k,m,i,"clear",100,0) for k in range(4)
                     for m in ("reserve5","break5") for i in range(n)]
            self.runs.append(dict(run=rows, checked=[[k,0,True,1] for k in range(4)]))

    def choose(self, lose):
        def profiler(card):
            return dict(penalty=10 if card["layouts"][0] == self.alt else 40)
        offers = deepcopy(self.runs)
        for run in offers:
            run["run"] = [row for row in run["run"] if row[0]==0]
            if lose:
                run["run"][0] = (0,"plan",run["run"][0][2],"overflow",34,0)
        pools = [[(0,q,self.runs)] for q in self.card["layouts"]]
        pools[0].append((1,self.alt,offers))
        chosen = combine(self.card,pools,profiler)[1]
        refined = select_queues(self.card,self.runs,[(0,self.alt,offers)],profiler)
        for card in (chosen,refined["candidate"]):
            self.assertEqual(card["layouts"][0],self.card["layouts"][0] if lose else self.alt)

    def test_profile_breaks_tie(self):
        self.choose(False)

    def test_planner_first(self):
        self.choose(True)
