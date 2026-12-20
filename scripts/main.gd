extends Control
## Root scene controller managing screen transitions and global feature modals
## (Settings, Challenges, Leaderboard, Rewards, Progress, Shop).

const HOME_SCENE := preload("res://scenes/home.tscn")
const LEVEL_SELECT_SCENE := preload("res://scenes/level_select.tscn")
const BOARD_SCENE := preload("res://scenes/board.tscn")
const HUD_SCENE := preload("res://scenes/hud.tscn")

var _home: Control
var _level_select: Control
var _game_container: Control
var _board: BoardController
var _hud: Control

var _modal_overlay: ColorRect
var _modal_panel: PanelContainer
var _modal_vbox: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	GameManager.register_main(self)
	GameManager.screen_changed.connect(_on_screen_changed)

	_home = HOME_SCENE.instantiate()
	_home.open_modal.connect(_open_modal)
	add_child(_home)

	_level_select = LEVEL_SELECT_SCENE.instantiate()
	_level_select.visible = false
	add_child(_level_select)

	_game_container = Control.new()
	_game_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_container.visible = false
	add_child(_game_container)

	_game_container.add_child(UITheme.make_gradient_bg())

	_board = BOARD_SCENE.instantiate()
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_container.add_child(_board)

	_hud = HUD_SCENE.instantiate()
	_hud.request_open_settings.connect(func() -> void: _open_modal("settings"))
	_game_container.add_child(_hud)

	_build_modal_overlay()
	_on_screen_changed("home")


func _on_screen_changed(screen_name: String) -> void:
	_modal_overlay.visible = false
	_home.visible = (screen_name == "home")
	_level_select.visible = (screen_name == "level_select")
	_game_container.visible = (screen_name == "game")

	if screen_name == "home":
		_home.refresh()
	elif screen_name == "level_select":
		_level_select.refresh()
	elif screen_name == "game":
		var max_moves := -1
		if GameManager.current_mode == "challenge":
			var cfg := ChallengeManager.get_challenge(GameManager.active_challenge_id)
			var bonus := int(cfg.get("max_moves_bonus", -1))
			if bonus >= 0:
				max_moves = int(GameManager.active_level_data.get("par_moves", 5)) + bonus
		var lvl_payload: Dictionary = GameManager.active_level_data.duplicate(true)
		lvl_payload["show_tutorial"] = (GameManager.current_mode == "campaign" and GameManager.active_level_id == 1)
		_board.load_level(lvl_payload, max_moves)
		_hud.bind_board(_board)


func toggle_pause() -> void:
	if _hud != null and _board != null and not _board.is_finished:
		if _board.is_paused:
			_board.set_paused(false)
			_hud._hide_modal()
		else:
			_hud.show_pause_modal()


func pause_active_game() -> void:
	if _hud != null and _board != null and not _board.is_finished and not _board.is_paused:
		_hud.show_pause_modal()


func _build_modal_overlay() -> void:
	_modal_overlay = ColorRect.new()
	_modal_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.color = Color(0.03, 0.04, 0.10, 0.82)
	_modal_overlay.visible = false
	add_child(_modal_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.add_child(center)

	_modal_panel = PanelContainer.new()
	_modal_panel.custom_minimum_size = Vector2(860, 0)
	_modal_panel.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color("#1A1F42"), UITheme.GOLD, 28, 3))
	center.add_child(_modal_panel)

	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 18)
	_modal_panel.add_child(outer_v)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 760)
	outer_v.add_child(scroll)

	_modal_vbox = VBoxContainer.new()
	_modal_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_modal_vbox.add_theme_constant_override("separation", 16)
	scroll.add_child(_modal_vbox)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(0, 78)
	UITheme.style_button(close_btn, UITheme.CORAL, 18, 26)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		_modal_overlay.visible = false
		_home.refresh()
	)
	outer_v.add_child(close_btn)


func _open_modal(modal_name: String) -> void:
	for c in _modal_vbox.get_children():
		c.queue_free()

	match modal_name:
		"settings":
			_populate_settings()
		"challenges":
			_populate_challenges()
		"leaderboard":
			_populate_leaderboard()
		"rewards":
			_populate_rewards()
		"progress":
			_populate_progress()
		"shop":
			_populate_shop()

	_modal_overlay.visible = true


func _add_heading(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 36)
	lbl.add_theme_color_override("font_color", UITheme.GOLD)
	_modal_vbox.add_child(lbl)


