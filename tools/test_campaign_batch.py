"""Проверки пакетной обработки без записи игровых уровней."""
import unittest
from unittest.mock import patch
from campaign_batch import layout_key, process, rearrange, validate_runs, spam_gap


class BatchTest(unittest.TestCase):
    def setUp(self):
        guns = [dict(color=c,ammo=10,hide=False) for c in "RYBG"]
        self.card = dict(level=23,goal=dict(level=23,tier="E",d_min=27,d_max=33,d_target=30),
                         plan=dict(lesson=""),layouts=[dict(columns=[guns])])

    def test_keep(self):
        result = dict(reasons=[],stats=dict(d=30),slots=[])
        with patch("campaign_batch.sample",return_value={"run":[]}), \
             patch("campaign_batch.analyse",return_value=result), \
             patch("campaign_batch.rearrange") as change:
            r = process(None,None,self.card,4,False)
            change.assert_not_called()
            self.assertIs(r["candidate"],self.card)

    def test_protect_art_when_spam_high(self):
        result = dict(reasons=["спам"],stats=dict(d=30),slots=[])
        with patch("campaign_batch.sample",return_value={"run":[]}), \
             patch("campaign_batch.analyse",return_value=result), \
             patch("campaign_batch.variant") as edit:
            process(None,None,self.card,0,False)
            edit.assert_not_called()

    def test_layout(self):
        new = rearrange(self.card,0,1)
        a,b = (c["layouts"][0]["columns"][0] for c in (self.card,new))
        self.assertEqual(a[0],b[0])
        self.assertNotEqual(a,b)
        self.assertCountEqual(a,b)

    def test_palette(self):
        def key(colors):
            return layout_key(dict(columns=[[dict(color=c,hide=False) for c in colors]]),True)
        self.assertEqual(key("RRB"),key("GGY"))
        self.assertNotEqual(key("RBR"),key("GGY"))

    def test_pairing(self):
        rows = [[0,m,i,"clear",500,0] for m in ("reserve5","break5") for i in range(5)]
        rows.append([0,"plan",27,"clear",12,None])
        validate_runs(rows,"quick",[0])
        rows[0][4]+=1
        with self.assertRaises(ValueError):
            validate_runs(rows,"quick",[0])
        with self.assertRaises(ValueError):
            validate_runs(rows[1:],"quick",[0])

    def test_lesson(self):
        self.assertEqual(spam_gap(dict(level=1,tier="E"),dict(spam=100)),0)
        self.assertGreater(spam_gap(dict(level=23,tier="E"),dict(spam=100)),0)
