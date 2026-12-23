extends Control
## Root scene controller managing screen transitions and global feature modals
## (Settings, Challenges, Leaderboard, Rewards, Progress, Shop).

const HOME_SCENE := preload("res://scenes/home.tscn")
const LEVEL_SELECT_SCENE := preload("res://scenes/level_select.tscn")
const LEVELS_GRID_SCENE := preload("res://scenes/levels_grid.tscn")
const BOARD_SCENE := preload("res://scenes/board.tscn")
const HUD_SCENE := preload("res://scenes/hud.tscn")
const LEADERBOARD_SCENE := preload("res://scenes/leaderboard_popup.tscn")
const DAILY_REWARDS_SCENE := preload("res://scenes/rewards/rewards_screen.tscn")
const PROGRESS_SCENE := preload("res://progress_screen/progress_screen.tscn")
const SHOP_SCENE := preload("res://scenes/shop/shop_screen.tscn")
const SETTINGS_SCENE := preload("res://settings_screen/settings_screen.tscn")
const PAUSE_SCENE := preload("res://scenes/pause_screen.tscn")
const WIN_POPUP_SCENE := preload("res://scenes/win_popup.tscn")
const USE_NEW_GAMEPLAY := false

var _home: Control
var _level_select: Control
var _levels_grid: Control
var _game_container: Control
var _board: BoardController
var _hud: Control
var _gameplay_screen: GameplayScreen = null
var _gp_pause_popup: GlydoPauseScreen = null
var _gp_win_popup: Control = null
var _gp_fail_popup: TimeUpPopup = null
var _gp_win_coins_earned: int = 0
var _gp_win_double_claimed: bool = false
var _gp_continue_used: bool = false
var _leaderboard_popup: LeaderboardPopup = null
var _leaderboard_screen: GlydoLeaderboardScreen = null
var _lb_cache: Dictionary = {}
var _lb_override_stars := -1
var _lb_override_name := ""
var _daily_rewards_popup: RewardsScreen = null
var _rewards_backend: GameRewardsBackend = null
var _progress_popup: ProgressScreen = null
var _shop_popup: ShopScreen = null
var _shop_backend: GameShopBackend = null
var _profile_popup: GlydoProfileScreen = null
var _profile_subdialog: Control = null
var _settings_popup: SettingsScreen = null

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

	_levels_grid = LEVELS_GRID_SCENE.instantiate()
	_levels_grid.visible = false
	_levels_grid.open_modal.connect(_open_modal)
	add_child(_levels_grid)

	_game_container = Control.new()
	_game_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_container.visible = false
	add_child(_game_container)

	_build_game_backdrop(_game_container)

	_board = BOARD_SCENE.instantiate()
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_container.add_child(_board)

	_hud = HUD_SCENE.instantiate()
	_hud.request_open_settings.connect(func() -> void: _open_modal("settings"))
	_game_container.add_child(_hud)

	if USE_NEW_GAMEPLAY:
		_gameplay_screen = GameplayScreen.new()
		_gameplay_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
		_game_container.add_child(_gameplay_screen)
		_gameplay_screen.pause_requested.connect(_open_gp_pause)
		_gameplay_screen.info_requested.connect(_open_gp_info)
		_gameplay_screen.level_completed.connect(_on_gp_level_completed)
		_gameplay_screen.level_failed.connect(_on_gp_level_failed)
		_gameplay_screen.next_level_requested.connect(func() -> void:
			_close_gp_popups()
			GameManager.start_campaign_level(GameManager.active_level_id + 1)
		)
		_gameplay_screen.replay_requested.connect(func() -> void:
			_close_gp_popups()
			_load_active_level_into_gp()
		)
		_board.visible = false
		_hud.visible = false

	_build_modal_overlay()
	_on_screen_changed("home")
	if OS.is_debug_build():
		call_deferred("_check_debug_launch_args")


func _check_debug_launch_args() -> void:
	var target_screen := ""
	var tab := "global"
	var stars_override := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screen="):
			target_screen = arg.substr(9)
		elif arg.begins_with("--tab="):
			tab = arg.substr(6)
		elif arg.begins_with("--player_stars="):
			stars_override = int(arg.substr(15))
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		var q_str: String = str(JavaScriptBridge.eval("window.location.search || ''"))
		if q_str.begins_with("?"):
			for pair in q_str.substr(1).split("&"):
				var kv := pair.split("=")
				if kv.size() == 2:
					var k := kv[0]
					var v := kv[1]
					if k == "screen":
						target_screen = v
					elif k == "tab":
						tab = v
					elif k == "player_stars":
						stars_override = int(v)
	if target_screen == "leaderboard":
		_open_leaderboard(tab, stars_override)
	elif target_screen == "rewards":
		_open_daily_rewards()
	elif target_screen == "progress":
		_open_progress()
	elif target_screen == "shop":
		_open_shop()
	elif target_screen == "gameplay":
		GameManager.start_campaign_level(1)
	elif target_screen == "profile":
		_open_profile()
	elif target_screen == "settings":
		_open_settings()


func close_settings_if_open() -> bool:
	if _settings_popup != null and _settings_popup.is_open():
		_settings_popup.close()
		return true
	return false


func _open_settings() -> void:
	_modal_overlay.visible = false
	if _settings_popup == null:
		_settings_popup = SETTINGS_SCENE.instantiate() as SettingsScreen
		_settings_popup.support_email = "glydogame.support@gmail.com"
		_settings_popup.privacy_url = ""
		add_child(_settings_popup)
		_settings_popup.setting_changed.connect(func(_key: String, _value: bool) -> void:
			AudioManager.play_click()
		)
		_settings_popup.closed.connect(func() -> void:
			_home.refresh()
		)
		_settings_popup.privacy_policy_requested.connect(func() -> void:
			if _settings_popup.privacy_url.is_empty():
				_open_in_app_privacy_policy()
		)
	move_child(_settings_popup, get_child_count() - 1)
	_settings_popup.open()


