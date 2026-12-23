class_name GlydoLevelAdapter
extends RefCounted
## Converts GLYDO's JSON level Dictionary (LevelManager / DailyChallenge / ChallengeManager)
## into a LevelData instance for the new DynamicBoard visual layer.
## Never assumes grid size or gate positions — everything is read from the level dictionary.

const COLOR_TO_GP := {
	"coral": "red",
	"red": "red",
	"indigo": "blue",
	"blue": "blue",
	"amber": "yellow",
	"yellow": "yellow",
	"teal": "green",
	"green": "green",
	"plum": "purple",
	"purple": "purple",
}

const SIDE_TO_GP := {
	"top": LevelData.Side.TOP,
	"right": LevelData.Side.RIGHT,
	"bottom": LevelData.Side.BOTTOM,
	"left": LevelData.Side.LEFT,
}


static func map_color(glydo_color: String) -> String:
	var key := glydo_color.strip_edges().to_lower()
	return str(COLOR_TO_GP.get(key, "red"))


static func map_side(side_str: String) -> int:
	var key := side_str.strip_edges().to_lower()
	return int(SIDE_TO_GP.get(key, LevelData.Side.RIGHT))


static func from_dict(d: Dictionary, best_moves: int = 0) -> LevelData:
	var lv := LevelData.new()
	lv.number = int(d.get("id", 1))
	lv.cols = maxi(1, int(d.get("width", d.get("cols", 4))))
	lv.rows = maxi(1, int(d.get("height", d.get("rows", 4))))
	lv.par_moves = maxi(1, int(d.get("par_moves", 10)))
	lv.best_moves = maxi(0, best_moves)
	lv.time_limit = maxi(0, int(d.get("time_limit", 0)))

	for p in d.get("pillars", d.get("stones", [])):
		if p is Vector2i:
			lv.stones.append(p)
		elif p is Array and p.size() >= 2:
			lv.stones.append(Vector2i(int(p[0]), int(p[1])))

	for g in d.get("gates", []):
		if not (g is Dictionary):
			continue
		var gd: Dictionary = g
		var side_val: int = int(gd.get("side", LevelData.Side.RIGHT)) if (gd.get("side") is int) else map_side(str(gd.get("side", "right")))
		lv.add_gate(
			side_val,
			int(gd.get("start", 0)),
			maxi(1, int(gd.get("length", 1))),
			map_color(str(gd.get("color", "coral")))
		)
		var added_g: LevelData.GateDef = lv.gates[lv.gates.size() - 1]
		var sc = gd.get("switch_color", null)
		if sc != null and not str(sc).is_empty():
			added_g.switch_color = map_color(str(sc))
			added_g.switch_after = maxi(0, int(gd.get("switch_after", 1)))

	for b in d.get("blocks", []):
		if not (b is Dictionary):
			continue
		var bd: Dictionary = b
		var origin := Vector2i.ZERO
		var raw_origin = bd.get("origin", bd.get("pos", [0, 0]))
		if raw_origin is Vector2i:
			origin = raw_origin
		elif raw_origin is Array and raw_origin.size() >= 2:
			origin = Vector2i(int(raw_origin[0]), int(raw_origin[1]))

		var cells: Array = []
		for c in bd.get("cells", [[0, 0]]):
			if c is Vector2i:
				cells.append(c)
			elif c is Array and c.size() >= 2:
				cells.append(Vector2i(int(c[0]), int(c[1])))
		if cells.is_empty():
			cells.append(Vector2i.ZERO)

		var bdef: LevelData.BlockDef = lv.add_block(map_color(str(bd.get("color", "coral"))), cells, origin)
		var al = bd.get("axis_lock", null)
		if al != null:
			bdef.axis_lock = str(al).strip_edges().to_lower()
		var ic = bd.get("inner_color", null)
		if ic != null and not str(ic).is_empty():
			bdef.inner_color = map_color(str(ic))

	return lv
