"""
GLYDO Level Validator, BFS Solvability Verifier, and Procedural Generator.

Usage:
    python tools/level_generator.py --generate-samples
    python tools/level_generator.py --validate levels/level_data.json
    python tools/level_generator.py --daily 2026-12-20
"""

from __future__ import annotations

import argparse
import hashlib
import json
import random
from collections import deque
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional, Set, Tuple

VALID_COLORS = ("coral", "teal", "amber", "indigo", "plum")
VALID_SIDES = ("top", "bottom", "left", "right")
GENERATOR_VERSION = 1


@dataclass(frozen=True)
class Gate:
    side: str
    start: int
    length: int
    color: str
    switch_color: Optional[str] = None
    switch_after: int = 0


@dataclass(frozen=True)
class BlockDef:
    id: str
    color: str
    origin: Tuple[int, int]
    cells: Tuple[Tuple[int, int], ...]
    axis_lock: Optional[str] = None
    inner_color: Optional[str] = None


def validate_level_schema(level: Dict[str, Any]) -> List[str]:
    """Validate level structure, bounds, gates, pillars, and non-overlapping blocks."""
    errors: List[str] = []

    required_keys = ("id", "width", "height", "time_limit", "par_moves", "pillars", "gates", "blocks")
    for key in required_keys:
        if key not in level:
            errors.append(f"Missing required key: {key}")
    if errors:
        return errors

    width = level["width"]
    height = level["height"]
    if not isinstance(width, int) or not isinstance(height, int) or width < 3 or height < 3 or width > 8 or height > 9:
        errors.append(f"Invalid board dimensions: {width}x{height}")
        return errors

    if not isinstance(level["time_limit"], int) or level["time_limit"] < 0:
        errors.append("time_limit must be a non-negative integer")
    if not isinstance(level["par_moves"], int) or level["par_moves"] < 1:
        errors.append("par_moves must be a positive integer")

    occupied: Set[Tuple[int, int]] = set()

    # Validate pillars
    for idx, pillar in enumerate(level["pillars"]):
        if not (isinstance(pillar, list) and len(pillar) == 2 and all(isinstance(v, int) for v in pillar)):
            errors.append(f"Invalid pillar at index {idx}: {pillar}")
            continue
        px, py = pillar
        if not (0 <= px < width and 0 <= py < height):
            errors.append(f"Pillar {pillar} out of bounds ({width}x{height})")
            continue
        if (px, py) in occupied:
            errors.append(f"Duplicate pillar at {(px, py)}")
        occupied.add((px, py))

    # Validate gates
    if not level["gates"]:
        errors.append("Level must have at least one gate")
    for idx, g in enumerate(level["gates"]):
        side = g.get("side")
        start = g.get("start")
        length = g.get("length")
        color = g.get("color")
        if side not in VALID_SIDES:
            errors.append(f"Gate {idx} invalid side: {side}")
            continue
        if color not in VALID_COLORS:
            errors.append(f"Gate {idx} invalid color: {color}")
        if not isinstance(start, int) or not isinstance(length, int) or length < 1 or length > 3:
            errors.append(f"Gate {idx} invalid start/length: {start}, {length}")
            continue
        limit = width if side in ("top", "bottom") else height
        if start < 0 or start + length > limit:
            errors.append(f"Gate {idx} ({side} {start}+{length}) exceeds boundary {limit}")
        switch_color = g.get("switch_color")
        if switch_color is not None and switch_color not in VALID_COLORS:
            errors.append(f"Gate {idx} invalid switch_color: {switch_color}")

    # Validate blocks
    if not level["blocks"]:
        errors.append("Level must have at least one block")
    seen_ids: Set[str] = set()
    for idx, b in enumerate(level["blocks"]):
        bid = b.get("id")
        if not bid or not isinstance(bid, str):
            errors.append(f"Block {idx} missing valid string id")
        elif bid in seen_ids:
            errors.append(f"Duplicate block id: {bid}")
        else:
            seen_ids.add(bid)

        color = b.get("color")
        if color not in VALID_COLORS:
            errors.append(f"Block {bid} invalid color: {color}")

        inner_color = b.get("inner_color")
        if inner_color is not None and inner_color not in VALID_COLORS:
            errors.append(f"Block {bid} invalid inner_color: {inner_color}")

        axis_lock = b.get("axis_lock")
        if axis_lock not in (None, "x", "y"):
            errors.append(f"Block {bid} invalid axis_lock: {axis_lock}")

        origin = b.get("origin")
        cells = b.get("cells")
        if not (isinstance(origin, list) and len(origin) == 2 and all(isinstance(v, int) for v in origin)):
            errors.append(f"Block {bid} invalid origin: {origin}")
            continue
        if not (isinstance(cells, list) and len(cells) >= 1):
            errors.append(f"Block {bid} must have at least 1 cell")
            continue

        ox, oy = origin
        for c in cells:
            if not (isinstance(c, list) and len(c) == 2 and all(isinstance(v, int) for v in c)):
                errors.append(f"Block {bid} invalid cell: {c}")
                continue
            wx, wy = ox + c[0], oy + c[1]
            if not (0 <= wx < width and 0 <= wy < height):
                errors.append(f"Block {bid} cell {(wx, wy)} out of bounds ({width}x{height})")
            elif (wx, wy) in occupied:
                errors.append(f"Block {bid} overlaps at {(wx, wy)}")
            else:
                occupied.add((wx, wy))

    return errors