func _open_in_app_privacy_policy() -> void:
	var existing := get_node_or_null("PrivacyPolicyDialog")
	if existing != null:
		existing.queue_free()
	var ov := ColorRect.new()
	ov.name = "PrivacyPolicyDialog"
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.color = Color(0.02, 0.03, 0.09, 0.80)
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(ov)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.add_child(center)
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(640, 860)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1f2242")
	sb.border_color = Color("#d2a35e")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(20)
	sb.set_content_margin_all(24)
	box.add_theme_stylebox_override("panel", sb)
	center.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	box.add_child(vb)
	var title := Label.new()
	title.text = "PRIVACY POLICY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("#fbe29c"))
	vb.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 680)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	var body := Label.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 20)
	body.add_theme_color_override("font_color", Color("#e6eaf8"))
	body.text = (
		"Effective Date: December 23, 2026\n"
		+ "App: GLYDO (com.glydo.puzzle.dev)\n"
		+ "Developer: Ritik upadhyay, shailendra pathak\n"
		+ "Contact: glydogame.support@gmail.com\n\n"
		+ "1. Local Data Storage\n"
		+ "Your game progress, nickname, avatar, stars, coins, gems, boosters, themes, daily leaderboard points, and settings are stored locally on your device (glydo_save.json).\n\n"
		+ "2. No Personal Data Collection\n"
		+ "We do not require login and do not collect your phone number, location, contacts, camera, or microphone data.\n\n"
		+ "3. Permissions\n"
		+ "Only VIBRATE is used for optional haptic feedback (toggle anytime in Settings).\n\n"
		+ "4. Third-Party Services\n"
		+ "This build has no live advertising SDK, real-money billing, or cloud server upload. If future updates add AdMob, Play Billing, or online leaderboards, this policy will be updated.\n\n"
		+ "5. Data Deletion\n"
		+ "You can delete all saved data anytime by clearing app storage in Android Settings or uninstalling GLYDO.\n\n"
		+ "6. Contact Us\n"
		+ "Questions? Email glydogame.support@gmail.com"
	)
	scroll.add_child(body)
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 16)
	vb.add_child(btn_row)
	var copy_btn := Button.new()
	copy_btn.text = "Copy Email"
	copy_btn.custom_minimum_size = Vector2(200, 62)
	UITheme.style_button(copy_btn, UITheme.INDIGO, 14, 22)
	copy_btn.pressed.connect(func() -> void:
		DisplayServer.clipboard_set("glydogame.support@gmail.com")
		copy_btn.text = "Copied!"
	)
	btn_row.add_child(copy_btn)
	var close_btn := Button.new()
	close_btn.text = "CLOSE"
	close_btn.custom_minimum_size = Vector2(200, 62)
	UITheme.style_button(close_btn, UITheme.CORAL, 14, 22)
	close_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		ov.queue_free()
	)
	btn_row.add_child(close_btn)


func close_shop_if_open() -> bool:
	if _shop_popup != null and _shop_popup.is_open():
		_shop_popup.close()
		return true
	return false


func close_profile_if_open() -> bool:
	if is_instance_valid(_profile_subdialog):
		_profile_subdialog.queue_free()
		_profile_subdialog = null
		return true
	if is_instance_valid(_profile_popup):
		_profile_popup.close()
		_profile_popup = null
		return true
	return false


func _build_profile_data() -> Dictionary:
	var completed: Dictionary = SaveManager.data.get("completed_levels", {})
	var levels_cleared := completed.size()
	var perfect_clears := 0
	for k in completed.keys():
		var e: Dictionary = completed[k]
		if int(e.get("stars", 0)) >= 3:
			perfect_clears += 1
	var streak := int(SaveManager.data.get("daily_streak", SaveManager.data.get("daily_streak_day", 0)))
	var challenges_won: int = int(SaveManager.data.get("challenges_won", 0))
	if SaveManager.data.has("challenge_records") and SaveManager.data["challenge_records"] is Dictionary:
		challenges_won = maxi(challenges_won, (SaveManager.data["challenge_records"] as Dictionary).size())
	var blocks_cleared := int(SaveManager.data.get("blocks_cleared", levels_cleared * 4))
	var xp_total := levels_cleared * 120 + perfect_clears * 80 + streak * 50 + challenges_won * 150
	var p_level := maxi(1, 1 + int(xp_total / 1000))
	var xp_in_rank := xp_total % 10000
	var rank_titles := ["ROOKIE", "SLIDER", "PRO SLIDER", "MASTER SLIDER", "GRAND MASTER"]
	var rank_idx := clampi(1 + int(xp_total / 2500), 1, 5)
	var unlocked_themes: Array = SaveManager.data.get("unlocked_themes", ["classic"])
	var active_theme := str(SaveManager.data.get("active_theme", "classic"))
	var theme_defs := [
		{"id": "classic", "name": "Classic Stone", "thumb": "theme_classic"},
		{"id": "jaipur", "name": "Jaipur Terracotta", "thumb": "theme_jaipur"},
		{"id": "rangoli", "name": "Ceramic Rangoli", "thumb": "theme_rangoli"},
	]
	var themes_out: Array = []
	for td in theme_defs:
		var tid := str(td["id"])
		var owned := (tid == "classic") or unlocked_themes.has(tid)
		themes_out.append({
			"id": tid,
			"name": td["name"],
			"thumb": td["thumb"],
			"unlocked": owned,
			"equipped": (active_theme == tid) or (tid == "classic" and not unlocked_themes.has(active_theme)),
		})
	var best_pct := clampi(100 - levels_cleared * 2 - perfect_clears * 3, 5, 99)
	return {
		"name": str(SaveManager.data.get("player_name", "Player")),
		"level": p_level,
		"rank_title": rank_titles[rank_idx - 1],
		"rank": rank_idx,
		"xp": xp_in_rank,
		"xp_max": 10000,
		"stats": {
			"levels": levels_cleared,
			"levels_total": 1000,
			"perfect": perfect_clears,
			"streak": streak,
			"blocks": blocks_cleared,
			"challenges": challenges_won,
			"solver_top_pct": best_pct,
		},
		"badges": [
			{"title": "First Slide", "icon": "badge_first", "earned": levels_cleared >= 1},
			{"title": "Speed Demon", "icon": "badge_speed", "earned": perfect_clears >= 1},
			{"title": "Streak Master", "icon": "badge_streak", "earned": streak >= 7},
			{"title": "Theme Collector", "icon": "badge_theme", "earned": unlocked_themes.size() >= 3},
		],
		"themes_total": 10,
		"themes": themes_out,
	}


