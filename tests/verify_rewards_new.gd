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

	# Seed Day 3 unclaimed (yesterday = Day 2)
	sm.data["coins"] = 790
	sm.data["gems"] = 10
	sm.data["daily_streak_day"] = 2
	sm.data["daily_last_claim_date"] = "2026-12-22"
	sm.data["daily_claimed_days"] = [1, 2]
	sm.data["unlocked_themes"] = ["classic_wood"]

	var main_scn := load("res://scenes/main.tscn") as PackedScene
	var main := main_scn.instantiate() as Control
	root.add_child(main)
	await _wait_frames(4)

	main._open_modal("rewards")
	await create_timer(0.38).timeout
	var rw := main.get("_daily_rewards_popup") as RewardsScreen
	var bk := main.get("_rewards_backend") as GameRewardsBackend
	bk.debug_today_override = "2026-12-23"
	rw.refresh()

	_assert(rw != null and rw.is_open(), "New RewardsScreen opens from Rewards tab")
	_assert(bk.get_current_day() == 3, "Current streak day = 3")
	_assert(bk.is_claimable(), "Day 3 is claimable")

	root.size = Vector2i(540, 960)
	root.content_scale_size = Vector2i(1080, 1920)
	await _capture("res://screenshots/rewards_new_day3_1080x1920.png")

	root.content_scale_size = Vector2i(1080, 2400)
	await _capture("res://screenshots/rewards_new_day3_1080x2400.png")

	# Open Double Reward popup via CLAIM
	root.content_scale_size = Vector2i(1080, 1920)
	var confirm := rw.get_node("Stage/Confirm") as DoubleRewardPopup
	confirm.open(3)
	await create_timer(0.35).timeout
	await _capture("res://screenshots/rewards_new_double_1080x1920.png")

	# Ad-fail keeps reward claimable
	bk._debug_simulate_ad_fail = true
	var d_res := [true]
	bk.double_claim_finished.connect(func(ok: bool, _m: String) -> void: d_res[0] = ok, CONNECT_ONE_SHOT)
	bk.request_double_claim()
	await _wait_frames(2)
	_assert(not d_res[0], "Ad-fail emits double_claim_finished(false)")
	_assert(bk.is_claimable(), "Reward stays claimable after ad-fail")
	bk._debug_simulate_ad_fail = false

	# Back button closes Confirm popup first
	gm._handle_back_button()
	await _wait_frames(2)
	_assert(not confirm.visible and rw.is_open(), "Back closes DoubleRewardPopup first")

	# 2X claim grants 500 coins + 10 gems
	bk.request_double_claim()
	await create_timer(0.30).timeout
	_assert(sm.get_coins() == 1290, "2X claim granted 500 coins (790 -> 1290)")
	_assert(sm.get_gems() == 20, "2X claim granted 10 gems (10 -> 20)")
	_assert(not bk.is_claimable(), "Day 3 no longer claimable after 2X")
	rw.refresh()
	await _capture("res://screenshots/rewards_new_claimed_1080x1920.png")

	# Double claim rejected
	var dup := bk.claim()
	_assert(not bool(dup["ok"]), "Duplicate claim rejected (idempotent)")

	# Day 7 Special Theme unlock test
	sm.data["daily_streak_day"] = 6
	sm.data["daily_last_claim_date"] = "2026-12-23"
	bk.debug_today_override = "2026-12-24"
	_assert(bk.get_current_day() == 7, "Advances to Day 7 after Day 6")
	var d7 := bk.claim()
	_assert(bool(d7["ok"]), "Day 7 claimed cleanly")
	_assert(sm.data["unlocked_themes"].has("obsidian_gold"), "Day 7 unlocks obsidian_gold theme")

	# Missed day resets to Day 1
	bk.debug_today_override = "2026-12-30"
	_assert(bk.get_current_day() == 1, "Missed day resets streak to Day 1")

	sm.data = _orig_data
	sm.save_game()
	print("=== VERIFY NEW REWARDS COMPLETE: failures=%d ===" % failures)
	quit(failures)
