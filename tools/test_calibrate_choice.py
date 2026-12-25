import json
import unittest
from unittest.mock import Mock

from calibrate_choice import OUTPUT, player_log, validate, verdict, wilson


class ChoiceTests(unittest.TestCase):
    def test_inclusive(self):
        for x in (30, 40):
            self.assertEqual(verdict(dict(pct=x, upper=x), (30, 40)), "в диапазоне")
        self.assertEqual(verdict(dict(pct=40.5, upper=40.5), (30, 40)), "выше")
        self.assertEqual(verdict(dict(pct=0, upper=0), (5, 10)), "ниже")

    def test_limit_is_not_loss(self):
        self.assertEqual(verdict(dict(pct=4, upper=12), (0, 5)), "неопределённо из-за лимитов")

    def test_wilson(self):
        self.assertLess(wilson(0, 400)[1], 1)
        low, high = wilson(162, 400)
        self.assertLess(low, 40)
        self.assertGreater(high, 40)

    def test_missing_and_duplicate(self):
        games = json.loads(OUTPUT.read_text())[0]["games"]
        validate(games)
        with self.assertRaises(ValueError):
            validate(games[:-1])
        with self.assertRaises(ValueError):
            validate(games[:-1]+games[:1])

    def test_player(self):
        p = Mock()
        p.read_text.return_value = '[33,1,20,10,5,4,2,"clear"]'
        self.assertEqual(player_log(p)["full_pct"], 50)
        p.read_text.return_value = '[33,1,2,1,1,0,0,"unfinished"]'
        self.assertIsNone(player_log(p)["full_pct"])
        p.read_text.return_value = '[33,1,2,1,1,0,0,"smoke"]'
        with self.assertRaises(ValueError):
            player_log(p)
