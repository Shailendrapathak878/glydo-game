extends Node
## Loads, validates, and serves JSON-based level definitions.

const LEVEL_DATA_PATH := "res://levels/level_data.json"
const GENERATED_PACK_PATHS := [
	"res://data/levels/packs/pack_001_050.json",
	"res://data/levels/packs/pack_051_100.json",
	"res://data/levels/packs/pack_101_150.json",
	"res://data/levels/packs/pack_151_200.json",
	"res://data/levels/packs/pack_201_250.json",
	"res://data/levels/packs/pack_251_300.json",
	"res://data/levels/packs/pack_301_350.json",
	"res://data/levels/packs/pack_351_400.json",
	"res://data/levels/packs/pack_401_450.json",
	"res://data/levels/packs/pack_451_500.json",
	"res://data/levels/packs/pack_501_550.json",
	"res://data/levels/packs/pack_551_600.json",
	"res://data/levels/packs/pack_601_650.json",
	"res://data/levels/packs/pack_651_700.json",
	"res://data/levels/packs/pack_701_750.json",
	"res://data/levels/packs/pack_751_800.json",
	"res://data/levels/packs/pack_801_850.json",
	"res://data/levels/packs/pack_851_900.json",
	"res://data/levels/packs/pack_901_950.json",
	"res://data/levels/packs/pack_951_1000.json",
]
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
	var loaded_ids := {}
	for item in raw_levels:
		if typeof(item) == TYPE_DICTIONARY:
			var errs := validate_level_dict(item)
			if errs.is_empty():
				levels.append(item)
				loaded_ids[int(item.get("id", 0))] = true
			else:
				push_warning("LevelManager: Skipping invalid level: %s" % str(errs))

	# Append generated & solver-verified levels (L13-500) without overriding curated L1-12
	for pack_path in GENERATED_PACK_PATHS:
		if not FileAccess.file_exists(pack_path):
			continue
		var bf := FileAccess.open(pack_path, FileAccess.READ)
		if bf == null:
			continue
		var bparsed: Variant = JSON.parse_string(bf.get_as_text())
		bf.close()
		if typeof(bparsed) == TYPE_DICTIONARY and bparsed.has("levels"):
			for item in bparsed["levels"]:
				if typeof(item) == TYPE_DICTIONARY:
					var lid := int(item.get("id", 0))
					if not loaded_ids.has(lid):
						var berrs := validate_level_dict(item)
						if berrs.is_empty():
							levels.append(item)
							loaded_ids[lid] = true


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
	var par := maxi(1, par_moves)
	var three_star_limit := par + int(floor(par * 0.1))
	var two_star_limit := par + maxi(3, int(round(par * 0.35)))
	if moves <= three_star_limit:
		return 3
	elif moves <= two_star_limit:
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
