class_name BoardModel
extends RefCounted
## Pure puzzle rules, no visuals. Blocks slide in any direction over free cells and leave
## the board through a gate of their colour whose span contains the block's whole edge-side footprint.
## Replace/adapt with GLYDO's own rules if they differ: the visual layer only uses this API.

var level: LevelData
var cols := 0
var rows := 0
var blocks := {}          # id -> {color, cells: Array[Vector2i], pos: Vector2i}
var stones := {}          # Vector2i -> true
var exited := {}          # id -> true
var gates: Array = []
var moves := 0
var goal_need := {}
var goal_done := {}
var _history: Array = []

func load_level(lv: LevelData) -> void:
	level = lv
	cols = lv.cols; rows = lv.rows
	blocks.clear(); stones.clear(); exited.clear(); _history.clear()
	moves = 0
	for b in lv.blocks:
		blocks[b.id] = {
			"color": b.color,
			"cells": b.cells.duplicate(),
			"pos": b.pos,
			"axis_lock": b.axis_lock,
			"inner_color": b.inner_color,
		}
	for s in lv.stones: stones[s] = true
	gates = lv.gates
	goal_need = lv.goals()
	goal_done = {}
	for c in goal_need: goal_done[c] = 0

func abs_cells(id: int, pos := Vector2i(-9999, -9999)) -> Array[Vector2i]:
	var p: Vector2i = blocks[id].pos if pos.x == -9999 else pos
	var out: Array[Vector2i] = []
	for c in blocks[id].cells: out.append(c + p)
	return out

func block_at(cell: Vector2i) -> int:
	for id in blocks:
		if exited.has(id): continue
		if cell in abs_cells(id): return id
	return 0

func is_free(cell: Vector2i, ignore_id := 0) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= cols or cell.y >= rows: return false
	if stones.has(cell): return false
	var o := block_at(cell)
	return o == 0 or o == ignore_id

static func dir_side(dir: Vector2i) -> int:
	if dir == Vector2i.UP: return LevelData.Side.TOP
	if dir == Vector2i.RIGHT: return LevelData.Side.RIGHT
	if dir == Vector2i.DOWN: return LevelData.Side.BOTTOM
	return LevelData.Side.LEFT

## Gate this block could leave through when moving in `dir` (or null).
func gate_for(id: int, dir: Vector2i) -> LevelData.GateDef:
	var side := dir_side(dir)
	var cells := abs_cells(id)
	var lo := 9999; var hi := -9999
	for c in cells:
		var along: int = c.x if dir.y != 0 else c.y
		lo = mini(lo, along); hi = maxi(hi, along)
	for g in gates:
		if g.side == side and g.color == blocks[id].color and lo >= g.start and hi <= g.start + g.length - 1:
			return g
	return null

## Cells between the block and the board edge in `dir` (how far it can slide before leaving).
func edge_distance(id: int, dir: Vector2i) -> int:
	var best := 9999
	for c in abs_cells(id):
		var d := 0
		var p := c + dir
		while p.x >= 0 and p.y >= 0 and p.x < cols and p.y < rows:
			d += 1; p += dir
		best = mini(best, d)
	return best

## How many whole cells the block can move in `dir`; with a gate the count includes leaving fully.
func max_steps(id: int, dir: Vector2i) -> int:
	var lock: String = str(blocks[id].get("axis_lock", ""))
	if lock == "x" and dir.y != 0:
		return 0
	if lock == "y" and dir.x != 0:
		return 0
	var gate := gate_for(id, dir)
	var limit := 0
	var k := 1
	var edge := edge_distance(id, dir)
	var depth := _depth_along(id, dir)
	var max_out: int = edge + depth if gate != null else edge
	while k <= max_out:
		var ok := true
		for c in abs_cells(id, blocks[id].pos + dir * k):
			var inside := c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows
			if inside and not is_free(c, id):
				ok = false; break
		if not ok: break
		limit = k; k += 1
	return limit

## Block thickness measured along `dir` (cells it must travel to be fully outside).
func _depth_along(id: int, dir: Vector2i) -> int:
	var lo := 9999; var hi := -9999
	for c in blocks[id].cells:
		var a: int = c.x * dir.x + c.y * dir.y
		lo = mini(lo, a); hi = maxi(hi, a)
	return hi - lo + 1

func leaves_board(id: int, dir: Vector2i, steps: int) -> bool:
	if gate_for(id, dir) == null: return false
	return steps > edge_distance(id, dir)

func move(id: int, dir: Vector2i, steps: int) -> bool:
	if steps <= 0 or steps > max_steps(id, dir): return false
	_push()
	if leaves_board(id, dir, steps):
		var col: String = blocks[id].color
		goal_done[col] = goal_done.get(col, 0) + 1
		var inner: String = str(blocks[id].get("inner_color", ""))
		if not inner.is_empty():
			# Crack outer shell and reveal inner color on board
			blocks[id].color = inner
			blocks[id].inner_color = ""
		else:
			exited[id] = true
		var g := gate_for(id, dir)
		if g != null and not g.switch_color.is_empty():
			g.switch_after -= 1
			if g.switch_after <= 0:
				g.color = g.switch_color
				g.switch_color = ""
	else:
		blocks[id].pos += dir * steps
	moves += 1
	return true

func is_won() -> bool:
	for c in goal_need:
		if goal_done.get(c, 0) < goal_need[c]: return false
	return not goal_need.is_empty()

func _snapshot() -> Dictionary:
	var pos := {}
	var cols_map := {}
	var inner_map := {}
	for id in blocks:
		pos[id] = blocks[id].pos
		cols_map[id] = blocks[id].color
		inner_map[id] = str(blocks[id].get("inner_color", ""))
	return {
		"pos": pos,
		"cols": cols_map,
		"inner": inner_map,
		"exited": exited.duplicate(),
		"stones": stones.duplicate(),
		"moves": moves,
		"done": goal_done.duplicate(),
	}

func _push() -> void:
	_history.append(_snapshot())

func can_undo() -> bool:
	return not _history.is_empty()

func undo() -> bool:
	if _history.is_empty(): return false
	var s: Dictionary = _history.pop_back()
	for id in s.pos:
		blocks[id].pos = s.pos[id]
		if s.has("cols") and s.cols.has(id):
			blocks[id].color = s.cols[id]
		if s.has("inner") and s.inner.has(id):
			blocks[id].inner_color = s.inner[id]
	exited = s.exited; stones = s.stones; moves = s.moves; goal_done = s.done
	return true

## Hammer: destroy one stone (counts as an undoable action but not as a move).
func smash(cell: Vector2i) -> bool:
	if not stones.has(cell): return false
	_push(); stones.erase(cell)
	_history[_history.size() - 1].moves = moves
	return true

## Swap: exchange two blocks that have identical shapes.
func swap(a: int, b: int) -> bool:
	if a == b or exited.has(a) or exited.has(b): return false
	if blocks[a].cells != blocks[b].cells: return false
	_push()
	var t: Vector2i = blocks[a].pos
	blocks[a].pos = blocks[b].pos; blocks[b].pos = t
	return true

## First useful move: a block that can leave now, else any block that can move.
func hint() -> Dictionary:
	var any := {}
	for id in blocks:
		if exited.has(id): continue
		for dir in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var s := max_steps(id, dir)
			if s <= 0: continue
			var d := {"id": id, "dir": dir, "steps": s}
			if leaves_board(id, dir, s): return d
			if any.is_empty(): any = d
	return any
