extends Node
## Deterministic offline Daily Challenge generator and streak tracker.
## Note: Offline date manipulation on the client device cannot be completely prevented.

const GENERATOR_VERSION := 1
const COLORS := ["coral", "teal", "amber", "indigo", "plum"]
const SIDES := ["top", "bottom", "left", "right"]


func get_today_date_str() -> String:
	return Time.get_date_string_from_system()


func is_today_completed() -> bool:
	var history: Dictionary = SaveManager.data.get("daily_history", {})
	return history.has(get_today_date_str())


func get_daily_puzzle(date_str: String = "") -> Dictionary:
	if date_str.is_empty():
		date_str = get_today_date_str()

	var seed_val := _hash_date("GLYDO_DAILY_v%d_%s" % [GENERATOR_VERSION, date_str])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var widths := [5, 5, 6]
	var heights := [5, 6]
	var width: int = widths[rng.randi() % widths.size()]
	var height: int = heights[rng.randi() % heights.size()]
	var num_pillars := 1 + (rng.randi() % 2)
	var num_blocks := 4 + (rng.randi() % 2)

	var shapes := [
		[[0, 0]],
		[[0, 0], [1, 0]],
		[[0, 0], [0, 1]],
		[[0, 0], [0, 1], [1, 1]],
	]

	for _attempt in range(80):
		var occupied := {}
		var pillars: Array = []
		for _p in range(num_pillars):
			var px: int = 1 + (rng.randi() % maxi(1, width - 2))
			var py: int = 1 + (rng.randi() % maxi(1, height - 2))
			var k := Vector2i(px, py)
			if not occupied.has(k):
				occupied[k] = true
				pillars.append([px, py])

		var blocks: Array = []
		var used_colors := {}
		var palette := COLORS.duplicate()
		# Deterministic shuffle
		for i in range(palette.size() - 1, 0, -1):
			var j := rng.randi() % (i + 1)
			var tmp: String = palette[i]
			palette[i] = palette[j]
			palette[j] = tmp

		for b_idx in range(num_blocks):
			var color: String = palette[b_idx % 4]
			var shape: Array = shapes[rng.randi() % shapes.size()]
			var placed := false
			for _t in range(30):
				var ox := rng.randi() % width
				var oy := rng.randi() % height
				var ok := true
				var cells_abs: Array[Vector2i] = []
				for c in shape:
					var wx := ox + int(c[0])
					var wy := oy + int(c[1])
					if wx < 0 or wx >= width or wy < 0 or wy >= height or occupied.has(Vector2i(wx, wy)):
						ok = false
						break
					cells_abs.append(Vector2i(wx, wy))
				if ok:
					for ca in cells_abs:
						occupied[ca] = true
					used_colors[color] = true
					blocks.append({
						"id": "daily_%d" % (b_idx + 1),
						"color": color,
						"origin": [ox, oy],
						"cells": shape.duplicate(true),
						"axis_lock": null,
						"inner_color": null,
					})
					placed = true
					break
			if not placed:
				break

		if blocks.size() < 3:
			continue

		var gates: Array = []
		var color_keys := used_colors.keys()
		color_keys.sort()
		for idx in range(color_keys.size()):
			var c_name: String = color_keys[idx]
			var side: String = SIDES[idx % SIDES.size()]
			var limit := width if (side == "top" or side == "bottom") else height
			var length := 2 if limit >= 4 else 1
			var start: int = rng.randi() % maxi(1, limit - length + 1)
			gates.append({
				"side": side,
				"start": start,
				"length": length,
				"color": c_name,
			})

		var lvl := {
			"id": 9000,
			"width": width,
			"height": height,
			"time_limit": 90,
			"par_moves": blocks.size() + 2,
			"pillars": pillars,
			"gates": gates,
			"blocks": blocks,
			"date": date_str,
			"generator_version": GENERATOR_VERSION,
		}

		if LevelManager.validate_level_dict(lvl).is_empty() and _is_solvable_quick(lvl):
			return lvl

	# Guaranteed solvable fallback template if random attempts didn't converge
	var fallback := LevelManager.get_level(6)
	fallback["id"] = 9000
	fallback["date"] = date_str
	fallback["generator_version"] = GENERATOR_VERSION
	return fallback


func record_daily_completion(moves: int, time_remaining: int, stars: int) -> int:
	var today := get_today_date_str()
	var history: Dictionary = SaveManager.data.get("daily_history", {})
	var first_time_today := not history.has(today)

	var prev: Dictionary = history.get(today, {})
	var best_stars: int = max(stars, int(prev.get("stars", 0)))
	var prev_moves: int = int(prev.get("best_moves", 9999))
	var best_moves: int = min(moves, prev_moves) if prev_moves > 0 else moves

	history[today] = {
		"stars": best_stars,
		"best_moves": best_moves,
		"time_remaining": max(time_remaining, int(prev.get("time_remaining", 0))),
	}
	SaveManager.data["daily_history"] = history

	var reward := 0
	if first_time_today:
		var last_date := str(SaveManager.data.get("last_daily_date", ""))
		var streak := int(SaveManager.data.get("daily_streak", 0))
		if _is_yesterday(last_date, today):
			streak += 1
		else:
			streak = 1
		SaveManager.data["daily_streak"] = streak
		SaveManager.data["last_daily_date"] = today
		reward = 50 + min(streak * 10, 100)
		SaveManager.add_coins(reward)
		SaveManager.add_gems(2)

	SaveManager._check_achievements()
	SaveManager.save_game()
	return reward


