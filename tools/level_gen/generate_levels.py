#!/usr/bin/env python3
"""
GLYDO Deterministic Level Generator & Exact BFS Solver (Levels 1-50 batch, scalable to 500).
Matches exact rules in scripts/board_controller.gd and scripts/level_manager.gd:
  - Colors: coral (red/circle), teal (diamond), amber (orange/triangle), indigo (blue/square), plum (magenta/plus)
  - One drag = slide 1..k free cells orthogonally = 1 move
  - When a block ends a slide flush against a matching-color gate with its full side inside [start, start+length), it exits immediately!
  - Win condition: all blocks cleared (blocks is empty)
  - Star rule: <= par_moves = 3 stars, <= par_moves + 3 = 2 stars, else 1 star
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import random
from collections import deque
from dataclasses import dataclass
from typing import Dict, List, Optional, Sequence, Set, Tuple

COLORS = ["coral", "teal", "amber", "indigo", "plum"]
COLOR_META = {
    "coral": ("red", "circle"),
    "teal": ("teal", "diamond"),
    "amber": ("orange", "triangle"),
    "indigo": ("blue", "square"),
    "plum": ("purple", "plus"),
}
SIDES = ["top", "bottom", "left", "right"]
DIRS = [
    ("R", 1, 0),
    ("L", -1, 0),
    ("D", 0, 1),
    ("U", 0, -1),
]

SHAPES = {
    "1x1": [(0, 0)],
    "2x1": [(0, 0), (1, 0)],
    "1x2": [(0, 0), (0, 1)],
    "3x1": [(0, 0), (1, 0), (2, 0)],
    "1x3": [(0, 0), (0, 1), (0, 2)],
    "2x2": [(0, 0), (1, 0), (0, 1), (1, 1)],
    "L3": [(0, 0), (0, 1), (1, 1)],
    "T4": [(0, 0), (1, 0), (2, 0), (1, 1)],
}


@dataclass(frozen=True)
class Gate:
    side: str
    start: int
    length: int
    color: str


@dataclass(frozen=True)
class Block:
    bid: str
    color: str
    cells: Tuple[Tuple[int, int], ...]
    origin: Tuple[int, int]
    axis_lock: Optional[str] = None
    inner_color: Optional[str] = None


def block_fits_exit_gate(
    cells: Tuple[Tuple[int, int], ...],
    origin: Tuple[int, int],
    color: str,
    width: int,
    height: int,
    gates: Sequence[Gate],
) -> Optional[Gate]:
    ox, oy = origin
    for g in gates:
        if g.color != color:
            continue
        if g.side == "left":
            if min(ox + cx for cx, _ in cells) == 0 and all(g.start <= oy + cy < g.start + g.length for _, cy in cells):
                return g
        elif g.side == "right":
            if max(ox + cx for cx, _ in cells) == width - 1 and all(g.start <= oy + cy < g.start + g.length for _, cy in cells):
                return g
        elif g.side == "top":
            if min(oy + cy for _, cy in cells) == 0 and all(g.start <= ox + cx < g.start + g.length for cx, _ in cells):
                return g
        elif g.side == "bottom":
            if max(oy + cy for _, cy in cells) == height - 1 and all(g.start <= ox + cx < g.start + g.length for cx, _ in cells):
                return g
    return None


def solve_bfs(
    width: int,
    height: int,
    pillars: Set[Tuple[int, int]],
    gates: Sequence[Gate],
    blocks: Sequence[Block],
    max_states: int = 25000,
    max_depth: int = 40,
) -> Optional[Tuple[int, List[List], int]]:
    """
    Returns (optimal_moves, solution_moves, states_explored) or None if unsolvable within budget.
    Each move in solution: [block_id, "U"|"D"|"L"|"R", distance_cells].
    """
    n = len(blocks)
    b_colors = [b.color for b in blocks]
    b_cells = [b.cells for b in blocks]
    b_locks = [b.axis_lock for b in blocks]
    b_ids = [b.bid for b in blocks]

    start_state = tuple(b.origin for b in blocks)
    if all(p is None for p in start_state):
        return (0, [], 1)

    q: deque = deque()
    q.append((start_state, 0))
    visited: Dict[tuple, Tuple[Optional[tuple], Optional[List]]] = {start_state: (None, None)}
    states = 0

    while q:
        state, depth = q.popleft()
        states += 1
        if states > max_states:
            return None
        if depth >= max_depth:
            continue

        # Build occupied set once per state
        occ: Set[Tuple[int, int]] = set(pillars)
        for i in range(n):
            pos = state[i]
            if pos is None:
                continue
            ox, oy = pos
            for cx, cy in b_cells[i]:
                occ.add((ox + cx, oy + cy))

        for i in range(n):
            pos = state[i]
            if pos is None:
                continue
            ox, oy = pos
            cells = b_cells[i]
            color = b_colors[i]
            lock = b_locks[i]

            # Remove current block's cells temporarily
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

                    # Check immediate exit on release (exact BoardController rule)
                    exits = block_fits_exit_gate(cells, (nx, ny), color, width, height, gates) is not None
                    new_state = list(state)
                    new_state[i] = None if exits else (nx, ny)
                    ns = tuple(new_state)

                    if ns not in visited:
                        move_rec = [b_ids[i], dname, dist]
                        visited[ns] = (state, move_rec)
                        if all(p is None for p in ns):
                            # Reconstruct shortest solution
                            path: List[List] = []
                            cur = ns
                            while cur is not None:
                                prev, mv = visited[cur]
                                if mv is not None:
                                    path.append(mv)
                                cur = prev
                            path.reverse()
                            return (depth + 1, path, states)
                        q.append((ns, depth + 1))

                    if exits:
                        # No need to slide past an exit-ready cell in the same drag
                        break
                    dist += 1

            for sc in self_cells:
                occ.add(sc)

    return None


def canonical_hash(width: int, height: int, pillars: Set[Tuple[int, int]], gates: Sequence[Gate], blocks: Sequence[Block]) -> str:
    payload = {
        "w": width,
        "h": height,
        "p": sorted(pillars),
        "g": sorted((g.side, g.start, g.length, g.color) for g in gates),
        "b": sorted((b.color, b.cells, b.origin) for b in blocks),
    }
    return hashlib.sha1(json.dumps(payload, separators=(",", ":")).encode("utf-8")).hexdigest()[:16]


def gates_overlap(gates: Sequence[Gate]) -> bool:
    used: Set[Tuple[str, int]] = set()
    for g in gates:
        for k in range(g.start, g.start + g.length):
            if (g.side, k) in used:
                return True
            used.add((g.side, k))
    return False


def place_gates_for_colors(
    rng: random.Random,
    width: int,
    height: int,
    needed: Dict[str, Tuple[int, int]],  # color -> (max_bw, max_bh)
) -> Optional[List[Gate]]:
    """Place non-overlapping gates covering every needed color's max footprint."""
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


