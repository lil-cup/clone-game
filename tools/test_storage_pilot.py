"""Проверки правил отбора этапа 12.2 без запуска сцены."""
from copy import deepcopy
import unittest

from storage_pilot import audit, choose, storage
from test_decision_pilot import trial


def sample(early, late):
    data = trial(21,0)
    for r in data["run"]:
        if r["mode"] == "reserve5":
            wins = early if r["layout"] == 1 else late
            r.update(outcome="clear" if r["trial"]-500 < wins else "limit",
                     empty_returns=4,tail=1800,no_new=1800)
    return data


def proposal(old, wins):
    new = deepcopy(old)
    new["card"][0]["layouts"][0]["columns"][0][0]["color"] = "V"
    new["run"] = [r for r in sample(wins,0)["run"] if r["layout"] == 1]
    new["prior"] = {0:dict(failures=0,errors=2,recovered=2,full=0)}
    new["proposed"] = deepcopy(new["prior"])
    return new


class Storage(unittest.TestCase):
    def test_limit_is_not_a_loss(self):
        rows = sample(10,10)["run"]
        self.assertEqual(storage(rows)["cycles"],40)
        for r in rows:
            if r["outcome"] == "limit":
                r.update(outcome="overflow")
        self.assertEqual(storage(rows)["cycles"],0)

    def test_spread_and_recovery(self):
        old = sample(16,3)
        new = proposal(old,4)
        score, _, tags = choose(old,[("new",new)])
        self.assertEqual((score["spread"],tags[0]),(5,"new"))
        new["proposed"][0]["recovered"] = 1
        self.assertEqual(choose(old,[("new",new)])[2][0],"base")

    def test_no_hidden_target_and_no_regression(self):
        old = sample(16,3)
        new = proposal(old,4)
        next(r for r in new["run"] if r["outcome"]=="limit")["active_useful"] = False
        self.assertEqual(choose(old,[("new",new)])[2][0],"base")
        new = proposal(old,4)
        new["run"][0]["outcome"] = "overflow"
        self.assertEqual(choose(old,[("new",new)])[2][0],"base")

    def test_missing_second_move(self):
        group = [dict(mode=m,trial=t,layout=1,outcome="clear",escapes=0,frames=5000)
                 for m in ("reserve5","break5") for t in (8700,8701,8702)]
        group.extend(dict(mode=m,trial=8750,layout=1,outcome="clear") for m in ("plan","mistake","skipped"))
        self.assertEqual(audit(group,1)["double_runs"],0)
        with self.assertRaises(ValueError):
            audit(group[1:],1)


if __name__ == "__main__":
    unittest.main()