func _load_selected_avatar_tex() -> Texture2D:
	var av_path := str(SaveManager.data.get("avatar_path", ""))
	if not av_path.is_empty() and ResourceLoader.exists(av_path):
		return load(av_path) as Texture2D
	return null


func _open_profile(override_data: Dictionary = {}) -> void:
	_modal_overlay.visible = false
	close_profile_if_open()
	var data := override_data if not override_data.is_empty() else _build_profile_data()
	_profile_popup = GlydoProfileScreen.show_on(self, data)
	var av_t := _load_selected_avatar_tex()
	if av_t != null:
		_profile_popup.set_avatar(av_t)
	_profile_popup.close_pressed.connect(func() -> void:
		_profile_popup = null
		_home.refresh()
	)
	_profile_popup.edit_name_pressed.connect(_open_profile_rename_dialog)
	_profile_popup.edit_avatar_pressed.connect(_open_profile_avatar_picker)
	_profile_popup.theme_pressed.connect(func(idx: int) -> void:
		var pd := _build_profile_data()
		var themes: Array = pd.get("themes", [])
		if idx < 0 or idx >= themes.size():
			return
		var t: Dictionary = themes[idx]
		if bool(t.get("unlocked", false)):
			SaveManager.set_active_theme(str(t.get("id", "classic")))
			if is_instance_valid(_profile_popup):
				_profile_popup.set_profile(_build_profile_data())
		else:
			close_profile_if_open()
			_open_shop()
	)


func _open_profile_rename_dialog() -> void:
	if is_instance_valid(_profile_subdialog):
		_profile_subdialog.queue_free()
	var ov := ColorRect.new()
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.color = Color(0.02, 0.02, 0.06, 0.72)
	add_child(ov)
	_profile_subdialog = ov
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(560, 260)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position -= box.custom_minimum_size * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("23244a")
	sb.border_color = Color("d3a864")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(20)
	sb.set_content_margin_all(24)
	box.add_theme_stylebox_override("panel", sb)
	ov.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	box.add_child(vb)
	var title := Label.new()
	title.text = "EDIT NAME"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("fce2a0"))
	vb.add_child(title)
	var edit := LineEdit.new()
	edit.text = str(SaveManager.data.get("player_name", "Player"))
	edit.max_length = 12
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_font_size_override("font_size", 26)
	vb.add_child(edit)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 20)
	vb.add_child(hb)
	var cancel_btn := Button.new()
	cancel_btn.text = "CANCEL"
	cancel_btn.custom_minimum_size = Vector2(180, 56)
	cancel_btn.pressed.connect(func() -> void:
		ov.queue_free()
		_profile_subdialog = null
	)
	hb.add_child(cancel_btn)
	var save_btn := Button.new()
	save_btn.text = "SAVE"
	save_btn.custom_minimum_size = Vector2(180, 56)
	save_btn.pressed.connect(func() -> void:
		var clean := edit.text.strip_edges()
		if not clean.is_empty():
			SaveManager.data["player_name"] = clean.substr(0, 12)
			SaveManager.save_game()
			if is_instance_valid(_profile_popup):
				_profile_popup.set_profile(_build_profile_data())
			_home.refresh()
		ov.queue_free()
		_profile_subdialog = null
	)
	hb.add_child(save_btn)