def make_spec(level_id: int) -> Dict:
    is_boss = (level_id % 10 == 0)
    is_breather = (level_id % 5 == 0 and not is_boss)
    intro = None
    intro_booster = {4: "undo", 7: "hint", 10: "restart", 15: "hammer", 20: "swap", 25: "freeze"}.get(level_id)

    if level_id == 1:
        return dict(w=4, h=4, n_blocks=1, n_stones=0, shapes=["1x1"], colors=1, target_opt=(1, 1), time=0, slack=4, is_boss=False, is_breather=False, intro="basic_slide", intro_booster=intro_booster)
    if level_id == 2:
        return dict(w=4, h=4, n_blocks=2, n_stones=0, shapes=["1x1"], colors=1, target_opt=(2, 3), time=0, slack=4, is_boss=False, is_breather=False, intro=None, intro_booster=intro_booster)
    if level_id == 3:
        return dict(w=4, h=4, n_blocks=2, n_stones=0, shapes=["1x1", "2x1"], colors=2, target_opt=(2, 3), time=0, slack=4, is_boss=False, is_breather=False, intro="two_colors", intro_booster=intro_booster)
    if level_id == 5:
        intro = "blocking"
    if level_id == 8:
        intro = "stone"
    if level_id == 11:
        intro = "multi_goal"
    if level_id == 18:
        intro = "shape_2x1"
    if level_id == 41:
        intro = "board_5x5"

    if level_id <= 10:
        n_b = 2 if level_id <= 4 else (3 if level_id <= 9 else 3)
        n_s = 1 if level_id >= 8 else 0
        cols = 2 if level_id <= 7 else 2
        opt_lo, opt_hi = (2, 3) if level_id <= 4 else (3, 5)
        if is_boss:
            opt_lo, opt_hi = 4, 6
        return dict(w=4, h=4, n_blocks=n_b, n_stones=n_s, shapes=["1x1", "2x1", "1x2"], colors=cols, target_opt=(opt_lo, opt_hi), time=0, slack=4, is_boss=is_boss, is_breather=is_breather, intro=intro, intro_booster=intro_booster)

    if level_id <= 40:
        w, h = (4, 4) if level_id <= 22 else (5, 5)
        n_b = 3 if is_breather else (5 if is_boss else (3 if level_id <= 18 else 4))
        n_s = 0 if level_id < 16 else (1 if level_id < 28 else (2 if is_boss else 1))
        cols = 2 if level_id <= 15 else 3
        base_opt = 3 + (level_id - 10) // 6
        if is_breather:
            base_opt = max(2, base_opt - 1)
        elif is_boss:
            base_opt += 2
        shapes = ["1x1", "2x1", "1x2"] if level_id < 26 else ["1x1", "2x1", "1x2", "3x1"]
        slack = 3 if level_id <= 25 else 2
        return dict(w=w, h=h, n_blocks=n_b, n_stones=n_s, shapes=shapes, colors=cols, target_opt=(base_opt, base_opt + 3), time=0, slack=slack, is_boss=is_boss, is_breather=is_breather, intro=intro, intro_booster=intro_booster)

    # 41-50: 5x5 dense intro with stones & bars
    n_b = 4 if is_breather else (6 if is_boss else 5)
    n_s = 1 if is_breather else (3 if is_boss else 2)
    cols = 3 if level_id < 46 else 4
    base_opt = 5 + (level_id - 40) // 3
    if is_breather:
        base_opt = max(4, base_opt - 2)
    elif is_boss:
        base_opt += 2
    return dict(
        w=5, h=5, n_blocks=n_b, n_stones=n_s,
        shapes=["1x1", "2x1", "1x2", "3x1", "1x3"],
        colors=cols,
        target_opt=(base_opt, base_opt + 4),
        time=0,
        slack=2 if not is_boss else 2,
        is_boss=is_boss,
        is_breather=is_breather,
        intro=intro,
        intro_booster=intro_booster,
    )