def _gate_active_color(gate: Gate, uses: int) -> str:
    if gate.switch_color and gate.switch_after > 0 and uses >= gate.switch_after:
        return gate.switch_color
    return gate.color


def _can_exit_gate(
    abs_cells: Tuple[Tuple[int, int], ...],
    block_color: str,
    axis_lock: Optional[str],
    gate: Gate,
    gate_color: str,
    width: int,
    height: int,
    other_occupied: Set[Tuple[int, int]],
) -> bool:
    """Check if block can slide straight out of `gate` without obstruction."""
    if block_color != gate_color:
        return False

    if gate.side in ("left", "right"):
        if axis_lock == "y":
            return False
        ys = [y for _, y in abs_cells]
        if min(ys) < gate.start or max(ys) >= gate.start + gate.length:
            return False
        # Every cell must have a clear path to the boundary
        dx = -1 if gate.side == "left" else 1
        target_x = 0 if gate.side == "left" else width - 1
        for cx, cy in abs_cells:
            x = cx + dx
            while (x >= 0 if dx < 0 else x < width):
                if (x, cy) in other_occupied:
                    return False
                x += dx
            # Also check if already at boundary or path clear to target_x
            _ = target_x
        return True
    else:
        if axis_lock == "x":
            return False
        xs = [x for x, _ in abs_cells]
        if min(xs) < gate.start or max(xs) >= gate.start + gate.length:
            return False
        dy = -1 if gate.side == "top" else 1
        for cx, cy in abs_cells:
            y = cy + dy
            while (y >= 0 if dy < 0 else y < height):
                if (cx, y) in other_occupied:
                    return False
                y += dy
        return True


