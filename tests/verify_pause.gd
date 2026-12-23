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

	var main_scn := load("res://scenes/main.tscn") as PackedScene
	var main := main_scn.instantiate() as Control
	root.add_child(main)
	await _wait_frames(4)

	gm.start_campaign_level(3)
	await _wait_frames(4)
	var hud := main.get("_hud") as Control
	var board := main.get("_board") as BoardController

	# Open Pause screen (instant for clean screenshots)
	hud.show_pause_modal(false)
	await _wait_frames(4)
	var pp := hud.get("_pause_popup") as GlydoPauseScreen
	_assert(pp != null and is_instance_valid(pp), "GlydoPauseScreen opens on show_pause_modal")
	_assert(board.is_paused, "Board paused while pause screen open")
	_assert(not paused, "SceneTree not double-paused (pause_tree=false)")

	root.size = Vector2i(540, 960)
	root.content_scale_size = Vector2i(1080, 1920)
	await _capture("res://screenshots/pause_1080x1920.png")

	root.content_scale_size = Vector2i(1080, 2400)
	await _capture("res://screenshots/pause_1080x2400.png")

	root.content_scale_size = Vector2i(720, 1600)
	await _capture("res://screenshots/pause_720x1600.png")

	# Level 128 (3-digit) & sound OFF state
	pp.level = 128
	pp.set_toggle_states(false, true, true)
	root.content_scale_size = Vector2i(1080, 1920)
	await _capture("res://screenshots/pause_state_128_sound_off.png")

	# Timer does NOT tick while paused
	var t_before := board.time_remaining
	board._process(1.0)
	_assert(is_equal_approx(board.time_remaining, t_before), "Timer frozen while paused")

	# Toggle signal updates SaveManager
	pp.sound_toggled.emit(false)
	_assert(not bool(sm.data.get("sound_enabled", true)), "sound_toggled updates SaveManager")

	# Resume via signal unpauses board
	pp.resume_pressed.emit()
	await _wait_frames(2)
	_assert(not board.is_paused, "Resume unpauses board")

	# Restore save
	sm.data = _orig_data
	sm.save_game()
	print("=== VERIFY PAUSE COMPLETE: failures=%d ===" % failures)
	quit(failures)