func _is_yesterday(prev_date: String, today_date: String) -> bool:
	if prev_date.is_empty():
		return false
	var prev_unix := Time.get_unix_time_from_datetime_string(prev_date + "T00:00:00")
	var today_unix := Time.get_unix_time_from_datetime_string(today_date + "T00:00:00")
	var diff := today_unix - prev_unix
	return diff >= 80000 and diff <= 95000


func _hash_date(text: String) -> int:
	var h: int = 2166136261
	for i in range(text.length()):
		h = (h ^ text.unicode_at(i)) * 16777619
		h = h & 0x7FFFFFFF
	return h


func _is_solvable_quick(lvl: Dictionary) -> bool:
	# Lightweight BFS check (up to 4000 states) to guarantee generated daily is solvable
	var w := int(lvl["width"])
	var h := int(lvl["height"])
	var pillars := {}
	for p in lvl["pillars"]:
		pillars[Vector2i(int(p[0]), int(p[1]))] = true

	var gates: Array = lvl["gates"]
	var blocks: Array = lvl["blocks"]
	var init_pos: Array = []
	for b in blocks:
		init_pos.append(Vector2i(int(b["origin"][0]), int(b["origin"][1])))

	var queue: Array = [init_pos]
	var visited := {str(init_pos): true}
	var head := 0
	var states := 0

	while head < queue.size() and states < 4000:
		var pos_list: Array = queue[head]
		head += 1
		states += 1

		var all_cleared := true
		for p in pos_list:
			if p.x >= 0:
				all_cleared = false
				break
		if all_cleared:
			return true

		var occ := pillars.duplicate()
		for i in range(blocks.size()):
			var origin: Vector2i = pos_list[i]
			if origin.x < 0:
				continue
			for c in blocks[i]["cells"]:
				occ[Vector2i(origin.x + int(c[0]), origin.y + int(c[1]))] = true

		for i in range(blocks.size()):
			var origin: Vector2i = pos_list[i]
			if origin.x < 0:
				continue
			var b_color: String = blocks[i]["color"]
			var cells: Array = blocks[i]["cells"]
			var other_occ := occ.duplicate()
			for c in cells:
				other_occ.erase(Vector2i(origin.x + int(c[0]), origin.y + int(c[1])))

			# Check gate exits
			for g in gates:
				if str(g["color"]) != b_color:
					continue
				if _quick_can_exit(origin, cells, g, w, h, other_occ):
					var nxt := pos_list.duplicate()
					nxt[i] = Vector2i(-99, -99)
					var key := str(nxt)
					if not visited.has(key):
						visited[key] = true
						queue.append(nxt)

			# Check orthogonal slides (1 step or full slide)
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var dir: Vector2i = d
				var step := 1
				while true:
					var np: Vector2i = origin + dir * step
					var valid := true
					for c in cells:
						var wx: int = np.x + int(c[0])
						var wy: int = np.y + int(c[1])
						if wx < 0 or wx >= w or wy < 0 or wy >= h or other_occ.has(Vector2i(wx, wy)):
							valid = false
							break
					if not valid:
						break
					var nxt := pos_list.duplicate()
					nxt[i] = np
					var key := str(nxt)
					if not visited.has(key):
						visited[key] = true
						queue.append(nxt)
					step += 1

	return false


func _quick_can_exit(origin: Vector2i, cells: Array, gate: Dictionary, w: int, h: int, other_occ: Dictionary) -> bool:
	var side := str(gate["side"])
	var start := int(gate["start"])
	var length := int(gate["length"])

	if side == "left" or side == "right":
		var dx := -1 if side == "left" else 1
		for c in cells:
			var wy := origin.y + int(c[1])
			if wy < start or wy >= start + length:
				return false
			var x := origin.x + int(c[0]) + dx
			while (x >= 0 if dx < 0 else x < w):
				if other_occ.has(Vector2i(x, wy)):
					return false
				x += dx
		return true
	else:
		var dy := -1 if side == "top" else 1
		for c in cells:
			var wx := origin.x + int(c[0])
			if wx < start or wx >= start + length:
				return false
			var y := origin.y + int(c[1]) + dy
			while (y >= 0 if dy < 0 else y < h):
				if other_occ.has(Vector2i(wx, y)):
					return false
				y += dy
		return true
