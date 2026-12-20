extends Control
## Gameplay HUD, Booster bar, Pause Menu, Win Screen, and Lose Screen.

signal request_open_settings()

@onready var board: BoardController = null

var _level_label: Label
var _timer_label: Label
var _blocks_label: Label
var _moves_label: Label
var _coins_label: Label
var _freeze_label: Label

var _time_up_btn: Button
var _hammer_btn: Button
var _freeze_btn: Button

var _overlay: ColorRect
var _modal_box: PanelContainer
var _modal_vbox: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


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


func _refresh_boosters() -> void:
	var no_boosters := false
	if GameManager.current_mode == "challenge":
		var cfg := ChallengeManager.get_challenge(GameManager.active_challenge_id)
		no_boosters = bool(cfg.get("no_boosters", false))

	_time_up_btn.disabled = no_boosters or (board != null and board.time_limit == 0)
	_hammer_btn.disabled = no_boosters
	_freeze_btn.disabled = no_boosters or (board != null and board.time_limit == 0)

	_time_up_btn.text = "+30s (%d)" % SaveManager.get_booster_count("time_up")
	_hammer_btn.text = "Hammer (%d)" % SaveManager.get_booster_count("hammer")
	_freeze_btn.text = "Freeze (%d)" % SaveManager.get_booster_count("freeze")


func _on_move_made(moves: int) -> void:
	var par := board.par_moves if board != null else 1
	_moves_label.text = "Moves: %d / %d" % [moves, par]


func _on_blocks_changed(remaining: int) -> void:
	_blocks_label.text = "Blocks: %d" % remaining


func _on_timer_updated(seconds_left: int) -> void:
	if board != null and board.time_limit <= 0:
		_timer_label.text = "∞"
	else:
		var m := int(seconds_left / 60)
		var s := int(seconds_left % 60)
		_timer_label.text = "%02d:%02d" % [m, s]


func _on_freeze_changed(seconds_left: float) -> void:
	if seconds_left > 0.0:
		_freeze_label.visible = true
		_freeze_label.text = "FROZEN %.0fs" % ceilf(seconds_left)
	else:
		_freeze_label.visible = false


func _on_hammer_mode_changed(active: bool) -> void:
	_hammer_btn.text = "TAP BLOCK!" if active else "Hammer (%d)" % SaveManager.get_booster_count("hammer")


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
	_show_lose_modal(reason)


func show_pause_modal() -> void:
	if board != null:
		board.set_paused(true)
	_clear_modal()
	_add_modal_title("PAUSED")

	var resume_btn := _add_modal_button("Resume", UITheme.TEAL)
	resume_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		_hide_modal()
		if board != null:
			board.set_paused(false)
	)

	var restart_btn := _add_modal_button("Restart", UITheme.INDIGO)
	restart_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		_hide_modal()
		if board != null:
			board.load_level(GameManager.active_level_data, board.max_moves_limit)
		_refresh_boosters()
	)

	var settings_btn := _add_modal_button("Settings", Color("#2A3163"))
	settings_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		request_open_settings.emit()
	)

	var home_btn := _add_modal_button("Home", UITheme.CORAL)
	home_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		GameManager.go_home()
	)
	_overlay.visible = true


func _show_win_modal(stars: int, moves: int, time_left: int, coins_earned: int) -> void:
	_clear_modal()
	_add_modal_title("LEVEL COMPLETE!")

	var star_str := ""
	for i in range(3):
		star_str += "★ " if i < stars else "☆ "
	var star_lbl := Label.new()
	star_lbl.text = star_str.strip_edges()
	star_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	star_lbl.add_theme_font_size_override("font_size", 52)
	star_lbl.add_theme_color_override("font_color", UITheme.GOLD)
	_modal_vbox.add_child(star_lbl)

	var info := Label.new()
	info.text = "Moves: %d\nTime Left: %ds\nCoins Earned: +%d" % [moves, time_left, coins_earned]
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 26)
	info.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	_modal_vbox.add_child(info)

	var x2_btn := _add_modal_button("Watch Ad for 2x Coins (+%d)" % coins_earned, Color("#C97B2B"))
	x2_btn.pressed.connect(func() -> void:
		x2_btn.disabled = true
		AdService.show_rewarded_ad("double_coins", func(ok: bool) -> void:
			if ok:
				SaveManager.add_coins(coins_earned)
				AudioManager.play_reward()
				_refresh_header()
				x2_btn.text = "2x Bonus Claimed!"
		)
	)

	if GameManager.current_mode == "campaign" and GameManager.active_level_id < LevelManager.get_level_count():
		var next_btn := _add_modal_button("Next Level", UITheme.TEAL)
		next_btn.pressed.connect(func() -> void:
			AudioManager.play_click()
			GameManager.start_campaign_level(GameManager.active_level_id + 1)
		)

	var home_btn := _add_modal_button("Home", UITheme.INDIGO)
	home_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		GameManager.go_home()
	)
	_overlay.visible = true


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