def solve_level_bfs(level: Dict[str, Any], max_states: int = 50000) -> Optional[int]:
    """
    Find minimum number of moves to clear all blocks using BFS.
    Returns minimum move count if solvable within max_states, else None.
    """
    errors = validate_level_schema(level)
    if errors:
        return None

    width: int = level["width"]
    height: int = level["height"]
    pillars: Set[Tuple[int, int]] = {tuple(p) for p in level["pillars"]}
    gates: Tuple[Gate, ...] = tuple(
        Gate(
            side=g["side"],
            start=g["start"],
            length=g["length"],
            color=g["color"],
            switch_color=g.get("switch_color"),
            switch_after=g.get("switch_after", 0),
        )
        for g in level["gates"]
    )

    blocks_meta: List[Tuple[Tuple[Tuple[int, int], ...], Optional[str]]] = []
    init_blocks: List[Optional[Tuple[int, int, str, Optional[str]]]] = []
    for b in level["blocks"]:
        cells = tuple((int(c[0]), int(c[1])) for c in b["cells"])
        blocks_meta.append((cells, b.get("axis_lock")))
        init_blocks.append((int(b["origin"][0]), int(b["origin"][1]), b["color"], b.get("inner_color")))

    init_gate_uses = tuple(0 for _ in gates)
    start_state = (tuple(init_blocks), init_gate_uses)

    if all(b is None for b in start_state[0]):
        return 0

    visited = {start_state}
    queue = deque([(start_state, 0)])

    while queue and len(visited) <= max_states:
        (b_states, g_uses), dist = queue.popleft()

        # Build occupied map per block
        block_abs: List[Optional[Tuple[Tuple[int, int], ...]]] = []
        all_occ: Set[Tuple[int, int]] = set(pillars)
        for idx, bs in enumerate(b_states):
            if bs is None:
                block_abs.append(None)
                continue
            ox, oy, _, _ = bs
            cells, _ = blocks_meta[idx]
            abs_c = tuple((ox + cx, oy + cy) for cx, cy in cells)
            block_abs.append(abs_c)
            all_occ.update(abs_c)

        for idx, bs in enumerate(b_states):
            if bs is None:
                continue
            ox, oy, color, inner_color = bs
            cells, axis_lock = blocks_meta[idx]
            abs_c = block_abs[idx]
            assert abs_c is not None
            other_occ = all_occ - set(abs_c)

            # 1. Check gate exits (1 move)
            for g_idx, gate in enumerate(gates):
                g_color = _gate_active_color(gate, g_uses[g_idx])
                if _can_exit_gate(abs_c, color, axis_lock, gate, g_color, width, height, other_occ):
                    new_b = list(b_states)
                    new_g = list(g_uses)
                    new_g[g_idx] += 1
                    if inner_color is not None:
                        # Shell breaks, block stays at boundary with inner_color
                        # Move it flush to boundary in that direction
                        nx, ny = ox, oy
                        if gate.side == "left":
                            while all((nx + cx - 1, ny + cy) not in other_occ and nx + cx - 1 >= 0 for cx, cy in cells):
                                nx -= 1
                        elif gate.side == "right":
                            while all((nx + cx + 1, ny + cy) not in other_occ and nx + cx + 1 < width for cx, cy in cells):
                                nx += 1
                        elif gate.side == "top":
                            while all((nx + cx, ny + cy - 1) not in other_occ and ny + cy - 1 >= 0 for cx, cy in cells):
                                ny -= 1
                        elif gate.side == "bottom":
                            while all((nx + cx, ny + cy + 1) not in other_occ and ny + cy + 1 < height for cx, cy in cells):
                                ny += 1
                        new_b[idx] = (nx, ny, inner_color, None)
                    else:
                        new_b[idx] = None

                    next_state = (tuple(new_b), tuple(new_g))
                    if all(x is None for x in next_state[0]):
                        return dist + 1
                    if next_state not in visited:
                        visited.add(next_state)
                        queue.append((next_state, dist + 1))

            # 2. Orthogonal slides (1..k cells in 1 move)
            dirs = []
            if axis_lock != "y":
                dirs.extend([(-1, 0), (1, 0)])
            if axis_lock != "x":
                dirs.extend([(0, -1), (0, 1)])

            for dx, dy in dirs:
                step = 1
                while True:
                    nx, ny = ox + dx * step, oy + dy * step
                    valid = True
                    for cx, cy in cells:
                        wx, wy = nx + cx, ny + cy
                        if not (0 <= wx < width and 0 <= wy < height) or (wx, wy) in other_occ:
                            valid = False
                            break
                    if not valid:
                        break
                    new_b = list(b_states)
                    new_b[idx] = (nx, ny, color, inner_color)
                    next_state = (tuple(new_b), g_uses)
                    if next_state not in visited:
                        visited.add(next_state)
                        queue.append((next_state, dist + 1))
                    step += 1

    return None


def _build_level(
    level_id: int,
    width: int,
    height: int,
    time_limit: int,
    pillars: List[List[int]],
    gates: List[Dict[str, Any]],
    blocks: List[Dict[str, Any]],
) -> Dict[str, Any]:
    lvl: Dict[str, Any] = {
        "id": level_id,
        "width": width,
        "height": height,
        "time_limit": time_limit,
        "par_moves": 1,
        "pillars": pillars,
        "gates": gates,
        "blocks": blocks,
    }
    errors = validate_level_schema(lvl)
    if errors:
        raise ValueError(f"Level {level_id} schema error: {errors}")
    par = solve_level_bfs(lvl)
    if par is None:
        raise ValueError(f"Level {level_id} is unsolvable!")
    lvl["par_moves"] = par
    return lvl


