"""Контроль старта, сравнение до смены колонки и ограничения подбора."""
import unittest
from adaptive_pilot import adapt, paired, choose


class AdaptiveTest(unittest.TestCase):
    def setUp(self):
        self.rows = [dict(layout=1,trial=i,outcome="clear",escapes=0,frames=42)
                     for i in [*range(500,520),*range(7600,7605)]]

    def test_repeated_seed(self):
        self.rows[0]["trial"]=501
        with self.assertRaises(ValueError):
            adapt(self.rows,1)

    def test_pairing(self):
        main = dict(run=[dict(r,mode="reserve5") for r in self.rows[:20]],adaptive=self.rows)
        extra = dict(extra=[dict(r,mode="reserve5") for r in self.rows[20:]])
        self.rows[0]["outcome"]="overflow"
        with self.assertRaises(ValueError):
            paired(main,extra,1)
        self.rows[0]["escapes"]=1
        data = paired(main,extra,1)
        self.assertEqual((data["adaptive"],data["extra_adaptive"],data["adaptive_overflow"]),(19,5,1))

    def test_regression_in_one_strategy(self):
        card = dict(goal=dict(tier="V",d_target=30,d_min=27,d_max=33))
        def item(i,tag,wins,adaptive):
            f = dict(signature=i,raw=16.1665013130758,wins=wins,errors=1,recovered=1,
                     peaks=4,opening=(i,),failures=0,stuck=0,cycles=0)
            return dict(tag=tag,features=f,entry=i,trials=[],index=[],adaptive=[],wins=adaptive)
        groups = [[item(i,"old",10,5)] for i in range(4)]
        groups[0].append(item(0,"unsafe",0,6))
        self.assertEqual(choose(card,groups,None,[])[1][0],"old")
        groups[0].append(item(0,"ok",7,1))
        self.assertEqual(choose(card,groups,None,[])[1][0],"ok")