func _open_profile_avatar_picker() -> void:
	if is_instance_valid(_profile_subdialog):
		_profile_subdialog.queue_free()
	var ov := ColorRect.new()
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.color = Color(0.02, 0.02, 0.06, 0.72)
	add_child(ov)
	_profile_subdialog = ov
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(620, 400)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position -= box.custom_minimum_size * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("23244a")
	sb.border_color = Color("d3a864")
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(20)
	sb.set_content_margin_all(24)
	box.add_theme_stylebox_override("panel", sb)
	ov.add_child(box)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	box.add_child(vb)
	var title := Label.new()
	title.text = "CHOOSE AVATAR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("fce2a0"))
	vb.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	vb.add_child(grid)
	var presets := [
		"res://assets/profile/avatar_default.png",
		"res://assets/ui/leaderboard/avatar_aarav.png",
		"res://assets/ui/leaderboard/avatar_maya.png",
		"res://assets/ui/leaderboard/avatar_leo.png",
		"res://assets/ui/leaderboard/avatar_sofia.png",
		"res://assets/ui/leaderboard/avatar_kai.png",
		"res://assets/ui/leaderboard/avatar_emma.png",
		"res://assets/ui/leaderboard/avatar_player_hud.png",
	]
	for p in presets:
		if not ResourceLoader.exists(p):
			continue
		var t := load(p) as Texture2D
		var b := TextureButton.new()
		b.texture_normal = t
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(110, 110)
		b.pressed.connect(func() -> void:
			SaveManager.data["avatar_path"] = p
			SaveManager.save_game()
			if is_instance_valid(_profile_popup):
				_profile_popup.set_avatar(t)
			ov.queue_free()
			_profile_subdialog = null
		)
		grid.add_child(b)
	var close_btn := Button.new()
	close_btn.text = "CLOSE"
	close_btn.custom_minimum_size = Vector2(180, 52)
	close_btn.pressed.connect(func() -> void:
		ov.queue_free()
		_profile_subdialog = null
	)
	vb.add_child(close_btn)


func _open_shop() -> void:
	_modal_overlay.visible = false
	if _shop_popup == null:
		_shop_backend = GameShopBackend.new()
		add_child(_shop_backend)
		_shop_popup = SHOP_SCENE.instantiate() as ShopScreen
		_shop_popup.show_currency_bar = false # Home top bar shows live balances above!
		add_child(_shop_popup)
		_shop_popup.bind(_shop_backend)
		_shop_backend.state_changed.connect(func() -> void:
			_home.refresh()
		)
		_shop_popup.closed.connect(func() -> void:
			_home.refresh()
		)
	move_child(_shop_popup, get_child_count() - 1)
	_shop_popup.open()


func close_progress_if_open() -> bool:
	if _progress_popup != null and _progress_popup.is_open():
		_progress_popup.close()
		return true
	return false


func _open_progress() -> void:
	_modal_overlay.visible = false
	if _progress_popup == null:
		_progress_popup = PROGRESS_SCENE.instantiate() as ProgressScreen
		add_child(_progress_popup)
		_progress_popup.closed.connect(func() -> void:
			_home.refresh()
		)
		_progress_popup.coins_changed.connect(func(_total: int) -> void:
			_home.refresh()
		)
		_progress_popup.chapter_selected.connect(func(_chapter_id: String) -> void:
			_progress_popup.close()
			GameManager.go_level_select()
		)
	move_child(_progress_popup, get_child_count() - 1)
	_progress_popup.open()


func close_daily_rewards_if_open() -> bool:
	if _daily_rewards_popup != null and _daily_rewards_popup.is_open():
		var confirm: Control = _daily_rewards_popup.get_node_or_null("Stage/Confirm") as Control
		if confirm != null and confirm.visible:
			confirm.hide()
			return true
		_daily_rewards_popup.close()
		return true
	return false


func _open_daily_rewards() -> void:
	_modal_overlay.visible = false
	if _daily_rewards_popup == null:
		_rewards_backend = GameRewardsBackend.new()
		add_child(_rewards_backend)
		_daily_rewards_popup = DAILY_REWARDS_SCENE.instantiate() as RewardsScreen
		_daily_rewards_popup.show_top_bar = false # Home already shows live profile/coins/gems above!
		add_child(_daily_rewards_popup)
		_daily_rewards_popup.bind(_rewards_backend)
		_rewards_backend.state_changed.connect(func() -> void:
			_home.refresh()
		)
		_daily_rewards_popup.closed.connect(func() -> void:
			_home.refresh()
		)
	move_child(_daily_rewards_popup, get_child_count() - 1)
	_daily_rewards_popup.open()


func close_leaderboard_if_open() -> bool:
	if is_instance_valid(_leaderboard_screen):
		_leaderboard_screen.close()
		_leaderboard_screen = null
		return true
	if _leaderboard_popup != null and _leaderboard_popup.visible:
		_leaderboard_popup.close_popup()
		return true
	return false


func _build_leaderboard_screen_data(tab: String, override_stars: int = -1, override_name: String = "") -> Dictionary:
	var board: Dictionary = LeaderboardData.get_board(tab, override_stars, override_name)
	var all_entries: Array = board.get("entries", [])
	var map_av := func(avatar_id: String) -> String:
		var known := ["aarav", "maya", "leo", "sofia", "kai", "emma", "player"]
		return ("av_" + avatar_id) if known.has(avatar_id) else ""

	var top3: Array = []
	for i in range(mini(3, all_entries.size())):
		var e: Dictionary = all_entries[i]
		top3.append({
			"name": str(e.get("name", "")),
			"score": int(e.get("points", 0)),
			"avatar": map_av.call(str(e.get("avatar_id", ""))),
		})

	var rows: Array = []
	for i in range(3, all_entries.size()):
		var e: Dictionary = all_entries[i]
		rows.append({
			"rank": int(e.get("rank", i + 1)),
			"name": str(e.get("name", "")),
			"score": int(e.get("points", 0)),
			"avatar": map_av.call(str(e.get("avatar_id", ""))),
		})

	var pl: Dictionary = board.get("player", {})
	return {
		"tab": 1 if tab == "daily" else 0,
		"season_text": str(board.get("timer_text", "Season Ends: 3d 12h")),
		"top3": top3,
		"rows": rows,
		"me": {
			"rank": int(pl.get("rank", 1)),
			"name": str(pl.get("name", "Player")),
			"score": int(pl.get("points", 0)),
			"avatar": map_av.call(str(pl.get("avatar_id", "player"))),
			"suffix": " pts",
		},
	}


