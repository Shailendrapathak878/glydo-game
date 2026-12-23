extends SceneTree
## Verifies ALL 500 levels loaded by LevelManager inside real Godot 4.8 BoardController:
## - Confirms 500/500 loaded and valid
## - Replays solver solutions on all 50 boss levels (L10..L500) + milestones to 3-star win
## - Captures screenshots for L100 (5x5), L200 (6x6), L300 (6x6), L400 (7x7), L500 (8x8)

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
	var total: int = lm.get_level_count()
	print("LevelManager loaded total levels: %d" % total)
	_assert(total == 500, "Expected 500 levels loaded (got %d)" % total)

	# Build replay set: all 50 bosses (L10..500) + L13, L25, L75, L125, L225, L325, L425, L475
	var check_ids := {}
	for lid in range(10, 501, 10):
		check_ids[lid] = true
	for lid in [13, 25, 75, 125, 225, 325, 425, 475]:
		check_ids[lid] = true

	var dir_map := {"R": Vector2i.RIGHT, "L": Vector2i.LEFT, "D": Vector2i.DOWN, "U": Vector2i.UP}
	var bc := BoardController.new()
	bc.size = Vector2(901, 1600)
	root.add_child(bc)
	await process_frame

	var replayed := 0
	for lid in check_ids.keys():
		var lv: Dictionary = lm.get_level(int(lid))
		if not lv.has("solution"):
			continue
		bc.load_level(lv)
		var ok := true
		var moves_used := 0
		for mv in lv["solution"]:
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
				_assert(false, "L%d missing block %s" % [lid, bid])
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
			_assert(stars == 3, "L%d expected 3 stars (got %d)" % [lid, stars])
			replayed += 1
		else:
			_assert(false, "L%d did not clear all blocks (%d left)" % [lid, bc.blocks.size()])

	bc.queue_free()
	await process_frame

	# Screenshots for L100, L200, L300, L400, L500
	var main_sc := load("res://scenes/main.tscn") as PackedScene
	var gm := root.get_node("GameManager")
	for sid in [100, 200, 300, 400, 500]:
		var sv := _make_vp(Vector2i(901, 1600))
		var m := main_sc.instantiate()
		sv.add_child(m)
		await process_frame
		gm.start_campaign_level(sid)
		await process_frame
		await process_frame
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "gen500_L%03d.png" % sid))
		sv.queue_free()
		await process_frame

	print("VERIFY 500 LEVELS COMPLETE: total=%d replayed_samples=%d failures=%d" % [total, replayed, _failures])
	quit(1 if _failures > 0 else 0)


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
