extends Control
## Daily Rewards 7-day streak screen (REF_A) + Double Reward popup flow (REF_B).
## Strict rule: Individual day cards (1-6) and Day 7 banner are DISPLAY ONLY
## (mouse_filter = IGNORE). ONLY the single big golden CLAIM button opens the
## Double Reward popup. Existing Achievements data in SaveManager is untouched.

signal closed

const RW_UI := "res://assets/rewards/"
const LB_UI := "res://assets/ui/leaderboard/"
const HOME_UI := "res://assets/ui/"
const FONT_PATH := "res://assets/fonts/Poppins-ExtraBold.ttf"
const DOUBLE_SCENE := preload("res://scenes/double_reward_popup.tscn")
const REF_W := 756.0

# Data-driven 7-day reward table (single source of truth)
const REWARDS: Array[Dictionary] = [
	{"day": 1, "coins": 100, "gems": 0,  "booster": "",       "booster_qty": 0, "theme": "",             "icon": "icon_coins.png",      "label": "100 Coins"},
	{"day": 2, "coins": 0,   "gems": 0,  "booster": "freeze", "booster_qty": 1, "theme": "",             "icon": "icon_freeze.png",     "label": "1 Freeze"},
	{"day": 3, "coins": 250, "gems": 5,  "booster": "",       "booster_qty": 0, "theme": "",             "icon": "icon_coins_gems.png", "label": "250 Coins\n+ 5 Gems"},
	{"day": 4, "coins": 0,   "gems": 0,  "booster": "hammer", "booster_qty": 1, "theme": "",             "icon": "icon_hammer.png",     "label": "1 Hammer"},
	{"day": 5, "coins": 150, "gems": 0,  "booster": "time_up","booster_qty": 1, "theme": "",             "icon": "icon_swap.png",       "label": "1 Swap +\n150 Coins"},
	{"day": 6, "coins": 0,   "gems": 10, "booster": "time_up","booster_qty": 1, "theme": "",             "icon": "icon_hint.png",       "label": "1 Hint +\n10 Gems"},
	{"day": 7, "coins": 500, "gems": 0,  "booster": "",       "booster_qty": 0, "theme": "obsidian_gold","icon": "icon_chest.png",      "label": "500 Coins + Special Theme"},
]

# Test hook (ignored in release builds)
var debug_today_override: String = ""
var _debug_simulate_ad_fail: bool = false

var _font: Font
var _tex_cache: Dictionary = {}
var _built := false
var _claim_in_progress := false

# Nodes
var _header_bar: Control
var _hdr_name_lbl: Label
var _hdr_lvl_lbl: Label
var _hdr_coin_lbl: Label
var _hdr_gem_lbl: Label
var _panel: Control
var _streak_count_lbl: Label
var _streak_holder: Control
var _grid: Control
var _day7_banner: Control
var _day7_check: Label
var _claim_holder: Control
var _claim_img: TextureRect
var _claim_lbl: Label
var _claim_hit: Button
var _countdown_lbl: Label
var _double_popup: Control = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font
	get_viewport().size_changed.connect(_layout)
	_build_ui()
	_built = true
	_layout()


func _process(_delta: float) -> void:
	if not visible or _countdown_lbl == null or not _countdown_lbl.visible:
		return
	_update_countdown_text()


# ------------------------------------------------------------------ public API
func open_screen(instant: bool = false) -> void:
	visible = true
	_claim_in_progress = false
	if _double_popup != null:
		_double_popup.visible = false
	_layout()
	_refresh_header()
	_refresh_state()
	if not instant:
		var target_s := get_viewport_rect().size.x / REF_W
		_panel.scale = Vector2(target_s * 0.92, target_s * 0.92)
		_panel.modulate.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_panel, "scale", Vector2(target_s, target_s), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_panel, "modulate:a", 1.0, 0.20)


func close_screen() -> void:
	if _double_popup != null:
		_double_popup.visible = false
	visible = false
	closed.emit()


func close_double_if_open() -> bool:
	if _double_popup != null and _double_popup.visible:
		_double_popup.close_popup()
		return true
	return false


