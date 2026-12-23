#!/usr/bin/env python3
"""
Measures difficulty diagnostics on a GLYDO level JSON batch:
  - optimal_moves
  - one_move_exits (blocks that can exit on move 1)
  - branching_factor (legal moves from initial state)
  - trap_count (initial moves that either deadlock or cannot win within moves_max)
  - empty_pct (% of cells empty)
  - random_bot win rate & greedy_bot win rate (exit-first heuristic) within moves_max
"""

from __future__ import annotations

import argparse
import json
import random
from typing import Dict, List, Set, Tuple

from generate_levels import DIRS, Block, Gate, block_fits_exit_gate, solve_bfs


def legal_moves(
    width: int,
    height: int,
    pillars: Set[Tuple[int, int]],
    gates: List[Gate],
    b_colors: List[str],
    b_cells: List[Tuple[Tuple[int, int], ...]],
    b_locks: List[str | None],
    state: tuple,
) -> List[Tuple[int, str, int, tuple, bool]]:
    occ = set(pillars)
    n = len(b_cells)
    for i in range(n):
        pos = state[i]
        if pos is None:
            continue
        ox, oy = pos
        for cx, cy in b_cells[i]:
            occ.add((ox + cx, oy + cy))

    out = []
    for i in range(n):
        pos = state[i]
        if pos is None:
            continue
        ox, oy = pos
        cells = b_cells[i]
        color = b_colors[i]
        lock = b_locks[i]
        self_cells = [(ox + cx, oy + cy) for cx, cy in cells]
        for sc in self_cells:
            occ.discard(sc)
        for dname, dx, dy in DIRS:
            if lock == "x" and dy != 0:
                continue
            if lock == "y" and dx != 0:
                continue
            dist = 1
            while True:
                nx, ny = ox + dx * dist, oy + dy * dist
                ok = True
                for cx, cy in cells:
                    wx, wy = nx + cx, ny + cy
                    if wx < 0 or wx >= width or wy < 0 or wy >= height or (wx, wy) in occ:
                        ok = False
                        break
                if not ok:
                    break
                exits = block_fits_exit_gate(cells, (nx, ny), color, width, height, gates) is not None
                ns = list(state)
                ns[i] = None if exits else (nx, ny)
                out.append((i, dname, dist, tuple(ns), exits))
                if exits:
                    break
                dist += 1
        for sc in self_cells:
            occ.add(sc)
    return out


