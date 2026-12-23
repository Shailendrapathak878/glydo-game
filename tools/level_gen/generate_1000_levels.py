#!/usr/bin/env python3
"""
GLYDO 1000-Level Generator (L13-L1000, preserving curated L1-L12 in levels/level_data.json).
Writes 20 packs of 50 levels to data/levels/packs/pack_001_050.json .. pack_951_1000.json.

Features requested by user:
- NO hard moves_max failure in Campaign (stars awarded by moves vs par_moves).
- Rich polyomino shapes: 1x1, 2x1, 1x2, 3x1, 1x3, 2x2 (RECTANGLE),
  L3, L4, L4_r (L), TRI3 (TRIANGLE corner), T4, T4_u (T), STAR5 (STAR cross/plus).
- Adjustable board sizes per level (4x5 -> 5x5 -> 5x6 -> 6x6 -> 6x7 -> 7x7 -> 7x8 -> 8x8).
- Dynamic stone counts scaled by difficulty (never fixed!).
- Progressive difficulty curve with twists (axis_lock blocks, breather every 5th, boss every 10th,
  multi-color gates, tighter timers on higher tiers).
- Every level's solution is mathematically verified by exact forward replay matching BoardController.
"""

from __future__ import annotations

import json
import os
import random
from collections import Counter
from typing import Dict, List, Optional, Sequence, Set, Tuple

COLORS = ["coral", "teal", "amber", "indigo", "plum"]
SIDES = ["top", "bottom", "left", "right"]
DIR_VEC = {"R": (1, 0), "L": (-1, 0), "D": (0, 1), "U": (0, -1)}
OPPOSITE_DIR = {"R": "L", "L": "R", "D": "U", "U": "D"}

SHAPES: Dict[str, List[Tuple[int, int]]] = {
    # Rectangles
    "1x1": [(0, 0)],
    "2x1": [(0, 0), (1, 0)],
    "1x2": [(0, 0), (0, 1)],
    "3x1": [(0, 0), (1, 0), (2, 0)],
    "1x3": [(0, 0), (0, 1), (0, 2)],
    "2x2": [(0, 0), (1, 0), (0, 1), (1, 1)],
    # L shapes
    "L3": [(0, 0), (0, 1), (1, 1)],
    "L4": [(0, 0), (0, 1), (0, 2), (1, 2)],
    "L4_r": [(0, 0), (1, 0), (0, 1), (0, 2)],
    # Triangle-corner (3-cell)
    "TRI3": [(1, 0), (0, 1), (1, 1)],
    # T shapes
    "T4": [(0, 0), (1, 0), (2, 0), (1, 1)],
    "T4_u": [(1, 0), (0, 1), (1, 1), (2, 1)],
    # Star / Plus 5-cell polyomino
    "STAR5": [(1, 0), (0, 1), (1, 1), (2, 1), (1, 2)],
}

SHAPE_CATEGORY = {
    "1x1": "RECT", "2x1": "RECT", "1x2": "RECT", "3x1": "RECT", "1x3": "RECT", "2x2": "RECT",
    "L3": "L", "L4": "L", "L4_r": "L",
    "TRI3": "TRIANGLE",
    "T4": "T", "T4_u": "T",
    "STAR5": "STAR",
}

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PACKS_DIR = os.path.join(ROOT_DIR, "data", "levels", "packs")
CURATED_PATH = os.path.join(ROOT_DIR, "levels", "level_data.json")


class Gate:
    __slots__ = ("side", "start", "length", "color")

    def __init__(self, side: str, start: int, length: int, color: str) -> None:
        self.side = side
        self.start = start
        self.length = length
        self.color = color


class Block:
    __slots__ = ("bid", "color", "cells", "origin", "shape_name", "axis_lock")

    def __init__(
        self,
        bid: str,
        color: str,
        cells: Tuple[Tuple[int, int], ...],
        origin: Tuple[int, int],
        shape_name: str = "1x1",
        axis_lock: Optional[str] = None,
    ) -> None:
        self.bid = bid
        self.color = color
        self.cells = cells
        self.origin = origin
        self.shape_name = shape_name
        self.axis_lock = axis_lock