func is_today_claimed() -> bool:
	var sm := get_node_or_null("/root/SaveManager")
	if sm == null:
		return false
	return str(sm.data.get("daily_last_claim_date", "")) == _today_str()


func get_streak_state() -> Dictionary:
	var sm := get_node_or_null("/root/SaveManager")
	var today := _today_str()
	if sm == null:
		return {"day": 1, "claimed_today": false, "claimed_days": []}
	var last := str(sm.data.get("daily_last_claim_date", ""))
	var prev_day := clampi(int(sm.data.get("daily_streak_day", 0)), 0, 7)
	var prev_claimed: Array = sm.data.get("daily_claimed_days", [])

	if last == today:
		var cd := prev_claimed.duplicate()
		if prev_day > 0 and not cd.has(prev_day):
			cd.append(prev_day)
		return {"day": maxi(1, prev_day), "claimed_today": true, "claimed_days": cd}
	elif last == _yesterday_str(today) and prev_day >= 1 and prev_day < 7:
		return {"day": prev_day + 1, "claimed_today": false, "claimed_days": prev_claimed.duplicate()}
	else:
		# Missed a day OR finished Day 7 -> reset cycle cleanly to Day 1
		return {"day": 1, "claimed_today": false, "claimed_days": []}


func get_double_text(day: int, mult: int = 2) -> String:
	var r := REWARDS[clampi(day - 1, 0, 6)]
	var parts: Array[String] = []
	var c := int(r["coins"]) * mult
	var g := int(r["gems"]) * mult
	var bq := int(r["booster_qty"]) * mult
	var bname := str(r["booster"])
	if c > 0:
		parts.append("%d Coins" % c)
	if g > 0:
		parts.append("%d Gems" % g)
	if bq > 0 and not bname.is_empty():
		var nice := "Freeze" if bname == "freeze" else ("Hammer" if bname == "hammer" else ("Swap" if day == 5 else "Hint"))
		parts.append("%d %s" % [bq, nice])
	if not str(r["theme"]).is_empty():
		parts.append("Special Theme")
	return " + ".join(parts) + "!"


func claim_daily(multiplier: int) -> bool:
	if _claim_in_progress or is_today_claimed():
		return false
	var sm := get_node_or_null("/root/SaveManager")
	if sm == null:
		return false
	_claim_in_progress = true
	var st := get_streak_state()
	var day := int(st["day"])
	var r := REWARDS[clampi(day - 1, 0, 6)]
	var mult := clampi(multiplier, 1, 2)

	# Grant rewards atomically with date/streak save
	var coins_add := int(r["coins"]) * mult
	var gems_add := int(r["gems"]) * mult
	var bq := int(r["booster_qty"]) * mult
	if coins_add > 0:
		sm.data["coins"] = int(sm.data.get("coins", 0)) + coins_add
	if gems_add > 0:
		sm.data["gems"] = int(sm.data.get("gems", 0)) + gems_add
	if bq > 0 and not str(r["booster"]).is_empty():
		var boosters: Dictionary = sm.data.get("boosters", {})
		var bk := str(r["booster"])
		boosters[bk] = int(boosters.get(bk, 0)) + bq
		sm.data["boosters"] = boosters
	if not str(r["theme"]).is_empty() and sm.has_method("unlock_theme"):
		sm.unlock_theme(str(r["theme"]))

	var claimed_days: Array = st["claimed_days"]
	if not claimed_days.has(day):
		claimed_days.append(day)
	sm.data["daily_streak_day"] = day
	sm.data["daily_last_claim_date"] = _today_str()
	sm.data["daily_claimed_days"] = claimed_days
	sm.data["last_daily_reward_date"] = _today_str()
	sm.save_game()

	if _double_popup != null:
		_double_popup.visible = false
	AudioManager.play_reward()
	_refresh_header()
	_refresh_state()
	_claim_in_progress = false
	return true


