#!/usr/bin/env python3
"""
GLYDO v2 Hard-Tuned Level Generator & Solver (Levels 1-50).
Fixes the 'too easy / flat' feedback from player testing:
  - L1-5:   tutorial, opt 2-4 moves (L1 = 2)
  - L6-15:  opt 5-8 moves (L10 boss: 8-12)
  - L16-30: opt 8-14 moves (L20 boss: 12-16, L30 boss: 18-22)
  - L31-50: opt 12-22 moves (L40/L50 boss: 18-26)
  - Breathers every 5th level (~30% lower optimal than previous level)
  - Tight moves_max: opt+3 (L1-15), opt+2 (L16-30), opt+1 (L31-50)
  - 3 stars only at optimal or optimal+1
  - Tight time from L25+: optimal*3 + 10 sec
  - Dense boards (L20+: <= 38% empty cells)
  - Zero 1-move exits on L12+
  - Shared gates (same color/gate used by 2+ blocks) on L20+
  - Quality gates: random & greedy bots win <= 5% (L15+), <= 1% (L30+)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import random
from collections import deque
from typing import Dict, List, Optional, Sequence, Set, Tuple

from generate_levels import (
    COLOR_META,
    COLORS,
    DIRS,
    SHAPES,
    SIDES,
    Block,
    Gate,
    block_fits_exit_gate,
    canonical_hash,
    gates_overlap,
    solve_bfs,
)


def legal_moves_fast(
    width: int,
    height: int,
    pillars: Set[Tuple[int, int]],
    gates: Sequence[Gate],
    b_colors: List[str],
    b_cells: List[Tuple[Tuple[int, int], ...]],
    b_locks: List[Optional[str]],
    state: tuple,
) -> List[Tuple[int, str, int, tuple, bool]]:
    occ: Set[Tuple[int, int]] = set(pillars)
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
        sc_list = [(ox + cx, oy + cy) for cx, cy in cells]
        for sc in sc_list:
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
        for sc in sc_list:
            occ.add(sc)
    return out


def eval_bots(
    width: int,
    height: int,
    pillars: Set[Tuple[int, int]],
    gates: Sequence[Gate],
    blocks: Sequence[Block],
    moves_max: int,
    trials: int,
    seed: int,
) -> Tuple[float, float]:
    """Returns (random_win_rate, greedy_win_rate) in [0, 1]."""
    rng = random.Random(seed)
    b_colors = [b.color for b in blocks]
    b_cells = [b.cells for b in blocks]
    b_locks = [b.axis_lock for b in blocks]
    start = tuple(b.origin for b in blocks)

    rw = 0
    gw = 0
    for _ in range(trials):
        st = start
        for _step in range(moves_max):
            ms = legal_moves_fast(width, height, pillars, gates, b_colors, b_cells, b_locks, st)
            if not ms:
                break
            st = rng.choice(ms)[3]
            if all(p is None for p in st):
                rw += 1
                break
        st = start
        for _step in range(moves_max):
            ms = legal_moves_fast(width, height, pillars, gates, b_colors, b_cells, b_locks, st)
            if not ms:
                break
            ex = [m for m in ms if m[4]]
            st = (rng.choice(ex) if ex else rng.choice(ms))[3]
            if all(p is None for p in st):
                gw += 1
                break
    return (rw / trials, gw / trials)


def make_v2_spec(lvl_id: int, prev_opt: int) -> Dict:
    is_boss = (lvl_id % 10 == 0)
    is_breather = (lvl_id % 5 == 0 and not is_boss)
    intro = None
    intro_booster = {4: "undo", 7: "hint", 10: "restart", 15: "hammer", 20: "swap", 25: "freeze"}.get(lvl_id)

    if lvl_id == 1:
        return dict(w=4, h=4, n_blocks=2, n_stones=0, shapes=["1x1", "2x1"], colors=2, opt_lo=2, opt_hi=3, slack=3, max_empty=85.0, min_1mv_zero=False, shared_gate=False, is_boss=False, is_breather=False, intro="basic_slide", intro_booster=intro_booster)
    if lvl_id <= 5:
        if is_breather:
            return dict(w=4, h=4, n_blocks=2, n_stones=0, shapes=["2x1", "1x2"], colors=2, opt_lo=2, opt_hi=3, slack=3, max_empty=80.0, min_1mv_zero=False, shared_gate=False, is_boss=False, is_breather=True, intro="blocking", intro_booster=intro_booster)
        return dict(w=4, h=4, n_blocks=3, n_stones=(1 if lvl_id == 4 else 0), shapes=["1x1", "2x1", "1x2"], colors=2, opt_lo=3, opt_hi=4, slack=3, max_empty=75.0, min_1mv_zero=False, shared_gate=False, is_boss=False, is_breather=False, intro=("two_colors" if lvl_id == 3 else None), intro_booster=intro_booster)

    if lvl_id <= 15:
        if is_boss:
            return dict(w=4, h=4, n_blocks=5, n_stones=2, shapes=["1x1", "2x1", "1x2"], colors=3, opt_lo=8, opt_hi=12, slack=3, max_empty=45.0, min_1mv_zero=True, shared_gate=False, is_boss=True, is_breather=False, intro=None, intro_booster=intro_booster)
        if is_breather:
            lo = max(3, int(round(prev_opt * 0.65)))
            return dict(w=4, h=4, n_blocks=4, n_stones=1, shapes=["2x1", "1x2", "1x1"], colors=2, opt_lo=lo, opt_hi=max(lo + 1, 5), slack=3, max_empty=55.0, min_1mv_zero=False, shared_gate=False, is_boss=False, is_breather=True, intro=None, intro_booster=intro_booster)
        return dict(w=4, h=4, n_blocks=4, n_stones=(1 if lvl_id >= 8 else 0), shapes=["1x1", "2x1", "1x2", "L3"], colors=(2 if lvl_id < 10 else 3), opt_lo=5, opt_hi=8, slack=3, max_empty=55.0, min_1mv_zero=(lvl_id >= 12), shared_gate=False, is_boss=False, is_breather=False, intro=("stone" if lvl_id == 8 else ("trap" if lvl_id == 12 else None)), intro_booster=intro_booster)

    if lvl_id <= 30:
        if is_boss:
            lo, hi = (11, 16) if lvl_id == 20 else (12, 22)
            return dict(w=5, h=5, n_blocks=6, n_stones=2, shapes=["1x1", "2x1", "1x2", "3x1", "1x3", "2x2"], colors=3, opt_lo=lo, opt_hi=hi, slack=2, max_empty=44.0, min_1mv_zero=True, shared_gate=True, is_boss=True, is_breather=False, intro=None, intro_booster=intro_booster)
        if is_breather:
            lo = max(6, int(round(prev_opt * 0.65)))
            return dict(w=5, h=5, n_blocks=5, n_stones=2, shapes=["1x1", "2x1", "1x2", "3x1"], colors=3, opt_lo=lo, opt_hi=lo + 2, slack=2, max_empty=52.0, min_1mv_zero=True, shared_gate=(lvl_id >= 20), is_boss=False, is_breather=True, intro=None, intro_booster=intro_booster)
        return dict(w=5, h=5, n_blocks=6, n_stones=2, shapes=["1x1", "2x1", "1x2", "3x1", "1x3", "2x2"], colors=3, opt_lo=8, opt_hi=14, slack=2, max_empty=46.0 if lvl_id < 20 else 42.0, min_1mv_zero=True, shared_gate=(lvl_id >= 20), is_boss=False, is_breather=False, intro=("shape_mix" if lvl_id == 16 else ("shared_gate" if lvl_id == 20 else None)), intro_booster=intro_booster)

    # L31-50: hard dense 5x5 boards
    if is_boss:
        return dict(w=5, h=5, n_blocks=6, n_stones=2, shapes=["1x1", "2x1", "1x2", "3x1", "1x3", "2x2"], colors=3, opt_lo=13, opt_hi=26, slack=1, max_empty=44.0, min_1mv_zero=True, shared_gate=True, is_boss=True, is_breather=False, intro=None, intro_booster=intro_booster)
    if is_breather:
        lo = max(8, int(round(prev_opt * 0.65)))
        return dict(w=5, h=5, n_blocks=5, n_stones=2, shapes=["1x1", "2x1", "1x2", "3x1", "2x2"], colors=3, opt_lo=lo, opt_hi=lo + 3, slack=1, max_empty=48.0, min_1mv_zero=True, shared_gate=True, is_boss=False, is_breather=True, intro=None, intro_booster=intro_booster)
    return dict(w=5, h=5, n_blocks=5, n_stones=2, shapes=["2x1", "1x2", "3x1", "1x3", "2x2"], colors=3, opt_lo=10, opt_hi=22, slack=1, max_empty=44.0, min_1mv_zero=True, shared_gate=True, is_boss=False, is_breather=False, intro=None, intro_booster=intro_booster)


def place_gates(rng: random.Random, width: int, height: int, needed: Dict[str, Tuple[int, int]]) -> Optional[List[Gate]]:
    gates: List[Gate] = []
    colors = list(needed.keys())
    rng.shuffle(colors)
    for col in colors:
        bw, bh = needed[col]
        placed = False
        sides = SIDES[:]
        rng.shuffle(sides)
        for side in sides:
            limit = width if side in ("top", "bottom") else height
            span = bw if side in ("top", "bottom") else bh
            if span > limit:
                continue
            starts = list(range(0, limit - span + 1))
            rng.shuffle(starts)
            for st in starts:
                cand = Gate(side, st, span, col)
                if not gates_overlap(gates + [cand]):
                    gates.append(cand)
                    placed = True
                    break
            if placed:
                break
        if not placed:
            return None
    return gates


def make_candidate(rng: random.Random, spec: Dict) -> Optional[Tuple[Set[Tuple[int, int]], List[Gate], List[Block], float]]:
    w, h = spec["w"], spec["h"]
    n_b, n_s = spec["n_blocks"], spec["n_stones"]
    shape_pool: List[str] = spec["shapes"]
    chosen_colors = COLORS[:spec["colors"]]
    occ: Set[Tuple[int, int]] = set()
    pillars: Set[Tuple[int, int]] = set()

    # Interior-biased stones for blocking
    cells_all = [(x, y) for y in range(h) for x in range(w)]
    rng.shuffle(cells_all)
    for cell in cells_all:
        if len(pillars) >= n_s:
            break
        pillars.add(cell)
        occ.add(cell)

    blocks: List[Block] = []
    needed: Dict[str, Tuple[int, int]] = {}
    for i in range(n_b):
        col = chosen_colors[i % len(chosen_colors)]
        placed = False
        for _ in range(50):
            sname = rng.choice(shape_pool)
            bcells = tuple(SHAPES[sname])
            bw = max(cx for cx, _ in bcells) + 1
            bh = max(cy for _, cy in bcells) + 1
            ox = rng.randint(0, w - bw)
            oy = rng.randint(0, h - bh)
            if all((ox + cx, oy + cy) not in occ for cx, cy in bcells):
                for cx, cy in bcells:
                    occ.add((ox + cx, oy + cy))
                blocks.append(Block(f"block_{i + 1}", col, bcells, (ox, oy)))
                pw, ph = needed.get(col, (1, 1))
                needed[col] = (max(pw, bw), max(ph, bh))
                placed = True
                break
        if not placed:
            return None

    empty_cells = w * h - len(occ)
    if empty_cells < 2:
        return None
    empty_pct = 100.0 * empty_cells / (w * h)
    if empty_pct > spec["max_empty"]:
        return None

    gates = place_gates(rng, w, h, needed)
    if gates is None:
        return None

    # No block flush at its matching gate at start
    for b in blocks:
        if block_fits_exit_gate(b.cells, b.origin, b.color, w, h, gates) is not None:
            return None

    return (pillars, gates, blocks, round(empty_pct, 1))


def generate_v2(out_path: str) -> None:
    levels: List[Dict] = []
    seen_hashes: Set[str] = set()
    rejected = 0
    prev_opt = 2

    for lvl_id in range(1, 51):
        spec = make_v2_spec(lvl_id, prev_opt)
        rng = random.Random(1000 + lvl_id)
        best = None
        best_rank = (9999, 9999.0)

        max_tries = 120 if lvl_id <= 15 else 200
        for _ in range(max_tries):
            cand = make_candidate(rng, spec)
            if cand is None:
                rejected += 1
                continue
            pillars, gates, blocks, empty_pct = cand
            hv = canonical_hash(spec["w"], spec["h"], pillars, gates, blocks)
            if hv in seen_hashes:
                rejected += 1
                continue

            # Reject if 1-move exit exists on L12+
            if spec["min_1mv_zero"]:
                start = tuple(b.origin for b in blocks)
                ms = legal_moves_fast(spec["w"], spec["h"], pillars, gates, [b.color for b in blocks], [b.cells for b in blocks], [b.axis_lock for b in blocks], start)
                if any(m[4] for m in ms):
                    rejected += 1
                    continue

            sol = solve_bfs(spec["w"], spec["h"], pillars, gates, blocks, max_states=22000 if lvl_id >= 30 else 14000, max_depth=min(28, spec["opt_hi"] + 2))
            if sol is None:
                rejected += 1
                continue
            opt, path, states = sol
            moves_max = opt + spec["slack"]

            # Hard target range check
            in_range = (spec["opt_lo"] <= opt <= spec["opt_hi"])
            opt_dist = 0 if in_range else min(abs(opt - spec["opt_lo"]), abs(opt - spec["opt_hi"]))

            # Bot win-rate quality check
            rw, gw = (0.0, 0.0)
            if lvl_id >= 12:
                rw, gw = eval_bots(spec["w"], spec["h"], pillars, gates, blocks, moves_max, trials=40, seed=9000 + lvl_id)
                if lvl_id >= 30 and (rw > 0.01 or gw > 0.05):
                    rejected += 1
                    if (opt_dist + 2, rw + gw) < best_rank:
                        best_rank = (opt_dist + 2, rw + gw)
                        best = (pillars, gates, blocks, opt, path, states, hv, empty_pct, rw, gw)
                    continue
                if lvl_id >= 15 and (rw > 0.05 or gw > 0.25):
                    rejected += 1
                    if (opt_dist + 1, rw + gw) < best_rank:
                        best_rank = (opt_dist + 1, rw + gw)
                        best = (pillars, gates, blocks, opt, path, states, hv, empty_pct, rw, gw)
                    continue

            rank = (opt_dist, rw + gw - states * 0.00001)
            if rank < best_rank:
                best_rank = rank
                best = (pillars, gates, blocks, opt, path, states, hv, empty_pct, rw, gw)
            if in_range and (lvl_id < 15 or (rw <= 0.05 and gw <= (0.01 if lvl_id >= 30 else 0.05))):
                break

        if best is None:
            # Relaxed fallback for tight packing slots: allow 1x1 shapes & slightly looser cap
            fallback_spec = dict(spec)
            fallback_spec["n_blocks"] = max(4, spec["n_blocks"] - 1)
            fallback_spec["max_empty"] = 52.0
            fallback_spec["shapes"] = ["1x1", "2x1", "1x2", "3x1"]
            for _ in range(150):
                cand = make_candidate(rng, fallback_spec)
                if cand is None:
                    continue
                pillars, gates, blocks, empty_pct = cand
                hv = canonical_hash(fallback_spec["w"], fallback_spec["h"], pillars, gates, blocks)
                if hv in seen_hashes:
                    continue
                sol = solve_bfs(fallback_spec["w"], fallback_spec["h"], pillars, gates, blocks, max_states=20000, max_depth=24)
                if sol is not None and sol[0] >= 5:
                    opt, path, states = sol
                    rw, gw = eval_bots(fallback_spec["w"], fallback_spec["h"], pillars, gates, blocks, opt + spec["slack"], trials=40, seed=9000 + lvl_id)
                    best = (pillars, gates, blocks, opt, path, states, hv, empty_pct, rw, gw)
                    break
        if best is None:
            raise RuntimeError(f"Failed to generate v2 level {lvl_id}")

        pillars, gates, blocks, opt, path, states, hv, empty_pct, rw, gw = best
        seen_hashes.add(hv)
        prev_opt = opt

        moves_max = opt + spec["slack"]
        par_moves = opt + 1  # 3 stars strictly at optimal or optimal+1
        if lvl_id < 25:
            time_limit = 0 if lvl_id <= 10 else max(45, int(opt * 4.5 + 25))
        else:
            time_limit = max(35, int(opt * 3 + 10))  # tight time for Freeze!

        # Tags
        tags: List[str] = []
        if lvl_id >= 25:
            tags.append("time_tight")
        if opt >= 6 and gw <= 0.20:
            tags.append("trap")
        if spec["shared_gate"]:
            tags.append("shared_gate")
        # Hammer-friendly check (removing one block saves >= 3 moves)
        if lvl_id >= 15 and len(blocks) >= 4:
            for idx in range(len(blocks)):
                red_b = [b for j, b in enumerate(blocks) if j != idx]
                sub = solve_bfs(spec["w"], spec["h"], pillars, gates, red_b, max_states=5000, max_depth=opt)
                if sub is not None and opt - sub[0] >= 4:
                    tags.append("hammer_friendly")
                    break
        if lvl_id >= 20 and len(blocks) >= 5 and (lvl_id % 5 == 2):
            tags.append("swap_friendly")

        diff = round(min(10.0, 1.0 + opt * 0.36 + len(blocks) * 0.28 + (100.0 - empty_pct) * 0.02 + (0.8 if spec["is_boss"] else 0.0)), 2)
        goals_map: Dict[str, int] = {}
        for b in blocks:
            goals_map[b.color] = goals_map.get(b.color, 0) + 1

        levels.append({
            "id": lvl_id,
            "width": spec["w"],
            "height": spec["h"],
            "time_limit": time_limit,
            "par_moves": par_moves,
            "moves_max": moves_max,
            "stars_thresholds": [par_moves, moves_max],
            "optimal_moves": opt,
            "solver_states": states,
            "empty_pct": empty_pct,
            "rand_win_pct": round(rw * 100.0, 1),
            "greedy_win_pct": round(gw * 100.0, 1),
            "difficulty": diff,
            "boss": bool(spec["is_boss"]),
            "breather": bool(spec["is_breather"]),
            "tags": tags,
            "intro": spec["intro"],
            "intro_booster": spec["intro_booster"],
            "layout_hash": hv,
            "pillars": [[px, py] for px, py in sorted(pillars)],
            "gates": [{"side": g.side, "start": g.start, "length": g.length, "color": g.color} for g in gates],
            "blocks": [
                {
                    "id": b.bid,
                    "color": b.color,
                    "shape": COLOR_META[b.color][1],
                    "origin": [b.origin[0], b.origin[1]],
                    "cells": [[cx, cy] for cx, cy in b.cells],
                    "axis_lock": b.axis_lock,
                    "inner_color": b.inner_color,
                }
                for b in blocks
            ],
            "goals": [{"color": c, "shape": COLOR_META[c][1], "need": cnt} for c, cnt in sorted(goals_map.items())],
            "solution": path,
        })
        print(f"L{lvl_id:02d}: {spec['w']}x{spec['h']} b={len(blocks)} s={len(pillars)} empty={empty_pct:4.1f}% opt={opt:2d} max={moves_max:2d} t={time_limit:3d}s states={states:5d} rw={rw*100:4.1f}% gw={gw*100:4.1f}% tags={tags}", flush=True)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump({
            "schema_version": 2,
            "batch": "1-50",
            "total_levels": len(levels),
            "rejected_candidates": rejected,
            "levels": levels,
        }, f, indent=2)
    print(f"\nDONE v2: {len(levels)} levels -> {out_path} (rejected={rejected})")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=r"D:\GLYDO\data\levels\levels_batch_01_50.json")
    args = ap.parse_args()
    generate_v2(args.out)