func _populate_settings() -> void:
	_add_heading("SETTINGS")

	var sound_btn := Button.new()
	sound_btn.custom_minimum_size = Vector2(0, 82)
	var s_on := bool(SaveManager.data.get("sound_enabled", true))
	sound_btn.text = "Sound Effects: %s" % ("ON" if s_on else "OFF")
	UITheme.style_button(sound_btn, UITheme.TEAL if s_on else Color("#3A3F5C"), 18, 26)
	sound_btn.pressed.connect(func() -> void:
		var next := not bool(SaveManager.data.get("sound_enabled", true))
		SaveManager.data["sound_enabled"] = next
		SaveManager.save_game()
		AudioManager.play_click()
		_open_modal("settings")
	)
	_modal_vbox.add_child(sound_btn)

	var hap_btn := Button.new()
	hap_btn.custom_minimum_size = Vector2(0, 82)
	var h_on := bool(SaveManager.data.get("haptics_enabled", true))
	hap_btn.text = "Haptic Feedback: %s" % ("ON" if h_on else "OFF")
	UITheme.style_button(hap_btn, UITheme.TEAL if h_on else Color("#3A3F5C"), 18, 26)
	hap_btn.pressed.connect(func() -> void:
		var next := not bool(SaveManager.data.get("haptics_enabled", true))
		SaveManager.data["haptics_enabled"] = next
		SaveManager.save_game()
		AudioManager.play_click()
		_open_modal("settings")
	)
	_modal_vbox.add_child(hap_btn)

	var note := Label.new()
	note.text = "GLYDO v1.0 • Offline-First Edition\nRenderer: GL Compatibility"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 22)
	note.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	_modal_vbox.add_child(note)


func _populate_challenges() -> void:
	_add_heading("CHALLENGE MODES")
	var records: Dictionary = SaveManager.data.get("challenge_records", {})
	for c in ChallengeManager.get_all_challenges():
		var cid: String = c["id"]
		var done := records.has(cid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color("#222854"), UITheme.TEAL if done else UITheme.CARD_BORDER, 18, 2))
		var hb := HBoxContainer.new()
		card.add_child(hb)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(vb)

		var t := Label.new()
		t.text = "%s %s" % [c["title"], "✓" if done else ""]
		t.add_theme_font_size_override("font_size", 26)
		t.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
		vb.add_child(t)

		var d := Label.new()
		d.text = "%s (+%d C)" % [c["description"], int(c["coin_reward"])]
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.add_theme_font_size_override("font_size", 20)
		d.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
		vb.add_child(d)

		var play_b := Button.new()
		play_b.text = "PLAY"
		play_b.custom_minimum_size = Vector2(140, 74)
		UITheme.style_button(play_b, UITheme.CORAL, 16, 22)
		play_b.pressed.connect(func() -> void:
			AudioManager.play_click()
			_modal_overlay.visible = false
			GameManager.start_challenge_mode(cid)
		)
		hb.add_child(play_b)
		_modal_vbox.add_child(card)


func _populate_leaderboard() -> void:
	_add_heading("LEADERBOARD")
	var info := Label.new()
	info.text = "Local & Global Standings (Offline Preview)"
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 20)
	info.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	_modal_vbox.add_child(info)

	var player_stars := SaveManager.get_total_stars()
	var rows := [
		["1. AriaV", "42 ★"],
		["2. KairoX", "36 ★"],
		["3. %s (You)" % str(SaveManager.data.get("player_name", "Player")), "%d ★" % player_stars],
		["4. NovaSlide", "12 ★"],
	]
	for r in rows:
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UITheme.make_panel_style(Color("#222854"), UITheme.CARD_BORDER, 14, 1))
		var hb := HBoxContainer.new()
		pc.add_child(hb)
		var l1 := Label.new()
		l1.text = r[0]
		l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l1.add_theme_font_size_override("font_size", 24)
		hb.add_child(l1)
		var l2 := Label.new()
		l2.text = r[1]
		l2.add_theme_font_size_override("font_size", 24)
		l2.add_theme_color_override("font_color", UITheme.GOLD)
		hb.add_child(l2)
		_modal_vbox.add_child(pc)