func _on_time_up_pressed() -> void:
	if board == null or board.time_up_uses >= 2:
		return
	AudioManager.play_click()
	if SaveManager.consume_booster("time_up"):
		board.add_extra_time(30)
		_refresh_boosters()
	else:
		AdService.show_rewarded_ad("time_up", func(ok: bool) -> void:
			if ok and board != null:
				board.add_extra_time(30)
				_refresh_boosters()
		)


func _on_hammer_pressed() -> void:
	if board == null:
		return
	AudioManager.play_click()
	if SaveManager.consume_booster("hammer"):
		board.toggle_hammer_mode(true)
		_refresh_boosters()
	else:
		AdService.show_rewarded_ad("hammer", func(ok: bool) -> void:
			if ok and board != null:
				board.toggle_hammer_mode(true)
				_refresh_boosters()
		)


func _on_freeze_pressed() -> void:
	if board == null:
		return
	AudioManager.play_click()
	if SaveManager.consume_booster("freeze"):
		board.activate_freeze(15.0)
		_refresh_boosters()
	else:
		AdService.show_rewarded_ad("freeze", func(ok: bool) -> void:
			if ok and board != null:
				board.activate_freeze(15.0)
				_refresh_boosters()
		)


func _build_ui() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 32)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	# Top HUD card
	var hud_panel := PanelContainer.new()
	hud_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color("#1A1F42"), Color("#343C75"), 20, 2))
	vbox.add_child(hud_panel)

	var hud_v := VBoxContainer.new()
	hud_v.add_theme_constant_override("separation", 10)
	hud_panel.add_child(hud_v)

	var row1 := HBoxContainer.new()
	hud_v.add_child(row1)

	_level_label = Label.new()
	_level_label.text = "LEVEL 1"
	_level_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level_label.add_theme_font_size_override("font_size", 28)
	_level_label.add_theme_color_override("font_color", UITheme.GOLD)
	row1.add_child(_level_label)

	_coins_label = Label.new()
	_coins_label.text = "C 150"
	_coins_label.add_theme_font_size_override("font_size", 24)
	_coins_label.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	row1.add_child(_coins_label)

	var pause_btn := Button.new()
	pause_btn.text = "II"
	pause_btn.custom_minimum_size = Vector2(64, 56)
	UITheme.style_button(pause_btn, Color("#2A3163"), 14, 24)
	pause_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		show_pause_modal()
	)
	row1.add_child(pause_btn)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 16)
	hud_v.add_child(row2)

	_timer_label = Label.new()
	_timer_label.text = "∞"
	_timer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timer_label.add_theme_font_size_override("font_size", 26)
	row2.add_child(_timer_label)

	_blocks_label = Label.new()
	_blocks_label.text = "Blocks: 0"
	_blocks_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blocks_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blocks_label.add_theme_font_size_override("font_size", 24)
	row2.add_child(_blocks_label)

	_moves_label = Label.new()
	_moves_label.text = "Moves: 0"
	_moves_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_moves_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_moves_label.add_theme_font_size_override("font_size", 24)
	row2.add_child(_moves_label)

	_freeze_label = Label.new()
	_freeze_label.visible = false
	_freeze_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_freeze_label.add_theme_font_size_override("font_size", 24)
	_freeze_label.add_theme_color_override("font_color", Color("#64D2FF"))
	vbox.add_child(_freeze_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spacer)

	# Bottom booster bar
	var booster_row := HBoxContainer.new()
	booster_row.add_theme_constant_override("separation", 14)
	vbox.add_child(booster_row)

	_time_up_btn = Button.new()
	_time_up_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_up_btn.custom_minimum_size = Vector2(0, 82)
	UITheme.style_button(_time_up_btn, UITheme.INDIGO, 18, 22)
	_time_up_btn.pressed.connect(_on_time_up_pressed)
	booster_row.add_child(_time_up_btn)

	_hammer_btn = Button.new()
	_hammer_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hammer_btn.custom_minimum_size = Vector2(0, 82)
	UITheme.style_button(_hammer_btn, UITheme.CORAL, 18, 22)
	_hammer_btn.pressed.connect(_on_hammer_pressed)
	booster_row.add_child(_hammer_btn)

	_freeze_btn = Button.new()
	_freeze_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_freeze_btn.custom_minimum_size = Vector2(0, 82)
	UITheme.style_button(_freeze_btn, UITheme.TEAL, 18, 22)
	_freeze_btn.pressed.connect(_on_freeze_pressed)
	booster_row.add_child(_freeze_btn)

	# Modal overlay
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


func _clear_modal() -> void:
	for child in _modal_vbox.get_children():
		child.queue_free()


func _hide_modal() -> void:
	_overlay.visible = false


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
