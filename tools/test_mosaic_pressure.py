import unittest
from collections import Counter
from copy import deepcopy

from mosaic_pressure import assessment, exposure, variants
from mosaic_shape import cells, shape


class MosaicPressureTest(unittest.TestCase):
    def setUp(self):
        self.rows = ["RRRRRGGGGG"]*10
        self.card = dict(level=33, map=self.rows, layouts=[1, 2, 3, 4], goal=dict(tier="V"))
        self.series = dict(slots=[dict(spam=n, adaptive=n/2) for n in (10, 20, 90, 100)])
        stats = dict(spam_wins=20, adaptive_wins=16, lost=0, planned=4,
                     spam_runs=20, adaptive_runs=20)
        self.test = dict(self.card, original=stats,
                         probes=[dict(stats=None), dict(stats=dict(stats, lost=1)),
                                 dict(stats=dict(stats, spam_wins=18))])

    def test_mask_and_stock(self):
        pool = variants(self.rows)
        self.assertTrue(pool)
        self.assertEqual(pool, variants(self.rows))
        for count, outer, inner, rows in pool:
            self.assertEqual(set(cells(rows)), set(cells(self.rows)))
            self.assertEqual(Counter("".join(rows)), Counter("".join(self.rows)))
            self.assertEqual(exposure(rows)[outer][0], exposure(self.rows)[outer][0]-count)
            self.assertTrue(shape(self.rows, rows)["valid"])

    def test_exclude_unsolved(self):
        a = assessment(self.card, self.series, self.series, self.test)
        self.assertEqual(a["deltas"], [dict(spam=2, adaptive=0)])
        self.assertTrue(a["above_all"])
        self.assertTrue(a["probe_signal"])
        self.test["probes"][-1]["stats"]["adaptive_wins"] = 17
        self.assertFalse(assessment(self.card, self.series, self.series, self.test)["probe_signal"])

    def test_target_boundary(self):
        main = deepcopy(self.series)
        main["slots"][1]["spam"] = 5
        self.assertFalse(assessment(self.card, main, self.series, self.test)["above_all"])

    def test_unmatched(self):
        for other in (dict(self.card, layouts=[]), dict(self.card, map=[])):
            with self.assertRaises(ValueError):
                assessment(other, self.series, self.series, self.test)