func _populate_rewards() -> void:
	_add_heading("DAILY REWARDS & ACHIEVEMENTS")
	var today := DailyChallenge.get_today_date_str()
	var claimed := (str(SaveManager.data.get("last_daily_reward_date", "")) == today)

	var claim_btn := Button.new()
	claim_btn.custom_minimum_size = Vector2(0, 88)
	claim_btn.text = "Daily Gift Claimed Today" if claimed else "Claim Daily Gift (+75 Coins)"
	claim_btn.disabled = claimed
	UITheme.style_button(claim_btn, UITheme.GOLD if not claimed else Color("#3A3F5C"), 18, 26)
	claim_btn.pressed.connect(func() -> void:
		SaveManager.data["last_daily_reward_date"] = today
		SaveManager.add_coins(75)
		AudioManager.play_reward()
		_open_modal("rewards")
	)
	_modal_vbox.add_child(claim_btn)

	var achs: Array = SaveManager.data.get("achievements", [])
	var defs := [
		["first_escape", "First Escape", "Complete your first level (+25 C)"],
		["tutorial_master", "Tutorial Master", "Complete 5 levels (+50 C)"],
		["star_collector", "Star Collector", "Earn 15 total stars (+75 C)"],
		["daily_streak_3", "Daily Streaker", "Reach a 3-day daily streak (+100 C)"],
	]
	for d in defs:
		var unlocked := achs.has(d[0])
		var lbl := Label.new()
		lbl.text = "%s %s — %s" % ["[✓]" if unlocked else "[ ]", d[1], d[2]]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 22)
		lbl.add_theme_color_override("font_color", UITheme.TEAL if unlocked else UITheme.TEXT_MUTED)
		_modal_vbox.add_child(lbl)


func _populate_progress() -> void:
	_add_heading("PLAYER PROGRESS")
	var completed: Dictionary = SaveManager.data.get("completed_levels", {})
	var daily_hist: Dictionary = SaveManager.data.get("daily_history", {})
	var chall_rec: Dictionary = SaveManager.data.get("challenge_records", {})

	var stats_text := (
		"Levels Completed: %d / %d\n"
		+ "Total Stars Earned: %d ★\n"
		+ "Daily Challenges Cleared: %d\n"
		+ "Current Daily Streak: %d days\n"
		+ "Special Challenges Cleared: %d / 5"
	) % [
		completed.size(),
		LevelManager.get_level_count(),
		SaveManager.get_total_stars(),
		daily_hist.size(),
		int(SaveManager.data.get("daily_streak", 0)),
		chall_rec.size(),
	]
	var lbl := Label.new()
	lbl.text = stats_text
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", UITheme.TEXT_PRIMARY)
	_modal_vbox.add_child(lbl)


func _populate_shop() -> void:
	_add_heading("COSMETIC BOARD THEMES")
	var note := Label.new()
	note.text = "Coins unlock cosmetic themes only — never pay-to-win!"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 20)
	note.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	_modal_vbox.add_child(note)

	var unlocked: Array = SaveManager.data.get("unlocked_themes", ["classic_wood"])
	var active := str(SaveManager.data.get("active_theme", "classic_wood"))
	var themes := [
		["classic_wood", "Classic Mahogany Wood", 0],
		["royal_indigo", "Royal Indigo Slate", 120],
		["obsidian_gold", "Obsidian & Brass", 250],
	]
	for t in themes:
		var tid: String = t[0]
		var tname: String = t[1]
		var price: int = t[2]
		var is_unlocked := unlocked.has(tid)
		var is_active := (active == tid)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 86)
		if is_active:
			btn.text = "%s (EQUIPPED)" % tname
			btn.disabled = true
			UITheme.style_button(btn, UITheme.TEAL, 18, 24)
		elif is_unlocked:
			btn.text = "Equip %s" % tname
			UITheme.style_button(btn, UITheme.INDIGO, 18, 24)
			btn.pressed.connect(func() -> void:
				SaveManager.set_active_theme(tid)
				AudioManager.play_click()
				_open_modal("shop")
			)
		else:
			btn.text = "Unlock %s (%d Coins)" % [tname, price]
			btn.disabled = SaveManager.get_coins() < price
			UITheme.style_button(btn, Color("#C97B2B"), 18, 24)
			btn.pressed.connect(func() -> void:
				if SaveManager.get_coins() >= price:
					SaveManager.add_coins(-price)
					SaveManager.unlock_theme(tid)
					SaveManager.set_active_theme(tid)
					AudioManager.play_reward()
					_open_modal("shop")
			)
		_modal_vbox.add_child(btn)
