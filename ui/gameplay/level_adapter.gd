class_name GameplayLevelAdapter
extends RefCounted
## Adapter converting GLYDO's existing LevelManager JSON schema to the
## res://ui/gameplay/dynamic_board.gd format without modifying LevelManager.

const COLOR_MAP := {
	"coral": "red",
	"teal": "green",
	"amber": "yellow",
	"indigo": "blue",
	"plum": "purple",
}


static func to_dynamic_board(level_data: Dictionary, best_moves: int = 0) -> Dictionary:
	var stones: Array[Vector2i] = []
	for p in level_data.get("pillars", []):
		if p is Array and p.size() >= 2:
			stones.append(Vector2i(int(p[0]), int(p[1])))

	var blocks: Array[Dictionary] = []
	for b in level_data.get("blocks", []):
		if not (b is Dictionary):
			continue
		var origin_arr: Array = b.get("origin", [0, 0])
		var ox := int(origin_arr[0]) if origin_arr.size() >= 1 else 0
		var oy := int(origin_arr[1]) if origin_arr.size() >= 2 else 0
		var cells: Array[Vector2i] = []
		for off in b.get("cells", []):
			if off is Array and off.size() >= 2:
				cells.append(Vector2i(ox + int(off[0]), oy + int(off[1])))
		var raw_col := str(b.get("color", "coral"))
		blocks.append({
			"color": str(COLOR_MAP.get(raw_col, raw_col)),
			"cells": cells,
		})

	var gates: Array[Dictionary] = []
	for g in level_data.get("gates", []):
		if not (g is Dictionary):
			continue
		var raw_gcol := str(g.get("color", "coral"))
		gates.append({
			"color": str(COLOR_MAP.get(raw_gcol, raw_gcol)),
			"side": str(g.get("side", "right")),
			"start": int(g.get("start", 0)),
			"length": int(g.get("length", 1)),
		})

	return {
		"number": int(level_data.get("id", 1)),
		"cols": int(level_data.get("width", 4)),
		"rows": int(level_data.get("height", 4)),
		"time": int(level_data.get("time_limit", 0)),
		"par": int(level_data.get("par_moves", 0)),
		"best": best_moves,
		"stones": stones,
		"blocks": blocks,
		"gates": gates,
	}
