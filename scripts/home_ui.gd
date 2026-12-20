extends Control
## GLYDO HOME SCREEN - Responsive reference-matched layout (2:3 through 9:20+ portrait).
## Distributes usable vertical space between Top Header and Bottom Nav proportionally
## so tall phones have no empty void above the logo, while keeping all elements unstretched.

const UI := "res://assets/ui/"
const HOME_UI := "res://assets/ui/home/"
const FONT_PATH := "res://assets/fonts/Baloo2-Bold.ttf"
const BASE_WIDTH := 1024.0
const BASE_HEIGHT := 1536.0
const HOME_MOCK_DATA := false

signal open_modal(modal_name: String)
signal play_pressed
signal levels_pressed
signal daily_pressed
signal challenges_pressed
signal plus_coins_pressed
signal plus_gems_pressed
signal settings_pressed
signal tab_pressed(tab_name: String)

var player_name := "Player"
var player_level := 1
var xp_ratio := 0.35
var coins := 150
var gems := 10
var current_level := 1
var daily_pending := true

var _bg_root: Control
var _c: Control
var _font: Font
var _hero: TextureRect
var _play_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = _make_font()
	_connect_game_hooks()

	_bg_root = Control.new()
	_bg_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_root)

	_c = Control.new()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_c)

	get_viewport().size_changed.connect(_on_viewport_resized)
	refresh()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.30)


func _on_viewport_resized() -> void:
	if not is_inside_tree():
		return
	update_home_layout()


func get_home_layout_metrics() -> Dictionary:
	var viewport_size := get_viewport_rect().size
	var scale_x := viewport_size.x / BASE_WIDTH
	var scale_y := viewport_size.y / BASE_HEIGHT
	var uniform_scale := minf(scale_x, scale_y)
	return {
		"screen_width": viewport_size.x,
		"screen_height": viewport_size.y,
		"scale": uniform_scale,
		"safe_margin_x": viewport_size.x * 0.035,
		"safe_margin_top": viewport_size.y * 0.015,
		"header_height": viewport_size.y * 0.085,
		"navigation_height": viewport_size.y * 0.095,
	}


func get_available_content_height(screen_height: float, top_reserved: float, bottom_reserved: float) -> float:
	return maxf(0.0, screen_height - top_reserved - bottom_reserved)


func _connect_game_hooks() -> void:
	play_pressed.connect(func() -> void:
		AudioManager.play_click()
		var cur := clampi(int(SaveManager.data.get("current_level", 1)), 1, max(1, LevelManager.get_level_count()))
		GameManager.start_campaign_level(cur)
	)
	levels_pressed.connect(func() -> void:
		AudioManager.play_click()
		GameManager.go_level_select()
	)
	daily_pressed.connect(func() -> void:
		AudioManager.play_click()
		GameManager.start_daily_challenge()
	)
	challenges_pressed.connect(func() -> void:
		AudioManager.play_click()
		open_modal.emit("challenges")
	)
	plus_coins_pressed.connect(func() -> void:
		AudioManager.play_click()
		open_modal.emit("shop")
	)
	plus_gems_pressed.connect(func() -> void:
		AudioManager.play_click()
		open_modal.emit("shop")
	)
	settings_pressed.connect(func() -> void:
		AudioManager.play_click()
		open_modal.emit("settings")
	)
	tab_pressed.connect(func(tab_name: String) -> void:
		AudioManager.play_click()
		if tab_name == "Home":
			refresh()
		else:
			open_modal.emit(tab_name.to_lower())
	)


func refresh() -> void:
	if OS.is_debug_build() and HOME_MOCK_DATA:
		set_values("Shailendra", 12, 0.67, 3450, 120, 201, true)
		return
	var completed_count := (SaveManager.data.get("completed_levels", {}) as Dictionary).size()
	var p_name := str(SaveManager.data.get("player_name", "Player"))
	var p_lvl := int(SaveManager.data.get("player_level", 1))
	var p_xp := clampf(float(completed_count % 3) * 0.33 + 0.15, 0.1, 1.0)
	var p_coins := SaveManager.get_coins()
	var p_gems := SaveManager.get_gems()
	var next_lvl := clampi(int(SaveManager.data.get("current_level", 1)), 1, max(1, LevelManager.get_level_count()))
	var p_daily := not DailyChallenge.is_today_completed()
	set_values(p_name, p_lvl, p_xp, p_coins, p_gems, next_lvl, p_daily)


