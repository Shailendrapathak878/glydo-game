extends Control
## REF_GAME Gameplay HUD: laurel level plaque, Pause/Info round gold buttons,
## Timer/Moves/Stars pill bar, Goal & Best side panels, 6-booster stone ledge
## (Undo, Restart, Hint, Hammer, Freeze, Swap), tip strip, Pause/Lose modals,
## and Win Popup wiring. All existing public methods & gameplay logic preserved.

signal request_open_settings()

const GAME_UI := "res://assets/game/"
const FONT_PATH := "res://assets/fonts/Poppins-ExtraBold.ttf"
const SHAPE_COLORS := {
	"coral": Color("#E5222B"),
	"teal": Color("#14C9B0"),
	"amber": Color("#F5A91B"),
	"indigo": Color("#1E4FE0"),
	"plum": Color("#B020D6"),
}
const TIPS: Array[String] = [
	"Use boosters to solve tricky levels!",
	"Slide blocks through matching colored gates!",
	"Use Undo to step back without restarting!",
]

@onready var board: BoardController = null

var _font: Font
var _tex_cache: Dictionary = {}

# Public / test-referenced labels & buttons (kept with exact names/text formats)
var _level_label: Label
var _timer_label: Label
var _blocks_label: Label
var _moves_label: Label
var _coins_label: Label
var _best_label: Label
var _freeze_label: Label
var _star_icons: Array[TextureRect] = []
var _goal_vbox: VBoxContainer

var _time_up_btn: Button
var _hammer_btn: Button
var _freeze_btn: Button
var _undo_btn: Button
var _restart_btn: Button
var _hint_btn: Button

var _badge_undo: Control
var _badge_hint: Control
var _badge_hammer: Control
var _badge_freeze: Control
var _badge_swap: Control

var _undo_free_left: int = 3
var _hint_free_left: int = 0
var _hammer_used_this_level: bool = false
var _freeze_used_this_level: bool = false
var _swap_used_this_level: bool = false
var _tip_idx: int = 0
var _tip_label: Label
var _toast_label: Label

# Layout containers adjusted on resize
var _top_hud: Control
var _side_goal: Control
var _side_best: Control
var _bottom_hud: Control

var _overlay: ColorRect
var _modal_box: PanelContainer
var _modal_vbox: VBoxContainer
var _win_popup: Control = null
var _win_popup_scene := preload("res://scenes/win_popup.tscn")
var _win_coins_earned: int = 0
var _win_double_claimed: bool = false
var _fail_popup: TimeUpPopup = null
var _last_fail_reason := "TIME_UP"
var _debug_simulate_fail_ad_error := false
var _pause_popup: GlydoPauseScreen = null
var _skin_hud: BoardSkinHud = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font
	get_viewport().size_changed.connect(_layout_hud)
	_build_ui()
	_setup_skin_hud()
	_layout_hud()


func _setup_skin_hud() -> void:
	_skin_hud = BoardSkinHud.new()
	_skin_hud.show_ad = not bool(SaveManager.data.get("no_ads", false))
	add_child(_skin_hud)
	move_child(_skin_hud, 0)
	_skin_hud.pause_pressed.connect(func() -> void:
		AudioManager.play_click()
		show_pause_modal()
	)
	_skin_hud.info_pressed.connect(func() -> void:
		AudioManager.play_click()
		_show_info_modal()
	)
	_skin_hud.ad_closed.connect(func() -> void:
		_skin_hud.show_ad = false
		_skin_hud.mark_dirty_and_rebuild()
	)
	_skin_hud.booster_pressed.connect(func(bid: String) -> void:
		match bid:
			"undo": _on_undo_pressed()
			"restart": _on_restart_pressed()
			"hint": _on_hint_pressed()
			"hammer": _on_hammer_pressed()
			"freeze": _on_freeze_pressed()
			"swap": _on_time_up_pressed()
	)
	# Hide legacy HUD plates while keeping labels/modals/logic alive
	if _top_hud != null: _top_hud.visible = false
	if _side_goal != null: _side_goal.visible = false
	if _side_best != null: _side_best.visible = false
	if _bottom_hud != null: _bottom_hud.visible = false