# ------------------------------------------------------------------ private actions
func _on_claim_pressed() -> void:
	if is_today_claimed() or _claim_in_progress:
		return
	AudioManager.play_click()
	_ensure_double_popup()
	var st := get_streak_state()
	var day := int(st["day"])
	var r := REWARDS[clampi(day - 1, 0, 6)]
	_double_popup.open(get_double_text(day, 2), str(r["icon"]))


func _ensure_double_popup() -> void:
	if _double_popup != null:
		return
	_double_popup = DOUBLE_SCENE.instantiate()
	add_child(_double_popup)
	_double_popup.claim_1x_pressed.connect(func() -> void:
		_double_popup.set_busy(true)
		claim_daily(1)
	)
	_double_popup.claim_2x_pressed.connect(func() -> void:
		_double_popup.set_busy(true)
		if _debug_simulate_ad_fail:
			_double_popup.set_busy(false)
			_double_popup.show_toast("Ad not available, try again")
			return
		AdService.show_rewarded_ad("daily_reward_2x", func(ok: bool) -> void:
			if ok:
				claim_daily(2)
			elif _double_popup != null:
				_double_popup.set_busy(false)
				_double_popup.show_toast("Ad not available, try again")
		)
	)


func _today_str() -> String:
	if OS.is_debug_build() and not debug_today_override.is_empty():
		return debug_today_override
	var dt := Time.get_date_dict_from_system(false)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


func _yesterday_str(today_iso: String) -> String:
	var parts := today_iso.split("-")
	if parts.size() != 3:
		return ""
	var unix := Time.get_unix_time_from_datetime_dict({"year": int(parts[0]), "month": int(parts[1]), "day": int(parts[2]), "hour": 12, "minute": 0, "second": 0})
	var y_dt := Time.get_date_dict_from_unix_time(unix - 86400)
	return "%04d-%02d-%02d" % [int(y_dt["year"]), int(y_dt["month"]), int(y_dt["day"])]


func _top_inset() -> float:
	var win := Vector2(DisplayServer.window_get_size())
	if win.y <= 0.0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	return clampf(float(safe.position.y) * get_viewport_rect().size.y / win.y, 0.0, 110.0)