func set_values(p_name: String, p_level: int, p_xp: float, p_coins: int, p_gems: int, p_next_level: int, p_daily: bool) -> void:
	player_name = p_name
	player_level = p_level
	xp_ratio = p_xp
	coins = p_coins
	gems = p_gems
	current_level = p_next_level
	daily_pending = p_daily
	update_home_layout()


# ------------------------------------------------------------------ helpers
func _make_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		return load(FONT_PATH)
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.9
	return fv


func _tex(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null


func _img_path(full_path: String, pos: Vector2, parent: Control, size_override := Vector2.ZERO) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _tex(full_path)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.position = pos
	if size_override != Vector2.ZERO:
		t.size = size_override
	elif t.texture:
		t.size = t.texture.get_size()
	else:
		push_warning("Missing asset: " + full_path)
	parent.add_child(t)
	return t


func _img(n: String, pos: Vector2, parent: Control, size_override := Vector2.ZERO) -> TextureRect:
	return _img_path(UI + n, pos, parent, size_override)


func _txt(parent: Control, text: String, c: Vector2, fsize: int, col := Color.WHITE, outline := 0, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.18, 0.9))
		l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := 460.0
	var h := float(fsize) * 1.45 * float(text.count("\n") + 1)
	l.size = Vector2(w, h)
	var x := c.x - w * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else c.x
	l.position = Vector2(x, c.y - h * 0.5)
	parent.add_child(l)
	return l


func _holder(parent: Control, rect: Rect2) -> Control:
	var h := Control.new()
	h.position = rect.position
	h.size = rect.size
	h.pivot_offset = rect.size * 0.5
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	return h


