extends SceneTree
## End-to-end interactive test of Main -> Home -> PLAY -> Board -> Drag/Collision/Exit -> Win -> Next Level -> All 12 Levels.

var _failures: int = 0


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)


func _run() -> void:
	var save_mgr: Node = root.get_node("SaveManager")
	var game_mgr: Node = root.get_node("GameManager")
	var lvl_mgr: Node = root.get_node("LevelManager")

	# Reset save to Level 1 for clean E2E test
	save_mgr.data["current_level"] = 1
	save_mgr.data["completed_levels"] = {}
	save_mgr.save_game()

	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main: Control = main_scene.instantiate()
	main.size = Vector2(1080, 1920)
	root.add_child(main)
	await process_frame

	var home: Control = main._home
	var board: BoardController = main._board
	var hud: Control = main._hud

	_assert(home.visible, "1-2. Game opens and Home screen is visible")
	var play_sub := home.find_child("PlaySub", true, false) as Label
	_assert(home._play_btn != null and play_sub != null and play_sub.text == "LEVEL 1", "3. Home PLAY button shows LEVEL 1")

	# Click PLAY
	home._play_btn.pressed.emit()
	await process_frame

	_assert(not home.visible and main._game_container.visible, "3b. Clicking PLAY transitions to gameplay")
	_assert(board.blocks.size() == 2, "4-5. Level 1 board loaded with 2 visible blocks")
	_assert(hud._level_label.text == "LEVEL 1", "HUD shows LEVEL 1")
	_assert(hud._blocks_label.text == "Blocks: 2", "HUD shows Blocks: 2 after bind_board")
	_assert(hud._moves_label.text == "Moves: 0 / 2", "HUD shows Moves: 0 / 2")

	# Simulate mouse drag on block_1 (coral at [0,1] -> right gate at x=3,y=1)
	var b1: BlockView = board.blocks[0]
	var b1_center: Vector2 = b1.position + Vector2(board.cell_size * 0.5, board.cell_size * 0.5)
	_simulate_drag(board, b1_center, b1_center + Vector2(board.cell_size * 3.2, 0.0))
	await create_timer(0.32).timeout

	_assert(board.blocks.size() == 1, "6-8. Coral block dragged, clamped, matched right gate, and exited")
	_assert(hud._moves_label.text == "Moves: 1 / 2", "Move counter incremented to 1")
	_assert(hud._blocks_label.text == "Blocks: 1", "HUD blocks count updated to 1")

	# Simulate mouse drag on block_2 (teal at [1,0] -> bottom gate at x=1,y=3)
	var b2: BlockView = board.blocks[0]
	var b2_center: Vector2 = b2.position + Vector2(board.cell_size * 0.5, board.cell_size * 0.5)
	_simulate_drag(board, b2_center, b2_center + Vector2(0.0, board.cell_size * 3.2))
	await create_timer(0.35).timeout

	_assert(board.blocks.is_empty() and board.is_finished, "8b. Teal block exited and board finished")
	_assert(hud._overlay.visible, "9. Win screen modal appeared")
	_assert(save_mgr.get_level_stars(1) == 3, "Level 1 recorded 3 stars")

	# Click Next Level in Win Modal
	var next_btn: Button = null
	for child in hud._modal_vbox.get_children():
		if child is Button and (child as Button).text == "Next Level":
			next_btn = child as Button
			break
	_assert(next_btn != null, "Next Level button present on Win modal")
	if next_btn != null:
		next_btn.pressed.emit()
		await process_frame
		_assert(game_mgr.active_level_id == 2 and board.blocks.size() == 3, "10. Next Level (Level 2) loaded with 3 blocks")
		_assert(not hud._overlay.visible, "Win modal closed on Next Level")

	# Verify all 12 levels load cleanly without errors
	for lvl_id in range(1, lvl_mgr.get_level_count() + 1):
		game_mgr.start_campaign_level(lvl_id)
		await process_frame
		var expected_blocks: int = lvl_mgr.get_level(lvl_id)["blocks"].size()
		_assert(board.blocks.size() == expected_blocks, "Level %d loaded %d blocks cleanly" % [lvl_id, expected_blocks])

	main.queue_free()
	print("=== E2E GAMEPLAY TESTS COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _simulate_drag(target: BoardController, from_pos: Vector2, to_pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = from_pos
	target._gui_input(down)

	var mid := InputEventMouseMotion.new()
	mid.position = from_pos.lerp(to_pos, 0.5)
	target._gui_input(mid)

	var end_m := InputEventMouseMotion.new()
	end_m.position = to_pos
	target._gui_input(end_m)

	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = to_pos
	target._gui_input(up)