# ------------------------------------------------------------------ UI build
func _build_ui() -> void:
	for ch in get_children():
		ch.queue_free()

	# Opaque dimmed stone backdrop (zero home-card bleed)
	var base := ColorRect.new()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.color = Color8(16, 16, 32)
	add_child(base)

	var wall_t := _tex("res://assets/game/bg_stone_wall.png")
	if wall_t != null:
		var wall := TextureRect.new()
		wall.set_anchors_preset(Control.PRESET_FULL_RECT)
		wall.texture = wall_t
		wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wall.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		wall.modulate = Color(0.62, 0.58, 0.72, 1.0)
		wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(wall)

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.03, 0.03, 0.09, 0.54)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	# Solid bright top header bar (above dim)
	_build_header_bar()

	# Main ornate panel (x 65..690 -> 625w, y 315..1155 -> 840h)
	_panel = Control.new()
	_panel.size = Vector2(626, 842)
	_panel.pivot_offset = _panel.size * 0.5
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var pbg := NinePatchRect.new()
	pbg.texture = _tex(LB_UI + "panel_frame.png")
	pbg.patch_margin_left = 48
	pbg.patch_margin_right = 48
	pbg.patch_margin_top = 48
	pbg.patch_margin_bottom = 48
	pbg.size = _panel.size
	pbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(pbg)

	# Glowing gift box + gold ribbon "DAILY REWARDS"
	_make_img(RW_UI + "gift_box.png", Vector2(313 - 44, -92), Vector2(88, 88), _panel)
	var rib := _make_img(RW_UI + "ribbon_gold_title.png", Vector2(313 - 224, -44), Vector2(448, 82), _panel)
	var rlbl := _make_label("DAILY REWARDS", 31, Color("fff6dc"), Color(0.30, 0.14, 0.02, 0.96), 5, rib)
	rlbl.position = Vector2(40, 8)
	rlbl.size = Vector2(368, 62)

	# Close red X button
	var xh := Control.new()
	xh.position = Vector2(626 - 42, -22)
	xh.size = Vector2(64, 64)
	xh.pivot_offset = Vector2(32, 32)
	_panel.add_child(xh)
	_make_img(LB_UI + "btn_close.png", Vector2.ZERO, Vector2(64, 64), xh)
	_make_hit_btn(xh, Vector2(64, 64), func() -> void:
		AudioManager.play_click()
		close_screen()
	).name = "CloseButton"

	# 7-DAY STREAK card
	var sc := Panel.new()
	sc.position = Vector2(48, 56)
	sc.size = Vector2(530, 130)
	var scsb := StyleBoxFlat.new()
	scsb.bg_color = Color("#26274F")
	scsb.border_color = Color("#5B5FB0")
	scsb.set_border_width_all(2)
	scsb.set_corner_radius_all(16)
	sc.add_theme_stylebox_override("panel", scsb)
	sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(sc)

	var st_lbl := _make_label("7-DAY STREAK", 22, Color("fff2d0"), Color(0.10, 0.06, 0.18, 0.9), 3, sc)
	st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	st_lbl.position = Vector2(18, 8)
	st_lbl.size = Vector2(260, 30)

	_streak_count_lbl = _make_label("Day 1 of 7", 20, Color("#8E94E8"), Color(0, 0, 0, 0), 0, sc)
	_streak_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_streak_count_lbl.position = Vector2(312, 8)
	_streak_count_lbl.size = Vector2(200, 30)

	_streak_holder = Control.new()
	_streak_holder.position = Vector2(0, 38)
	_streak_holder.size = Vector2(530, 90)
	_streak_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.add_child(_streak_holder)

	# 6 non-interactive Day cards container (3x2)
	_grid = Control.new()
	_grid.position = Vector2(48, 208)
	_grid.size = Vector2(530, 376)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_grid)

	# Day 7 grand banner (non-interactive!)
	_day7_banner = Control.new()
	_day7_banner.position = Vector2(48, 602)
	_day7_banner.size = Vector2(530, 114)
	_day7_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_day7_banner)
	var b7_bg := _make_img(RW_UI + "banner_day7.png", Vector2.ZERO, _day7_banner.size, _day7_banner)
	b7_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_make_img(RW_UI + "icon_chest.png", Vector2(24, 10), Vector2(114, 94), _day7_banner)
	var d7t := _make_label("DAY 7 GRAND REWARD", 24, Color("482204"), Color(1, 0.96, 0.72, 0.65), 2, _day7_banner)
	d7t.position = Vector2(138, 20)
	d7t.size = Vector2(376, 36)
	var d7s := _make_label("500 Coins + Special Theme", 22, Color("5a2c06"), Color(1, 0.96, 0.72, 0.55), 1, _day7_banner)
	d7s.position = Vector2(138, 56)
	d7s.size = Vector2(376, 36)
	_day7_check = _make_label("✓ CLAIMED", 22, Color("6BE08A"), Color(0.06, 0.16, 0.08, 0.96), 4, _day7_banner)
	_day7_check.position = Vector2(370, 8)
	_day7_check.size = Vector2(148, 28)
	_day7_check.visible = false

	# Single big glossy CLAIM button overlapping bottom edge of panel
	_claim_holder = Control.new()
	_claim_holder.position = Vector2(313 - 134, 742)
	_claim_holder.size = Vector2(268, 82)
	_claim_holder.pivot_offset = Vector2(134, 41)
	_panel.add_child(_claim_holder)
	_claim_img = _make_img(RW_UI + "btn_claim.png", Vector2.ZERO, _claim_holder.size, _claim_holder)
	_claim_img.stretch_mode = TextureRect.STRETCH_SCALE
	_claim_lbl = _make_label("CLAIM", 38, Color("fff8e0"), Color(0.32, 0.14, 0.02, 0.98), 6, _claim_holder)
	_claim_lbl.position = Vector2(8, 4)
	_claim_lbl.size = Vector2(252, 70)
	_claim_hit = _make_hit_btn(_claim_holder, _claim_holder.size, _on_claim_pressed)
	_claim_hit.name = "ClaimButton"

	_countdown_lbl = _make_label("Next reward in 00:00:00", 18, Color("e0e4ff"), Color(0.06, 0.06, 0.14, 0.94), 4, _panel)
	_countdown_lbl.position = Vector2(113, 846)
	_countdown_lbl.size = Vector2(400, 30)
	_countdown_lbl.visible = false