func _sync_skin_hud() -> void:
	if _skin_hud == null:
		return
	if GameManager.current_mode == "daily":
		_skin_hud.level_title = "Daily"
	elif GameManager.current_mode == "challenge":
		var cfg := ChallengeManager.get_challenge(GameManager.active_challenge_id)
		_skin_hud.level_title = str(cfg.get("title", "Challenge"))
	else:
		_skin_hud.level_title = "Level %d" % GameManager.active_level_id
	if board != null:
		var par := board.par_moves
		_skin_hud.moves = board.moves_count
		_skin_hud.max_moves = board.max_moves_limit if board.max_moves_limit > 0 else par
		_skin_hud.stars = LevelManager.calculate_stars(board.moves_count, par)
		if board.time_limit <= 0:
			_skin_hud.time_text = "∞"
		else:
			var sec_left := int(ceilf(board.time_remaining))
			_skin_hud.time_text = "%02d:%02d" % [int(sec_left / 60), int(sec_left % 60)]
		var g_arr: Array = []
		var sym_map := {"coral": "circle", "teal": "diamond", "amber": "triangle", "indigo": "square", "plum": "plus"}
		var g_keys: Array = board.initial_color_totals.keys()
		g_keys.sort()
		for ck in g_keys:
			if g_arr.size() >= 4:
				break
			var cname := str(ck)
			var tot := int(board.initial_color_totals.get(cname, 0))
			var clr := int(board.cleared_color_counts.get(cname, 0))
			g_arr.append({"color": cname, "symbol": str(sym_map.get(cname, "circle")), "text": "%d/%d" % [clr, tot]})
		_skin_hud.goals = g_arr
	var completed: Dictionary = SaveManager.data.get("completed_levels", {})
	var entry: Dictionary = completed.get(str(GameManager.active_level_id), {})
	var best_m := int(entry.get("best_moves", 0))
	_skin_hud.best_val = str(best_m) if best_m > 0 else "-"
	var hint_cnt := SaveManager.get_booster_count("hint")
	var h_cnt := SaveManager.get_booster_count("hammer")
	var f_cnt := SaveManager.get_booster_count("freeze")
	var s_cnt := SaveManager.get_booster_count("time_up") if (board != null and board.time_limit > 0) else 0
	_skin_hud.boosters = [
		{"id": "undo", "label": "Undo", "count": _undo_free_left},
		{"id": "restart", "label": "Restart"},
		{"id": "hint", "label": "Hint", "count": hint_cnt, "video": hint_cnt <= 0},
		{"id": "hammer", "label": "Hammer" if not _hammer_used_this_level else "Used", "count": 0 if _hammer_used_this_level else h_cnt, "video": (not _hammer_used_this_level) and h_cnt <= 0},
		{"id": "freeze", "label": "Freeze" if not _freeze_used_this_level else "Used", "count": 0 if _freeze_used_this_level else f_cnt, "video": (not _freeze_used_this_level) and f_cnt <= 0},
		{"id": "swap", "label": "Swap" if not _swap_used_this_level else "Used", "count": 0 if _swap_used_this_level else s_cnt, "video": (not _swap_used_this_level) and s_cnt <= 0},
	]
	_skin_hud.mark_dirty_and_rebuild()


func bind_board(p_board: BoardController) -> void:
	if board != p_board:
		board = p_board
		if not board.move_made.is_connected(_on_move_made):
			board.move_made.connect(_on_move_made)
		if not board.blocks_changed.is_connected(_on_blocks_changed):
			board.blocks_changed.connect(_on_blocks_changed)
		if not board.timer_updated.is_connected(_on_timer_updated):
			board.timer_updated.connect(_on_timer_updated)
		if not board.level_won.is_connected(_on_level_won):
			board.level_won.connect(_on_level_won)
		if not board.level_lost.is_connected(_on_level_lost):
			board.level_lost.connect(_on_level_lost)
		if not board.hammer_mode_changed.is_connected(_on_hammer_mode_changed):
			board.hammer_mode_changed.connect(_on_hammer_mode_changed)
		if not board.freeze_changed.is_connected(_on_freeze_changed):
			board.freeze_changed.connect(_on_freeze_changed)
	_undo_free_left = 3
	_hint_free_left = 0
	_hammer_used_this_level = false
	_freeze_used_this_level = false
	_swap_used_this_level = false
	_refresh_header()
	_on_move_made(board.moves_count)
	_on_blocks_changed(board.blocks.size())
	_on_timer_updated(int(ceilf(board.time_remaining)))
	_freeze_label.visible = false
	_refresh_boosters()
	_hide_modal()


func _refresh_header() -> void:
	if GameManager.current_mode == "daily":
		_level_label.text = "DAILY CHALLENGE"
	elif GameManager.current_mode == "challenge":
		var cfg := ChallengeManager.get_challenge(GameManager.active_challenge_id)
		_level_label.text = str(cfg.get("title", "CHALLENGE")).to_upper()
	else:
		_level_label.text = "LEVEL %d" % GameManager.active_level_id
	_coins_label.text = "C %d" % SaveManager.get_coins()

	# Best moves lookup from SaveManager
	var completed: Dictionary = SaveManager.data.get("completed_levels", {})
	var entry: Dictionary = completed.get(str(GameManager.active_level_id), {})
	var best_m := int(entry.get("best_moves", 0))
	if _best_label != null:
		_best_label.text = str(best_m) if best_m > 0 else "--"
	_sync_skin_hud()


func _refresh_boosters() -> void:
	var no_boosters := false
	if GameManager.current_mode == "challenge":
		var cfg := ChallengeManager.get_challenge(GameManager.active_challenge_id)
		no_boosters = bool(cfg.get("no_boosters", false))

	var is_timed := (board != null and board.time_limit > 0)
	_hammer_btn.disabled = no_boosters
	_freeze_btn.disabled = no_boosters or not is_timed
	_time_up_btn.disabled = no_boosters
	if _undo_btn != null:
		_undo_btn.disabled = no_boosters
	if _hint_btn != null:
		_hint_btn.disabled = no_boosters

	_set_badge(_badge_undo, _undo_free_left)
	_set_badge(_badge_hint, SaveManager.get_booster_count("hint"))
	_set_badge(_badge_hammer, 0 if _hammer_used_this_level else SaveManager.get_booster_count("hammer"))
	_set_badge(_badge_freeze, 0 if _freeze_used_this_level else SaveManager.get_booster_count("freeze"))
	_set_badge(_badge_swap, 0 if _swap_used_this_level else (SaveManager.get_booster_count("time_up") if is_timed else 0))

	# Keep accessible dimmed appearance for disabled buttons
	_hammer_btn.get_parent().modulate = Color(1, 1, 1, 1) if not _hammer_btn.disabled else Color(0.6, 0.6, 0.65, 0.72)
	_freeze_btn.get_parent().modulate = Color(1, 1, 1, 1) if not _freeze_btn.disabled else Color(0.6, 0.6, 0.65, 0.72)
	_sync_skin_hud()


