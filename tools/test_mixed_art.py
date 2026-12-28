"""python3 tools/test_mixed_art.py /path/to/mixed.json"""
import json
import sys
import unittest
from collections import Counter
from pathlib import Path

import mixed_art as mix


class MixedTests(unittest.TestCase):
    def test_palette(self):
        for rows in ([], ['...'], ['WX'], ['WW','W']):
            with self.assertRaises(ValueError):
                mix.validate(rows)
        self.assertEqual(len(mix.validate(list(mix.art.PALETTE))),14)

    def test_schedule(self):
        self.assertEqual([c['level'] for c in batch],list(range(101,201)))
        self.assertEqual(Counter(c['family'] for c in batch),{k:len(v) for k,v in mix.GROUPS.items()})
        self.assertEqual(len({tuple(c['map']) for c in batch}),100)
        self.assertEqual({c['source'] for c in batch},set(sum(mix.GROUPS.values(),[])))
        for i in range(0,100,10):
            self.assertEqual(sum(c['family'] in mix.ABSTRACT for c in batch[i:i+10]),2)
        for i,c in enumerate(batch):
            for prior in batch[max(0,i-10):i]:
                self.assertFalse(any(c['source'] in t and prior['source'] in t for t in mix.TAGS))
            if i:
                self.assertNotEqual(c['family'],batch[i-1]['family'])

    def test_metrics(self):
        for c in batch:
            self.assertTrue(5<=len(mix.validate(c['map']))<=8)
            self.assertLess(c['after']['closest'],c['level'])
            for k,v in mix.art.metrics(c['map']).items():
                self.assertEqual(v,c['after'][k])
            self.assertLessEqual(set(c['after']['flags']),{'patch','bands'})


if __name__=='__main__':
    batch=json.loads(Path(sys.argv.pop(1)).read_text())
    unittest.main()
