extends SceneTree
## Renders Level Select across 5 mobile resolutions (9:16 through 9:20) and 3 progress states
## into res://screenshots/ and verifies fixed-layer scroll stability + locked-node safety.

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
	var ls_scene := load("res://scenes/level_select.tscn") as PackedScene
	var sizes := [
		["1080x1920", Vector2i(1080, 1920)],
		["1080x2160", Vector2i(1080, 2160)],
		["1080x2340", Vector2i(1080, 2340)],
		["1080x2400", Vector2i(1080, 2400)],
		["720x1280", Vector2i(720, 1280)],
	]
	var mid_stars := {1: 3, 2: 3, 3: 3, 4: 3, 5: 3, 6: 3, 7: 3, 8: 3}

	# 1) Multi-resolution captures in mid-progress state (matches attached reference)
	for entry in sizes:
		var label: String = entry[0]
		var sz: Vector2i = entry[1]
		var sv := _make_vp(sz)
		var ls := ls_scene.instantiate()
		ls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sv.add_child(ls)
		await process_frame
		ls.set_progress(9, mid_stars, 12, 9)
		await process_frame
		await process_frame
		await process_frame

		var img := sv.get_texture().get_image()
		var out_path := OUT_DIR + "level_select_%s.png" % label
		img.save_png(ProjectSettings.globalize_path(out_path))
		print("Saved ", out_path, " size=", img.get_size())

		if label == "1080x1920":
			_verify_fixed_stability(ls, label)
			await process_frame
			ls.set_scroll_fraction(1.0)
			await process_frame
			await process_frame
			sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "level_select_1080x1920_top.png"))
			ls.set_scroll_fraction(0.0)
			await process_frame
			await process_frame
			sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "level_select_1080x1920_bot.png"))

		sv.queue_free()
		await process_frame

	# 2) Three progress state captures at 1080x1920
	var states := [
		["fresh", 1, {}, 12, 1],
		["mid", 9, mid_stars, 12, 9],
		["all_done", 12, {1: 3, 2: 3, 3: 3, 4: 3, 5: 3, 6: 3, 7: 3, 8: 3, 9: 3, 10: 3, 11: 3, 12: 3}, 12, 12],
	]
	for st in states:
		var sname: String = st[0]
		var sv := _make_vp(Vector2i(1080, 1920))
		var ls := ls_scene.instantiate()
		ls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sv.add_child(ls)
		await process_frame
		ls.set_progress(int(st[1]), st[2] as Dictionary, int(st[3]), int(st[4]))
		await process_frame
		await process_frame
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "level_select_state_%s.png" % sname))
		print("Saved state=", sname, " current=", ls.current_level_id, " unlocked=", ls.unlocked_level)

		if sname == "mid":
			# Verify locked Level 13 ("coming soon") never emits level_selected
			var fired := [false]
			ls.level_selected.connect(func(_id: int) -> void: fired[0] = true)
			ls._handle_level_tap(13)
			await process_frame
			_assert(not fired[0], "Coming-soon Level 13 does NOT emit level_selected")

			# Verify locked Level 10 does NOT emit level_selected
			ls._handle_level_tap(10)
			await process_frame
			_assert(not fired[0], "Locked Level 10 does NOT emit level_selected")

			# Verify drag > 12px does NOT trigger a tap
			var n9: Control = ls.get_node_control(9)
			_assert(n9 != null, "Node 9 exists in mid state")
			var down := InputEventMouseButton.new()
			down.button_index = MOUSE_BUTTON_LEFT
			down.pressed = true
			down.position = n9.position + ls._scroll_world.position + n9.size * 0.5
			ls._on_window_input(down)
			var move := InputEventMouseMotion.new()
			move.position = down.position + Vector2(0.0, 48.0)
			move.relative = Vector2(0.0, 48.0)
			ls._on_window_input(move)
			var up := InputEventMouseButton.new()
			up.button_index = MOUSE_BUTTON_LEFT
			up.pressed = false
			up.position = move.position
			ls._on_window_input(up)
			await process_frame
			_assert(not fired[0], "Drag (>12px) on Node 9 does NOT misfire tap")

		sv.queue_free()
		await process_frame

	print("=== VERIFY LEVEL SELECT COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _verify_fixed_stability(ls: Control, label: String) -> void:
	ls.set_scroll_fraction(0.0)
	var fixed_bot: Dictionary = ls.get_fixed_positions()
	var n1_bot: Vector2 = ls.get_node_control(1).global_position
	var n13_bot: Vector2 = ls.get_node_control(13).global_position
	var thumb_bot: float = ls._thumb.position.y

	ls.set_scroll_fraction(1.0)
	var fixed_top: Dictionary = ls.get_fixed_positions()
	var n1_top: Vector2 = ls.get_node_control(1).global_position
	var n13_top: Vector2 = ls.get_node_control(13).global_position
	var thumb_top: float = ls._thumb.position.y

	for key in fixed_bot.keys():
		var delta: float = (fixed_bot[key] as Vector2).distance_to(fixed_top[key] as Vector2)
		_assert(delta < 0.01, "[%s] Fixed '%s' stayed pixel-stable on scroll (delta=%.4f)" % [label, key, delta])

	_assert(n1_bot.distance_to(n1_top) > 100.0, "[%s] Node 1 scrolled vertically (%.1f -> %.1f)" % [label, n1_bot.y, n1_top.y])
	_assert(n13_bot.distance_to(n13_top) > 100.0, "[%s] Node 13 scrolled vertically (%.1f -> %.1f)" % [label, n13_bot.y, n13_top.y])
	_assert(thumb_top < thumb_bot - 100.0, "[%s] Scrollbar thumb moved up with scroll (%.1f -> %.1f)" % [label, thumb_bot, thumb_top])


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
