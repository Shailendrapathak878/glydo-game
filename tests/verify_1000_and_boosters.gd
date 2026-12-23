extends SceneTree

var _failures := 0

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var lm := root.get_node_or_null("LevelManager")
	var sm := root.get_node_or_null("SaveManager")
	var gm := root.get_node_or_null("GameManager")
	var orig_save: Dictionary = sm.data.duplicate(true)

	# 1. Verify all 1000 levels loaded & valid
	var count: int = lm.get_level_count()
	_check(count == 1000, "LevelManager loaded 1000 levels (got %d)" % count)

	var invalid := 0
	var shapes_seen := {}
	var boards_seen := {}
	for i in range(1, count + 1):
		var lv: Dictionary = lm.get_level(i)
		var errs: Array[String] = lm.validate_level_dict(lv)
		if not errs.is_empty():
			invalid += 1
		boards_seen["%dx%d" % [int(lv["width"]), int(lv["height"])]] = true
		for b in lv["blocks"]:
			if b.has("shape_type"):
				shapes_seen[str(b["shape_type"])] = true
	_check(invalid == 0, "All 1000 levels pass LevelManager validation (invalid=%d)" % invalid)
	_check(shapes_seen.has("L") and shapes_seen.has("T") and shapes_seen.has("STAR") and shapes_seen.has("TRIANGLE") and shapes_seen.has("RECT"),
		"All requested shapes present: " + str(shapes_seen.keys()))
	_check(boards_seen.size() >= 8, "Adjustable board sizes present: " + str(boards_seen.size()))

	# 2. Verify campaign star scaling
	_check(lm.calculate_stars(5, 5) == 3, "Stars(5,5)=3")
	_check(lm.calculate_stars(8, 5) == 2, "Stars(8,5)=2")
	_check(lm.calculate_stars(9, 5) == 1, "Stars(9,5)=1")
	_check(lm.calculate_stars(22, 20) == 3, "Stars(22,20)=3")
	_check(lm.calculate_stars(27, 20) == 2, "Stars(27,20)=2")
	_check(lm.calculate_stars(28, 20) == 1, "Stars(28,20)=1")

	# 3. Verify live Campaign has NO hard move limit + booster rules
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	gm.start_campaign_level(200)
	await process_frame
	await process_frame
	var board: BoardController = main._board
	var hud: Control = main._hud
	_check(board.max_moves_limit == -1, "Campaign L200 has no hard move limit (max_moves_limit=-1)")

	# Give 2 of each booster in SaveManager and test once-per-level limit
	sm.data["boosters"] = {"hammer": 2, "freeze": 2, "time_up": 2, "hint": 2}
	sm.save_game()
	hud._refresh_boosters()

	hud._on_hammer_pressed()
	_check(hud._hammer_used_this_level == true, "Hammer marked used after 1st use")
	_check(sm.get_booster_count("hammer") == 1, "Hammer consumed 1 shop stock (no ad)")
	hud._on_hammer_pressed()
	_check(sm.get_booster_count("hammer") == 1, "Hammer blocked on 2nd use in same level")

	hud._on_freeze_pressed()
	_check(hud._freeze_used_this_level == true, "Freeze marked used after 1st use")
	_check(sm.get_booster_count("freeze") == 1, "Freeze consumed 1 shop stock (no ad)")
	hud._on_freeze_pressed()
	_check(sm.get_booster_count("freeze") == 1, "Freeze blocked on 2nd use in same level")

	hud._on_time_up_pressed()
	_check(hud._swap_used_this_level == true, "Swap marked used after 1st use")
	_check(sm.get_booster_count("time_up") == 1, "Swap consumed 1 shop stock (no ad)")
	hud._on_time_up_pressed()
	_check(sm.get_booster_count("time_up") == 1, "Swap blocked on 2nd use in same level")

	# Hint consumes shop stock (no ad), NOT locked to 1/level
	hud._on_hint_pressed()
	_check(sm.get_booster_count("hint") == 1, "Hint consumed 1st shop stock (no ad)")
	hud._on_hint_pressed()
	_check(sm.get_booster_count("hint") == 0, "Hint consumed 2nd shop stock (no ad)")

	# Restart resets once-per-level locks
	hud._on_restart_pressed()
	_check(not hud._hammer_used_this_level and not hud._freeze_used_this_level and not hud._swap_used_this_level,
		"Restart resets once-per-level flags")

	# Restore save
	sm.data = orig_save
	sm.save_game()

	print("VERIFY_1000_AND_BOOSTERS_DONE failures=%d" % _failures)
	quit(0 if _failures == 0 else 1)