def gates_overlap(gates: Sequence[Gate]) -> bool:
    for i in range(len(gates)):
        for j in range(i + 1, len(gates)):
            a, b = gates[i], gates[j]
            if a.side != b.side:
                continue
            if a.start < b.start + b.length and b.start < a.start + a.length:
                return True
    return False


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


def spec_for_level(lvl_id: int, rng: random.Random) -> Dict:
    is_boss = (lvl_id % 10 == 0)
    is_breather = (lvl_id % 5 == 0 and not is_boss)
    t = max(0.0, min(1.0, (lvl_id - 1) / 999.0))

    # Adjustable board sizes scaling smoothly across 1-1000
    if lvl_id <= 40:
        board_choices = [(4, 5), (5, 4), (5, 5)]
        n_c = 3
        n_b = 4 if is_breather else (6 if is_boss else 5)
        base_stones = 1 if lvl_id < 25 else 2
        shapes = ["1x1", "2x1", "1x2", "2x2", "L3", "TRI3"]
        scramble = 6 + (lvl_id - 12) // 5
        axis_prob = 0.0
        t_mult = 3.6
    elif lvl_id <= 120:
        board_choices = [(5, 5), (5, 6), (6, 5)]
        n_c = 3 if lvl_id < 75 else 4
        n_b = 5 if is_breather else (7 if is_boss else 6)
        base_stones = 2 + (1 if lvl_id > 85 else 0)
        shapes = ["1x1", "2x1", "1x2", "3x1", "1x3", "2x2", "L3", "L4", "TRI3", "T4"]
        scramble = 9 + (lvl_id - 40) // 10
        axis_prob = 0.14
        t_mult = 3.2
    elif lvl_id <= 250:
        board_choices = [(5, 6), (6, 5), (6, 6)]
        n_c = 4
        n_b = 6 if is_breather else (8 if is_boss else 7)
        base_stones = 3 + (1 if lvl_id > 190 else 0)
        shapes = ["1x1", "2x1", "1x2", "3x1", "1x3", "2x2", "L3", "L4", "L4_r", "TRI3", "T4", "T4_u", "STAR5"]
        scramble = 12 + (lvl_id - 120) // 14
        axis_prob = 0.18
        t_mult = 2.9
    elif lvl_id <= 450:
        board_choices = [(6, 6), (6, 7), (7, 6)]
        n_c = 4 if lvl_id < 330 else 5
        n_b = 7 if is_breather else (9 if is_boss else 8)
        base_stones = 3 + (1 if lvl_id > 340 else 0) + (1 if lvl_id > 410 else 0)
        shapes = ["2x1", "1x2", "3x1", "1x3", "2x2", "L3", "L4", "L4_r", "TRI3", "T4", "T4_u", "STAR5"]
        scramble = 15 + (lvl_id - 250) // 22
        axis_prob = 0.22
        t_mult = 2.7
    elif lvl_id <= 700:
        board_choices = [(6, 7), (7, 6), (7, 7)]
        n_c = 5
        n_b = 8 if is_breather else (11 if is_boss else 9)
        base_stones = 4 + (lvl_id - 450) // 90  # 4..6
        shapes = ["2x1", "1x2", "3x1", "1x3", "2x2", "L3", "L4", "L4_r", "TRI3", "T4", "T4_u", "STAR5"]
        scramble = 18 + (lvl_id - 450) // 25
        axis_prob = 0.25
        t_mult = 2.5
    else:
        board_choices = [(7, 7), (7, 8), (8, 7), (8, 8)]
        n_c = 5
        n_b = 9 if is_breather else (13 if is_boss else 11)
        base_stones = 5 + (lvl_id - 700) // 75  # 5..9
        shapes = ["2x1", "1x2", "3x1", "1x3", "2x2", "L3", "L4", "L4_r", "TRI3", "T4", "T4_u", "STAR5"]
        scramble = 22 + (lvl_id - 700) // 25
        axis_prob = 0.28
        t_mult = 2.35

    w, h = rng.choice(board_choices)
    # Adjust stone count dynamically with board area + boss/breather
    stones = base_stones + (1 if is_boss else (-1 if is_breather else 0))
    # Cap stones safely so board stays playable (~18% of cells max)
    max_safe_stones = max(0, (w * h) // 5)
    stones = max(0, min(stones, max_safe_stones))

    if is_breather:
        scramble = max(5, int(round(scramble * 0.72)))
    elif is_boss:
        scramble += 4

    # Give breather slightly more relaxed board size on early-mid
    if is_breather and w > 5 and h > 5 and lvl_id < 700:
        w = max(5, w - 1) if w >= h else w
        h = max(5, h - 1) if h > w else h

    return {
        "w": w, "h": h, "n_blocks": n_b, "n_stones": stones,
        "colors": n_c, "shapes": shapes, "scramble": scramble,
        "axis_prob": axis_prob, "t_mult": t_mult,
        "is_boss": is_boss, "is_breather": is_breather,
        "difficulty": round(0.15 + 0.85 * t + (0.08 if is_boss else (-0.08 if is_breather else 0.0)), 3),
    }


def can_place(cells: Sequence[Tuple[int, int]], origin: Tuple[int, int], w: int, h: int, occ: Set[Tuple[int, int]]) -> bool:
    ox, oy = origin
    for cx, cy in cells:
        wx, wy = ox + cx, oy + cy
        if wx < 0 or wx >= w or wy < 0 or wy >= h or (wx, wy) in occ:
            return False
    return True


def max_slide(block: Block, dname: str, w: int, h: int, occ: Set[Tuple[int, int]]) -> int:
    if block.axis_lock == "x" and dname in ("U", "D"):
        return 0
    if block.axis_lock == "y" and dname in ("L", "R"):
        return 0
    dx, dy = DIR_VEC[dname]
    dist = 0
    while True:
        nxt = (block.origin[0] + dx * (dist + 1), block.origin[1] + dy * (dist + 1))
        if can_place(block.cells, nxt, w, h, occ):
            dist += 1
        else:
            break
    return dist


def forward_replay_ok(
    w: int,
    h: int,
    pillars: Set[Tuple[int, int]],
    gates: Sequence[Gate],
    blocks: Sequence[Block],
    solution: Sequence[List],
) -> bool:
    bmap = {
        b.bid: Block(b.bid, b.color, b.cells, b.origin, b.shape_name, b.axis_lock)
        for b in blocks
    }
    for bid, dname, dist in solution:
        if bid not in bmap or dist <= 0:
            return False
        b = bmap[bid]
        if b.axis_lock == "x" and dname in ("U", "D"):
            return False
        if b.axis_lock == "y" and dname in ("L", "R"):
            return False
        dx, dy = DIR_VEC[dname]
        occ = set(pillars)
        for obid, ob in bmap.items():
            if obid == bid:
                continue
            for cx, cy in ob.cells:
                occ.add((ob.origin[0] + cx, ob.origin[1] + cy))
        for k in range(1, dist + 1):
            nx, ny = b.origin[0] + dx * k, b.origin[1] + dy * k
            if not can_place(b.cells, (nx, ny), w, h, occ):
                return False
        new_pos = (b.origin[0] + dx * dist, b.origin[1] + dy * dist)
        if block_fits_exit_gate(b.cells, new_pos, b.color, w, h, gates) is not None:
            del bmap[bid]
        else:
            bmap[bid] = Block(b.bid, b.color, b.cells, new_pos, b.shape_name, b.axis_lock)
    return len(bmap) == 0


def build_level(rng: random.Random, spec: Dict) -> Optional[Tuple[Set[Tuple[int, int]], List[Gate], List[Block], List[List]]]:
    w, h = spec["w"], spec["h"]
    n_b, n_s = spec["n_blocks"], spec["n_stones"]
    n_c = spec["colors"]
    chosen_colors = COLORS[:n_c]

    # 1. Place gates (width >= 3 when larger polyominoes are enabled)
    has_wide = any(s in spec["shapes"] for s in ("3x1", "1x3", "T4", "T4_u", "STAR5"))
    gates: List[Gate] = []
    sides = SIDES[:]
    rng.shuffle(sides)
    for i in range(n_c):
        col = chosen_colors[i]
        placed = False
        for attempt in range(40):
            side = sides[(i + attempt) % 4]
            limit = w if side in ("top", "bottom") else h
            span = min(limit, 3 if (has_wide or attempt > 15) else 2)
            st = rng.randint(0, limit - span)
            g = Gate(side, st, span, col)
            if not gates_overlap(gates + [g]):
                gates.append(g)
                placed = True
                break
        if not placed:
            return None

    # 2. Place stones (dynamic count, never directly on gate opening edge)
    gate_guard: Set[Tuple[int, int]] = set()
    for g in gates:
        for k in range(g.start, g.start + g.length):
            if g.side == "top":
                gate_guard.add((k, 0))
            elif g.side == "bottom":
                gate_guard.add((k, h - 1))
            elif g.side == "left":
                gate_guard.add((0, k))
            else:
                gate_guard.add((w - 1, k))

    pillars: Set[Tuple[int, int]] = set()
    candidates = [(x, y) for y in range(h) for x in range(w) if (x, y) not in gate_guard]
    rng.shuffle(candidates)
    for cell in candidates:
        if len(pillars) >= n_s:
            break
        pillars.add(cell)

    occ: Set[Tuple[int, int]] = set(pillars)
    blocks: List[Block] = []
    rev_moves: List[List] = []

    # 3. Insert blocks at a matching gate and slide inward (reverse history)
    for i in range(n_b):
        col = chosen_colors[i % n_c]
        matching_gates = [g for g in gates if g.color == col]
        if not matching_gates:
            return None
        inserted = False
        for attempt in range(55):
            g = rng.choice(matching_gates)
            sname = rng.choice(spec["shapes"])
            # Fallback to smaller shapes if tight
            if attempt > 30:
                sname = rng.choice(["1x1", "2x1", "1x2", "L3", "TRI3"])
            bcells = tuple(SHAPES[sname])
            bw = max(cx for cx, _ in bcells) + 1
            bh = max(cy for _, cy in bcells) + 1
            if g.side in ("top", "bottom") and bw > g.length:
                continue
            if g.side in ("left", "right") and bh > g.length:
                continue

            if g.side == "top":
                ox = rng.randint(g.start, g.start + g.length - bw)
                oy = 0
                in_dir = "D"
            elif g.side == "bottom":
                ox = rng.randint(g.start, g.start + g.length - bw)
                oy = h - bh
                in_dir = "U"
            elif g.side == "left":
                ox = 0
                oy = rng.randint(g.start, g.start + g.length - bh)
                in_dir = "R"
            else:
                ox = w - bw
                oy = rng.randint(g.start, g.start + g.length - bh)
                in_dir = "L"

            if not can_place(bcells, (ox, oy), w, h, occ):
                continue

            # Assign axis_lock only along the gate's exit axis so it remains 100% solvable!
            axis_lock: Optional[str] = None
            if rng.random() < spec["axis_prob"] and attempt < 30:
                axis_lock = "x" if in_dir in ("L", "R") else "y"

            bid = f"b{i + 1}"
            b = Block(bid, col, bcells, (ox, oy), sname, axis_lock)
            dmax = max_slide(b, in_dir, w, h, occ)
            if dmax >= 1:
                step = rng.randint(1, dmax)
                dx, dy = DIR_VEC[in_dir]
                b.origin = (ox + dx * step, oy + dy * step)
                # Record reverse: in forward play, block moves OPPOSITE (toward gate) by `step`
                rev_moves.append([bid, OPPOSITE_DIR[in_dir], step])
            else:
                # Needs at least 1 cell slide to exit later; skip unless final fallback
                if attempt < 40:
                    continue
                # If placed flush with gate, forward replay will exit in 1 move if dist=0 -> skip!
                continue

            for cx, cy in b.cells:
                occ.add((b.origin[0] + cx, b.origin[1] + cy))
            blocks.append(b)
            inserted = True
            break

        if not inserted:
            if len(blocks) >= max(3, n_b - 2):
                break
            return None

    # 4. Perform extra scramble slides (also reversed into forward solution)
    last_bid = ""
    for _ in range(spec["scramble"]):
        order = blocks[:]
        rng.shuffle(order)
        moved = False
        for b in order:
            if b.bid == last_bid and len(blocks) > 1:
                continue
            other_occ = set(pillars)
            for ob in blocks:
                if ob.bid == b.bid:
                    continue
                for cx, cy in ob.cells:
                    other_occ.add((ob.origin[0] + cx, ob.origin[1] + cy))
            dirs = ["L", "R", "U", "D"]
            rng.shuffle(dirs)
            for dname in dirs:
                dmax = max_slide(b, dname, w, h, other_occ)
                if dmax >= 1:
                    step = rng.randint(1, dmax)
                    dx, dy = DIR_VEC[dname]
                    nxt = (b.origin[0] + dx * step, b.origin[1] + dy * step)
                    # Don't accidentally park flush against matching exit gate during scramble
                    if block_fits_exit_gate(b.cells, nxt, b.color, w, h, gates) is not None:
                        continue
                    b.origin = nxt
                    rev_moves.append([b.bid, OPPOSITE_DIR[dname], step])
                    last_bid = b.bid
                    moved = True
                    break
            if moved:
                break
        if not moved:
            break

    solution = list(reversed(rev_moves))
    if len(solution) < max(3, len(blocks)):
        return None
    if not forward_replay_ok(w, h, pillars, gates, blocks, solution):
        return None
    return pillars, gates, blocks, solution


def layout_hash(w: int, h: int, pillars: Set[Tuple[int, int]], blocks: Sequence[Block]) -> str:
    ps = tuple(sorted(pillars))
    bs = tuple(sorted((b.color, b.origin, b.cells) for b in blocks))
    return f"{w}x{h}|{ps}|{bs}"


def main() -> None:
    os.makedirs(PACKS_DIR, exist_ok=True)
    # Remove old packs cleanly so no stale pack remains
    for fn in os.listdir(PACKS_DIR):
        if fn.startswith("pack_") and fn.endswith(".json"):
            os.remove(os.path.join(PACKS_DIR, fn))

    seen_hashes: Set[str] = set()
    shape_counts: Counter = Counter()
    board_counts: Counter = Counter()
    total_levels = 0
    axis_lock_levels = 0
    stone_min, stone_max = 99, 0

    all_generated: List[Dict] = []

    for lvl_id in range(13, 1001):
        rng = random.Random(20261223 + lvl_id * 7919)
        spec = spec_for_level(lvl_id, rng)
        built = None
        for attempt in range(80):
            cand_spec = spec if attempt < 40 else {**spec, "n_stones": max(0, spec["n_stones"] - 1)}
            res = build_level(rng, cand_spec)
            if res is None:
                continue
            pillars, gates, blocks, solution = res
            hkey = layout_hash(cand_spec["w"], cand_spec["h"], pillars, blocks)
            if hkey in seen_hashes:
                continue
            seen_hashes.add(hkey)
            built = (cand_spec, pillars, gates, blocks, solution)
            break

        if built is None:
            # Ultimate safe fallback with slightly larger board / fewer stones & simpler shape set
            fb_spec = {
                **spec,
                "w": min(8, spec["w"] + 1),
                "h": min(8, spec["h"] + 1),
                "n_blocks": max(6, spec["n_blocks"] - 2),
                "n_stones": max(0, spec["n_stones"] - 2),
                "shapes": ["1x1", "2x1", "1x2", "2x2", "L3", "TRI3"],
                "axis_prob": 0.0,
            }
            for _ in range(160):
                res = build_level(rng, fb_spec)
                if res is not None:
                    pillars, gates, blocks, solution = res
                    built = (fb_spec, pillars, gates, blocks, solution)
                    break

        if built is None:
            raise RuntimeError(f"Failed to generate valid level {lvl_id}")

        used_spec, pillars, gates, blocks, solution = built
        par_moves = len(solution)
        time_limit = max(35, min(210, int(round(par_moves * used_spec["t_mult"] + 15))))
        if used_spec["is_boss"]:
            time_limit += 15

        has_axis = any(b.axis_lock is not None for b in blocks)
        if has_axis:
            axis_lock_levels += 1

        tags = []
        if used_spec["is_boss"]:
            tags.append("boss")
        if used_spec["is_breather"]:
            tags.append("breather")
        if has_axis:
            tags.append("axis_lock")
        if any(b.shape_name == "STAR5" for b in blocks):
            tags.append("star_shape")
        if any(SHAPE_CATEGORY.get(b.shape_name) == "L" for b in blocks):
            tags.append("l_shape")
        if any(SHAPE_CATEGORY.get(b.shape_name) == "T" for b in blocks):
            tags.append("t_shape")
        if any(SHAPE_CATEGORY.get(b.shape_name) == "TRIANGLE" for b in blocks):
            tags.append("triangle_shape")

        for b in blocks:
            shape_counts[SHAPE_CATEGORY.get(b.shape_name, "RECT")] += 1
        board_counts[f"{used_spec['w']}x{used_spec['h']}"] += 1
        stone_min = min(stone_min, len(pillars))
        stone_max = max(stone_max, len(pillars))

        lvl_json = {
            "id": lvl_id,
            "name": f"Level {lvl_id}",
            "width": used_spec["w"],
            "height": used_spec["h"],
            "time_limit": time_limit,
            "par_moves": par_moves,
            "difficulty": used_spec["difficulty"],
            "tags": tags,
            "pillars": [[px, py] for px, py in sorted(pillars)],
            "gates": [
                {"side": g.side, "start": g.start, "length": g.length, "color": g.color}
                for g in gates
            ],
            "blocks": [
                {
                    "id": b.bid,
                    "color": b.color,
                    "origin": [b.origin[0], b.origin[1]],
                    "cells": [[cx, cy] for cx, cy in b.cells],
                    "shape_type": SHAPE_CATEGORY.get(b.shape_name, "RECT"),
                    **({"axis_lock": b.axis_lock} if b.axis_lock else {}),
                }
                for b in blocks
            ],
            "solution": solution,
        }
        all_generated.append(lvl_json)
        total_levels += 1

    # Write 20 packs of 50 levels (pack_001_050.json .. pack_951_1000.json)
    by_id = {lv["id"]: lv for lv in all_generated}
    pack_count = 0
    for start in range(1, 1001, 50):
        end = start + 49
        pack_levels = [by_id[i] for i in range(start, end + 1) if i in by_id]
        pack_name = f"pack_{start:03d}_{end:03d}.json"
        pack_path = os.path.join(PACKS_DIR, pack_name)
        with open(pack_path, "w", encoding="utf-8") as f:
            json.dump({"pack": f"{start}-{end}", "levels": pack_levels}, f, separators=(",", ":"))
        pack_count += 1

    print(f"GENERATED_OK levels={total_levels} (L13-L1000) packs={pack_count}")
    print(f"STONE_RANGE min={stone_min} max={stone_max}")
    print(f"AXIS_LOCK_LEVELS={axis_lock_levels}")
    print("SHAPE_COUNTS:", dict(sorted(shape_counts.items())))
    print("BOARD_SIZES:", dict(sorted(board_counts.items())))


if __name__ == "__main__":
    main()
