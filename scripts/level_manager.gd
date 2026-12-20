extends Node
## Loads, validates, and serves JSON-based level definitions.

const LEVEL_DATA_PATH := "res://levels/level_data.json"
const VALID_COLORS := ["coral", "teal", "amber", "indigo", "plum"]
const VALID_SIDES := ["top", "bottom", "left", "right"]

var levels: Array[Dictionary] = []


func _ready() -> void:
	load_levels()


func load_levels() -> void:
	levels.clear()
	if not FileAccess.file_exists(LEVEL_DATA_PATH):
		push_error("LevelManager: Missing level_data.json")
		return

	var file := FileAccess.open(LEVEL_DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("LevelManager: Cannot open level_data.json")
		return

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()

	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("levels"):
		push_error("LevelManager: Invalid level_data.json root structure")
		return

	var raw_levels: Array = parsed["levels"]
	for item in raw_levels:
		if typeof(item) == TYPE_DICTIONARY:
			var errs := validate_level_dict(item)
			if errs.is_empty():
				levels.append(item)
			else:
				push_warning("LevelManager: Skipping invalid level: %s" % str(errs))


func get_level_count() -> int:
	return levels.size()


func get_level(level_id: int) -> Dictionary:
	for lvl in levels:
		if int(lvl.get("id", 0)) == level_id:
			return lvl.duplicate(true)
	if not levels.is_empty():
		return levels[0].duplicate(true)
	return {}


func calculate_stars(moves: int, par_moves: int) -> int:
	if moves <= par_moves:
		return 3
	elif moves <= par_moves + 3:
		return 2
	return 1


func validate_level_dict(level: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	for key in ["id", "width", "height", "time_limit", "par_moves", "pillars", "gates", "blocks"]:
		if not level.has(key):
			errors.append("Missing key: " + key)
	if not errors.is_empty():
		return errors

	var w := int(level["width"])
	var h := int(level["height"])
	if w < 3 or h < 3 or w > 8 or h > 9:
		errors.append("Invalid dimensions")
		return errors

	var occupied := {}
	for p in level["pillars"]:
		if typeof(p) != TYPE_ARRAY or p.size() != 2:
			errors.append("Invalid pillar")
			continue
		var px := int(p[0])
		var py := int(p[1])
		if px < 0 or px >= w or py < 0 or py >= h:
			errors.append("Pillar out of bounds")
			continue
		var key := Vector2i(px, py)
		if occupied.has(key):
			errors.append("Duplicate pillar")
		occupied[key] = true

	var gates: Array = level["gates"]
	if gates.is_empty():
		errors.append("No gates")
	for g in gates:
		var side := str(g.get("side", ""))
		var start := int(g.get("start", -1))
		var length := int(g.get("length", 0))
		var color := str(g.get("color", ""))
		if not VALID_SIDES.has(side) or not VALID_COLORS.has(color):
			errors.append("Invalid gate side/color")
			continue
		var limit := w if (side == "top" or side == "bottom") else h
		if start < 0 or length < 1 or start + length > limit:
			errors.append("Gate out of bounds")

	var blocks: Array = level["blocks"]
	if blocks.is_empty():
		errors.append("No blocks")
	for b in blocks:
		var color := str(b.get("color", ""))
		if not VALID_COLORS.has(color):
			errors.append("Invalid block color")
		var origin: Array = b.get("origin", [])
		var cells: Array = b.get("cells", [])
		if origin.size() != 2 or cells.is_empty():
			errors.append("Invalid block origin/cells")
			continue
		var ox := int(origin[0])
		var oy := int(origin[1])
		for c in cells:
			var wx := ox + int(c[0])
			var wy := oy + int(c[1])
			if wx < 0 or wx >= w or wy < 0 or wy >= h:
				errors.append("Block cell out of bounds")
			else:
				var key := Vector2i(wx, wy)
				if occupied.has(key):
					errors.append("Overlapping block/pillar at %s" % str(key))
				occupied[key] = true

	return errors