func _get_cached_lb_data(tab: String, override_stars: int = -1, override_name: String = "", force: bool = false) -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var key := "%s|%d|%s" % [tab, override_stars, override_name]
	if not force and _lb_cache.has(key):
		var entry: Dictionary = _lb_cache[key]
		if now - float(entry.get("ts", 0.0)) < 60.0:
			return entry["data"]
	var data := _build_leaderboard_screen_data(tab, override_stars, override_name)
	_lb_cache[key] = {"ts": now, "data": data}
	return data


func _open_leaderboard(tab: String = "global", override_stars: int = -1, override_name: String = "") -> void:
	_modal_overlay.visible = false
	_lb_override_stars = override_stars
	_lb_override_name = override_name
	var data := _get_cached_lb_data(tab, override_stars, override_name, true)
	if is_instance_valid(_leaderboard_screen):
		_leaderboard_screen.set_data(data)
		move_child(_leaderboard_screen, get_child_count() - 1)
		return
	_leaderboard_screen = GlydoLeaderboardScreen.show_on(self, data)
	_leaderboard_screen.close_pressed.connect(func() -> void:
		_leaderboard_screen = null
		_home.refresh()
	)
	_leaderboard_screen.tab_changed.connect(func(new_idx: int) -> void:
		var new_tab := "daily" if new_idx == 1 else "global"
		if is_instance_valid(_leaderboard_screen):
			_leaderboard_screen.set_data(_get_cached_lb_data(new_tab, _lb_override_stars, _lb_override_name, false))
	)
	_leaderboard_screen.refresh_requested.connect(func(cur_idx: int) -> void:
		var cur_tab := "daily" if cur_idx == 1 else "global"
		if is_instance_valid(_leaderboard_screen):
			_leaderboard_screen.set_data(_get_cached_lb_data(cur_tab, _lb_override_stars, _lb_override_name, true))
	)


func _build_leaderboard_payload(tab: String, override_stars: int = -1, override_name: String = "") -> Dictionary:
	var board: Dictionary = LeaderboardData.get_board(tab, override_stars, override_name)
	var all_entries: Array = board.get("entries", [])
	var map_avatar := func(avatar_id: String) -> String:
		var known := ["aarav", "maya", "leo", "sofia", "kai", "emma", "player"]
		return ("avatar_" + avatar_id) if known.has(avatar_id) else avatar_id

	var podium: Array[Dictionary] = []
	# LeaderboardPopup expects podium order: [2nd (silver), 1st (gold), 3rd (bronze)]
	if all_entries.size() >= 3:
		for idx in [1, 0, 2]:
			var e: Dictionary = all_entries[idx]
			var aid := str(e.get("avatar_id", ""))
			var av_key: String = "avatar_player_hud" if aid == "player" else map_avatar.call(aid)
			podium.append({
				"name": str(e.get("name", "")),
				"score": int(e.get("points", 0)),
				"avatar": av_key,
			})

	var list_entries: Array[Dictionary] = []
	for i in range(3, all_entries.size()):
		var e: Dictionary = all_entries[i]
		list_entries.append({
			"rank": int(e.get("rank", i + 1)),
			"name": str(e.get("name", "")),
			"score": int(e.get("points", 0)),
			"avatar": map_avatar.call(str(e.get("avatar_id", ""))),
			"is_player": bool(e.get("is_player", false)),
		})

	var pl: Dictionary = board.get("player", {})
	return {
		"tab": tab,
		"season_text": str(board.get("timer_text", "Season Ends: 3d 12h")),
		"podium": podium,
		"entries": list_entries,
		"player": {
			"rank": int(pl.get("rank", 1)),
			"name": str(pl.get("name", "Player")),
			"score": int(pl.get("points", 0)),
			"avatar": map_avatar.call(str(pl.get("avatar_id", "player"))),
		},
	}


