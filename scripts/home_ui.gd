extends Control
## GLYDO HOME SCREEN v3 - runtime sliced background + proportional adaptive layout.
## Design space: 1024 x 1536 (reference).

const UI := "res://assets/ui/"
const FONT_PATH := "res://assets/fonts/Baloo2-Bold.ttf"
const DW := 1024.0
const RH := 1536.0
const ZS := 112.0
const ZE := 890.0
const GMAX := 0.28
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
var rewards_pending := true

var _c: Control
var _ui: Control
var _font: Font
var _L := {}
var _ref_img: Image
var _sky_img: Image
var _hero: TextureRect
var _play_btn: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = _make_font()
	_connect_game_hooks()
	var base := ColorRect.new()
	base.color = Color(0.0, 0.09, 0.24)
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	_c = Control.new()
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_c)
	get_viewport().size_changed.connect(_layout)
	refresh()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.35)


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
		set_values("Shailendra", 12, 0.55, 3450, 120, 201, true)
		return
	var completed_count := (SaveManager.data.get("completed_levels", {}) as Dictionary).size()
	var p_name := str(SaveManager.data.get("player_name", "Player"))
	var p_lvl := int(SaveManager.data.get("player_level", 1))
	var p_xp := clampf(float(completed_count % 3) * 0.33 + 0.15, 0.1, 1.0)
	var p_coins := SaveManager.get_coins()
	var p_gems := SaveManager.get_gems()
	var next_lvl := clampi(int(SaveManager.data.get("current_level", 1)), 1, max(1, LevelManager.get_level_count()))
	var p_daily := not DailyChallenge.is_today_completed()
	rewards_pending = (str(SaveManager.data.get("last_daily_reward_date", "")) != DailyChallenge.get_today_date_str())
	set_values(p_name, p_lvl, p_xp, p_coins, p_gems, next_lvl, p_daily)


func set_values(p_name: String, p_level: int, p_xp: float, p_coins: int, p_gems: int, p_next_level: int, p_daily: bool) -> void:
	player_name = p_name
	player_level = p_level
	xp_ratio = p_xp
	coins = p_coins
	gems = p_gems
	current_level = p_next_level
	daily_pending = p_daily
	_layout()


# ------------------------------------------------------------------ basics
func _make_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		return load(FONT_PATH)
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.9
	return fv


func _tex(n: String) -> Texture2D:
	var p := UI + n
	return load(p) if ResourceLoader.exists(p) else null


func _image_of(n: String) -> Image:
	var t := _tex(n)
	if t == null:
		return null
	var im := t.get_image()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	return im


func _img(n: String, pos: Vector2, parent: Control, size_override := Vector2.ZERO) -> TextureRect:
	var t := TextureRect.new()
	t.texture = _tex(n)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.position = pos
	if size_override != Vector2.ZERO:
		t.size = size_override
	elif t.texture:
		t.size = t.texture.get_size()
	else:
		push_warning("Missing asset: " + UI + n)
	parent.add_child(t)
	return t


