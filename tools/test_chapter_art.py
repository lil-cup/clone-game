"""Run with python3 tools/test_chapter_art.py /path/to/art.json."""
import json
import sys
import unittest
from collections import Counter
from pathlib import Path

from chapter_art import PALETTE, metrics, signature, similarity


class ArtTests(unittest.TestCase):
    def test_rim(self):
        self.assertTrue(metrics(['NNNN','NYYN','VYYV','VVVV'])['shell'])
        self.assertFalse(metrics(['NNNN','NYYN','NYYN','OOOO'])['shell'])
        self.assertEqual(metrics(['NNNN','NYYN','NYYN','NNNN'])['rings'],1)

    def test_neighbors(self):
        m = metrics(['TS','ST'])
        self.assertEqual((m['patch'],m['contacts']),(25,100))
        self.assertEqual(similarity(signature(['TS','ST']),signature(['GB','BG'])),1)

    def test_batch(self):
        self.assertEqual([c['level'] for c in batch],list(range(101,201)))
        self.assertEqual(len(set(tuple(c['map']) for c in batch)),100)
        self.assertEqual(sorted(Counter(c['family'] for c in batch).values()),[5]*10+[50])
        for c in batch:
            rows = c['map']
            self.assertNotIn('name',c)
            self.assertTrue(all(len(r)==len(rows) and set(r)<=set(PALETTE)|{'.'} for r in rows))
            for key,val in metrics(rows).items():
                self.assertEqual(c['after'][key],val)
            self.assertFalse(set(c['after']['flags']) & {'dominant','blocks','rings','shell','small'})
            self.assertLess(c['after']['closest'],c['level'])


if __name__ == '__main__':
    batch = json.loads(Path(sys.argv.pop(1)).read_text())
    unittest.main()