func _build_header_bar() -> void:
	_header_bar = Control.new()
	_header_bar.size = Vector2(REF_W, 100)
	_header_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_header_bar)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#1F1E42")
	_header_bar.add_child(bg)

	var line := ColorRect.new()
	line.color = Color(0.86, 0.68, 0.28, 0.65)
	line.anchor_left = 0.0
	line.anchor_right = 1.0
	line.anchor_top = 1.0
	line.anchor_bottom = 1.0
	line.offset_top = -3
	_header_bar.add_child(line)

	var chip := Panel.new()
	chip.position = Vector2(20, 14)
	chip.size = Vector2(248, 72)
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color("#2B2A58")
	csb.border_color = Color("#5A588E")
	csb.set_border_width_all(2)
	csb.set_corner_radius_all(36)
	chip.add_theme_stylebox_override("panel", csb)
	_header_bar.add_child(chip)
	_make_img(HOME_UI + "avatar.png", Vector2(6, 4), Vector2(64, 64), chip)
	_hdr_name_lbl = _make_label("Player", 20, Color.WHITE, Color(0.08, 0.04, 0.14, 0.9), 3, chip)
	_hdr_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hdr_name_lbl.position = Vector2(78, 8)
	_hdr_name_lbl.size = Vector2(154, 28)
	_hdr_lvl_lbl = _make_label("Level 1", 15, Color("#d4d8ff"), Color(0, 0, 0, 0), 0, chip)
	_hdr_lvl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hdr_lvl_lbl.position = Vector2(78, 32)
	_hdr_lvl_lbl.size = Vector2(150, 20)
	var xp_bg := ColorRect.new()
	xp_bg.color = Color("#181938")
	xp_bg.position = Vector2(78, 54)
	xp_bg.size = Vector2(142, 8)
	chip.add_child(xp_bg)
	var xp_fill := ColorRect.new()
	xp_fill.color = Color("#F5C136")
	xp_fill.position = Vector2(78, 54)
	xp_fill.size = Vector2(76, 8)
	chip.add_child(xp_fill)

	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("#171936")
	psb.border_color = Color("#D8A642")
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(28)

	var cp := Panel.new()
	cp.position = Vector2(298, 22)
	cp.size = Vector2(174, 56)
	cp.add_theme_stylebox_override("panel", psb)
	_header_bar.add_child(cp)
	_make_img(HOME_UI + "icon_coin.png", Vector2(-6, -4), Vector2(64, 64), cp)
	_hdr_coin_lbl = _make_label("0", 22, Color.WHITE, Color(0.1, 0.04, 0.02, 0.9), 3, cp)
	_hdr_coin_lbl.position = Vector2(54, 6)
	_hdr_coin_lbl.size = Vector2(74, 44)
	_make_img(LB_UI + "btn_plus_green.png", Vector2(130, 8), Vector2(40, 40), cp)

	var gp := Panel.new()
	gp.position = Vector2(488, 22)
	gp.size = Vector2(174, 56)
	gp.add_theme_stylebox_override("panel", psb)
	_header_bar.add_child(gp)
	_make_img(HOME_UI + "icon_gem.png", Vector2(-4, -2), Vector2(60, 60), gp)
	_hdr_gem_lbl = _make_label("0", 22, Color.WHITE, Color(0.1, 0.04, 0.02, 0.9), 3, gp)
	_hdr_gem_lbl.position = Vector2(54, 6)
	_hdr_gem_lbl.size = Vector2(74, 44)
	_make_img(LB_UI + "btn_plus_green.png", Vector2(130, 8), Vector2(40, 40), gp)

	var gb := Panel.new()
	gb.position = Vector2(680, 21)
	gb.size = Vector2(58, 58)
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color("#34508A")
	gsb.border_color = Color("#7DA2E8")
	gsb.set_border_width_all(3)
	gsb.set_corner_radius_all(29)
	gb.add_theme_stylebox_override("panel", gsb)
	_header_bar.add_child(gb)
	_make_img(HOME_UI + "icon_settings.png", Vector2(10, 10), Vector2(38, 38), gb)


