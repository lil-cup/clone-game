"""Regression checks for the chapter queue selector."""
import unittest
from unittest.mock import patch
from copy import deepcopy
import chapter_pipeline as p


def draft(offset):
    layouts = [dict(columns=[[dict(color='B', ammo=offset+s, hide=False)]]) for s in range(4)]
    return dict(job=dict(map=['B'],level=102),draft=[[dict(level=102),layouts,[offset]*4]],
                run=[[s,offset] for s in range(4)],control=[])


class Selection(unittest.TestCase):
    def test_seed_and_board_isolation(self):
        a,b=draft(10),draft(20)
        pool=list(p.combine_slots([a,b]))
        self.assertEqual(len(pool),14)
        for r in pool:
            for i,(slot,offset) in enumerate(r['run']):
                self.assertEqual(slot,i)
                self.assertEqual(r['draft'][0][2][slot],offset)
                self.assertEqual(r['draft'][0][1][slot]['columns'][0][0]['ammo'],offset+slot)
        for key,value in [('seconds',155),('map',['G']),('vault',dict(x=1,y=2))]:
            c=deepcopy(b)
            c['job'][key]=value
            self.assertFalse(list(p.combine_slots([a,c])))

    def test_no_duplicates(self):
        a,b=draft(10),draft(20)
        b['draft'][0][1][0]=a['draft'][0][1][1]
        for r in p.combine_slots([a,b]):
            self.assertEqual(len({p.cb.layout_key(e) for e in r['draft'][0][1]}),4)

    def test_review_is_not_release(self):
        from tempfile import TemporaryDirectory
        import json
        with TemporaryDirectory() as folder, patch.multiple(
                p,create=True,root=p.Path(folder),cards={102:dict(mechanics=[])}), \
                patch.object(p,'generate',return_value=[draft(10)]), \
                patch.object(p,'evaluate',return_value=dict(status='проверить',flags=['5 ячеек'])):
            p.execute(102)
            data=json.loads((p.Path(folder)/'102.json').read_text())
            self.assertIsNone(data['selected'])
            self.assertEqual(data['best_review'],0)

    def test_no_spam_regression(self):
        def score(r):
            new=r['run'][0][1]==20
            return dict(rank=(False,0 if new else 1),metrics=dict(reserve5=75 if new else 50,adaptive=60))
        a,b=draft(10),draft(20)
        with patch.object(p,'evaluate',score):
            self.assertIs(p.best_trial([a,b]),a)


if __name__=='__main__':
    unittest.main()
