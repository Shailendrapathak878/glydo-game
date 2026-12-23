extends SceneTree

var failures := 0
var _orig_data: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: ", msg)
	else:
		failures += 1
		printerr("FAIL: ", msg)


func _wait_frames(n: int = 3) -> void:
	for i in range(n):
		await process_frame


func _capture(path: String) -> void:
	await _wait_frames(4)
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("Saved ", path.get_file())


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://screenshots")
	var sm := root.get_node("SaveManager")
	var gm := root.get_node("GameManager")
	_orig_data = sm.data.duplicate(true)

	# Seed realistic mid-game save data so Mossy Courtyard = COMPLETED,
	# Jaipur Terracotta = CURRENT, Ceramic Rangoli = LOCKED, Speed Escaper = CLAIMABLE (5/5)
	sm.data["player_name"] = "Player"
	sm.data["coins"] = 790
	sm.data["gems"] = 10
	sm.data["daily_streak"] = 5
	sm.data["achievements"] = []
	var completed: Dictionary = {}
	for i in range(1, 15):
		completed[str(i)] = {"stars": 3 if i <= 5 else 2, "best_moves": 5, "best_time": 40}
	sm.data["completed_levels"] = completed
	sm.data["current_level"] = 15
	sm.data["player_level"] = 3

	var main_scn := load("res://scenes/main.tscn") as PackedScene
	var main := main_scn.instantiate() as Control
	root.add_child(main)
	await _wait_frames(4)

	# Open Progress from main._open_modal("progress") (same path as Home bottom nav)
	main._open_modal("progress")
	await _wait_frames(2)
	var popup := main.get("_progress_popup") as ProgressScreen
	_assert(popup != null, "ProgressScreen instantiated once")
	popup.instant = true
	popup.close()
	await _wait_frames(2)
	main._open_modal("progress")
	await _wait_frames(4)
	_assert(popup.is_open(), "ProgressScreen opens from bottom nav 'progress'")

	# 1) Check real data wired via ProgressRepository
	var p := ProgressRepository.player()
	_assert(p.levels_done == 14, "Real levels_done = 14")
	_assert(p.perfect_clears == 5, "Real perfect_clears = 5")
	_assert(p.streak_days == 5, "Real streak_days = 5")
	var chs := ProgressRepository.chapters()
	_assert(chs[0].state == ProgressData.Chapter.State.COMPLETED, "Mossy Courtyard COMPLETED")
	_assert(chs[1].state == ProgressData.Chapter.State.CURRENT, "Jaipur Terracotta CURRENT")
	_assert(chs[2].state == ProgressData.Chapter.State.LOCKED, "Ceramic Rangoli LOCKED")

	# 2) Capture 1080x1920 BEFORE claiming Speed Escaper (shows green CLAIM button!)
	root.size = Vector2i(540, 960)
	root.content_scale_size = Vector2i(1080, 1920)
	await _capture("res://screenshots/progress_1080x1920.png")

	# 3) Test atomic claim & idempotency
	var gained := ProgressRepository.claim("speed_escaper")
	_assert(gained == 50, "Claiming Speed Escaper grants exactly 50 coins")
	_assert(sm.get_coins() == 840, "SaveManager coins updated 790 -> 840")
	_assert(ProgressRepository.claim("speed_escaper") == 0, "Double claim rejected (idempotent)")
	_assert(sm.get_coins() == 840, "Coins unchanged after duplicate claim")
	popup.refresh()
	await _capture("res://screenshots/progress_claimed_1080x1920.png")

	# 4) Test Android Back closes Progress popup first
	gm._handle_back_button()
	await _wait_frames(3)
	_assert(not popup.is_open(), "Android Back closes Progress popup")

	# 5) Reopen & capture other phone sizes
	main._open_modal("progress")
	await _wait_frames(3)
	_assert(popup.is_open(), "Reopening Progress works cleanly")

	root.content_scale_size = Vector2i(720, 1280)
	await _capture("res://screenshots/progress_720x1280.png")

	root.content_scale_size = Vector2i(1080, 2400)
	await _capture("res://screenshots/progress_1080x2400.png")

	root.content_scale_size = Vector2i(1440, 1920)
	await _capture("res://screenshots/progress_1440x1920.png")

	root.content_scale_size = Vector2i(1080, 1300)
	await _capture("res://screenshots/progress_short_scroll.png")

	# Restore original SaveManager data (do not corrupt user save!)
	sm.data = _orig_data
	sm.save_game()

	print("=== VERIFY PROGRESS COMPLETE: failures=%d ===" % failures)
	quit(failures)
