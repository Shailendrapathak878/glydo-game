extends SceneTree
## Renders WinPopup at 1024x1536 (reference data), 5 phone resolutions, and all
## key visual states into res://screenshots/ (gitignored).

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
	var sc := load("res://scenes/win_popup.tscn") as PackedScene
	var ref_data := {
		"title_text": "Level 28",
		"stars": 3,
		"coins_earned": 20,
		"coins_total": 3450,
		"gems_total": 120,
		"can_double": true,
		"can_next": true,
		"instant": true,
	}

	# 1) Reference size + phone resolutions
	var sizes := [
		["1024x1536", Vector2i(1024, 1536)],
		["1080x1920", Vector2i(1080, 1920)],
		["1080x2160", Vector2i(1080, 2160)],
		["1080x2340", Vector2i(1080, 2340)],
		["1080x2400", Vector2i(1080, 2400)],
		["720x1280", Vector2i(720, 1280)],
	]
	for entry in sizes:
		var tag: String = entry[0]
		var sz: Vector2i = entry[1]
		var sv := _make_vp(sz)
		var wp := sc.instantiate()
		sv.add_child(wp)
		await process_frame
		wp.setup(ref_data)
		await process_frame
		await process_frame
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "win_popup_%s.png" % tag))
		print("Saved win_popup_%s.png" % tag)
		sv.queue_free()
		await process_frame

	# 2) Key visual states at 1024x1536
	var states := [
		["2stars", {"title_text": "Level 28", "stars": 2, "coins_earned": 20, "coins_total": 3450, "gems_total": 120, "can_double": true, "can_next": true, "instant": true}],
		["1star", {"title_text": "Level 28", "stars": 1, "coins_earned": 20, "coins_total": 3450, "gems_total": 120, "can_double": true, "can_next": true, "instant": true}],
		["0stars", {"title_text": "Level 28", "stars": 0, "coins_earned": 15, "coins_total": 3450, "gems_total": 120, "can_double": true, "can_next": true, "instant": true}],
		["no_next", {"title_text": "Daily Challenge", "stars": 3, "coins_earned": 50, "coins_total": 3500, "gems_total": 120, "can_double": true, "can_next": false, "instant": true}],
		["claimed", {"title_text": "Level 28", "stars": 3, "coins_earned": 40, "coins_total": 3490, "gems_total": 120, "can_double": false, "can_next": true, "instant": true}],
		["challenge_long", {"title_text": "Perfect Clear", "stars": 3, "coins_earned": 125, "coins_total": 12345, "gems_total": 990, "can_double": true, "can_next": false, "instant": true}],
	]
	for entry in states:
		var sname: String = entry[0]
		var sv := _make_vp(Vector2i(1024, 1536))
		var wp := sc.instantiate()
		sv.add_child(wp)
		await process_frame
		wp.setup(entry[1] as Dictionary)
		await process_frame
		await process_frame
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "win_popup_state_%s.png" % sname))
		if sname == "no_next":
			_assert(not wp._next_btn.visible, "no_next hides Next Level button")
			_assert(wp._home_btn.size.x >= 760.0, "no_next expands Home button to full row width")
		elif sname == "claimed":
			_assert(wp._ad_btn_hit.disabled, "claimed disables 2x ad button")
			_assert(not wp._x2_tag.visible, "claimed hides x2 badge")
		elif sname == "challenge_long":
			_assert(wp._coin_label.text == "12,345", "long coin amount formatted as '12,345'")
		sv.queue_free()
		await process_frame

	# 3) Live reward doubling check
	var sv2 := _make_vp(Vector2i(1024, 1536))
	var wp2 := sc.instantiate()
	sv2.add_child(wp2)
	await process_frame
	wp2.setup(ref_data)
	wp2.apply_double_bonus(40, 3470)
	await create_timer(0.55).timeout
	_assert(wp2._coin_label.text == "3,470", "apply_double_bonus updates coin pill to 3,470")
	_assert(wp2._reward_label.text == "+40", "apply_double_bonus updates reward label to +40")
	_assert(wp2._ad_btn_hit.disabled and not wp2._x2_tag.visible, "apply_double_bonus disables ad button and hides x2 tag")
	sv2.queue_free()
	await process_frame

	print("=== VERIFY WIN POPUP COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
