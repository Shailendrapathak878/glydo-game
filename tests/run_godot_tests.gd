extends SceneTree
## Headless Godot test suite for GLYDO core gameplay, progression, save/load, and daily challenge.

var _failures: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)


func _run_all() -> void:
	var save_mgr: Node = root.get_node("SaveManager")
	var lvl_mgr: Node = root.get_node("LevelManager")
	var daily_mgr: Node = root.get_node("DailyChallenge")
	var chall_mgr: Node = root.get_node("ChallengeManager")

	# 1. Level loading & validation
	_assert(lvl_mgr.get_level_count() >= 12, "LevelManager loaded >= 12 curated levels")
	var invalid_lvl := {"id": 99, "width": 4, "height": 4, "time_limit": 0, "par_moves": 1, "pillars": [[0, 0]], "gates": [], "blocks": []}
	_assert(not lvl_mgr.validate_level_dict(invalid_lvl).is_empty(), "Invalid level rejected by validator")

	# 2. Star scoring
	_assert(lvl_mgr.calculate_stars(4, 4) == 3, "3 stars at par moves")
	_assert(lvl_mgr.calculate_stars(7, 4) == 2, "2 stars at par + 3 moves")
	_assert(lvl_mgr.calculate_stars(8, 4) == 1, "1 star above par + 3 moves")

	# 3. Board generation, collision, gate matching, and win condition
	var board_scene := load("res://scenes/board.tscn") as PackedScene
	var board: BoardController = board_scene.instantiate()
	board.size = Vector2(1080, 1400)
	root.add_child(board)

	var lvl1: Dictionary = lvl_mgr.get_level(1)
	board.load_level(lvl1)
	_assert(board.blocks.size() == 2, "Board spawned 2 blocks for Level 1")

	# Check collision bounds on block_1 (coral at [0,1] on 4x4)
	var b1: BlockView = board.blocks[0]
	board._compute_slide_bounds(b1, "x")
	_assert(board._drag_max_offset > 0.0, "Block 1 can slide right toward coral gate")

	# Move block_1 flush to right boundary (x=3, y=1) and test gate match
	b1.grid_origin = Vector2i(3, 1)
	var gate_match := board._find_matching_exit_gate(b1)
	_assert(not gate_match.is_empty(), "Block 1 matches right coral gate at [3,1]")

	# Pause/resume prevents timer decrement
	board.time_limit = 60
	board.time_remaining = 60.0
	board.set_paused(true)
	board._process(1.0)
	_assert(is_equal_approx(board.time_remaining, 60.0), "Timer does not tick while paused")
	board.set_paused(false)
	board._process(1.0)
	_assert(board.time_remaining < 60.0, "Timer ticks when unpaused")

	# 4. Layered block shell crack (Level 12)
	var lvl12: Dictionary = lvl_mgr.get_level(12)
	board.load_level(lvl12)
	var layered: BlockView = board.blocks[0]
	_assert(layered.inner_color == "teal", "Level 12 block_1 has inner_color teal")
	layered.grid_origin = Vector2i(5, 1)
	var g12 := board._find_matching_exit_gate(layered)
	_assert(not g12.is_empty(), "Layered block matches coral gate before cracking")
	board._handle_gate_exit(layered, g12)
	_assert(layered.color_name == "teal" and layered.inner_color == null, "First clear cracks shell and reveals inner teal color")

	# 5. Save/load & invalid JSON handling
	save_mgr.add_coins(50)
	var c_before: int = save_mgr.get_coins()
	save_mgr.save_game()
	save_mgr.load_save()
	_assert(save_mgr.get_coins() == c_before, "SaveManager persists and reloads coins")

	var f := FileAccess.open("user://glydo_save.json", FileAccess.WRITE)
	f.store_string("{invalid json")
	f.close()
	save_mgr.load_save()
	_assert(save_mgr.get_coins() == 150, "SaveManager safely recovers defaults on invalid JSON")

	# 6. Daily challenge deterministic generation
	var d1: Dictionary = daily_mgr.get_daily_puzzle("2026-12-20")
	var d2: Dictionary = daily_mgr.get_daily_puzzle("2026-12-20")
	_assert(d1["blocks"].size() == d2["blocks"].size() and d1["gates"] == d2["gates"], "DailyChallenge is deterministic for same date")

	# 7. Challenge mode completion check
	_assert(chall_mgr.check_completion("perfect_clear", 5, 5), "Perfect Clear passes at par")
	_assert(not chall_mgr.check_completion("perfect_clear", 6, 5), "Perfect Clear fails above par")

	board.queue_free()
	print("=== GODOT TESTS COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)
