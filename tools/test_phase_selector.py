import json
import sys
import unittest
from copy import deepcopy
from pathlib import Path
import phase_selector as ps


class TestPhase(unittest.TestCase):
    def test_invariants(self):
        for result in results:
            source=cards[result['level']-1]
            candidate=dict(source,layouts=result['layouts'])
            ps.guard(source,candidate)
            bad=deepcopy(candidate)
            bad['layouts'][0]['columns'][0][0]['ammo']+=1
            with self.assertRaises(ValueError):
                ps.guard(source,bad)
            with self.assertRaises(ValueError):
                ps.guard(source,dict(candidate,map=[]))

    def test_runs(self):
        for result in results:
            for tag in ('before','after'):
                part=result[tag]
                ps.cb.validate_runs(part['runs'],mode,list(range(4)),full=True)
                self.assertEqual(ps.cb.metrics(part['runs']),part['metrics'])
                self.assertEqual(len(part['trace']),4)
                for _,_,_,stats in part['trace']:
                    raw,windows,outcome=stats[0]
                    self.assertEqual(len(windows),5)
                    if outcome=='clear':
                        self.assertTrue(all(w['samples'] for w in windows))
                    for w in windows:
                        self.assertTrue(0<=w['peak']<=5)
                        self.assertLessEqual(w['found'],w['samples'])

    def test_selection(self):
        for result in results:
            source=cards[result['level']-1]
            for t in ps.variants(source,result['before']['trace'],10):
                copy=deepcopy(source)
                copy['layouts'][t['slot']]=t['entry']
                ps.guard(source,copy)


if __name__=='__main__':
    mode=sys.argv[1]
    ps.cb.ROUNDS["holdout"]=(10,[18,22,24,32,38])
    cards=json.loads(Path(sys.argv[2]).read_text())
    results=[json.loads(Path(f).read_text()) for f in sys.argv[3:]]
    assert results
    unittest.main(argv=[sys.argv[0]])