def generate_candidate(rng: random.Random, spec: Dict) -> Optional[Tuple[Set[Tuple[int, int]], List[Gate], List[Block]]]:
    w, h = spec["w"], spec["h"]
    n_b = spec["n_blocks"]
    n_s = spec["n_stones"]
    shape_pool: List[str] = spec["shapes"]
    n_cols = spec["colors"]

    chosen_colors = COLORS[:n_cols]
    occ: Set[Tuple[int, int]] = set()
    pillars: Set[Tuple[int, int]] = set()

    # Place stones avoiding full row/column lockouts
    all_cells = [(x, y) for y in range(h) for x in range(w)]
    rng.shuffle(all_cells)
    for cell in all_cells:
        if len(pillars) >= n_s:
            break
        # Prefer interior stones on 4x4/5x5
        if n_s <= 2 and (cell[0] in (0, w - 1) and cell[1] in (0, h - 1)):
            continue
        pillars.add(cell)
        occ.add(cell)

    blocks: List[Block] = []
    needed: Dict[str, Tuple[int, int]] = {}
    for i in range(n_b):
        col = chosen_colors[i % len(chosen_colors)]
        placed = False
        for _ in range(40):
            sname = rng.choice(shape_pool)
            cells = tuple(SHAPES[sname])
            bw = max(cx for cx, _ in cells) + 1
            bh = max(cy for _, cy in cells) + 1
            ox = rng.randint(0, w - bw)
            oy = rng.randint(0, h - bh)
            if all((ox + cx, oy + cy) not in occ for cx, cy in cells):
                for cx, cy in cells:
                    occ.add((ox + cx, oy + cy))
                blocks.append(Block(f"block_{i + 1}", col, cells, (ox, oy)))
                prev_w, prev_h = needed.get(col, (1, 1))
                needed[col] = (max(prev_w, bw), max(prev_h, bh))
                placed = True
                break
        if not placed:
            return None

    # Require at least 1 empty cell
    if len(occ) >= w * h:
        return None

    gates = place_gates_for_colors(rng, w, h, needed)
    if gates is None:
        return None

    # No block may start already flush at a matching gate (no instant exit/win)
    for b in blocks:
        if block_fits_exit_gate(b.cells, b.origin, b.color, w, h, gates) is not None:
            return None

    return (pillars, gates, blocks)


def compute_tags(width: int, height: int, pillars: Set[Tuple[int, int]], gates: Sequence[Gate], blocks: Sequence[Block], opt_moves: int, time_limit: int) -> List[str]:
    tags: List[str] = []
    # Check if smashing any single block saves >= 1 move or simplifies board
    if len(blocks) >= 3 and opt_moves >= 4:
        for idx in range(len(blocks)):
            reduced = [b for j, b in enumerate(blocks) if j != idx]
            res = solve_bfs(width, height, pillars, gates, reduced, max_states=4000, max_depth=opt_moves)
            if res is not None and opt_moves - res[0] >= 2:
                tags.append("hammer_friendly")
                break
    if time_limit > 0 and time_limit <= int(opt_moves * 4.5 + 15):
        tags.append("time_tight")
    if opt_moves >= 5 and len(blocks) >= 4:
        tags.append("trap")
    return tags


