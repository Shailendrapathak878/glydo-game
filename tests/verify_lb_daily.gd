extends SceneTree

const OUT_DIR := "D:/GLYDO/tests/lb_daily_screenshots"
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

func _shot(fname: String, sz: Vector2i) -> void:
	root.size = sz
	await process_frame
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	_check(img != null and img.save_png(OUT_DIR + "/" + fname) == OK, "Saved " + fname)

func _run() -> void:
	var sm := root.get_node_or_null("SaveManager")
	var orig_save: Dictionary = sm.data.duplicate(true)

	# 1. Test daily points tracking & date rollover reset
	sm.data = sm._default_data()
	sm.record_level_win(1, 3, 2, 30)
	_check(sm.get_daily_points() == 150, "record_level_win(3 stars) adds 150 daily_points")
	sm.data["daily_date"] = "2020-01-01"
	_check(sm.get_daily_points() == 0, "Changing daily_date resets get_daily_points() to 0")
	sm.record_level_win(2, 2, 5, 20)
	_check(sm.get_daily_points() == 100, "New day win starts fresh at 100 daily_points")

	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	main._open_modal("leaderboard")
	await process_frame
	var lb: GlydoLeaderboardScreen = main._leaderboard_screen
	_check(is_instance_valid(lb), "GlydoLeaderboardScreen opened")

	# 2. Rapid tab switching 10x
	for i in range(10):
		lb._select_tab(1 if i % 2 == 0 else 0)
		await process_frame
	_check(true, "Rapid 10x tab switch completed without crash")
	_check(main._lb_cache.size() >= 2, "Leaderboard cache populated for global & daily")

	# 3. Daily with data (matching preview: Aarav/Maya/Leo, #18 Player 340 pts)
	var daily_demo := {
		"tab": 1,
		"season_text": "Resets in: 5h 20m",
		"top3": [
			{"name": "Aarav", "score": 640, "avatar": "av_aarav"},
			{"name": "Maya", "score": 580, "avatar": "av_maya"},
			{"name": "Leo", "score": 520, "avatar": "av_leo"},
		],
		"rows": [
			{"rank": 4, "name": "Sofia", "score": 470, "avatar": "av_sofia"},
			{"rank": 5, "name": "Kai", "score": 430, "avatar": "av_kai"},
			{"rank": 6, "name": "Emma", "score": 385, "avatar": "av_emma"},
		],
		"me": {"rank": 18, "name": "Player", "score": 340, "avatar": "av_player", "suffix": " pts"},
	}
	lb.set_data(daily_demo)
	await _shot("daily_data_1080x2400.png", Vector2i(1080, 2400))
	await _shot("daily_data_1080x1920.png", Vector2i(1080, 1920))

	# 4. Daily empty state (0 scores today)
	lb.set_data({
		"tab": 1,
		"season_text": "Resets in: 5h 20m",
		"top3": [],
		"rows": [],
		"me": {"rank": 0, "name": "Player", "score": 0, "avatar": "av_player", "suffix": " pts"},
	})
	await _shot("daily_empty_1080x1920.png", Vector2i(1080, 1920))

	# 5. Daily player in Top 3 + large score (1,250,000)
	lb.set_data({
		"tab": 1,
		"season_text": "Resets in: 5h 20m",
		"top3": [
			{"name": "Player", "score": 1250000, "avatar": "av_player"},
			{"name": "Maya", "score": 580, "avatar": "av_maya"},
			{"name": "Leo", "score": 520, "avatar": "av_leo"},
		],
		"rows": [{"rank": 4, "name": "Sofia", "score": 470, "avatar": "av_sofia"}],
		"me": {"rank": 1, "name": "Player", "score": 1250000, "avatar": "av_player", "suffix": " pts"},
	})
	await _shot("daily_top3_1080x1920.png", Vector2i(1080, 1920))

	# 6. show_tabs = false
	lb.show_tabs = false
	lb.set_data(GlydoLeaderboardScreen.demo_data())
	await _shot("show_tabs_false_1080x1920.png", Vector2i(1080, 1920))

	# Restore save
	sm.data = orig_save
	sm.save_game()

	print("VERIFY_LB_DAILY_DONE failures=%d" % _failures)
	quit(0 if _failures == 0 else 1)
