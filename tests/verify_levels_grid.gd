extends SceneTree
## Renders LevelsGrid (4x5 paginated SELECT LEVEL screen) across mobile resolutions
## and verifies reference-matched tile states, pagination, and locked-node safety.

const OUT_DIR := "res://screenshots/"

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var sc := load("res://scenes/levels_grid.tscn") as PackedScene
	var ref_stars := {1: 3, 2: 3, 3: 3, 4: 2, 5: 3, 6: 3, 7: 3, 8: 2, 9: 1}

	var sizes := [
		["1080x1920", Vector2i(1080, 1920)],
		["1080x2400", Vector2i(1080, 2400)],
		["720x1280", Vector2i(720, 1280)],
	]
	for entry in sizes:
		var tag: String = entry[0]
		var sz: Vector2i = entry[1]
		var sv := SubViewport.new()
		sv.size = sz
		sv.size_2d_override = sz
		sv.size_2d_override_stretch = true
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(sv)

		var lg := sc.instantiate()
		lg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sv.add_child(lg)
		await process_frame
		# Exact reference preview: coins 230, gems 10, 1-8 done, 9 current (1★), 10 next (0★), 11-20 locked
		lg.set_preview_state(230, 10, 10, 9, ref_stars, 12)
		await process_frame
		await process_frame
		await process_frame

		var p := OUT_DIR + "levels_grid_%s.png" % tag
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(p))
		print("Saved ", p)

		if tag == "1080x1920":
			_assert(lg.page == 0, "Opens on page 0 for level 9")
			_assert(lg.page_label.text == "1 - 20", "Page pill shows '1 - 20'")
			_assert(lg._tile_state(1) == "done", "Level 1 state is 'done'")
			_assert(lg._tile_state(9) == "current", "Level 9 state is 'current'")
			_assert(lg._tile_state(10) == "next", "Level 10 state is 'next'")
			_assert(lg._tile_state(11) == "locked", "Level 11 state is 'locked'")
			_assert(lg._tile_state(13) == "locked", "Level 13 (> playable) state is 'locked'")

			# Capture page 2 (21 - 40)
			lg.go_page(1, 1)
			await create_timer(0.40).timeout
			_assert(lg.page == 1 and lg.page_label.text == "21 - 40", "Page 2 shows '21 - 40'")
			sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "levels_grid_page2.png"))

		sv.queue_free()
		await process_frame

	print("=== VERIFY LEVELS GRID COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)