func _refresh_header() -> void:
	var sm := get_node_or_null("/root/SaveManager")
	if sm == null:
		return
	_hdr_name_lbl.text = str(sm.data.get("player_name", "Player"))
	_hdr_lvl_lbl.text = "Level %d" % int(sm.data.get("player_level", 1))
	_hdr_coin_lbl.text = LeaderboardData.format_points(int(sm.get_coins()))
	_hdr_gem_lbl.text = LeaderboardData.format_points(int(sm.get_gems()))


func _refresh_state() -> void:
	var st := get_streak_state()
	var today_day := int(st["day"])
	var claimed_today := bool(st["claimed_today"])
	var claimed_days: Array = st["claimed_days"]

	_streak_count_lbl.text = "Day %d of 7" % today_day
	_rebuild_streak_flames(today_day, claimed_today, claimed_days)
	_rebuild_day_cards(today_day, claimed_today, claimed_days)

	# Day 7 banner state
	var d7_claimed := claimed_days.has(7)
	_day7_banner.modulate = Color(0.75, 0.75, 0.80, 1.0) if d7_claimed else Color.WHITE
	_day7_check.visible = d7_claimed

	# Big CLAIM button state
	_claim_hit.disabled = claimed_today
	_claim_img.texture = _tex(RW_UI + ("btn_claim_disabled.png" if claimed_today else "btn_claim.png"))
	_claim_lbl.text = "CLAIMED" if claimed_today else "CLAIM"
	_countdown_lbl.visible = claimed_today
	if claimed_today:
		_update_countdown_text()


func _rebuild_streak_flames(today_day: int, claimed_today: bool, claimed_days: Array) -> void:
	for ch in _streak_holder.get_children():
		ch.queue_free()

	var step_x := 74.0
	var start_x := 43.0
	for i in range(6):
		var done_seg := (i + 1) < today_day or ((i + 1) == today_day and claimed_today)
		var seg := ColorRect.new()
		seg.color = Color("#FFA022") if done_seg else Color("#343A6C")
		seg.position = Vector2(start_x + i * step_x, 30)
		seg.size = Vector2(step_x, 6)
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_streak_holder.add_child(seg)

	for d in range(1, 8):
		var cx := start_x + (d - 1) * step_x
		var is_today := (d == today_day)
		var is_done := claimed_days.has(d) or d < today_day
		var fn := "flame_today.png" if (is_today and not claimed_today) else ("flame_on.png" if is_done else "flame_off.png")
		var sz := 54.0 if (is_today and not claimed_today) else 44.0
		_make_img(RW_UI + fn, Vector2(cx - sz * 0.5, 32 - sz * 0.5), Vector2(sz, sz), _streak_holder)
		var dl := _make_label("Day %d" % d, 14, Color.WHITE if is_today else Color("#8E94E8"), Color(0, 0, 0, 0), 0, _streak_holder)
		dl.position = Vector2(cx - 32, 62)
		dl.size = Vector2(64, 22)