func _set_badge(badge: Control, count: int) -> void:
	if badge == null:
		return
	var count_bg := badge.get_node_or_null("CountBg") as TextureRect
	var count_lbl := badge.get_node_or_null("CountLbl") as Label
	var vid_bg := badge.get_node_or_null("VidBg") as TextureRect
	if count > 0:
		if count_bg != null:
			count_bg.visible = true
		if count_lbl != null:
			count_lbl.visible = true
			count_lbl.text = str(count)
		if vid_bg != null:
			vid_bg.visible = false
	else:
		if count_bg != null:
			count_bg.visible = false
		if count_lbl != null:
			count_lbl.visible = false
		if vid_bg != null:
			vid_bg.visible = true


func _on_move_made(moves: int) -> void:
	var par := board.par_moves if board != null else 1
	_moves_label.text = "Moves: %d / %d" % [moves, par]
	# Live projected 3-star update
	var proj := LevelManager.calculate_stars(moves, par)
	for i in range(_star_icons.size()):
		var on := i < proj
		_star_icons[i].texture = _tex("res://assets/game/" + ("star_on.png" if on else "star_off.png"))
	_sync_skin_hud()


func _on_blocks_changed(remaining: int) -> void:
	_blocks_label.text = "Blocks: %d" % remaining
	_refresh_goal_panel()
	_sync_skin_hud()


func _refresh_goal_panel() -> void:
	if _goal_vbox == null or board == null:
		return
	for ch in _goal_vbox.get_children():
		ch.queue_free()

	var color_keys: Array = board.initial_color_totals.keys()
	color_keys.sort()
	var shown := 0
	for ck in color_keys:
		if shown >= 4:
			break
		var cname := str(ck)
		var tot := int(board.initial_color_totals.get(cname, 0))
		var clr := int(board.cleared_color_counts.get(cname, 0))
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var sw := ColorRect.new()
		sw.color = SHAPE_COLORS.get(cname, Color.WHITE)
		sw.custom_minimum_size = Vector2(24, 24)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(sw)

		var lbl := _make_label("%d/%d" % [clr, tot], 21, Color("fff3d4"), Color(0.14, 0.06, 0.02, 0.9), 4)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lbl)
		_goal_vbox.add_child(row)
		shown += 1


func _on_timer_updated(seconds_left: int) -> void:
	if board != null and board.time_limit <= 0:
		_timer_label.text = "∞"
	else:
		var m := int(seconds_left / 60)
		var s := int(seconds_left % 60)
		_timer_label.text = "%02d:%02d" % [m, s]
	_sync_skin_hud()


func _on_freeze_changed(seconds_left: float) -> void:
	if seconds_left > 0.0:
		_freeze_label.visible = true
		_freeze_label.text = "FROZEN %.0fs" % ceilf(seconds_left)
	else:
		_freeze_label.visible = false


func _on_hammer_mode_changed(active: bool) -> void:
	if _hammer_btn == null:
		return
	var lbl := _hammer_btn.get_parent().get_node_or_null("Lbl") as Label
	if lbl != null:
		lbl.text = "TAP!" if active else "Hammer"
	if active:
		_show_toast("Tap any block to smash it!")


func _on_level_won(stats: Dictionary) -> void:
	var moves := int(stats.get("moves", 1))
	var par := int(stats.get("par_moves", 1))
	var time_left := int(stats.get("time_remaining", 0))
	var stars := LevelManager.calculate_stars(moves, par)

	var coins_earned := 25 + stars * 10
	if GameManager.current_mode == "campaign":
		SaveManager.record_level_win(GameManager.active_level_id, stars, moves, time_left)
		SaveManager.add_coins(coins_earned)
	elif GameManager.current_mode == "daily":
		var daily_reward := DailyChallenge.record_daily_completion(moves, time_left, stars)
		coins_earned = daily_reward if daily_reward > 0 else 20
		if daily_reward == 0:
			SaveManager.add_coins(coins_earned)
	elif GameManager.current_mode == "challenge":
		if not ChallengeManager.check_completion(GameManager.active_challenge_id, moves, par):
			_on_level_lost("Challenge objective not met! (Moves: %d)" % moves)
			return
		var res := ChallengeManager.record_challenge_win(GameManager.active_challenge_id, moves, time_left)
		coins_earned = int(res.get("coins", 30))

	_refresh_header()
	_show_win_modal(stars, moves, time_left, coins_earned)


func _on_level_lost(reason: String) -> void:
	# Priority: WIN always beats fail if both occur on the same frame
	if is_win_popup_open() or is_fail_popup_open():
		return
	var norm := "OUT_OF_MOVES" if reason.to_lower().find("move") != -1 else "TIME_UP"
	_show_fail_popup(norm, false)


func is_fail_popup_open() -> bool:
	return _fail_popup != null and _fail_popup.has_method("is_open") and bool(_fail_popup.is_open())


func debug_force_fail(reason: String = "TIME_UP", instant: bool = true, custom_goals: Array = []) -> void:
	if board != null:
		board.is_finished = true
		board.is_paused = true
	_show_fail_popup(reason, instant, custom_goals)