func _txt(parent: Control, text: String, c: Vector2, fsize: int, col := Color.WHITE, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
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


func _inset_vp() -> float:
	var win := Vector2(DisplayServer.window_get_size())
	if win.y <= 0.0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	return clampf(float(safe.position.y) * get_viewport_rect().size.y / win.y, 0.0, 160.0)


# ------------------------------------------------------------------ layout math
func _compute(vp: Vector2) -> void:
	var inset := _inset_vp()
	var k := vp.x / DW
	var ins := inset / k
	if vp.y / k < RH + ins:
		k = vp.y / (RH + ins)
		ins = inset / k
	var hd := vp.y / k
	var wd := vp.x / k
	var e := maxf(hd - RH, 0.0)
	var avail := maxf(e - ins, 0.0)
	var t := minf(avail / 700.0, 1.0)
	var g := 1.0 + GMAX * t
	var ezone := (ZE - ZS) * (g - 1.0)
	var r := maxf(avail - ezone, 0.0)
	_L = {
		"k": k, "ins": ins, "hd": hd, "wd": wd, "g": g,
		"s": ins + 0.50 * r, "b1": 0.30 * r, "b2": 0.20 * r,
		"ox": (wd - DW) * 0.5,
	}


func _m(y: float) -> float:
	var s: float = _L["s"]
	var g: float = _L["g"]
	if y <= ZS:
		return s + y
	if y <= ZE:
		return s + ZS + (y - ZS) * g
	var base := s + ZS + (ZE - ZS) * g
	if y <= 1100.0:
		return base + (y - ZE)
	base += 210.0
	if y <= 1336.0:
		return base + _L["b1"] + (y - 1100.0)
	base += 236.0
	return base + _L["b1"] + _L["b2"] + (y - 1336.0)


func _build_bg() -> void:
	if _ref_img == null:
		_ref_img = _image_of("bg_ruins.png")
		_sky_img = _image_of("bg_sky.png")
	if _ref_img == null or _sky_img == null:
		push_warning("bg_ruins.png / bg_sky.png missing")
		return
	var wd := maxi(1, int(round(_L["wd"])))
	var hd := maxi(1, int(round(_L["hd"])))
	var out := Image.create(wd, hd, false, Image.FORMAT_RGBA8)
	var g: float = _L["g"]
	var pieces := [
		[_sky_img, 0, 512, _L["s"]],
		[_ref_img, 0, 112, 112.0],
		[_ref_img, 112, 890, (ZE - ZS) * g],
		[_ref_img, 890, 1100, 210.0],
		[_ref_img, 1099, 1103, _L["b1"]],
		[_ref_img, 1100, 1336, 236.0],
		[_ref_img, 1335, 1339, _L["b2"]],
		[_ref_img, 1336, 1536, 200.0],
	]
	var y := 0.0
	for p in pieces:
		var h0 := int(round(y))
		y += float(p[3])
		var hh := int(round(y)) - h0
		if hh <= 0:
			continue
		var src: Image = p[0]
		var part: Image = src.get_region(Rect2i(0, int(p[1]), 1024, int(p[2]) - int(p[1])))
		part.resize(wd, hh, Image.INTERPOLATE_BILINEAR)
		out.blit_rect(part, Rect2i(0, 0, wd, hh), Vector2i(0, h0))
	var bg := TextureRect.new()
	bg.texture = ImageTexture.create_from_image(out)
	bg.size = Vector2(wd, hd)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.add_child(bg)
	var seam := _m(130.0)
	_add_leaf("bg_leaf_left.png", false, wd, seam)
	_add_leaf("bg_leaf_right.png", true, wd, seam)


func _add_leaf(n: String, right: bool, wd: int, seam: float) -> void:
	var t := _tex(n)
	if t == null:
		return
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size = t.get_size()
	r.position = Vector2(float(wd) - r.size.x if right else 0.0, seam - r.size.y)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.add_child(r)


func _layout() -> void:
	if _c == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	for ch in _c.get_children():
		ch.queue_free()
	_compute(vp)
	var k: float = _L["k"]
	_c.scale = Vector2(k, k)
	_c.position = Vector2.ZERO
	_c.size = Vector2(_L["wd"], _L["hd"])
	_build_bg()
	_build_fireflies()
	_ui = Control.new()
	_ui.position = Vector2(_L["ox"], 0.0)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.add_child(_ui)
	_build_top()
	_build_middle()
	_build_bottom()


func _build_fireflies() -> void:
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 32
	gt.height = 32
	var gr := Gradient.new()
	gr.set_color(0, Color(1.0, 0.85, 0.4, 0.9))
	gr.set_color(1, Color(1.0, 0.85, 0.4, 0.0))
	gt.gradient = gr
	var p := CPUParticles2D.new()
	p.texture = gt
	p.amount = 22
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.position = Vector2(_L["wd"] * 0.5, float(_L["hd"]) * 0.42)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(float(_L["wd"]) * 0.5, float(_L["hd"]) * 0.36)
	p.direction = Vector2(0, -1)
	p.spread = 40.0
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 22.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.7
	p.color = Color(1, 1, 1, 0.85)
	var cr := Curve.new()
	cr.add_point(Vector2(0, 0))
	cr.add_point(Vector2(0.25, 1))
	cr.add_point(Vector2(0.75, 1))
	cr.add_point(Vector2(1, 0))
	p.scale_amount_curve = cr
	_c.add_child(p)


# ------------------------------------------------------------------ sections
func _build_top() -> void:
	var o := Vector2(0.0, _L["ins"])
	var g := Control.new()
	g.position = o
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(g)

	_img("pill_profile.png", Vector2(30, 18), g)
	_img("avatar.png", Vector2(24, 10), g)
	_txt(g, player_name, Vector2(158, 44), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_txt(g, "Level %d" % player_level, Vector2(158, 77), 23, Color("c4cbf0"), HORIZONTAL_ALIGNMENT_LEFT)
	var xp := ProgressBar.new()
	xp.show_percentage = false
	xp.position = Vector2(158, 96)
	xp.size = Vector2(172, 12)
	xp.max_value = 1.0
	xp.value = xp_ratio
	var xp_bg := StyleBoxFlat.new()
	xp_bg.bg_color = Color(0.22, 0.25, 0.45, 0.9)
	xp_bg.set_corner_radius_all(6)
	var fl := StyleBoxFlat.new()
	fl.bg_color = Color("ffc21a")
	fl.set_corner_radius_all(6)
	xp.add_theme_stylebox_override("background", xp_bg)
	xp.add_theme_stylebox_override("fill", fl)
	xp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_child(xp)

	_img("pill_coin.png", Vector2(430, 26), g)
	_img("icon_coin.png", Vector2(434, 26), g)
	_txt(g, _fmt(coins), Vector2(552, 60), 36)
	_hit(g, Rect2(603, 36, 57, 50), null, func() -> void: plus_coins_pressed.emit())

	_img("pill_gem.png", Vector2(668, 26), g)
	_img("icon_gem.png", Vector2(672, 26), g)
	_txt(g, str(gems), Vector2(790, 60), 36)
	_hit(g, Rect2(842, 36, 55, 50), null, func() -> void: plus_gems_pressed.emit())

	_img("btn_gear_bg.png", Vector2(914, 16), g)
	_img("icon_settings.png", Vector2(928, 30), g)
	_hit(g, Rect2(914, 16, 90, 88), null, func() -> void: settings_pressed.emit())


func _build_middle() -> void:
	var gs: float = _L["g"]
	var lsz := Vector2(615, 330) * gs
	var hsz := Vector2(544, 380) * gs
	_img("glydo_logo.png", Vector2(512.5 - 307.5 * gs, _m(115.0)), _ui, lsz)
	var hy := _m(500.0)
	_hero = _img("hero_board.png", Vector2(498.0 - 272.0 * gs, hy), _ui, hsz)
	var tw := _hero.create_tween().set_loops()
	tw.tween_property(_hero, "position:y", hy - 8.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_hero, "position:y", hy + 8.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _build_bottom() -> void:
	# ---- PLAY
	var py := _m(890.0)
	var pg := _holder(_ui, Rect2(196, py, 630, 200))
	_img("btn_play.png", Vector2.ZERO, pg)
	_img("icon_play.png", Vector2(139, 25), pg)
	_txt(pg, "PLAY", Vector2(369, 66), 84, Color("3a1c05"))
	var sub_lbl := _txt(pg, "LEVEL %d" % current_level, Vector2(369, 118), 37, Color("3a1c05"))
	sub_lbl.name = "PlaySub"
	_play_btn = _hit(pg, Rect2(9, 8, 612, 178), pg, func() -> void: play_pressed.emit())
	var pt := pg.create_tween().set_loops()
	pt.tween_property(pg, "scale", Vector2(1.03, 1.03), 0.9).set_trans(Tween.TRANS_SINE)
	pt.tween_property(pg, "scale", Vector2.ONE, 0.9).set_trans(Tween.TRANS_SINE)

	# ---- 3 cards
	var cy := _m(1112.0) - 1112.0
	var cards := [
		{"img": "card_levels.png", "x": 36.0, "icon": "icon_levels.png", "ix": 130.0,
		 "l1": "LEVELS", "l2": "1 - 1000", "c2": Color("9fd2ff"), "cx": 193.0, "sig": "levels"},
		{"img": "card_daily.png", "x": 358.0, "icon": "icon_daily.png", "ix": 455.0,
		 "l1": "DAILY\nCHALLENGE", "l2": "", "c2": Color.WHITE, "cx": 512.0, "sig": "daily"},
		{"img": "card_challenges.png", "x": 682.0, "icon": "icon_trophy.png", "ix": 775.0,
		 "l1": "CHALLENGES", "l2": "SPECIAL PUZZLES", "c2": Color("63f2c4"), "cx": 838.0, "sig": "challenges"},
	]
	for cd in cards:
		var cx0: float = cd["x"]
		var h := _holder(_ui, Rect2(cx0, 1112.0 + cy, 308, 210))
		_img(cd["img"], Vector2.ZERO, h)
		_img(cd["icon"], Vector2(float(cd["ix"]) - cx0, 23), h)
		var cx: float = float(cd["cx"]) - cx0
		if cd["l2"] == "":
			_txt(h, cd["l1"], Vector2(cx, 143), 36)
		else:
			_txt(h, cd["l1"], Vector2(cx, 125), 36)
			_txt(h, cd["l2"], Vector2(cx, 165), 28, cd["c2"])
		var sig: String = cd["sig"]
		_hit(h, Rect2(0, 0, 308, 210), h, func() -> void: _on_card(sig))
	if daily_pending:
		_img("badge_red.png", Vector2(600, 1100 + cy), _ui)

	# ---- bottom nav
	var ny := _m(1352.0) - 1352.0
	_img("nav_bar.png", Vector2(0, 1352 + ny), _ui)
	_img("nav_active.png", Vector2(28, 1374 + ny), _ui)
	var tabs := [
		{"n": "Home", "icon": "nav_home.png", "ix": 70.0, "iy": 1380.0, "cx": 121.0, "x": 28.0},
		{"n": "Leaderboard", "icon": "nav_leaderboard.png", "ix": 282.0, "iy": 1388.0, "cx": 329.0, "x": 236.0},
		{"n": "Rewards", "icon": "nav_rewards.png", "ix": 478.0, "iy": 1376.0, "cx": 522.0, "x": 430.0},
		{"n": "Progress", "icon": "nav_progress.png", "ix": 672.0, "iy": 1380.0, "cx": 713.0, "x": 622.0},
		{"n": "Shop", "icon": "nav_shop.png", "ix": 860.0, "iy": 1380.0, "cx": 908.0, "x": 814.0},
	]
	for i in tabs.size():
		var tb: Dictionary = tabs[i]
		_img(tb["icon"], Vector2(float(tb["ix"]), float(tb["iy"]) + ny), _ui)
		var col := Color.WHITE if i == 0 else Color("a9b3e6")
		_txt(_ui, tb["n"], Vector2(float(tb["cx"]), 1470.0 + ny), 27, col)
		var nm: String = tb["n"]
		_hit(_ui, Rect2(float(tb["x"]), 1374.0 + ny, 188, 130), null, func() -> void: tab_pressed.emit(nm))
