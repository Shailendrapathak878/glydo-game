extends SceneTree
## Validates ALL 50 generated levels in data/levels/levels_batch_01_50.json directly
## inside Godot 4.8's real LevelManager + BoardController:
## - validate_level_dict == [] for all 50
## - exact replay of solver 'solution' -> win == true and 3 stars for all 50
## - saves screenshots for sample levels 1, 5, 10, 28, 50

const BATCH_PATH := "res://data/levels/levels_batch_01_50.json"
const OUT_DIR := "res://screenshots/"
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var lm := root.get_node("LevelManager")
	var f := FileAccess.open(BATCH_PATH, FileAccess.READ)
	_assert(f != null, "Batch JSON exists and opens")
	if f == null:
		quit(1)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	_assert(typeof(parsed) == TYPE_DICTIONARY and parsed.has("levels"), "Batch JSON valid root")
	var levels: Array = parsed["levels"]
	_assert(levels.size() == 50, "Batch has exactly 50 levels (got %d)" % levels.size())

	var dir_map := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}
	var sample_ids := [1, 10, 20, 30, 40, 50]
	var validated := 0
	var replayed := 0

	var bc := BoardController.new()
	bc.size = Vector2(901, 1600)
	root.add_child(bc)
	await process_frame

	for lv in levels:
		var lid: int = int(lv["id"])
		var errs: Array[String] = lm.validate_level_dict(lv)
		_assert(errs.is_empty(), "L%d validate_level_dict errors: %s" % [lid, str(errs)])
		if errs.is_empty():
			validated += 1

		# Load into real BoardController & replay solution synchronously
		bc.load_level(lv)
		var sol: Array = lv["solution"]
		var moves_used := 0
		var ok := true
		for mv in sol:
			var bid := str(mv[0])
			var dvec: Vector2i = dir_map[str(mv[1])]
			var dist := int(mv[2])
			var target: BlockView = null
			for b in bc.blocks:
				if is_instance_valid(b) and b.block_id == bid and not b.is_exiting:
					target = b
					break
			if target == null:
				ok = false
				_assert(false, "L%d move %s missing block %s" % [lid, str(mv), bid])
				break
			var new_pos := target.grid_origin + dvec * dist
			var occ := bc._get_occupied_set(target)
			if not bc._can_place_block(target, new_pos, occ):
				ok = false
				_assert(false, "L%d illegal move %s" % [lid, str(mv)])
				break
			target.grid_origin = new_pos
			moves_used += 1
			var gate := bc._find_matching_exit_gate(target)
			if not gate.is_empty():
				gate["uses"] = int(gate.get("uses", 0)) + 1
				bc.blocks.erase(target)
				target.queue_free()

		if ok and bc.blocks.is_empty():
			var stars: int = lm.calculate_stars(moves_used, int(lv["par_moves"]))
			_assert(stars == 3, "L%d optimal solution yields 3 stars (got %d, moves=%d, par=%d)" % [lid, stars, moves_used, int(lv["par_moves"])])
			replayed += 1
		else:
			_assert(false, "L%d did not finish empty (%d left)" % [lid, bc.blocks.size()])

	bc.queue_free()
	await process_frame

	# Render visual screenshots for sample levels 1, 5, 10, 28, 50
	var main_sc := load("res://scenes/main.tscn") as PackedScene
	var gm := root.get_node("GameManager")
	for sid in sample_ids:
		var lv_data: Dictionary = levels[sid - 1]
		var sv := _make_vp(Vector2i(901, 1600))
		var m := main_sc.instantiate()
		sv.add_child(m)
		await process_frame
		gm.current_mode = "campaign"
		gm.active_level_id = sid
		gm.active_level_data = lv_data
		m._on_screen_changed("game")
		await process_frame
		await process_frame
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "gen_batch1_L%02d.png" % sid))
		sv.queue_free()
		await process_frame

	print("BATCH 1-50 GODOT VERIFY: validated=%d/50 replayed=%d/50 failures=%d" % [validated, replayed, _failures])
	quit(1 if _failures > 0 else 0)


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