func _build_game_backdrop(parent: Control) -> void:
	var fallback := ColorRect.new()
	fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	fallback.color = Color8(24, 21, 34)
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(fallback)

	var wall_tex: Texture2D = null # BoardSkin procedural dark stone wall (#2D2530 -> #17131C)
	if wall_tex == null:
		var skin_bg := Control.new()
		skin_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		skin_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skin_bg.draw.connect(func() -> void:
			var sz := skin_bg.size
			if sz.x < 10.0:
				return
			var s := sz.x / 901.0
			var hr := sz.y / maxf(s, 0.001)
			var extra := maxf(0.0, hr - 1600.0)
			var steps := 16
			for i in steps:
				var t := float(i) / float(steps - 1)
				var c := Color("2d2530").lerp(Color("17131c"), t)
				skin_bg.draw_rect(Rect2(0, sz.y * float(i) / float(steps), sz.x, sz.y / float(steps) + 2.0), c)
			var by := -20.0 * s
			var row := 0
			while by < sz.y:
				var bx := (-60.0 + (60.0 if row % 2 == 1 else 0.0)) * s
				while bx < sz.x:
					var shade := 0.045 + 0.03 * sin(bx / maxf(s, 0.01) * 0.07 + by / maxf(s, 0.01) * 0.11)
					skin_bg.draw_rect(Rect2(bx + 3.0 * s, by + 3.0 * s, 114.0 * s, 54.0 * s), Color(1, 1, 1, shade))
					bx += 120.0 * s
				by += 60.0 * s
				row += 1
			var cy := (800.0 + extra * 0.5) * s
			for i in 10:
				skin_bg.draw_circle(Vector2(sz.x * 0.5, cy), (520.0 - float(i) * 40.0) * s, Color(1.0, 0.62, 0.2, 0.018))
			for i in 8:
				var vw := (70.0 - float(i) * 8.0) * s
				skin_bg.draw_rect(Rect2(0, 0, vw, sz.y), Color(0, 0, 0, 0.07))
				skin_bg.draw_rect(Rect2(sz.x - vw, 0, vw, sz.y), Color(0, 0, 0, 0.07))
		)
		skin_bg.resized.connect(func() -> void: skin_bg.queue_redraw())
		parent.add_child(skin_bg)
		return
	if wall_tex != null:
		var wall := TextureRect.new()
		wall.set_anchors_preset(Control.PRESET_FULL_RECT)
		wall.texture = wall_tex
		wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wall.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(wall)

	# Edge glowing lanterns + ivy vines
	var vtl_tex: Texture2D = load("res://assets/ui/home/home_vines_tl.png") if ResourceLoader.exists("res://assets/ui/home/home_vines_tl.png") else null
	if vtl_tex != null:
		var vtl := TextureRect.new()
		vtl.texture = vtl_tex
		vtl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		vtl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		vtl.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		vtl.offset_right = 210
		vtl.offset_bottom = 290
		vtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(vtl)

	var vtr_tex: Texture2D = load("res://assets/ui/home/home_vines_tr.png") if ResourceLoader.exists("res://assets/ui/home/home_vines_tr.png") else null
	if vtr_tex != null:
		var vtr := TextureRect.new()
		vtr.texture = vtr_tex
		vtr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		vtr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		vtr.anchor_left = 1.0
		vtr.anchor_right = 1.0
		vtr.offset_left = -210
		vtr.offset_right = 0
		vtr.offset_top = 0
		vtr.offset_bottom = 290
		vtr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(vtr)

	# Subtle warm lantern glow left & right edges
	var glow_tex: Texture2D = load("res://assets/ui/win/star_glow.png") if ResourceLoader.exists("res://assets/ui/win/star_glow.png") else null
	if glow_tex != null:
		var amat := CanvasItemMaterial.new()
		amat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		var gl := TextureRect.new()
		gl.texture = glow_tex
		gl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gl.anchor_top = 0.43
		gl.anchor_bottom = 0.43
		gl.offset_left = -140
		gl.offset_right = 150
		gl.offset_top = -150
		gl.offset_bottom = 150
		gl.modulate = Color(1.0, 0.66, 0.18, 0.55)
		gl.material = amat
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(gl)

		var gr := TextureRect.new()
		gr.texture = glow_tex
		gr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gr.anchor_left = 1.0
		gr.anchor_right = 1.0
		gr.anchor_top = 0.43
		gr.anchor_bottom = 0.43
		gr.offset_left = -150
		gr.offset_right = 140
		gr.offset_top = -150
		gr.offset_bottom = 150
		gr.modulate = Color(1.0, 0.66, 0.18, 0.55)
		gr.material = amat
		gr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(gr)

	# Bottom carved stone ledge for booster bar
	var ledge_tex: Texture2D = load("res://assets/game/ledge_bottom.png") if ResourceLoader.exists("res://assets/game/ledge_bottom.png") else null
	if ledge_tex != null:
		var ledge := TextureRect.new()
		ledge.texture = ledge_tex
		ledge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ledge.stretch_mode = TextureRect.STRETCH_SCALE
		ledge.anchor_left = 0.0
		ledge.anchor_right = 1.0
		ledge.anchor_top = 1.0
		ledge.anchor_bottom = 1.0
		ledge.offset_top = -360
		ledge.offset_bottom = 0
		ledge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(ledge)


func _on_screen_changed(screen_name: String) -> void:
	_modal_overlay.visible = false
	_home.visible = (screen_name == "home")
	_level_select.visible = (screen_name == "level_select")
	_levels_grid.visible = (screen_name == "levels_grid")
	_game_container.visible = (screen_name == "game")

	if screen_name == "home":
		_home.refresh()
	elif screen_name == "level_select":
		_level_select.refresh()
	elif screen_name == "levels_grid":
		_levels_grid.refresh()
	elif screen_name == "game":
		_close_gp_popups()
		if USE_NEW_GAMEPLAY and _gameplay_screen != null:
			_board.visible = false
			_hud.visible = false
			_gameplay_screen.visible = true
			_gameplay_screen.set_ad_visible(not bool(SaveManager.data.get("no_ads", false)))
			_load_active_level_into_gp()
		else:
			var max_moves := -1
			if GameManager.current_mode == "challenge":
				var cfg := ChallengeManager.get_challenge(GameManager.active_challenge_id)
				var bonus := int(cfg.get("max_moves_bonus", -1))
				if bonus >= 0:
					max_moves = int(GameManager.active_level_data.get("par_moves", 5)) + bonus
			elif GameManager.current_mode == "campaign":
				# Campaign levels do not enforce a hard move limit; stars are awarded based on moves vs par_moves.
				max_moves = -1
			var lvl_payload: Dictionary = GameManager.active_level_data.duplicate(true)
			lvl_payload["show_tutorial"] = (GameManager.current_mode == "campaign" and GameManager.active_level_id == 1)
			_board.load_level(lvl_payload, max_moves)
			_hud.bind_board(_board)


func _load_active_level_into_gp() -> void:
	if _gameplay_screen == null:
		return
	_gp_continue_used = false
	var lvl_payload: Dictionary = GameManager.active_level_data.duplicate(true)
	var best_map: Dictionary = SaveManager.data.get("best_moves", {})
	var best_m := int(best_map.get(str(GameManager.active_level_id), 0))
	_gameplay_screen.load_level_dict(lvl_payload, best_m)


