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

	var coins_before: int = sm.get_coins()
	var lvl_before: int = int(sm.data.get("current_level", 1))

	var main_scn := load("res://scenes/main.tscn") as PackedScene
	var main := main_scn.instantiate() as Control
	root.add_child(main)
	await _wait_frames(4)

	# Start Level 1 (or 6 if timed)
	gm.start_campaign_level(6)
	await _wait_frames(4)
	var hud := main.get("_hud") as Control
	var board := main.get("_board") as BoardController
	var moves_before := 3
	board.moves_count = moves_before

	# 1) Force TIME_UP with REF-matching 2 goals remaining
	var ref_goals := [
		{"shape": "circle", "color": "coral", "count": 1},
		{"shape": "diamond", "color": "teal", "count": 2},
	]
	root.size = Vector2i(378, 672)
	root.content_scale_size = Vector2i(756, 1344)
	hud.debug_force_fail("TIME_UP", true, ref_goals)
	await _capture("res://screenshots/fail_times_up_756x1344.png")

	var popup := hud.get("_fail_popup") as Control
	_assert(popup != null and hud.is_fail_popup_open(), "Fail popup opens on TIME_UP")

	# Back button ignored while Fail popup is open
	main.toggle_pause()
	await _wait_frames(2)
	_assert(hud.is_fail_popup_open(), "Android Back does NOT close Fail popup")

	# Fail does NOT change coins/unlocks
	_assert(sm.get_coins() == coins_before, "Coins unchanged on fail")
	_assert(int(sm.data.get("current_level", 1)) == lvl_before, "Current level unchanged on fail")

	# 2) Ad-fail test
	hud.set("_debug_simulate_fail_ad_error", true)
	hud._on_fail_continue_pressed()
	await _wait_frames(2)
	_assert(hud.is_fail_popup_open(), "Ad fail keeps popup open")
	_assert(not board.continue_used, "Ad fail does not consume continue")
	hud.set("_debug_simulate_fail_ad_error", false)

	# 3) Continue success (+45s, keeps board/moves!) — wait for AdService 0.15s mock callback
	var blocks_before := board.blocks.size()
	hud._on_fail_continue_pressed()
	await create_timer(0.32).timeout
	await _wait_frames(3)
	_assert(not hud.is_fail_popup_open(), "Continue closes Fail popup")
	_assert(board.continue_used, "continue_used flagged true")
	_assert(is_equal_approx(board.time_remaining, 45.0) or board.time_remaining >= 44.0, "Timer reset to 45s on Continue")
	_assert(board.moves_count == moves_before, "Moves preserved on Continue")
	_assert(board.blocks.size() == blocks_before, "Board blocks preserved on Continue")

	# 4) Capture CONTINUE (USED) state
	hud.debug_force_fail("TIME_UP", true, ref_goals)
	await _capture("res://screenshots/fail_continue_used_756x1344.png")
	_assert(not board.continue_with_time(45), "Second continue rejected (once per attempt)")

	# 5) Capture OUT_OF_MOVES variant
	board.continue_used = false
	hud.debug_force_fail("OUT_OF_MOVES", true, ref_goals)
	await _capture("res://screenshots/fail_out_of_moves_756x1344.png")

	# 6) Capture 1080x2400 and 1080x1920
	hud.debug_force_fail("TIME_UP", true, ref_goals)
	root.content_scale_size = Vector2i(1080, 1920)
	await _capture("res://screenshots/fail_times_up_1080x1920.png")
	root.content_scale_size = Vector2i(1080, 2400)
	await _capture("res://screenshots/fail_times_up_1080x2400.png")

	# 7) Restart resets continue_used and moves
	hud._on_fail_restart_pressed()
	await _wait_frames(3)
	_assert(not hud.is_fail_popup_open(), "Restart closes Fail popup")
	_assert(not board.continue_used, "Restart resets continue_used")
	_assert(board.moves_count == 0, "Restart resets moves to 0")

	# 8) Exit to Home
	hud.debug_force_fail("TIME_UP", true, ref_goals)
	await _wait_frames(2)
	hud._on_fail_exit_pressed()
	await _wait_frames(3)
	_assert(gm.current_screen == "home", "Exit to Home returns to home screen")

	sm.data = _orig_data
	sm.save_game()
	print("=== VERIFY FAIL POPUP COMPLETE: failures=%d ===" % failures)
	quit(failures)
