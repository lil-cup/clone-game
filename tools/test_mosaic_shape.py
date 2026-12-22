"""Проверки формы без запуска игры. Дополнительно можно передать снимок 11.1."""
import json
import sys
import unittest
from pathlib import Path

from mosaic_shape import shape


class Contours(unittest.TestCase):
    def test_silhouette(self):
        src = ["RRRR", "RBBR", "RBBR", "RRRR"]
        expanded = ["GGGWWW", "GRRRRW", "GRBBRW", "GRBBRW", "GRRRRW", "GGGWWW"]
        self.assertFalse(shape(src, expanded)["valid"])
        self.assertFalse(shape(src, expanded, "обод колеса")["valid"])

    def test_rim(self):
        wheel = ["..NNN..", ".NTBTN.", "NTBBBTN", "NBBYBBN", "NTBBBTN", ".NTBTN.", "..NNN.."]
        self.assertFalse(shape(wheel, wheel)["valid"])
        self.assertTrue(shape(wheel, wheel, "обод колеса")["valid"])
        arc = wheel[:4] + ["TTBBBTB", ".BTBTB.", "..TBT.."]
        self.assertTrue(shape(arc, arc)["valid"])

    def test_nested(self):
        rows = ["PPPPPPP", "PTTTTTP", "PTBBRTP", "PTBYRTP", "PTBRRTP", "PTTTTTP", "PPPPPPP"]
        check = shape(rows, rows)
        self.assertEqual(check["bands"], [1, 2])
        self.assertFalse(check["valid"])

    def test_pilot(self):
        if not BASELINE:
            self.skipTest("Передайте JSON 11.1 для проверки архива")
        items = json.loads(BASELINE.read_text())
        for name, rings in [("Апельсин", 1), ("Полярная ночь", 3), ("Огненный рубин", 3)]:
            rows = next(card["map"] for card in items if card["name"] == name)
            check = shape(rows, rows)
            self.assertFalse(check["valid"])
            self.assertEqual(check["bands"][:rings], list(range(1, rings+1)))


BASELINE = None
if __name__ == "__main__":
    if len(sys.argv) > 1:
        BASELINE = Path(sys.argv.pop(1))
    unittest.main()
