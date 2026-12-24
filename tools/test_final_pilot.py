"""Проверки независимой серии 12.4.3."""
from unittest import TestCase
from final_pilot import fresh_stats, TEMPOS, pick


class FinalTest(TestCase):
    def setUp(self):
        self.rows = [dict(layout=1,trial=9400+i,mode=m,interval=t,frames=52,escapes=0,outcome="clear")
                     for m in ("reserve5","break5","plan")
                     for i,t in enumerate(TEMPOS if m=="plan" else [6]*10)]

    def test_counts(self):
        stats = fresh_stats(self.rows,1)
        self.assertEqual([stats["fresh_"+m] for m in ("spam","adaptive","plan")],[10,10,5])

    def test_repeated_seed(self):
        self.rows[0]["trial"]+=1
        with self.assertRaises(ValueError):
            fresh_stats(self.rows,1)

    def test_wrong_tempo(self):
        self.rows[-1]["interval"]=39
        with self.assertRaises(ValueError):
            fresh_stats(self.rows,1)

    def test_pairing(self):
        self.rows[10]["outcome"]="overflow"
        with self.assertRaises(ValueError):
            fresh_stats(self.rows,1)
        self.rows[10]["escapes"]=1
        self.assertEqual(fresh_stats(self.rows,1)["fresh_adaptive_overflow"],1)

    def test_do_not_sacrifice_d(self):
        def item(k,raw,tag):
            features = dict(signature=k,raw=raw,wins=2,errors=1,recovered=1,
                            peaks=3,opening=(k,),failures=0,stuck=0,cycles=0)
            return dict(tag=tag,features=features,entry=k,trials=[],index=[],adaptive=[],wins=1)
        options = [[item(k,16.1665013130758,"old")] for k in range(4)]
        options[1].append(item(1,40,"repair"))
        card = dict(goal=dict(tier="H",d_target=30,d_min=27,d_max=33))
        self.assertEqual(pick(card,options,[],[1])[1],["old"]*4)