func _hit(parent: Control, rect: Rect2, target: Control, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.position = rect.position
	b.size = rect.size
	parent.add_child(b)
	if target:
		b.button_down.connect(func() -> void: _scale_to(target, 0.95, 0.06))
		b.button_up.connect(func() -> void: _scale_to(target, 1.0, 0.12))
	b.pressed.connect(cb)
	return b


func _scale_to(target: Control, v: float, d: float) -> void:
	var tw := target.create_tween()
	tw.tween_property(target, "scale", Vector2(v, v), d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_card(sig: String) -> void:
	match sig:
		"levels":
			levels_pressed.emit()
		"daily":
			daily_pressed.emit()
		_:
			challenges_pressed.emit()


func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out


func _top_inset() -> float:
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	var vp_h := get_viewport_rect().size.y
	return clampf(float(safe.position.y) * vp_h / float(win.y) / maxf(_c.scale.y, 0.01), 0.0, 140.0)


func _bottom_inset() -> float:
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	var vp_h := get_viewport_rect().size.y
	return clampf(float(win.y - safe.end.y) * vp_h / float(win.y) / maxf(_c.scale.y, 0.01), 0.0, 96.0)


# ------------------------------------------------------------------ layout
func update_home_layout() -> void:
	if _c == null or _bg_root == null:
		return
	for ch in _bg_root.get_children():
		ch.queue_free()
	for ch in _c.get_children():
		ch.queue_free()

	var metrics := get_home_layout_metrics()
	var vp := Vector2(float(metrics["screen_width"]), float(metrics["screen_height"]))
	if vp.x <= 0.0 or vp.y <= 0.0:
		return

	var k := float(metrics["scale"])
	_c.scale = Vector2(k, k)
	var design_h := vp.y / k
	_c.size = Vector2(BASE_WIDTH, design_h)
	_c.position = Vector2((vp.x - BASE_WIDTH * k) * 0.5, 0.0)

	var top_in := _top_inset()
	var bot_in := _bottom_inset()
	var header_bottom := top_in + 112.0
	var nav_h := 180.0
	var nav_y := design_h - bot_in - nav_h
	var usable_h := get_available_content_height(design_h, header_bottom, nav_h + bot_in)

	# Keep bottom stack (Board -> PLAY -> Mode Cards -> Bottom Nav) compact like IMAGE A.
	var tall_t := clampf((design_h - BASE_HEIGHT) / 740.0, 0.0, 1.0)
	var lsz := Vector2(615.0, 330.0) * (1.0 + 0.14 * tall_t)
	var hsz := Vector2(544.0, 380.0) * (1.0 + 0.20 * tall_t)
	var play_h := 192.0
	var cards_h := 210.0

	var g_bp := lerpf(28.0, 42.0, tall_t)
	var g_pc := lerpf(26.0, 38.0, tall_t)
	var g_cn := lerpf(28.0, 40.0, tall_t)

	var cards_y := nav_y - g_cn - cards_h
	var play_y := cards_y - g_pc - play_h
	var hy := play_y - g_bp - hsz.y
	var rem_top := maxf(24.0, hy - header_bottom - lsz.y)
	var g_top := rem_top * 0.42
	var ly := header_bottom + g_top

	_build_layered_background(hy, hsz, top_in)
	_build_top(top_in)
	_build_middle(ly, lsz, hy, hsz)
	_build_bottom(play_y, cards_y, nav_y)


func _build_layered_background(hy: float, hsz: Vector2, top_in: float) -> void:
	# L0: Deep navy starry night sky (full screen, zero seams)
	var sky := _img_path(HOME_UI + "home_sky_stars.png", Vector2.ZERO, _bg_root, _bg_root.size)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.stretch_mode = TextureRect.STRETCH_SCALE

	# L1: Continuous feathered fantasy ruins (arch, lantern, left/right pillars, cobble floor, crystals)
	# Anchored to the board center so the glowing arch + floor align seamlessly behind the board.
	var ruins_y := (hy + hsz.y * 0.5) - 690.0
	_img_path(HOME_UI + "home_ruins_continuous.png", Vector2(0.0, ruins_y), _c, Vector2(BASE_WIDTH, BASE_HEIGHT))

	# L2: Small corner vine accents at top corners
	_img_path(HOME_UI + "home_vines_tl.png", Vector2(0.0, top_in), _c, Vector2(175.0, 250.0))
	_img_path(HOME_UI + "home_vines_tr.png", Vector2(BASE_WIDTH - 229.0, top_in), _c, Vector2(229.0, 285.0))


func _build_top(top_in: float) -> void:
	var g := Control.new()
	g.position = Vector2(0.0, top_in)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.add_child(g)

	# Profile pill
	_img("pill_profile.png", Vector2(30, 18), g)
	_img("avatar.png", Vector2(24, 10), g)
	_txt(g, player_name, Vector2(158, 44), 30, Color.WHITE, 0, HORIZONTAL_ALIGNMENT_LEFT)
	_txt(g, "Level %d" % player_level, Vector2(158, 77), 23, Color("c4cbf0"), 0, HORIZONTAL_ALIGNMENT_LEFT)
	var xp := ProgressBar.new()
	xp.show_percentage = false
	xp.position = Vector2(158, 96)
	xp.size = Vector2(172, 12)
	xp.max_value = 1.0
	xp.value = xp_ratio
	var tr := StyleBoxFlat.new()
	tr.bg_color = Color(0.22, 0.25, 0.45, 0.9)
	tr.set_corner_radius_all(6)
	var fl := StyleBoxFlat.new()
	fl.bg_color = Color("ffc21a")
	fl.set_corner_radius_all(6)
	xp.add_theme_stylebox_override("background", tr)
	xp.add_theme_stylebox_override("fill", fl)
	xp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_child(xp)

	# Coins
	_img("pill_coin.png", Vector2(430, 26), g)
	_img("icon_coin.png", Vector2(434, 26), g)
	_txt(g, _fmt(coins), Vector2(552, 60), 36)
	_hit(g, Rect2(603, 36, 57, 50), null, func() -> void: plus_coins_pressed.emit())

	# Gems
	_img("pill_gem.png", Vector2(668, 26), g)
	_img("icon_gem.png", Vector2(672, 26), g)
	_txt(g, str(gems), Vector2(790, 60), 36)
	_hit(g, Rect2(842, 36, 55, 50), null, func() -> void: plus_gems_pressed.emit())

	# Settings
	_img("btn_gear_bg.png", Vector2(914, 16), g)
	_img("icon_settings.png", Vector2(928, 30), g)
	_hit(g, Rect2(914, 16, 90, 88), null, func() -> void: settings_pressed.emit())


func _build_middle(ly: float, lsz: Vector2, hy: float, hsz: Vector2) -> void:
	_img("glydo_logo.png", Vector2((BASE_WIDTH - lsz.x) * 0.5, ly), _c, lsz)

	# Soft radial contact shadow under the board
	var sh := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.0)])
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 64
	sh.texture = gt
	sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sh.stretch_mode = TextureRect.STRETCH_SCALE
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sh.size = Vector2(hsz.x * 0.92, 64.0)
	sh.position = Vector2((BASE_WIDTH - sh.size.x) * 0.5, hy + hsz.y - 36.0)
	_c.add_child(sh)

	_hero = _img("hero_board.png", Vector2((BASE_WIDTH - hsz.x) * 0.5, hy), _c, hsz)
	var tw := _hero.create_tween().set_loops()
	tw.tween_property(_hero, "position:y", hy - 5.0, 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_hero, "position:y", hy + 5.0, 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _build_bottom(play_y: float, cards_y: float, nav_y: float) -> void:
	# ---- PLAY button
	var pg := _holder(_c, Rect2(196.0, play_y, 630.0, 200.0))
	_img("btn_play.png", Vector2.ZERO, pg)
	_img("icon_play.png", Vector2(139, 25), pg)
	_txt(pg, "PLAY", Vector2(369, 64), 78, Color("3a1c05"))
	var sub_lbl := _txt(pg, "LEVEL %d" % current_level, Vector2(369, 114), 35, Color("3a1c05"))
	sub_lbl.name = "PlaySub"
	_play_btn = _hit(pg, Rect2(9, 8, 612, 178), pg, func() -> void: play_pressed.emit())
	var pt := pg.create_tween().set_loops()
	pt.tween_property(pg, "scale", Vector2(1.025, 1.025), 0.9).set_trans(Tween.TRANS_SINE)
	pt.tween_property(pg, "scale", Vector2.ONE, 0.9).set_trans(Tween.TRANS_SINE)

	# ---- 3 mode cards
	var cards := [
		{"img": "card_levels.png", "x": 36.0, "icon": "icon_levels.png", "ix": 130.0, "iy": 23.0,
		 "l1": "LEVELS", "l2": "1 - 1000", "c2": Color("9fd2ff"), "cx": 157.0, "sig": "levels"},
		{"img": "card_daily.png", "x": 358.0, "icon": "icon_daily.png", "ix": 455.0, "iy": 24.0,
		 "l1": "DAILY\nCHALLENGE", "l2": "", "c2": Color.WHITE, "cx": 154.0, "sig": "daily"},
		{"img": "card_challenges.png", "x": 682.0, "icon": "icon_trophy.png", "ix": 775.0, "iy": 24.0,
		 "l1": "CHALLENGES", "l2": "SPECIAL PUZZLES", "c2": Color("63f2c4"), "cx": 156.0, "sig": "challenges"},
	]
	for cd in cards:
		var pos := Vector2(float(cd["x"]), cards_y)
		var h := _holder(_c, Rect2(pos, Vector2(308, 210)))
		_img(cd["img"], Vector2.ZERO, h)
		_img(cd["icon"], Vector2(float(cd["ix"]) - pos.x, float(cd["iy"])), h)
		var cx: float = cd["cx"]
		if cd["l2"] == "":
			_txt(h, cd["l1"], Vector2(cx, 143), 36)
		else:
			_txt(h, cd["l1"], Vector2(cx, 125), 36)
			_txt(h, cd["l2"], Vector2(cx, 165), 28, cd["c2"])
		var sig: String = cd["sig"]
		_hit(h, Rect2(0, 0, 308, 210), h, func() -> void: _on_card(sig))
	if daily_pending:
		_img("badge_red.png", Vector2(600, cards_y - 12.0), _c)

	# ---- bottom navigation
	_img("nav_bar.png", Vector2(0, nav_y), _c)
	_img("nav_active.png", Vector2(28, nav_y + 22.0), _c)
	var tabs := [
		{"n": "Home", "icon": "nav_home.png", "ix": 70.0, "iy": 28.0, "cx": 121.0, "x": 28.0, "w": 188.0},
		{"n": "Leaderboard", "icon": "nav_leaderboard.png", "ix": 282.0, "iy": 36.0, "cx": 329.0, "x": 236.0, "w": 188.0},
		{"n": "Rewards", "icon": "nav_rewards.png", "ix": 478.0, "iy": 24.0, "cx": 522.0, "x": 430.0, "w": 188.0},
		{"n": "Progress", "icon": "nav_progress.png", "ix": 672.0, "iy": 28.0, "cx": 713.0, "x": 622.0, "w": 188.0},
		{"n": "Shop", "icon": "nav_shop.png", "ix": 860.0, "iy": 28.0, "cx": 908.0, "x": 814.0, "w": 188.0},
	]
	for i in tabs.size():
		var tb: Dictionary = tabs[i]
		_img(tb["icon"], Vector2(float(tb["ix"]), nav_y + float(tb["iy"])), _c)
		var col := Color.WHITE if i == 0 else Color("a9b3e6")
		_txt(_c, tb["n"], Vector2(tb["cx"], nav_y + 118.0), 27, col)
		var nm: String = tb["n"]
		_hit(_c, Rect2(tb["x"], nav_y + 22.0, tb["w"], 130.0), null, func() -> void: tab_pressed.emit(nm))
