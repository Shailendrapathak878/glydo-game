import json
from pathlib import Path
import unittest

from tools.level_generator import (
    generate_daily_puzzle,
    solve_level_bfs,
    validate_level_schema,
)


class TestLevelGenerator(unittest.TestCase):
    def test_curated_levels_valid_and_solvable(self) -> None:
        data = json.loads(Path("levels/level_data.json").read_text(encoding="utf-8"))
        self.assertGreaterEqual(len(data["levels"]), 12)
        for lvl in data["levels"]:
            self.assertEqual(validate_level_schema(lvl), [], f"Level {lvl['id']} schema failed")
            bfs_min = solve_level_bfs(lvl)
            self.assertIsNotNone(bfs_min, f"Level {lvl['id']} is unsolvable")
            self.assertEqual(bfs_min, lvl["par_moves"])

    def test_overlap_and_bounds_rejected(self) -> None:
        bad = {
            "id": 999,
            "width": 4,
            "height": 4,
            "time_limit": 0,
            "par_moves": 1,
            "pillars": [[1, 1]],
            "gates": [{"side": "right", "start": 0, "length": 1, "color": "coral"}],
            "blocks": [
                {"id": "b1", "color": "coral", "origin": [1, 1], "cells": [[0, 0]]},
            ],
        }
        errs = validate_level_schema(bad)
        self.assertTrue(any("overlaps" in e for e in errs))

    def test_daily_determinism(self) -> None:
        a = generate_daily_puzzle("2026-12-20")
        b = generate_daily_puzzle("2026-12-20")
        self.assertEqual(a, b)
        self.assertEqual(validate_level_schema(a), [])
        self.assertIsNotNone(solve_level_bfs(a))


if __name__ == "__main__":
    unittest.main()