func _show_fail_popup(reason: String, instant: bool = false, custom_goals: Array = []) -> void:
	if is_win_popup_open():
		return
	_last_fail_reason = reason
	if board != null:
		board.set_paused(true)
	_overlay.visible = false
	if _fail_popup == null:
		_fail_popup = TimeUpPopup.new()
		add_child(_fail_popup)
		_fail_popup.continue_pressed.connect(_on_fail_continue_pressed)
		_fail_popup.restart_pressed.connect(_on_fail_restart_pressed)
		_fail_popup.home_pressed.connect(_on_fail_exit_pressed)
	move_child(_fail_popup, get_child_count() - 1)
	var goals: Array = custom_goals if not custom_goals.is_empty() else (board.get_goals_remaining() if board != null else [])
	var can_cont: bool = (board != null and not board.continue_used)
	var is_moves := (reason == "OUT_OF_MOVES")
	_fail_popup.setup({
		"title": "OUT OF MOVES!" if is_moves else "TIME'S UP!",
		"level_text": "LEVEL %d • FAILED" % GameManager.active_level_id,
		"headline": "NO MOVES LEFT!" if is_moves else "OUT OF TIME!",
		"goals": goals,
		"can_continue": can_cont,
		"continue_title": "CONTINUE (+5 Moves)" if is_moves else "CONTINUE (+45s)",
		"continue_sub": "WATCH AD TO GET MORE MOVES & RESUME" if is_moves else "WATCH AD TO RESET TIMER & RESUME GAME",
		"pill_text": "ADDS MOVES • KEEPS BOARD SITUATION" if is_moves else "RESETS TIMER • KEEPS BOARD SITUATION",
		"tip": "Tip: Use Undo and Hint to save your moves!" if is_moves else "Tip: Use the Freeze booster to stop the timer!",
	}, instant)


func _on_fail_continue_pressed() -> void:
	if _fail_popup == null or board == null or board.continue_used:
		return
	_fail_popup.set_busy(true)
	if _debug_simulate_fail_ad_error:
		_fail_popup.set_busy(false)
		_fail_popup.show_toast("Ad not available")
		return
	AdService.show_rewarded_ad("continue_fail", func(ok: bool) -> void:
		if not ok or board == null:
			if _fail_popup != null:
				_fail_popup.set_busy(false)
				_fail_popup.show_toast("Ad not available")
			return
		var resumed := false
		if _last_fail_reason == "OUT_OF_MOVES":
			resumed = board.continue_with_moves(5)
		else:
			resumed = board.continue_with_time(45)
		if resumed and _fail_popup != null:
			_fail_popup.close_popup()
			_show_toast("+5 Moves!" if _last_fail_reason == "OUT_OF_MOVES" else "+45s!")
	)


func _on_fail_restart_pressed() -> void:
	if _fail_popup != null:
		_fail_popup.close_popup()
	if board != null:
		board.load_level(GameManager.active_level_data, board.max_moves_limit)
	_refresh_boosters()


func _on_fail_exit_pressed() -> void:
	if _fail_popup != null:
		_fail_popup.close_popup()
	GameManager.go_home()


func show_pause_modal(animate: bool = true) -> void:
	if is_instance_valid(_pause_popup):
		return
	if board != null:
		board.set_paused(true)
	_overlay.visible = false
	var scn := load("res://scenes/pause_screen.tscn") as PackedScene
	_pause_popup = scn.instantiate() as GlydoPauseScreen
	_pause_popup.level = GameManager.active_level_id
	_pause_popup.pause_tree = false # board.set_paused(true) handles timer freeze without double-pausing
	_pause_popup.play_open_animation = animate
	add_child(_pause_popup)
	_pause_popup.set_toggle_states(
		bool(SaveManager.data.get("sound_enabled", true)),
		bool(SaveManager.data.get("music_enabled", true)),
		bool(SaveManager.data.get("haptics_enabled", true))
	)
	_pause_popup.resume_pressed.connect(func() -> void:
		_pause_popup = null
		if board != null:
			board.set_paused(false)
	)
	_pause_popup.restart_pressed.connect(func() -> void:
		_pause_popup = null
		_undo_free_left = 3
		_hint_free_left = 0
		_hammer_used_this_level = false
		_freeze_used_this_level = false
		_swap_used_this_level = false
		if board != null:
			board.load_level(GameManager.active_level_data, board.max_moves_limit)
		_refresh_boosters()
	)
	_pause_popup.settings_pressed.connect(func() -> void:
		request_open_settings.emit()
	)
	_pause_popup.home_pressed.connect(func() -> void:
		_pause_popup = null
		GameManager.go_home()
	)
	_pause_popup.sound_toggled.connect(func(on: bool) -> void:
		SaveManager.data["sound_enabled"] = on
		SaveManager.save_game()
	)
	_pause_popup.music_toggled.connect(func(on: bool) -> void:
		SaveManager.data["music_enabled"] = on
		SaveManager.save_game()
	)
	_pause_popup.vibration_toggled.connect(func(on: bool) -> void:
		SaveManager.data["haptics_enabled"] = on
		SaveManager.save_game()
	)


func _show_info_modal() -> void:
	if board != null:
		board.set_paused(true)
	_clear_modal()
	_add_modal_title("HOW TO PLAY")
	var msg := Label.new()
	msg.text = "Slide each colored block to its matching gate on the golden frame.\n\nStone blocks cannot move. Clear all blocks in fewer moves to earn 3 stars!"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", 24)
	msg.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	_modal_vbox.add_child(msg)
	var ok := _add_modal_button("Got It!", UITheme.TEAL)
	ok.pressed.connect(func() -> void:
		AudioManager.play_click()
		_hide_modal()
		if board != null:
			board.set_paused(false)
	)
	_overlay.visible = true


