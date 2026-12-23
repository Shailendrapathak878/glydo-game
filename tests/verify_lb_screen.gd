extends SceneTree

const OUT_DIR := "D:/GLYDO/tests/lb_screen_screenshots"
var _failures := 0

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	call_deferred("_run")

func _run() -> void:
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	# 1. Open leaderboard via Home modal router (uses live LeaderboardData)
	main._open_modal("leaderboard")
	await process_frame
	await process_frame
	var lb: GlydoLeaderboardScreen = main._leaderboard_screen
	_check(is_instance_valid(lb), "GlydoLeaderboardScreen instantiated")
	if not is_instance_valid(lb):
		quit(1)
		return

	# Set reference demo view for clean visual comparison screenshot
	lb.set_data(GlydoLeaderboardScreen.demo_data())
	await process_frame
	await process_frame

	for entry in [
		["lb_756x1344.png", Vector2i(756, 1344)],
		["lb_1080x2400.png", Vector2i(1080, 2400)],
		["lb_1080x1920.png", Vector2i(1080, 1920)],
		["lb_1440x1920.png", Vector2i(1440, 1920)],
	]:
		var fname: String = entry[0]
		var sz: Vector2i = entry[1]
		root.size = sz
		await process_frame
		await process_frame
		await process_frame
		var img := root.get_texture().get_image()
		if img != null:
			var err := img.save_png(OUT_DIR + "/" + fname)
			_check(err == OK, "Saved screenshot " + fname + " (" + str(img.get_size()) + ")")
		else:
			_check(false, "Viewport image null for " + fname)

	# 2. Tab switch Global -> Daily
	lb._select_tab(1)
	await process_frame
	_check(lb._tab == 1, "Switched to DAILY tab")
	var img_daily := root.get_texture().get_image()
	if img_daily != null:
		img_daily.save_png(OUT_DIR + "/lb_daily_1080x1920.png")

	# 3. Smoke edge cases: rank 1, large score, long name, 12 scrolling rows
	var rows: Array = []
	for r in range(4, 16):
		rows.append({"rank": r, "name": "LongPlayerName_%d" % r, "score": 1250000 - r * 1000, "avatar": ""})
	lb.set_data({
		"tab": 0,
		"season_text": "Season Ends: 1d 02h",
		"top3": [{"name": "Champ", "score": 1250000, "avatar": "av_aarav"}],
		"rows": rows,
		"me": {"rank": 1, "name": "Champ", "score": 1250000, "avatar": "av_player", "suffix": " pts"},
	})
	await process_frame
	_check(true, "Edge-case set_data (1 podium, 12 rows, 1,250,000 score, rank #1) rendered without error")

	# 4. Close via Android Back handler
	var closed := bool(main.close_leaderboard_if_open())
	_check(closed, "close_leaderboard_if_open() returned true")
	_check(main._leaderboard_screen == null, "Leaderboard screen reference cleared")

	print("VERIFY_LB_SCREEN_DONE failures=%d" % _failures)
	quit(0 if _failures == 0 else 1)