func _close_gp_popups() -> void:
	if is_instance_valid(_gp_pause_popup):
		_gp_pause_popup.queue_free()
		_gp_pause_popup = null
	if _gp_win_popup != null:
		_gp_win_popup.visible = false
	if _gp_fail_popup != null and _gp_fail_popup.has_method("close_popup"):
		_gp_fail_popup.close_popup()


func _open_gp_pause() -> void:
	if _gameplay_screen == null or _gameplay_screen.won or _gameplay_screen.lost:
		return
	if is_instance_valid(_gp_pause_popup):
		return
	_gameplay_screen.set_paused(true)
	_modal_overlay.visible = false
	_gp_pause_popup = PAUSE_SCENE.instantiate() as GlydoPauseScreen
	_gp_pause_popup.level = GameManager.active_level_id
	_gp_pause_popup.pause_tree = false
	_gp_pause_popup.play_open_animation = true
	_game_container.add_child(_gp_pause_popup)
	_gp_pause_popup.set_toggle_states(
		bool(SaveManager.data.get("sound_enabled", true)),
		bool(SaveManager.data.get("music_enabled", true)),
		bool(SaveManager.data.get("haptics_enabled", true))
	)
	_gp_pause_popup.resume_pressed.connect(func() -> void:
		_gp_pause_popup = null
		if _gameplay_screen != null:
			_gameplay_screen.set_paused(false)
	)
	_gp_pause_popup.restart_pressed.connect(func() -> void:
		_gp_pause_popup = null
		_load_active_level_into_gp()
	)
	_gp_pause_popup.settings_pressed.connect(func() -> void:
		_open_modal("settings")
	)
	_gp_pause_popup.home_pressed.connect(func() -> void:
		_gp_pause_popup = null
		GameManager.go_home()
	)
	_gp_pause_popup.sound_toggled.connect(func(on: bool) -> void:
		SaveManager.data["sound_enabled"] = on
		SaveManager.save_game()
	)
	_gp_pause_popup.music_toggled.connect(func(on: bool) -> void:
		SaveManager.data["music_enabled"] = on
		SaveManager.save_game()
	)
	_gp_pause_popup.vibration_toggled.connect(func(on: bool) -> void:
		SaveManager.data["haptics_enabled"] = on
		SaveManager.save_game()
	)


func _open_gp_info() -> void:
	if _gameplay_screen != null:
		_gameplay_screen.set_paused(true)
	_modal_overlay.visible = true
	_add_heading("HOW TO PLAY")
	var msg := Label.new()
	msg.text = "Slide each colored block to its matching gate on the golden frame.\n\nStone blocks cannot move. Clear all blocks in fewer moves to earn 3 stars!"
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.add_theme_font_size_override("font_size", 24)
	msg.add_theme_color_override("font_color", Color("#F3EAD2"))
	_modal_vbox.add_child(msg)
	var btn := Button.new()
	btn.text = "GOT IT"
	btn.custom_minimum_size = Vector2(220, 64)
	btn.pressed.connect(func() -> void:
		_modal_overlay.visible = false
		if _gameplay_screen != null:
			_gameplay_screen.set_paused(false)
	)
	_modal_vbox.add_child(btn)


func _on_gp_level_completed(stars: int, moves: int, _seconds: int) -> void:
	var coins_earned := 25 + stars * 10
	_gp_win_coins_earned = coins_earned
	_gp_win_double_claimed = false
	if GameManager.current_mode == "campaign":
		var rem_sec := int(ceilf(_gameplay_screen.time_remaining)) if (_gameplay_screen != null and _gameplay_screen.level != null and _gameplay_screen.level.time_limit > 0) else _seconds
		SaveManager.record_level_win(GameManager.active_level_id, stars, moves, rem_sec)
		SaveManager.add_coins(coins_earned)
		if not SaveManager.data.has("best_moves"):
			SaveManager.data["best_moves"] = {}
		var prev_best := int(SaveManager.data["best_moves"].get(str(GameManager.active_level_id), 0))
		if prev_best == 0 or moves < prev_best:
			SaveManager.data["best_moves"][str(GameManager.active_level_id)] = moves
		SaveManager.save_game()
	else:
		SaveManager.add_coins(coins_earned)

	if _gp_win_popup == null:
		_gp_win_popup = WIN_POPUP_SCENE.instantiate()
		_game_container.add_child(_gp_win_popup)
		_gp_win_popup.double_coins_pressed.connect(_on_gp_win_double_pressed)
		_gp_win_popup.next_pressed.connect(func() -> void:
			_gp_win_popup.visible = false
			GameManager.start_campaign_level(GameManager.active_level_id + 1)
		)
		_gp_win_popup.home_pressed.connect(func() -> void:
			_gp_win_popup.visible = false
			GameManager.go_home()
		)
	var title_text := "Level %d" % GameManager.active_level_id
	if GameManager.current_mode == "daily":
		title_text = "Daily Challenge"
	elif GameManager.current_mode == "challenge":
		var cfg := ChallengeManager.get_challenge(GameManager.active_challenge_id)
		title_text = str(cfg.get("title", "Challenge"))
	var can_next := (GameManager.current_mode == "campaign" and GameManager.active_level_id < LevelManager.get_level_count())
	_gp_win_popup.visible = true
	_game_container.move_child(_gp_win_popup, _game_container.get_child_count() - 1)
	_gp_win_popup.setup({
		"title_text": title_text,
		"stars": stars,
		"coins_earned": coins_earned,
		"coins_total": SaveManager.get_coins(),
		"gems_total": SaveManager.get_gems(),
		"can_double": true,
		"can_next": can_next,
	})