def create_curated_levels() -> List[Dict[str, Any]]:
    """Create 12 curated, BFS-verified levels covering all progression tiers."""
    levels: List[Dict[str, Any]] = []

    # Level 1: Tutorial (4x4, 2 blocks, untimed)
    levels.append(_build_level(
        1, 4, 4, 0, [],
        [
            {"side": "right", "start": 1, "length": 1, "color": "coral"},
            {"side": "bottom", "start": 1, "length": 1, "color": "teal"},
        ],
        [
            {"id": "block_1", "color": "coral", "origin": [0, 1], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "teal", "origin": [1, 0], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 2: Tutorial (4x4, 3 blocks, 1x2 + 1x1, untimed)
    levels.append(_build_level(
        2, 4, 4, 0, [],
        [
            {"side": "right", "start": 1, "length": 2, "color": "coral"},
            {"side": "top", "start": 1, "length": 1, "color": "amber"},
            {"side": "left", "start": 2, "length": 1, "color": "teal"},
        ],
        [
            {"id": "block_1", "color": "coral", "origin": [0, 1], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "amber", "origin": [2, 2], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "teal", "origin": [2, 1], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 3: Tutorial (4x4, 4 blocks, blocking puzzle, untimed)
    levels.append(_build_level(
        3, 4, 4, 0, [],
        [
            {"side": "right", "start": 1, "length": 1, "color": "coral"},
            {"side": "top", "start": 2, "length": 1, "color": "indigo"},
            {"side": "bottom", "start": 0, "length": 2, "color": "teal"},
        ],
        [
            {"id": "block_1", "color": "coral", "origin": [0, 1], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "indigo", "origin": [2, 1], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "teal", "origin": [0, 2], "cells": [[0, 0], [1, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_4", "color": "coral", "origin": [1, 0], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 4: Tutorial (4x4, L-shape intro, untimed)
    levels.append(_build_level(
        4, 4, 4, 0, [],
        [
            {"side": "right", "start": 1, "length": 2, "color": "plum"},
            {"side": "left", "start": 0, "length": 1, "color": "amber"},
            {"side": "bottom", "start": 2, "length": 1, "color": "teal"},
        ],
        [
            {"id": "block_1", "color": "plum", "origin": [0, 1], "cells": [[0, 0], [0, 1], [1, 1]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "amber", "origin": [2, 0], "cells": [[0, 0], [1, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "teal", "origin": [2, 2], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 5: Tutorial finale (4x5, 4 blocks, untimed)
    levels.append(_build_level(
        5, 4, 5, 0, [],
        [
            {"side": "top", "start": 1, "length": 2, "color": "indigo"},
            {"side": "right", "start": 2, "length": 2, "color": "coral"},
            {"side": "bottom", "start": 0, "length": 1, "color": "amber"},
        ],
        [
            {"id": "block_1", "color": "indigo", "origin": [1, 2], "cells": [[0, 0], [1, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "coral", "origin": [0, 0], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "amber", "origin": [2, 3], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_4", "color": "coral", "origin": [1, 3], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 6: Timed 5x5 (60s, 3 colors)
    levels.append(_build_level(
        6, 5, 5, 60, [],
        [
            {"side": "right", "start": 1, "length": 2, "color": "coral"},
            {"side": "bottom", "start": 2, "length": 1, "color": "teal"},
            {"side": "left", "start": 3, "length": 1, "color": "amber"},
        ],
        [
            {"id": "block_1", "color": "coral", "origin": [0, 1], "cells": [[0, 0], [1, 0], [1, 1]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "teal", "origin": [2, 0], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "amber", "origin": [3, 2], "cells": [[0, 0], [1, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_4", "color": "teal", "origin": [0, 3], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 7: Timed 5x5 (55s, 4 colors, 2x2 block)
    levels.append(_build_level(
        7, 5, 5, 55, [],
        [
            {"side": "right", "start": 2, "length": 2, "color": "indigo"},
            {"side": "top", "start": 0, "length": 2, "color": "coral"},
            {"side": "left", "start": 1, "length": 1, "color": "plum"},
            {"side": "bottom", "start": 3, "length": 1, "color": "amber"},
        ],
        [
            {"id": "block_1", "color": "indigo", "origin": [1, 2], "cells": [[0, 0], [1, 0], [0, 1], [1, 1]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "coral", "origin": [0, 0], "cells": [[0, 0], [1, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "plum", "origin": [3, 1], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_4", "color": "amber", "origin": [3, 3], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 8: Timed 5x6 (75s, T-shaped block)
    levels.append(_build_level(
        8, 5, 6, 75, [],
        [
            {"side": "bottom", "start": 1, "length": 3, "color": "teal"},
            {"side": "right", "start": 0, "length": 1, "color": "coral"},
            {"side": "left", "start": 3, "length": 2, "color": "plum"},
        ],
        [
            {"id": "block_1", "color": "teal", "origin": [1, 1], "cells": [[0, 0], [1, 0], [2, 0], [1, 1]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "coral", "origin": [0, 0], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "plum", "origin": [3, 3], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": None},
            {"id": "block_4", "color": "coral", "origin": [0, 4], "cells": [[0, 0], [1, 0]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 9: Stone Pillars (5x5, 70s)
    levels.append(_build_level(
        9, 5, 5, 70, [[2, 2], [2, 0]],
        [
            {"side": "right", "start": 1, "length": 2, "color": "coral"},
            {"side": "left", "start": 3, "length": 1, "color": "teal"},
            {"side": "bottom", "start": 1, "length": 2, "color": "amber"},
        ],
        [
            {"id": "block_1", "color": "coral", "origin": [0, 1], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "teal", "origin": [4, 3], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "amber", "origin": [1, 3], "cells": [[0, 0], [1, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_4", "color": "coral", "origin": [3, 0], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 10: Stone Pillars + 1x3 (5x6, 80s)
    levels.append(_build_level(
        10, 5, 6, 80, [[1, 2], [3, 3]],
        [
            {"side": "top", "start": 2, "length": 1, "color": "indigo"},
            {"side": "right", "start": 4, "length": 1, "color": "coral"},
            {"side": "left", "start": 0, "length": 2, "color": "plum"},
        ],
        [
            {"id": "block_1", "color": "indigo", "origin": [2, 3], "cells": [[0, 0], [0, 1], [0, 2]], "axis_lock": None, "inner_color": None},
            {"id": "block_2", "color": "coral", "origin": [0, 4], "cells": [[0, 0], [1, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "plum", "origin": [2, 0], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": None},
            {"id": "block_4", "color": "coral", "origin": [4, 1], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
        ],
    ))

    # Level 11: Axis-Locked Blocks (5x5, 80s)
    levels.append(_build_level(
        11, 5, 5, 80, [[2, 1]],
        [
            {"side": "right", "start": 2, "length": 1, "color": "coral"},
            {"side": "bottom", "start": 1, "length": 1, "color": "teal"},
            {"side": "left", "start": 0, "length": 1, "color": "amber"},
        ],
        [
            {"id": "block_1", "color": "coral", "origin": [0, 2], "cells": [[0, 0], [1, 0]], "axis_lock": "x", "inner_color": None},
            {"id": "block_2", "color": "teal", "origin": [1, 0], "cells": [[0, 0], [0, 1]], "axis_lock": "y", "inner_color": None},
            {"id": "block_3", "color": "amber", "origin": [3, 0], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_4", "color": "teal", "origin": [1, 4], "cells": [[0, 0]], "axis_lock": "y", "inner_color": None},
        ],
    ))

    # Level 12: Cracked/Layered Block + Dual-Layer Gate (6x6, 90s)
    levels.append(_build_level(
        12, 6, 6, 90, [[2, 2], [3, 3]],
        [
            {"side": "right", "start": 1, "length": 2, "color": "coral", "switch_color": "teal", "switch_after": 1},
            {"side": "bottom", "start": 1, "length": 2, "color": "indigo"},
            {"side": "left", "start": 4, "length": 1, "color": "amber"},
        ],
        [
            {"id": "block_1", "color": "coral", "origin": [0, 1], "cells": [[0, 0], [0, 1]], "axis_lock": None, "inner_color": "teal"},
            {"id": "block_2", "color": "indigo", "origin": [1, 3], "cells": [[0, 0], [1, 0]], "axis_lock": None, "inner_color": None},
            {"id": "block_3", "color": "amber", "origin": [4, 4], "cells": [[0, 0]], "axis_lock": None, "inner_color": None},
        ],
    ))

    return levels


def generate_daily_puzzle(date_str: str, generator_version: int = GENERATOR_VERSION) -> Dict[str, Any]:
    """Deterministically generate and BFS-verify a daily puzzle for YYYY-MM-DD."""
    seed_bytes = hashlib.sha256(f"GLYDO_DAILY_v{generator_version}_{date_str}".encode("utf-8")).digest()
    rng = random.Random(int.from_bytes(seed_bytes[:8], "big"))

    width = rng.choice([5, 5, 6])
    height = rng.choice([5, 6])
    num_pillars = rng.randint(1, 2)
    num_blocks = rng.randint(4, 5)
    palette = rng.sample(VALID_COLORS, 4)

    for _attempt in range(200):
        occupied: Set[Tuple[int, int]] = set()
        pillars: List[List[int]] = []
        for _ in range(num_pillars):
            px, py = rng.randrange(1, width - 1), rng.randrange(1, height - 1)
            if (px, py) not in occupied:
                occupied.add((px, py))
                pillars.append([px, py])

        shapes = [
            [[0, 0]],
            [[0, 0], [1, 0]],
            [[0, 0], [0, 1]],
            [[0, 0], [0, 1], [1, 1]],
        ]
        blocks: List[Dict[str, Any]] = []
        used_colors: Set[str] = set()

        for b_idx in range(num_blocks):
            color = palette[b_idx % len(palette)]
            shape = rng.choice(shapes)
            placed = False
            for _ in range(40):
                ox = rng.randrange(0, width)
                oy = rng.randrange(0, height)
                abs_cells = [(ox + c[0], oy + c[1]) for c in shape]
                if all(0 <= x < width and 0 <= y < height and (x, y) not in occupied for x, y in abs_cells):
                    occupied.update(abs_cells)
                    used_colors.add(color)
                    blocks.append({
                        "id": f"daily_{b_idx + 1}",
                        "color": color,
                        "origin": [ox, oy],
                        "cells": shape,
                        "axis_lock": None,
                        "inner_color": None,
                    })
                    placed = True
                    break
            if not placed:
                break

        if len(blocks) < 3:
            continue

        gates: List[Dict[str, Any]] = []
        used_sides: Set[str] = set()
        for color in sorted(used_colors):
            side = rng.choice([s for s in VALID_SIDES if s not in used_sides] or list(VALID_SIDES))
            used_sides.add(side)
            limit = width if side in ("top", "bottom") else height
            length = 2 if limit >= 4 else 1
            start = rng.randrange(0, limit - length + 1)
            gates.append({"side": side, "start": start, "length": length, "color": color})

        lvl = {
            "id": 9000,
            "width": width,
            "height": height,
            "time_limit": 90,
            "par_moves": 1,
            "pillars": pillars,
            "gates": gates,
            "blocks": blocks,
        }
        if validate_level_schema(lvl):
            continue
        par = solve_level_bfs(lvl, max_states=15000)
        if par is not None and par >= len(blocks):
            lvl["par_moves"] = par
            lvl["date"] = date_str
            lvl["generator_version"] = generator_version
            return lvl

    raise RuntimeError(f"Failed to generate daily puzzle for {date_str}")


def main() -> None:
    parser = argparse.ArgumentParser(description="GLYDO Level Validator & Generator")
    parser.add_argument("--generate-samples", action="store_true", help="Write curated levels to levels/level_data.json")
    parser.add_argument("--validate", type=str, help="Validate and BFS-solve a level JSON file")
    parser.add_argument("--daily", type=str, help="Generate and print a daily puzzle for YYYY-MM-DD")
    args = parser.parse_args()

    if args.generate_samples:
        levels = create_curated_levels()
        out_path = Path("levels/level_data.json")
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps({"version": 1, "levels": levels}, indent=2), encoding="utf-8")
        print(f"Generated and verified {len(levels)} levels -> {out_path}")

    if args.validate:
        data = json.loads(Path(args.validate).read_text(encoding="utf-8"))
        lvls = data["levels"] if isinstance(data, dict) and "levels" in data else [data]
        all_ok = True
        for lvl in lvls:
            errs = validate_level_schema(lvl)
            if errs:
                print(f"Level {lvl.get('id')} INVALID: {errs}")
                all_ok = False
                continue
            par = solve_level_bfs(lvl)
            if par is None:
                print(f"Level {lvl.get('id')} UNSOLVABLE")
                all_ok = False
            else:
                print(f"Level {lvl.get('id')} OK (par_moves={lvl['par_moves']}, bfs_min={par})")
        if not all_ok:
            raise SystemExit(1)

    if args.daily:
        lvl = generate_daily_puzzle(args.daily)
        print(json.dumps(lvl, indent=2))


if __name__ == "__main__":
    main()
