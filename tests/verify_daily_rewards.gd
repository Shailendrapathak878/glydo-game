extends SceneTree
## PART H visual + functional test suite for Daily Rewards (REF_A) & Double Reward popup (REF_B).
## Saves captures into res://screenshots/ without permanently altering player save data.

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
	var sm := root.get_node("SaveManager")
	var orig_save: Dictionary = sm.data.duplicate(true)
	var dr_sc := load("res://scenes/daily_rewards.tscn") as PackedScene

	# 1) REF_A: Day 3 today (1 & 2 claimed) at 756x1344 and 1080x2400
	sm.data["coins"] = 790
	sm.data["gems"] = 10
	sm.data["player_name"] = "Player"
	sm.data["player_level"] = 3
	sm.data["daily_streak_day"] = 2
	sm.data["daily_last_claim_date"] = "2026-12-21"
	sm.data["daily_claimed_days"] = [1, 2]

	for entry in [["756x1344", Vector2i(756, 1344)], ["1080x2400", Vector2i(1080, 2400)], ["1080x1920", Vector2i(1080, 1920)]]:
		var tag: String = entry[0]
		var sz: Vector2i = entry[1]
		var sv := _make_vp(sz)
		var dr := dr_sc.instantiate()
		dr.debug_today_override = "2026-12-22"
		sv.add_child(dr)
		await process_frame
		dr.open_screen(true)
		await process_frame
		await process_frame
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "daily_rewards_day3_%s.png" % tag))
		print("Saved daily_rewards_day3_%s.png" % tag)
		if tag == "756x1344":
			# Verify day cards are non-interactive (mouse_filter = IGNORE)
			var card0 := dr._grid.get_child(0) as Control
			_assert(card0.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Day cards are non-interactive (IGNORE)")
			_assert(dr._double_popup == null or not dr._double_popup.visible, "Double popup closed before CLAIM")
			# Open Double Reward popup via CLAIM button
			dr._claim_hit.pressed.emit()
			await process_frame
			await process_frame
			_assert(dr._double_popup != null and dr._double_popup.visible, "CLAIM opens Double Reward popup")
			_assert(dr._double_popup._reward_lbl.text == "500 Coins + 5 Gems!".replace("5 Gems", "10 Gems"), "Double popup shows '500 Coins + 10 Gems!' for Day 3")
			sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "double_reward_day3_756x1344.png"))
			print("Saved double_reward_day3_756x1344.png")
			# Test X closes popup without granting
			var coins_pre := int(sm.data["coins"])
			dr._double_popup.close_popup()
			await process_frame
			_assert(not dr._double_popup.visible and int(sm.data["coins"]) == coins_pre, "Closing popup with X grants nothing")
			# Test CLAIM 2X grants 2x atomically & blocks double claim
			dr._claim_hit.pressed.emit()
			await process_frame
			dr.claim_daily(2)
			await process_frame
			_assert(int(sm.data["coins"]) == coins_pre + 500, "CLAIM 2X granted 500 coins")
			_assert(int(sm.data["gems"]) == 20, "CLAIM 2X granted 10 gems (10 -> 20)")
			_assert(dr.is_today_claimed() and dr._claim_hit.disabled, "After claim, CLAIM button disabled & today marked claimed")
			var second_try: bool = dr.claim_daily(1)
			_assert(not second_try and int(sm.data["coins"]) == coins_pre + 500, "Double claim rejected (idempotent)")
			await process_frame
			sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "daily_rewards_claimed_756x1344.png"))
		sv.queue_free()
		await process_frame

	# 2) Streak logic tests: Day 1 fresh, Day 7 rollover, missed day reset
	var sv2 := _make_vp(Vector2i(756, 1344))
	var dr2 := dr_sc.instantiate()
	sv2.add_child(dr2)
	await process_frame

	# Missed day -> resets to Day 1
	sm.data["daily_streak_day"] = 4
	sm.data["daily_last_claim_date"] = "2026-12-10"
	dr2.debug_today_override = "2026-12-22"
	var st_miss: Dictionary = dr2.get_streak_state()
	_assert(int(st_miss["day"]) == 1 and not bool(st_miss["claimed_today"]), "Missed day resets streak to Day 1")

	# Day 7 today
	sm.data["daily_streak_day"] = 6
	sm.data["daily_last_claim_date"] = "2026-12-21"
	sm.data["daily_claimed_days"] = [1, 2, 3, 4, 5, 6]
	dr2.open_screen(true)
	await process_frame
	await process_frame
	sv2.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "daily_rewards_day7_756x1344.png"))
	_assert(int(dr2.get_streak_state()["day"]) == 7, "After Day 6 yesterday, today is Day 7")

	# After Day 7 claimed -> next day rolls over to Day 1
	sm.data["daily_streak_day"] = 7
	sm.data["daily_last_claim_date"] = "2026-12-22"
	dr2.debug_today_override = "2026-12-23"
	_assert(int(dr2.get_streak_state()["day"]) == 1, "After Day 7 claimed, next day rolls over to Day 1")

	# Restore original save
	sm.data = orig_save
	sm.save_game()
	sv2.queue_free()
	await process_frame

	print("=== VERIFY DAILY REWARDS COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
