"""Проверки общего отбора на синтетических данных."""
import unittest
from quality_pilot import score, search_job


class QualityTest(unittest.TestCase):
    def setUp(self):
        self.goal = dict(tier="M",d_min=27,d_target=30,d_max=33)
        self.group = [dict(raw=16.1665013130758, wins=4, opening=(i,),
                           errors=2, recovered=2, peaks=2, failures=0,
                           cycles=0, stuck=0) for i in range(4)]

    def test_components(self):
        result = score(self.goal,self.group)
        self.assertAlmostEqual(result["value"],100)
        self.assertEqual(result["parts"],dict(accuracy=35,spam=25,stability=15,
                                              decisions=10,recovery=10,openings=5))
        for item in self.group:
            item.update(recovered=0,peaks=0,opening=(0,),wins=12)
        changed = score(self.goal,self.group)
        self.assertEqual(changed["parts"]["openings"],1.25)
        self.assertEqual(changed["parts"]["recovery"],0)
        self.assertEqual(changed["parts"]["spam"],3.125)
        self.assertEqual(changed["parts"]["decisions"],0)

    def test_spread_at_equal_rate(self):
        self.group[0]["wins"] = 0
        self.group[1]["wins"] = 8
        self.assertEqual(score(self.goal,self.group)["parts"]["stability"],9)

    def test_no_error_opportunity_is_neutral(self):
        for x in self.group:
            x.update(errors=0,recovered=0)
        self.assertEqual(score(self.goal,self.group)["parts"]["recovery"],5)

    def test_search_priority(self):
        rows = [dict(after_d=30,after_within=1,after_spam=n) for n in (0,1,7,10,3)]
        self.assertEqual(search_job(dict(goal=self.goal),rows)["slots"],[2,1])
        rows[0].update(after_within=0,after_d=50)
        job = search_job(dict(goal=self.goal),rows)
        self.assertEqual(len(job["slots"]),4)
        self.assertEqual(job["bias"],-16)