func _rebuild_day_cards(today_day: int, claimed_today: bool, claimed_days: Array) -> void:
	for ch in _grid.get_children():
		ch.queue_free()

	var cw := 164.0
	var ch_h := 178.0
	var gx := 19.0
	var gy := 20.0
	for i in range(6):
		var r := REWARDS[i]
		var d := int(r["day"])
		var col := i % 3
		var row := int(i / 3)
		var is_claimed := claimed_days.has(d) or d < today_day
		var is_today := (d == today_day and not claimed_today)

		var card := Panel.new()
		card.position = Vector2(col * (cw + gx), row * (ch_h + gy))
		card.size = Vector2(cw, ch_h)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE  # DISPLAY ONLY!
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color("#464992") if is_today else Color("#32346C")
		csb.border_color = Color("#FFD65E") if is_today else Color("#5B5FB0")
		csb.set_border_width_all(4 if is_today else 2)
		csb.set_corner_radius_all(14)
		card.add_theme_stylebox_override("panel", csb)
		_grid.add_child(card)

		var dl := _make_label("DAY %d" % d, 19, Color("fff4d4"), Color(0.10, 0.06, 0.18, 0.9), 3, card)
		dl.position = Vector2(0, 7)
		dl.size = Vector2(cw, 24)

		_make_img(RW_UI + str(r["icon"]), Vector2((cw - 78) * 0.5, 31), Vector2(78, 66), card)

		var rl := _make_label(str(r["label"]), 15, Color("fff4d4"), Color(0.10, 0.06, 0.18, 0.85), 2, card)
		rl.position = Vector2(6, 98)
		rl.size = Vector2(cw - 12, 42)

		if is_claimed:
			var strip := ColorRect.new()
			strip.color = Color(0.08, 0.12, 0.24, 0.88)
			strip.position = Vector2(2, ch_h - 30)
			strip.size = Vector2(cw - 4, 28)
			strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(strip)
			var cl := _make_label("✓ CLAIMED", 16, Color("6BE08A"), Color(0, 0, 0, 0), 0, strip)
			cl.position = Vector2.ZERO
			cl.size = strip.size
		elif is_today:
			var tab := Panel.new()
			tab.position = Vector2(cw * 0.5 - 48, ch_h - 14)
			tab.size = Vector2(96, 26)
			var tsb := StyleBoxFlat.new()
			tsb.bg_color = Color("#F8C236")
			tsb.border_color = Color("#FFF0A8")
			tsb.set_border_width_all(2)
			tsb.set_corner_radius_all(8)
			tab.add_theme_stylebox_override("panel", tsb)
			tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.add_child(tab)
			var tl := _make_label("TODAY!", 15, Color("3c1c04"), Color(0, 0, 0, 0), 0, tab)
			tl.position = Vector2.ZERO
			tl.size = tab.size


func _update_countdown_text() -> void:
	var dt := Time.get_datetime_dict_from_system(false)
	var sec_today := int(dt["hour"]) * 3600 + int(dt["minute"]) * 60 + int(dt["second"])
	var left := maxi(0, 86400 - sec_today)
	var h := int(left / 3600)
	var m := int((left % 3600) / 60)
	var s := int(left % 60)
	_countdown_lbl.text = "Next reward in %02d:%02d:%02d" % [h, m, s]


func _layout() -> void:
	if not is_inside_tree() or _panel == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = Vector2(1080, 1920)
	var s := vp.x / REF_W
	var top_in := _top_inset()

	_header_bar.scale = Vector2(s, s)
	_header_bar.position = Vector2.ZERO
	_header_bar.size = Vector2(REF_W, 100.0 + (top_in / s))

	var avail_top := (100.0 + (top_in / s)) + 78.0
	var avail_bot := (vp.y / s) - 56.0
	_panel.scale = Vector2(s, s)
	var cy_s := (avail_top + avail_bot) * 0.5
	_panel.position = Vector2((vp.x - _panel.size.x) * 0.5, cy_s * s - _panel.size.y * 0.5)


func _tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[path] = t
	return t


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


func _make_label(txt: String, fsize: int, col: Color, out_col: Color, out_sz: int, parent: Control) -> Label:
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
	parent.add_child(l)
	return l


func _make_hit_btn(parent: Control, sz: Vector2, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.position = Vector2.ZERO
	b.size = sz
	parent.add_child(b)
	b.button_down.connect(func() -> void:
		if not b.disabled:
			create_tween().tween_property(parent, "scale", Vector2(0.94, 0.94), 0.06)
	)
	b.button_up.connect(func() -> void:
		create_tween().tween_property(parent, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	b.pressed.connect(cb)
	return b