def generate_batch(start_id: int, end_id: int, out_path: str) -> Dict:
    levels: List[Dict] = []
    seen_hashes: Set[str] = set()
    rejected = 0

    for lvl_id in range(start_id, end_id + 1):
        spec = make_spec(lvl_id)
        rng = random.Random(1000 + lvl_id)
        opt_lo, opt_hi = spec["target_opt"]
        best_cand = None
        best_score_dist = 9999

        tries = 220 if lvl_id >= 10 else 160
        for _ in range(tries):
            cand = generate_candidate(rng, spec)
            if cand is None:
                rejected += 1
                continue
            pillars, gates, blocks = cand
            h_val = canonical_hash(spec["w"], spec["h"], pillars, gates, blocks)
            if h_val in seen_hashes:
                rejected += 1
                continue

            sol = solve_bfs(spec["w"], spec["h"], pillars, gates, blocks, max_states=18000, max_depth=max(12, opt_hi + 4))
            if sol is None:
                rejected += 1
                continue
            opt_moves, path, states = sol
            if opt_moves < opt_lo or opt_moves > opt_hi:
                # Keep closest fallback just in case
                dist = min(abs(opt_moves - opt_lo), abs(opt_moves - opt_hi))
                if dist < best_score_dist and opt_moves >= 1:
                    best_score_dist = dist
                    best_cand = (pillars, gates, blocks, opt_moves, path, states, h_val)
                rejected += 1
                continue

            best_cand = (pillars, gates, blocks, opt_moves, path, states, h_val)
            best_score_dist = 0
            break

        if best_cand is None:
            raise RuntimeError(f"Failed to generate valid solvable level {lvl_id}")

        pillars, gates, blocks, opt_moves, path, states, h_val = best_cand
        seen_hashes.add(h_val)

        par_moves = opt_moves + spec["slack"]
        if lvl_id <= 10:
            time_limit = 0  # Infinite/untimed tutorial
        else:
            time_limit = int(round((opt_moves * 4.0 + 35.0) / 5.0) * 5)
            time_limit = max(45, min(120, time_limit))
            if spec["is_boss"]:
                time_limit = max(45, time_limit - 10)

        diff = round(min(10.0, 0.8 + opt_moves * 0.42 + len(blocks) * 0.30 + len(pillars) * 0.35 + (1.0 if spec["is_boss"] else 0.0)), 2)
        tags = compute_tags(spec["w"], spec["h"], pillars, gates, blocks, opt_moves, time_limit)

        goals_map: Dict[str, int] = {}
        for b in blocks:
            goals_map[b.color] = goals_map.get(b.color, 0) + 1
        goals = [
            {"color": c, "shape": COLOR_META[c][1], "need": cnt}
            for c, cnt in sorted(goals_map.items())
        ]

        level_obj = {
            "id": lvl_id,
            "width": spec["w"],
            "height": spec["h"],
            "time_limit": time_limit,
            "par_moves": par_moves,
            "moves_max": par_moves + 3,
            "stars_thresholds": [par_moves, par_moves + 3],
            "optimal_moves": opt_moves,
            "solver_states": states,
            "difficulty": diff,
            "boss": bool(spec["is_boss"]),
            "breather": bool(spec["is_breather"]),
            "tags": tags,
            "intro": spec["intro"],
            "intro_booster": spec["intro_booster"],
            "layout_hash": h_val,
            "pillars": [[px, py] for px, py in sorted(pillars)],
            "gates": [
                {"side": g.side, "start": g.start, "length": g.length, "color": g.color}
                for g in gates
            ],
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
            "goals": goals,
            "solution": path,
        }
        levels.append(level_obj)
        print(f"L{lvl_id:03d}: {spec['w']}x{spec['h']} blocks={len(blocks)} stones={len(pillars)} opt={opt_moves} par={par_moves} diff={diff} states={states} tags={tags}")

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    doc = {
        "schema_version": 1,
        "batch": f"{start_id}-{end_id}",
        "total_levels": len(levels),
        "rejected_candidates": rejected,
        "levels": levels,
    }
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(doc, f, indent=2)
    return doc


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--start", type=int, default=1)
    ap.add_argument("--end", type=int, default=50)
    ap.add_argument("--out", type=str, default=r"D:\GLYDO\data\levels\levels_batch_01_50.json")
    args = ap.parse_args()
    doc = generate_batch(args.start, args.end, args.out)
    print(f"\nDONE: Generated {doc['total_levels']} levels -> {args.out} (rejected candidates: {doc['rejected_candidates']})")


if __name__ == "__main__":
    main()