def analyze_level(lv: dict, n_trials: int = 200) -> dict:
    w, h = int(lv["width"]), int(lv["height"])
    pillars = {(int(x), int(y)) for x, y in lv["pillars"]}
    gates = [Gate(g["side"], int(g["start"]), int(g["length"]), g["color"]) for g in lv["gates"]]
    blocks = [
        Block(
            b["id"],
            b["color"],
            tuple((int(cx), int(cy)) for cx, cy in b["cells"]),
            (int(b["origin"][0]), int(b["origin"][1])),
            b.get("axis_lock"),
            b.get("inner_color"),
        )
        for b in lv["blocks"]
    ]
    b_colors = [b.color for b in blocks]
    b_cells = [b.cells for b in blocks]
    b_locks = [b.axis_lock for b in blocks]
    start = tuple(b.origin for b in blocks)
    moves_max = int(lv.get("moves_max", lv["par_moves"] + 3))
    opt = int(lv["optimal_moves"])

    occupied_cells = len(pillars) + sum(len(b.cells) for b in blocks)
    empty_pct = round(100.0 * (w * h - occupied_cells) / (w * h), 1)

    m1 = legal_moves(w, h, pillars, gates, b_colors, b_cells, b_locks, start)
    exit_block_ids = {m[0] for m in m1 if m[4]}
    branching = len(m1)

    # Random-walk bot & greedy (exit-first) bot
    rng = random.Random(5000 + int(lv["id"]))
    rand_wins = 0
    greedy_wins = 0
    for _ in range(n_trials):
        # Random walk
        st = start
        for _step in range(moves_max):
            ms = legal_moves(w, h, pillars, gates, b_colors, b_cells, b_locks, st)
            if not ms:
                break
            chosen = rng.choice(ms)
            st = chosen[3]
            if all(p is None for p in st):
                rand_wins += 1
                break
        # Greedy (always take an exit if available, else random)
        st = start
        for _step in range(moves_max):
            ms = legal_moves(w, h, pillars, gates, b_colors, b_cells, b_locks, st)
            if not ms:
                break
            exits = [m for m in ms if m[4]]
            chosen = rng.choice(exits) if exits else rng.choice(ms)
            st = chosen[3]
            if all(p is None for p in st):
                greedy_wins += 1
                break

    # Approximate dead-end / over-budget traps among first-move choices
    trap_count = 0
    checked_next = set()
    for _i, _d, _dist, ns, _ex in m1:
        if ns in checked_next:
            continue
        checked_next.add(ns)
        if all(p is None for p in ns):
            continue
        # Only check up to 12 distinct first-moves for speed
        if len(checked_next) > 12:
            break
        sub_blocks = [
            Block(blocks[j].bid, blocks[j].color, blocks[j].cells, ns[j], blocks[j].axis_lock)
            for j in range(len(blocks))
            if ns[j] is not None
        ]
        res = solve_bfs(w, h, pillars, gates, sub_blocks, max_states=1500, max_depth=max(1, moves_max - 1))
        if res is None:
            trap_count += 1

    return {
        "id": lv["id"],
        "size": f"{w}x{h}",
        "opt": opt,
        "moves_max": moves_max,
        "empty_pct": empty_pct,
        "one_move_exits": len(exit_block_ids),
        "branching": branching,
        "traps": trap_count,
        "rand_win_pct": round(100.0 * rand_wins / n_trials, 1),
        "greedy_win_pct": round(100.0 * greedy_wins / n_trials, 1),
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", type=str, default=r"D:\GLYDO\data\levels\levels_batch_01_50.json")
    ap.add_argument("--trials", type=int, default=120)
    args = ap.parse_args()
    with open(args.input, "r", encoding="utf-8") as f:
        doc = json.load(f)

    rows = [analyze_level(lv, args.trials) for lv in doc["levels"]]
    print("ID | Size | Opt | Max | Empty% | 1MvExit | Branch | Traps | RandWin% | GreedyWin%")
    print("-" * 82)
    for r in rows:
        print(f"{r['id']:2d} | {r['size']:4s} | {r['opt']:3d} | {r['moves_max']:3d} | {r['empty_pct']:5.1f}% | {r['one_move_exits']:7d} | {r['branching']:6d} | {r['traps']:5d} | {r['rand_win_pct']:7.1f}% | {r['greedy_win_pct']:9.1f}%")

    print("\nSUMMARY BY BAND:")
    for lo, hi in [(1, 5), (6, 15), (16, 30), (31, 50)]:
        sub = [r for r in rows if lo <= r["id"] <= hi]
        if not sub:
            continue
        print(
            f"  L{lo:02d}-L{hi:02d}: "
            f"avg_opt={sum(x['opt'] for x in sub)/len(sub):.1f}, "
            f"avg_empty={sum(x['empty_pct'] for x in sub)/len(sub):.1f}%, "
            f"avg_1mv_exit={sum(x['one_move_exits'] for x in sub)/len(sub):.2f}, "
            f"avg_branch={sum(x['branching'] for x in sub)/len(sub):.1f}, "
            f"avg_traps={sum(x['traps'] for x in sub)/len(sub):.2f}, "
            f"rand_win={sum(x['rand_win_pct'] for x in sub)/len(sub):.1f}%, "
            f"greedy_win={sum(x['greedy_win_pct'] for x in sub)/len(sub):.1f}%"
        )


if __name__ == "__main__":
    main()