func _show_win_modal(stars: int, _moves: int, _time_left: int, coins_earned: int) -> void:
	_hide_modal()
	_win_coins_earned = coins_earned
	_win_double_claimed = false

	if _win_popup == null:
		_win_popup = _win_popup_scene.instantiate()
		add_child(_win_popup)
		_win_popup.double_coins_pressed.connect(_on_win_double_pressed)
		_win_popup.next_pressed.connect(_on_win_next_pressed)
		_win_popup.home_pressed.connect(_on_win_home_pressed)

	var title_text := "Level %d" % GameManager.active_level_id
	if GameManager.current_mode == "daily":
		title_text = "Daily Challenge"
	elif GameManager.current_mode == "challenge":
		var cfg := ChallengeManager.get_challenge(GameManager.active_challenge_id)
		title_text = str(cfg.get("title", "Challenge"))

	var can_next := (GameManager.current_mode == "campaign" and GameManager.active_level_id < LevelManager.get_level_count())
	_win_popup.visible = true
	move_child(_win_popup, get_child_count() - 1)
	_win_popup.setup({
		"title_text": title_text,
		"stars": stars,
		"coins_earned": coins_earned,
		"coins_total": SaveManager.get_coins(),
		"gems_total": SaveManager.get_gems(),
		"can_double": true,
		"can_next": can_next,
	})


func _on_win_double_pressed() -> void:
	if _win_double_claimed or _win_popup == null:
		return
	_win_popup.set_ad_busy(true)
	AdService.show_rewarded_ad("double_coins", func(ok: bool) -> void:
		if ok and not _win_double_claimed:
			_win_double_claimed = true
			SaveManager.add_coins(_win_coins_earned)
			AudioManager.play_reward()
			_refresh_header()
			if _win_popup != null:
				_win_popup.apply_double_bonus(_win_coins_earned * 2, SaveManager.get_coins())
		elif _win_popup != null:
			_win_popup.set_ad_busy(false)
	)


func _on_win_next_pressed() -> void:
	if _win_popup != null:
		_win_popup.visible = false
	GameManager.start_campaign_level(GameManager.active_level_id + 1)


func _on_win_home_pressed() -> void:
	if _win_popup != null:
		_win_popup.visible = false
	GameManager.go_home()


func is_win_popup_open() -> bool:
	return _win_popup != null and _win_popup.visible


func _show_lose_modal(reason: String) -> void:
	_clear_modal()
	_add_modal_title("TRY AGAIN")

	var msg := Label.new()
	msg.text = reason
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.add_theme_font_size_override("font_size", 26)
	msg.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	_modal_vbox.add_child(msg)

	if board != null and board.time_limit > 0 and board.time_up_uses < 2:
		var cont_btn := _add_modal_button("Watch Ad (+30s Continue)", Color("#C97B2B"))
		cont_btn.pressed.connect(func() -> void:
			cont_btn.disabled = true
			AdService.show_rewarded_ad("continue_time", func(ok: bool) -> void:
				if ok and board != null and board.add_extra_time(30):
					_hide_modal()
			)
		)

	var retry_btn := _add_modal_button("Retry", UITheme.TEAL)
	retry_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		_hide_modal()
		if board != null:
			board.load_level(GameManager.active_level_data, board.max_moves_limit)
		_refresh_boosters()
	)

	var home_btn := _add_modal_button("Home", UITheme.CORAL)
	home_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		GameManager.go_home()
	)
	_overlay.visible = true


# ------------------------------------------------------------------ booster callbacks
func _on_undo_pressed() -> void:
	if board == null:
		return
	AudioManager.play_click()
	if _undo_free_left > 0:
		if board.undo_last_move():
			_undo_free_left -= 1
			_refresh_boosters()
		else:
			_show_toast("Nothing to undo yet!")
	else:
		AdService.show_rewarded_ad("undo", func(ok: bool) -> void:
			if ok and board != null and board.undo_last_move():
				_refresh_boosters()
		)


func _on_restart_pressed() -> void:
	if board == null:
		return
	AudioManager.play_click()
	_undo_free_left = 3
	_hint_free_left = 0
	_hammer_used_this_level = false
	_freeze_used_this_level = false
	_swap_used_this_level = false
	board.load_level(GameManager.active_level_data, board.max_moves_limit)
	_refresh_boosters()


func _on_hint_pressed() -> void:
	if board == null:
		return
	AudioManager.play_click()
	if SaveManager.consume_booster("hint"):
		board.highlight_hint_block()
		_refresh_boosters()
	else:
		AdService.show_rewarded_ad("hint", func(ok: bool) -> void:
			if ok and board != null:
				board.highlight_hint_block()
				_refresh_boosters()
		)


func _on_time_up_pressed() -> void:
	if board == null:
		return
	AudioManager.play_click()
	if _swap_used_this_level:
		_show_toast("Swap already used this level!")
		return
	if board.time_limit <= 0:
		_show_toast("Swap booster coming soon!")
		return
	if SaveManager.consume_booster("time_up"):
		_swap_used_this_level = true
		board.add_extra_time(30)
		_refresh_boosters()
	else:
		AdService.show_rewarded_ad("time_up", func(ok: bool) -> void:
			if ok and board != null and not _swap_used_this_level:
				_swap_used_this_level = true
				board.add_extra_time(30)
				_refresh_boosters()
		)


