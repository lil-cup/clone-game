"""Проверки 13.8.7 без запуска Godot."""
import unittest
from unittest.mock import patch

import auto_balance as auto


class AutoBalanceTests(unittest.TestCase):
    def test_art(self):
        a = auto.features(["AA", "BB"])
        self.assertEqual(auto.similarity(a, a), 100)
        self.assertEqual(auto.similarity(a, auto.features(["CC", "DD"])), 30)

    def test_do_not_search_ok_or_lesson(self):
        for lesson, reasons in [("", []), ("gate", ["D"])]:
            source = dict(level=75, plan=dict(lesson=lesson), goal={})
            with patch.object(auto, "assess", return_value=[dict(reasons=reasons, slots=[])]*2):
                result = auto.optimize(None, None, source, [], 20)
            self.assertIs(result["candidate"], source)
            self.assertEqual(result["tried"], 0)

    def test_both_series_and_red_baseline(self):
        def pair(a, b, reasons, lost=0):
            return [dict(stats=dict(adaptive=x, lost=lost), reasons=reasons, slots=[]) for x in (a, b)]
        base = pair(25, 30, ["D"])
        with patch.object(auto, "score", side_effect=lambda g, r: len(r[0]["reasons"])):
            def accepts(t):
                return auto.acceptable({"tier":"V"}, base, base, t)
            self.assertFalse(accepts(pair(26, 20, [])))
            self.assertFalse(accepts(pair(25, 31, [])))
            self.assertFalse(accepts(pair(25, 30, [], 1)))
            self.assertTrue(accepts(pair(25, 30, [])))

    def test_spread_boundaries_and_ties(self):
        slots = [dict.fromkeys(auto.SPREAD_LIMITS, 10) for _ in range(4)]
        record = dict(slots=slots)
        for key, threshold in auto.SPREAD_LIMITS.items():
            slots[1][key] = 10 + threshold
            self.assertEqual(auto.spam_spread(record, "final")[key]["excess"], 0)
            slots[1][key] = slots[2][key] = 20 + threshold
            self.assertEqual(auto.spam_spread(record, "main")[key]["excess"], 0)
            detail = auto.spam_spread(record, "final")[key]
            self.assertEqual((detail["high"], detail["low"], detail["excess"]), ([2,3],[1,4],10))

    def test_dont_raise_spam_to_even_out_slots(self):
        def series(rates):
            return [dict(slots=[dict.fromkeys(auto.SPREAD_LIMITS, v) for v in rates],
                         stats=dict(lost=0, **dict.fromkeys(auto.SPREAD_LIMITS, sum(rates)/4)),
                         reasons=[]) for _ in auto.MODES]
        original = series([0, 0, 0, 80])
        with patch.object(auto.cb, "rank", return_value=(0,)):
            self.assertFalse(auto.acceptable({"tier":"M"}, original, original, series([40]*4)))
            self.assertTrue(auto.acceptable({"tier":"M"}, original, original, series([0,0,0,10])))

    def test_spread_alone_triggers_search(self):
        slots = [dict.fromkeys(auto.SPREAD_LIMITS, v) for v in (0, 0, 80, 0)]
        source = dict(level=86, layouts=[{}]*4, goal={}, plan=dict(lesson=""))
        records = [dict(reasons=[], slots=slots)]*2
        with patch.object(auto, "assess", return_value=records), \
                patch.object(auto.cb, "cost", return_value=0), \
                patch.object(auto.cb, "rearrange", return_value=None) as change:
            result = auto.optimize(None, None, source, [], 1)
        change.assert_called_once_with(source, 2, 0)
        self.assertEqual(result["spreads"]["final"]["adaptive"]["high"], [3])
        self.assertTrue(result["reasons"])

    def test_missing_samples(self):
        with self.assertRaises(ValueError):
            auto.combine(dict(layouts=[{}]), "main", [dict(run=[], checked=[])])


if __name__ == "__main__":
    unittest.main()
