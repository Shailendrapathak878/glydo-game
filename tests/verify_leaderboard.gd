extends SceneTree
## Renders LeaderboardPopup (Leaderboard_Pack) over the real Home screen at all 8 required
## aspect ratios and states, logs element % bounds vs reference, and verifies behavior.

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
	var main_sc := load("res://scenes/main.tscn") as PackedScene
	var gm := root.get_node("GameManager")

	# 1) All 8 required resolutions (756x1344 reference + mobile + tablet)
	var sizes := [
		["756x1344", Vector2i(756, 1344)],
		["720x1600", Vector2i(720, 1600)],
		["720x1280", Vector2i(720, 1280)],
		["1080x1920", Vector2i(1080, 1920)],
		["1080x2160", Vector2i(1080, 2160)],
		["1080x2340", Vector2i(1080, 2340)],
		["1080x2400", Vector2i(1080, 2400)],
		["1200x1600", Vector2i(1200, 1600)],
	]
	for entry in sizes:
		var tag: String = entry[0]
		var sz: Vector2i = entry[1]
		var sv := _make_vp(sz)
		var main := main_sc.instantiate()
		sv.add_child(main)
		await process_frame
		main._open_leaderboard("global", 16, "Player")  # 16*50 = 800 pts
		await process_frame
		await process_frame
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "lb_pack_%s.png" % tag))
		print("Saved lb_pack_%s.png" % tag)
		if tag == "756x1344":
			var lb: LeaderboardPopup = main._leaderboard_popup
			var rects := lb.get_element_rects_px()
			print("=== ELEMENT BOUNDS AT 756x1344 (% of screen) ===")
			for k in rects:
				var r: Rect2 = rects[k]
				print("  %s: x=%.2f..%.2f%%  y=%.2f..%.2f%%" % [
					k,
					r.position.x / 756.0 * 100.0,
					r.end.x / 756.0 * 100.0,
					r.position.y / 1344.0 * 100.0,
					r.end.y / 1344.0 * 100.0,
				])
			_assert(lb._you_name_lbl.text == "Player", "YOU bar displays player name")
			_assert(lb._you_pts_lbl.text == "800 pts", "YOU bar displays 800 pts (16 * 50)")
			# Android back closes leaderboard FIRST
			gm._handle_back_button()
			await process_frame
			_assert(not lb.visible, "Android Back closes Leaderboard popup first")
			# Repeated open/close stability
			for _i in range(3):
				main._open_leaderboard("global", 16, "Player")
				lb.close_popup()
			_assert(not lb.visible, "Repeated open/close works cleanly")
		sv.queue_free()
		await process_frame

	# 2) Key states at 756x1344
	var states := [
		["daily", "daily", 4, "Player", false],
		["fresh", "global", 0, "Player", false],
		["in_list", "global", 35, "Player", false],
		["podium", "global", 60, "Champion", false],
		["long_name", "global", 16, "SuperLongNameX", false],
		["scrolled_bottom", "global", 16, "Player", true],
	]
	for st in states:
		var sname: String = st[0]
		var sv := _make_vp(Vector2i(756, 1344))
		var main := main_sc.instantiate()
		sv.add_child(main)
		await process_frame
		main._open_leaderboard(str(st[1]), int(st[2]), str(st[3]))
		var lb: LeaderboardPopup = main._leaderboard_popup
		await process_frame
		if bool(st[4]):
			lb.scroll_to_bottom()
			await process_frame
		await process_frame
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "lb_pack_state_%s.png" % sname))
		if sname == "daily":
			_assert(lb.get_active_tab() == "daily" and lb._season_lbl.text.begins_with("Resets In:"), "DAILY tab switches timer to 'Resets In:'")
		elif sname == "podium":
			_assert(lb._you_rank_lbl.text == "#1", "Player with 3,000 pts ranks #1 on podium")
		elif sname == "fresh":
			_assert(lb._you_pts_lbl.text == "0 pts", "Fresh save shows 0 pts")
		sv.queue_free()
		await process_frame

	print("=== VERIFY LEADERBOARD COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