func _on_hammer_pressed() -> void:
	if board == null:
		return
	AudioManager.play_click()
	if _hammer_used_this_level:
		_show_toast("Hammer already used this level!")
		return
	if SaveManager.consume_booster("hammer"):
		_hammer_used_this_level = true
		board.toggle_hammer_mode(true)
		_refresh_boosters()
	else:
		AdService.show_rewarded_ad("hammer", func(ok: bool) -> void:
			if ok and board != null and not _hammer_used_this_level:
				_hammer_used_this_level = true
				board.toggle_hammer_mode(true)
				_refresh_boosters()
		)


func _on_freeze_pressed() -> void:
	if board == null:
		return
	AudioManager.play_click()
	if _freeze_used_this_level:
		_show_toast("Freeze already used this level!")
		return
	if board.time_limit <= 0:
		_show_toast("No timer on this level!")
		return
	if SaveManager.consume_booster("freeze"):
		_freeze_used_this_level = true
		board.activate_freeze(15.0)
		_refresh_boosters()
	else:
		AdService.show_rewarded_ad("freeze", func(ok: bool) -> void:
			if ok and board != null and not _freeze_used_this_level:
				_freeze_used_this_level = true
				board.activate_freeze(15.0)
				_refresh_boosters()
		)


# ------------------------------------------------------------------ UI construction
func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_star_icons.clear()

	# 1) TOP HUD (Pause, Level laurel plaque, Info, Timer/Moves/Stars pill bar)
	_top_hud = Control.new()
	_top_hud.size = Vector2(1080, 290)
	_top_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_hud)

	# Pause round gold button (left)
	var pause_holder := _make_round_btn(GAME_UI + "icon_pause.png", Vector2(24, 18), Vector2(104, 104), _top_hud, func() -> void:
		AudioManager.play_click()
		show_pause_modal()
	)
	pause_holder.name = "PauseBtn"

	# Info round gold button (right)
	var info_holder := _make_round_btn(GAME_UI + "icon_info.png", Vector2(952, 18), Vector2(104, 104), _top_hud, func() -> void:
		AudioManager.play_click()
		_show_info_modal()
	)
	info_holder.name = "InfoBtn"

	# Laurel Level plaque (center)
	var plaque := _make_img(GAME_UI + "hud_plaque_level.png", Vector2(266, 8), Vector2(548, 126), _top_hud)
	_level_label = _make_label("LEVEL 1", 40, Color("fff3d4"), Color(0.16, 0.08, 0.02, 0.96), 7)
	_level_label.position = Vector2(54, 18)
	_level_label.size = Vector2(440, 86)
	plaque.add_child(_level_label)

	# Pill row bar (Timer | Moves | 3 live Stars)
	var pill_bar := _make_9slice(GAME_UI + "hud_pill.png", Vector2(124, 138), Vector2(832, 92), 28, _top_hud)
	var pill_row := HBoxContainer.new()
	pill_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill_row.add_theme_constant_override("separation", 18)
	pill_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	pill_row.offset_left = 26
	pill_row.offset_right = -26
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_bar.add_child(pill_row)

	# Timer group
	var t_box := HBoxContainer.new()
	t_box.add_theme_constant_override("separation", 8)
	t_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(t_box)
	var t_ic := _make_icon_rect(GAME_UI + "icon_timer.png", Vector2(44, 44))
	t_box.add_child(t_ic)
	_timer_label = _make_label("∞", 30, Color("fff6e0"), Color(0.14, 0.06, 0.02, 0.95), 5)
	_timer_label.custom_minimum_size = Vector2(96, 56)
	t_box.add_child(_timer_label)

	var div1 := ColorRect.new()
	div1.color = Color(0.95, 0.78, 0.36, 0.45)
	div1.custom_minimum_size = Vector2(3, 44)
	div1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill_row.add_child(div1)

	# Moves group
	var m_box := HBoxContainer.new()
	m_box.add_theme_constant_override("separation", 8)
	m_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(m_box)
	m_box.add_child(_make_icon_rect(GAME_UI + "icon_moves.png", Vector2(42, 42)))
	_moves_label = _make_label("Moves: 0 / 1", 26, Color("fff6e0"), Color(0.14, 0.06, 0.02, 0.95), 5)
	_moves_label.custom_minimum_size = Vector2(210, 56)
	m_box.add_child(_moves_label)

	var div2 := ColorRect.new()
	div2.color = Color(0.95, 0.78, 0.36, 0.45)
	div2.custom_minimum_size = Vector2(3, 44)
	div2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill_row.add_child(div2)

	# 3 live projected stars
	var s_box := HBoxContainer.new()
	s_box.add_theme_constant_override("separation", 4)
	s_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(s_box)
	for _i in range(3):
		var st := _make_icon_rect("res://assets/game/star_on.png", Vector2(52, 52))
		s_box.add_child(st)
		_star_icons.append(st)

	_freeze_label = _make_label("", 26, Color("#7EE2FF"), Color(0.06, 0.14, 0.24, 0.95), 6)
	_freeze_label.position = Vector2(340, 236)
	_freeze_label.size = Vector2(400, 44)
	_freeze_label.visible = false
	_top_hud.add_child(_freeze_label)

	# 2) Side panels: Goal (left) & Best + Coins (right)
	_side_goal = _make_9slice(GAME_UI + "panel_side_gold.png", Vector2(18, 290), Vector2(132, 230), 22, self)
	var gv := VBoxContainer.new()
	gv.set_anchors_preset(Control.PRESET_FULL_RECT)
	gv.offset_left = 10
	gv.offset_right = -10
	gv.offset_top = 12
	gv.offset_bottom = -10
	gv.add_theme_constant_override("separation", 4)
	gv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side_goal.add_child(gv)
	var g_title := _make_label("Goal", 24, Color("ffdc6a"), Color(0.14, 0.06, 0.02, 0.95), 5)
	gv.add_child(g_title)
	_goal_vbox = VBoxContainer.new()
	_goal_vbox.add_theme_constant_override("separation", 4)
	_goal_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_goal_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gv.add_child(_goal_vbox)
	_blocks_label = _make_label("Blocks: 0", 16, Color("e6d4b0"), Color(0.14, 0.06, 0.02, 0.9), 3)
	gv.add_child(_blocks_label)

	_side_best = _make_9slice(GAME_UI + "panel_side_gold.png", Vector2(930, 290), Vector2(132, 198), 22, self)
	var bv := VBoxContainer.new()
	bv.set_anchors_preset(Control.PRESET_FULL_RECT)
	bv.offset_left = 8
	bv.offset_right = -8
	bv.offset_top = 10
	bv.offset_bottom = -10
	bv.add_theme_constant_override("separation", 2)
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side_best.add_child(bv)
	var cr_ic := _make_icon_rect(GAME_UI + "icon_crown.png", Vector2(54, 48))
	cr_ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bv.add_child(cr_ic)
	bv.add_child(_make_label("Best", 22, Color("ffdc6a"), Color(0.14, 0.06, 0.02, 0.95), 4))
	_best_label = _make_label("--", 30, Color.WHITE, Color(0.14, 0.06, 0.02, 0.95), 5)
	bv.add_child(_best_label)
	_coins_label = _make_label("C 150", 17, Color("ffd970"), Color(0.14, 0.06, 0.02, 0.9), 3)
	bv.add_child(_coins_label)

	# 3) Bottom stone-ledge 6-booster bar + tip strip
	_bottom_hud = Control.new()
	_bottom_hud.size = Vector2(1080, 296)
	_bottom_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bottom_hud)

	var b_row := HBoxContainer.new()
	b_row.alignment = BoxContainer.ALIGNMENT_CENTER
	b_row.add_theme_constant_override("separation", 14)
	b_row.position = Vector2(24, 18)
	b_row.size = Vector2(1032, 166)
	b_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_hud.add_child(b_row)

	var b1 := _make_booster_slot("Undo", "icon_undo.png", _on_undo_pressed, b_row)
	_undo_btn = b1["btn"]
	_badge_undo = b1["badge"]

	var b2 := _make_booster_slot("Restart", "icon_restart.png", _on_restart_pressed, b_row, false)
	_restart_btn = b2["btn"]

	var b3 := _make_booster_slot("Hint", "icon_hint.png", _on_hint_pressed, b_row)
	_hint_btn = b3["btn"]
	_badge_hint = b3["badge"]

	var b4 := _make_booster_slot("Hammer", "icon_hammer.png", _on_hammer_pressed, b_row)
	_hammer_btn = b4["btn"]
	_badge_hammer = b4["badge"]

	var b5 := _make_booster_slot("Freeze", "icon_freeze.png", _on_freeze_pressed, b_row)
	_freeze_btn = b5["btn"]
	_badge_freeze = b5["badge"]

	var b6 := _make_booster_slot("Swap", "icon_swap.png", _on_time_up_pressed, b_row)
	_time_up_btn = b6["btn"]
	_badge_swap = b6["badge"]

	# Bottom tip strip
	var tip_bar := _make_9slice(GAME_UI + "tip_strip.png", Vector2(140, 204), Vector2(800, 68), 24, _bottom_hud)
	tip_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	tip_bar.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			_tip_idx = (_tip_idx + 1) % TIPS.size()
			_tip_label.text = TIPS[_tip_idx]
	)
	var tip_row := HBoxContainer.new()
	tip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tip_row.add_theme_constant_override("separation", 12)
	tip_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	tip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_bar.add_child(tip_row)
	var tip_ic := _make_icon_rect(GAME_UI + "btn_round_gold.png", Vector2(38, 38))
	var tip_i := _make_label("i", 22, Color("381d08"), Color(1, 1, 1, 0), 0)
	tip_i.set_anchors_preset(Control.PRESET_FULL_RECT)
	tip_ic.add_child(tip_i)
	tip_row.add_child(tip_ic)
	_tip_label = _make_label(TIPS[0], 25, Color("fff3d4"), Color(0.14, 0.06, 0.02, 0.9), 4)
	tip_row.add_child(_tip_label)

	# Toast label above booster ledge
	_toast_label = _make_label("", 28, Color("ffe26a"), Color(0.08, 0.04, 0.02, 0.96), 6)
	_toast_label.size = Vector2(800, 56)
	_toast_label.modulate.a = 0.0
	add_child(_toast_label)

	# 4) Generic Modal overlay (used by Pause, Lose, and Info)
	_overlay = ColorRect.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0.04, 0.05, 0.12, 0.78)
	_overlay.visible = false
	add_child(_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	_modal_box = PanelContainer.new()
	_modal_box.custom_minimum_size = Vector2(720, 0)
	_modal_box.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color("#1A1F42"), UITheme.GOLD, 28, 3))
	center.add_child(_modal_box)

	_modal_vbox = VBoxContainer.new()
	_modal_vbox.add_theme_constant_override("separation", 20)
	_modal_box.add_child(_modal_vbox)