func _on_gp_win_double_pressed() -> void:
	if _gp_win_double_claimed or _gp_win_popup == null:
		return
	_gp_win_popup.set_ad_busy(true)
	AdService.show_rewarded_ad("double_coins", func(ok: bool) -> void:
		if ok and not _gp_win_double_claimed:
			_gp_win_double_claimed = true
			SaveManager.add_coins(_gp_win_coins_earned)
			AudioManager.play_reward()
			if _gp_win_popup != null:
				_gp_win_popup.apply_double_bonus(_gp_win_coins_earned * 2, SaveManager.get_coins())
		elif _gp_win_popup != null:
			_gp_win_popup.set_ad_busy(false)
	)


func _on_gp_level_failed(reason: String) -> void:
	if _gp_win_popup != null and _gp_win_popup.visible:
		return
	if _gp_fail_popup == null:
		_gp_fail_popup = TimeUpPopup.new()
		_game_container.add_child(_gp_fail_popup)
		_gp_fail_popup.continue_pressed.connect(func() -> void:
			if _gp_continue_used or _gameplay_screen == null:
				return
			_gp_fail_popup.set_busy(true)
			AdService.show_rewarded_ad("time_continue", func(ok: bool) -> void:
				if _gp_fail_popup == null or _gameplay_screen == null:
					return
				_gp_fail_popup.set_busy(false)
				if ok:
					_gp_continue_used = true
					_gameplay_screen.time_remaining = 45.0
					_gameplay_screen.lost = false
					_gameplay_screen.set_paused(false)
					_gp_fail_popup.close_popup()
				else:
					_gp_fail_popup.show_toast("Ad not available")
			)
		)
		_gp_fail_popup.restart_pressed.connect(func() -> void:
			_gp_fail_popup.close_popup()
			_load_active_level_into_gp()
		)
		_gp_fail_popup.home_pressed.connect(func() -> void:
			_gp_fail_popup.close_popup()
			GameManager.go_home()
		)
	_game_container.move_child(_gp_fail_popup, _game_container.get_child_count() - 1)
	_gp_fail_popup.setup({
		"reason": reason,
		"level": GameManager.active_level_id,
		"goals": [],
		"can_continue": not _gp_continue_used,
		"instant": false,
	})


func toggle_pause() -> void:
	if USE_NEW_GAMEPLAY and _gameplay_screen != null and _gameplay_screen.visible:
		if _gp_win_popup != null and _gp_win_popup.visible:
			return
		if _gp_fail_popup != null and _gp_fail_popup.has_method("is_open") and bool(_gp_fail_popup.is_open()):
			return
		if is_instance_valid(_gp_pause_popup):
			_gp_pause_popup.queue_free()
			_gp_pause_popup = null
			_gameplay_screen.set_paused(false)
		else:
			_open_gp_pause()
		return
	if _hud != null and _hud.has_method("is_win_popup_open") and _hud.is_win_popup_open():
		return  # Android Back does nothing while the Win Popup is open (prevents Pause behind Win)
	if _hud != null and _hud.has_method("is_fail_popup_open") and _hud.is_fail_popup_open():
		return  # Android Back ignored while Fail Popup is open
	if _hud != null and _board != null and not _board.is_finished:
		if _board.is_paused:
			_board.set_paused(false)
			_hud._hide_modal()
		else:
			_hud.show_pause_modal()


func pause_active_game() -> void:
	if USE_NEW_GAMEPLAY and _gameplay_screen != null and _gameplay_screen.visible:
		if _gp_win_popup != null and _gp_win_popup.visible:
			return
		if _gp_fail_popup != null and _gp_fail_popup.has_method("is_open") and bool(_gp_fail_popup.is_open()):
			return
		if not is_instance_valid(_gp_pause_popup):
			_open_gp_pause()
		return
	if _hud != null and _hud.has_method("is_win_popup_open") and _hud.is_win_popup_open():
		return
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
		"levels":
			_populate_levels()
		"settings":
			_open_settings()
			return
		"challenges":
			_populate_challenges()
		"leaderboard":
			_open_leaderboard()
			return
		"rewards":
			_open_daily_rewards()
			return
		"progress":
			_open_progress()
			return
		"shop":
			_open_shop()
			return
		"profile":
			_open_profile()
			return

	_modal_overlay.visible = true


func _add_heading(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 36)
	lbl.add_theme_color_override("font_color", UITheme.GOLD)
	_modal_vbox.add_child(lbl)


func _populate_levels() -> void:
	_add_heading("LEVELS")
	var info := Label.new()
	info.text = "Dedicated Levels UI coming next — quick-launch any unlocked level below."
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 20)
	info.add_theme_color_override("font_color", UITheme.TEXT_MUTED)
	_modal_vbox.add_child(info)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	_modal_vbox.add_child(grid)

	var count := LevelManager.get_level_count()
	for i in range(1, count + 1):
		var unlocked := SaveManager.is_level_unlocked(i)
		var stars := SaveManager.get_level_stars(i)
		var star_txt := ""
		for s in range(3):
			star_txt += "★" if s < stars else "☆"
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 110)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "Level %d\n%s" % [i, star_txt if unlocked else "LOCKED"]
		btn.disabled = not unlocked
		UITheme.style_button(btn, UITheme.TEAL if stars > 0 else UITheme.INDIGO, 18, 22)
		var lvl_id := i
		btn.pressed.connect(func() -> void:
			AudioManager.play_click()
			_modal_overlay.visible = false
			GameManager.start_campaign_level(lvl_id)
		)
		grid.add_child(btn)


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
