"""Защита мозаик и отбор полных наборов при изменении рисунка."""
import unittest
from pressure_pilot import protect, choose


class PressureTest(unittest.TestCase):
    def test_internal_exchange(self):
        base = ["ABABA","BABAB","ABABA","BABAB","ABABA"]
        self.assertTrue(protect(base,[base[0],"BBAAB",*base[2:]]))
        self.assertFalse(protect(base,["BAABA",*base[1:]]))
        self.assertFalse(protect(base,[base[0],"BAAAB",*base[2:]]))

    def test_deep_ring(self):
        rows = [["AB"[(i+j)%2] for i in range(17)] for j in range(17)]
        for i in range(5,12):
            for j in range(5,12):
                if i in (5,11) or j in (5,11):
                    rows[i][j]="A"
        ring = ["".join(r) for r in rows]
        rows[5][6],rows[7][8] = rows[7][8],rows[5][6]
        self.assertFalse(protect(["".join(r) for r in rows],ring))

    def test_different_maps_never_mix(self):
        card = dict(goal=dict(tier="H",d_target=30,d_min=27,d_max=33),map=["A"])
        def slot(k,tag,wins):
            f = dict(signature=k,raw=16.1665013130758,wins=wins,errors=1,recovered=1,
                     peaks=3,opening=(k,),failures=0,stuck=0,cycles=0)
            return dict(tag=tag,features=f,entry=k,trials=[],index=[])
        old = [[slot(i,"old",10)] for i in range(4)]
        art = dict(card,map=["B"])
        other = [slot(i,"art",1) for i in range(4)]
        self.assertEqual(choose(card,old,art,other[:3])[1],["old"]*4)
        self.assertEqual(choose(card,old,art,other)[1],["art"]*4)
        other[0]["features"]["raw"]=50
        self.assertEqual(choose(card,old,art,other)[1],["old"]*4)