func _layout_hud() -> void:
	if not is_inside_tree() or _top_hud == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = Vector2(1080, 1920)
	var s := clampf(vp.x / 1080.0, 0.60, 1.15)
	var top_in := _top_inset()

	_top_hud.scale = Vector2(s, s)
	_top_hud.position = Vector2((vp.x - 1080.0 * s) * 0.5, top_in + 12.0 * s)

	_side_goal.scale = Vector2(s, s)
	_side_goal.position = Vector2(14.0 * s, top_in + 266.0 * s)

	_side_best.scale = Vector2(s, s)
	_side_best.position = Vector2(vp.x - 146.0 * s, top_in + 266.0 * s)

	_bottom_hud.scale = Vector2(s, s)
	_bottom_hud.position = Vector2((vp.x - 1080.0 * s) * 0.5, vp.y - 296.0 * s)

	_toast_label.position = Vector2((vp.x - 800.0) * 0.5, vp.y - 360.0 * s)


func _top_inset() -> float:
	var win := Vector2(DisplayServer.window_get_size())
	if win.y <= 0.0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	return clampf(float(safe.position.y) * get_viewport_rect().size.y / win.y, 0.0, 120.0)


func _make_booster_slot(title: String, icon_file: String, cb: Callable, parent: Control, has_badge: bool = true) -> Dictionary:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(158, 160)
	holder.pivot_offset = Vector2(79, 80)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)

	_make_9slice(GAME_UI + "booster_btn.png", Vector2(0, 12), Vector2(154, 148), 26, holder)
	_make_img(GAME_UI + icon_file, Vector2(31, 24), Vector2(92, 92), holder)
	var lbl := _make_label(title, 22, Color("fff3d4"), Color(0.14, 0.06, 0.02, 0.96), 5)
	lbl.name = "Lbl"
	lbl.position = Vector2(4, 114)
	lbl.size = Vector2(146, 36)
	holder.add_child(lbl)

	var badge: Control = null
	if has_badge:
		badge = Control.new()
		badge.position = Vector2(106, -4)
		badge.size = Vector2(56, 56)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(badge)

		var c_bg := _make_img(GAME_UI + "badge_count.png", Vector2.ZERO, Vector2(56, 56), badge)
		c_bg.name = "CountBg"
		var c_lbl := _make_label("3", 28, Color("3c1c04"), Color(1, 0.96, 0.72, 0.6), 2)
		c_lbl.name = "CountLbl"
		c_lbl.position = Vector2(0, 0)
		c_lbl.size = Vector2(56, 52)
		badge.add_child(c_lbl)

		var v_bg := _make_img(GAME_UI + "badge_video.png", Vector2.ZERO, Vector2(56, 56), badge)
		v_bg.name = "VidBg"
		v_bg.visible = false

	var hit := Button.new()
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	for st_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		hit.add_theme_stylebox_override(st_name, StyleBoxEmpty.new())
	hit.position = Vector2.ZERO
	hit.size = Vector2(158, 160)
	holder.add_child(hit)
	hit.button_down.connect(func() -> void:
		if not hit.disabled:
			create_tween().tween_property(holder, "scale", Vector2(0.93, 0.93), 0.06)
	)
	hit.button_up.connect(func() -> void:
		create_tween().tween_property(holder, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	hit.pressed.connect(cb)
	return {"btn": hit, "badge": badge}


func _make_round_btn(icon_path: String, pos: Vector2, sz: Vector2, parent: Control, cb: Callable) -> Control:
	var h := Control.new()
	h.position = pos
	h.size = sz
	h.pivot_offset = sz * 0.5
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	_make_img(GAME_UI + "btn_round_gold.png", Vector2.ZERO, sz, h)
	_make_img(icon_path, sz * 0.22, sz * 0.56, h)
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.size = sz
	h.add_child(b)
	b.button_down.connect(func() -> void: create_tween().tween_property(h, "scale", Vector2(0.92, 0.92), 0.06))
	b.button_up.connect(func() -> void: create_tween().tween_property(h, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	b.pressed.connect(cb)
	return h


func _make_9slice(path: String, pos: Vector2, sz: Vector2, margin: int, parent: Control) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.texture = _tex(path)
	n.patch_margin_left = margin
	n.patch_margin_right = margin
	n.patch_margin_top = margin
	n.patch_margin_bottom = margin
	n.position = pos
	n.size = sz
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(n)
	return n


func _make_img(path: String, pos: Vector2, sz: Vector2, parent: Control) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _tex(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = pos
	t.size = sz
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


func _make_icon_rect(path: String, sz: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _tex(path)
	t.custom_minimum_size = sz
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _make_label(txt: String, fsize: int, col: Color, out_col: Color, out_sz: int) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	if out_sz > 0:
		l.add_theme_color_override("font_outline_color", out_col)
		l.add_theme_constant_override("outline_size", out_sz)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[path] = t
	return t


func _show_toast(msg: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = msg
	_toast_label.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(_toast_label, "modulate:a", 0.0, 0.35)


func _clear_modal() -> void:
	for child in _modal_vbox.get_children():
		child.queue_free()


func _hide_modal() -> void:
	_overlay.visible = false
	if _win_popup != null:
		_win_popup.visible = false
	if _fail_popup != null and _fail_popup.has_method("close_popup"):
		_fail_popup.close_popup()
	if is_instance_valid(_pause_popup):
		_pause_popup.queue_free()
		_pause_popup = null


func _add_modal_title(txt: String) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 38)
	lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	_modal_vbox.add_child(lbl)


func _add_modal_button(txt: String, col: Color) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.custom_minimum_size = Vector2(0, 84)
	UITheme.style_button(btn, col, 18, 26)
	_modal_vbox.add_child(btn)
	return btn
