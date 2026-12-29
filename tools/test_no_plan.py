"""Приёмка без записи карт и запуска игры."""
import unittest
from unittest.mock import patch

import no_plan as np
import phase_selector as ps


def sample(slot, seed, wins=0, mode="sight", limits=0):
    rows = []
    for m in np.MODES:
        for pace in np.INTERVALS:
            for i in range(1 if m == 'first_edge' else np.REPEATS):
                outcome = "overflow"
                if m == mode and pace == 36:
                    if i < wins:
                        outcome = "clear"
                    elif i < wins + limits:
                        outcome = "limit"
                rows.append([slot, m, pace, seed+i, outcome, 60, 2])
    return rows


class NoPlanTest(unittest.TestCase):
    def setUp(self):
        self.card = dict(level=75, goal=dict(tier="V"), layouts=[{}, {}])

    def report(self, wins, mode="sight", limits=0):
        runs = {(slot, seed): sample(slot, seed, wins[i] if slot == 1 else 0, mode, limits)
                for slot in (0, 1) for i, seed in enumerate(np.SEEDS)}
        return np.assess(self.card, runs)

    def test_strict(self):
        for tier in ("H", "V", "T"):
            self.assertTrue(np.required(dict(goal=dict(tier=tier))))
        self.card.update(goal=dict(tier="E"))
        self.assertFalse(np.reasons(self.report([5, 5])))
        self.card.update(stage={"seconds": 50})
        self.assertEqual(np.reasons(self.report([4, 4])), ["no-plan"])

    def test_paired(self):
        self.assertEqual(self.report([4, 4])["stable"], [[2, "sight", 36]])
        self.assertFalse(self.report([5, 3])["stable"])
        self.assertFalse(self.report([1, 0])["stable"])
        self.assertEqual(self.report([1, 1], "first_edge")["stable"], [[2, "first_edge", 36]])
        self.assertEqual(np.reasons(self.report([1, 0], "first_edge")), ["no-plan-unresolved"])
        self.assertEqual(np.reasons(self.report([2, 2], "reserve5", 3)), ["no-plan-unresolved"])

    def test_rows(self):
        rows = sample(0, np.SEEDS[0])
        for bad in (rows[:-1], rows+[rows[-1]], rows[1:]+rows[-1:], sample(1, np.SEEDS[0])):
            with self.assertRaises(ValueError):
                np.summarize(bad, 0, np.SEEDS[0])

    def test_even_spread(self):
        # Идеальный разброс и неизменившиеся 100% побед не отменяют защиту.
        metrics = dict(reserve5=100, adaptive=0, mixed=0, random=0, lost=0, d=84)
        part = dict(metrics=metrics, slots=[metrics]*4)
        result = dict(before=part, after=part, goal=self.card["goal"])
        with patch.object(ps.cb, "deviation", return_value=0), patch.object(ps.cb, "spam_gap", return_value=0):
            self.assertIn("no-plan-missing", ps.audit(result)["review"])
            result["no_plan"] = self.report([5, 5], "reserve5")
            self.assertEqual(ps.audit(result)["review"], ["no-plan"])


if __name__ == "__main__":
    unittest.main()
