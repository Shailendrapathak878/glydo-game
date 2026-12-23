extends SceneTree
## End-to-end gameplay verification against the live BoardController + HudUI (BoardSkinHud):
## Home -> PLAY -> Level Select -> Level 1 -> Exit -> WinPopup -> 2x Coins -> Next Level -> Home -> Levels 1..12

var _failures: int = 0


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: ", msg)
	else:
		_failures += 1
		printerr("FAIL: ", msg)


func _run() -> void:
	var save_mgr: Node = root.get_node("SaveManager")
	var game_mgr: Node = root.get_node("GameManager")
	var lvl_mgr: Node = root.get_node("LevelManager")

	save_mgr.data = save_mgr._default_data()
	var start_coins: int = save_mgr.get_coins()

	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main: Control = main_scene.instantiate()
	main.set_anchors_preset(Control.PRESET_FULL_RECT)
	main.size = Vector2(1080, 1920)
	root.add_child(main)
	await process_frame
	await process_frame

	var home: Control = main._home
	var bc: BoardController = main._board
	var hud: Control = main._hud
	_assert(home.visible, "1-2. Game opens and Home screen is visible")
	_assert(hud._skin_hud != null, "Live BoardSkinHud attached to HudUI")

	# Home PLAY -> Level Select -> Level 1
	home._play_btn.pressed.emit()
	await process_frame
	_assert(main._level_select.visible and not home.visible, "3b. Clicking PLAY transitions to Level Select map")

	game_mgr.start_campaign_level(1)
	await process_frame
	await process_frame
	_assert(main._game_container.visible and bc.visible and hud.visible, "3c. Starting Level 1 transitions to live BoardController/HudUI")
	_assert(bc.blocks.size() == 2, "4-5. Level 1 board loaded with 2 blocks")
	_assert(hud._skin_hud.level_title == "Level 1", "HUD plaque shows title-case 'Level 1'")

	# Exit both blocks on Level 1 via their matching gates
	var block_copy: Array = bc.blocks.duplicate()
	for bv in block_copy:
		if not is_instance_valid(bv):
			continue
		for g in bc.gates:
			if bc._gate_active_color(g) == bv.color_name:
				var side := str(g["side"])
				if side == "right":
					bv.grid_origin.x = bc.grid_width - 1
				elif side == "left":
					bv.grid_origin.x = 0
				elif side == "bottom":
					bv.grid_origin.y = bc.grid_height - 1
				elif side == "top":
					bv.grid_origin.y = 0
				bc._handle_gate_exit(bv, g)
				break
		await create_timer(0.32).timeout

	await process_frame
	_assert(bc.is_finished, "8b. Level 1 finished after all blocks exit")
	_assert(hud.is_win_popup_open(), "9. Win popup appeared")
	_assert(save_mgr.get_level_stars(1) == 3, "Level 1 recorded 3 stars")
	var after_win_coins: int = save_mgr.get_coins()
	_assert(after_win_coins > start_coins, "Win added reward coins (%d -> %d)" % [start_coins, after_win_coins])

	# Back/pause must NOT open Pause behind Win Popup
	main.toggle_pause()
	await process_frame
	_assert(hud._pause_popup == null, "Back/toggle_pause does not open Pause behind Win Popup")

	# Claim 2x Coins bonus once
	var earned: int = int(hud._win_coins_earned)
	hud._on_win_double_pressed()
	await create_timer(0.30).timeout
	_assert(save_mgr.get_coins() == after_win_coins + earned, "2x Coins bonus added once (%d -> %d)" % [after_win_coins, save_mgr.get_coins()])
	hud._on_win_double_pressed()
	await create_timer(0.25).timeout
	_assert(save_mgr.get_coins() == after_win_coins + earned, "2x Coins cannot be claimed twice")

	# Next Level
	hud._on_win_next_pressed()
	await process_frame
	await process_frame
	_assert(hud._skin_hud.level_title == "Level 2", "10. Next Level (Level 2) loaded")
	_assert(not hud.is_win_popup_open(), "Win popup closed on Next Level")

	# Pause -> Home
	main.toggle_pause()
	await process_frame
	_assert(is_instance_valid(hud._pause_popup), "Pause popup opens on live gameplay")
	hud._pause_popup.home_pressed.emit()
	await process_frame
	_assert(home.visible and not main._game_container.visible, "Home button returns to Home")

	# Smoke-load Levels 1..12
	for lvl_id in range(1, mini(13, lvl_mgr.get_level_count() + 1)):
		game_mgr.start_campaign_level(lvl_id)
		await process_frame
		_assert(bc.blocks.size() > 0, "Level %d loaded %d blocks cleanly" % [lvl_id, bc.blocks.size()])

	print("=== E2E GAMEPLAY TESTS COMPLETE: failures=%d ===" % _failures)
	main.queue_free()
	await process_frame
	quit(1 if _failures > 0 else 0)
