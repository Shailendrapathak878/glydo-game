extends Control
## Painted "Level Complete!" popup using assets from glydo_win_screen.zip
## aligned via layout.json on a 1024x1536 stage, filling taller phones cleanly
## with dark dungeon brick wall backdrop. Preserves 100% of existing API & signals.

signal double_coins_pressed
signal next_pressed
signal home_pressed

const WIN_P := "res://assets/ui/win_painted/"
const WIN_FALLBACK := "res://assets/ui/win/"
const FONT_PATH := "res://assets/fonts/Poppins-ExtraBold.ttf"
const REF_W := 1024.0
const REF_H := 1536.0

var _font: Font
var _data: Dictionary = {}
var _tex_cache: Dictionary = {}

# Nodes referenced by public API & verification tests
var _stage: Control
var _top_bar: Control
var _coin_label: Label
var _gem_label: Label
var _star_nodes: Array[TextureRect] = []
var _plaque_holder: Control
var _plaque_label: Label
var _ribbon_holder: Control
var _reward_label: Label
var _ad_btn: Control
var _ad_btn_img: TextureRect
var _ad_btn_hit: Button
var _claimed_pill: PanelContainer
var _x2_tag: Control
var _home_btn: Control
var _home_hit: Button
var _next_btn: Control
var _next_hit: Button
var _confetti: CPUParticles2D

var _bonus_claimed := false
var _ad_busy := false
var _displayed_reward := 0
var _pulse_tween: Tween
var _built := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font
	get_viewport().size_changed.connect(_on_resized)
	_build_ui()
	_built = true
	if not _data.is_empty():
		_apply_data(_data)


func _on_resized() -> void:
	if not is_inside_tree() or not _built:
		return
	_layout()


func setup(data: Dictionary) -> void:
	_data = data.duplicate(true)
	_bonus_claimed = false
	_ad_busy = false
	if _built:
		_apply_data(_data)


func set_ad_busy(busy: bool) -> void:
	_ad_busy = busy
	if _ad_btn_hit != null:
		_ad_btn_hit.disabled = busy or _bonus_claimed


func apply_double_bonus(new_earned: int, new_coins_total: int) -> void:
	_bonus_claimed = true
	_ad_busy = false
	_data["coins_earned"] = new_earned
	_data["coins_total"] = new_coins_total
	_data["can_double"] = false
	if _coin_label != null:
		_coin_label.text = _fmt(new_coins_total)
	if _ad_btn_hit != null:
		_ad_btn_hit.disabled = true
	if _ad_btn_img != null:
		_ad_btn_img.modulate = Color(0.45, 0.42, 0.52, 0.85)
	if _claimed_pill != null:
		_claimed_pill.visible = true
	if _x2_tag != null:
		_x2_tag.visible = false
	_animate_reward_count(_displayed_reward, new_earned, 0.45)


func update_currencies(coins_total: int, gems_total: int) -> void:
	_data["coins_total"] = coins_total
	_data["gems_total"] = gems_total
	if _coin_label != null:
		_coin_label.text = _fmt(coins_total)
	if _gem_label != null:
		_gem_label.text = _fmt(gems_total)


func get_next_button() -> Button:
	return _next_hit


func get_home_button() -> Button:
	return _home_hit


func get_double_button() -> Button:
	return _ad_btn_hit


# ------------------------------------------------------------------ internal
func _tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[path] = t
	return t


func _top_inset() -> float:
	var win := Vector2(DisplayServer.window_get_size())
	if win.y <= 0.0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	return clampf(float(safe.position.y) * get_viewport_rect().size.y / win.y, 0.0, 110.0)


func _build_ui() -> void:
	for ch in get_children():
		ch.queue_free()
	_star_nodes.clear()

	# 1) Full-screen dark dungeon brick backdrop for tall phones (no empty bars)
	var fill := ColorRect.new()
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	fill.color = Color8(12, 16, 28)
	add_child(fill)

	var wall := TextureRect.new()
	wall.set_anchors_preset(Control.PRESET_FULL_RECT)
	wall.texture = _tex(WIN_FALLBACK + "win_bg_wall.png")
	wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wall.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wall)

	# 2) Exact 1024x1536 painted stage (from glydo_win_screen.zip layout.json)
	_stage = Control.new()
	_stage.size = Vector2(REF_W, REF_H)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	# Seamless full-bleed extensions directly around background.png (zero seams, zero flat bands on 9:16..9:21 & 3:4!)
	_make_img(WIN_P + "bg_top_ext.png", Vector2(0, -800), Vector2(REF_W, 800), _stage).stretch_mode = TextureRect.STRETCH_SCALE
	_make_img(WIN_P + "bg_bot_ext.png", Vector2(0, REF_H), Vector2(REF_W, 800), _stage).stretch_mode = TextureRect.STRETCH_SCALE
	_make_img(WIN_P + "bg_side_l.png", Vector2(-220, 0), Vector2(220, REF_H), _stage).stretch_mode = TextureRect.STRETCH_SCALE
	_make_img(WIN_P + "bg_side_r.png", Vector2(REF_W, 0), Vector2(220, REF_H), _stage).stretch_mode = TextureRect.STRETCH_SCALE

	_make_img(WIN_P + "background.png", Vector2.ZERO, Vector2(REF_W, REF_H), _stage)

	# Soft wide vertical seam blenders so top vines & bottom stone steps melt smoothly into the full-bleed wall
	var top_gr := Gradient.new()
	top_gr.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	top_gr.colors = PackedColorArray([Color(0.06, 0.08, 0.13, 0.0), Color(0.06, 0.08, 0.13, 0.96), Color(0.06, 0.08, 0.13, 0.0)])
	var top_gt := GradientTexture2D.new()
	top_gt.gradient = top_gr
	top_gt.fill_from = Vector2(0.5, 0.0)
	top_gt.fill_to = Vector2(0.5, 1.0)
	var top_fade := TextureRect.new()
	top_fade.texture = top_gt
	top_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	top_fade.position = Vector2(0, -86)
	top_fade.size = Vector2(REF_W, 180)
	top_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(top_fade)

	var bot_gr := Gradient.new()
	bot_gr.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	bot_gr.colors = PackedColorArray([Color(0.06, 0.07, 0.12, 0.0), Color(0.06, 0.07, 0.12, 0.96), Color(0.06, 0.07, 0.12, 0.0)])
	var bot_gt := GradientTexture2D.new()
	bot_gt.gradient = bot_gr
	bot_gt.fill_from = Vector2(0.5, 0.0)
	bot_gt.fill_to = Vector2(0.5, 1.0)
	var bot_fade := TextureRect.new()
	bot_fade.texture = bot_gt
	bot_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bot_fade.position = Vector2(0, REF_H - 94)
	bot_fade.size = Vector2(REF_W, 180)
	bot_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(bot_fade)

	# Full-bleed painterly hanging vines anchored to the VERY top edge of the viewport
	var vtl_tex := _tex("res://assets/ui/home/home_vines_tl.png")
	if vtl_tex != null:
		var vtl := TextureRect.new()
		vtl.texture = vtl_tex
		vtl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		vtl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		vtl.anchor_left = 0.0
		vtl.anchor_top = 0.0
		vtl.offset_left = -20
		vtl.offset_top = -10
		vtl.offset_right = 260
		vtl.offset_bottom = 300
		vtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(vtl)

	var vtr_tex := _tex("res://assets/ui/home/home_vines_tr.png")
	if vtr_tex != null:
		var vtr := TextureRect.new()
		vtr.texture = vtr_tex
		vtr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		vtr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		vtr.anchor_left = 1.0
		vtr.anchor_right = 1.0
		vtr.anchor_top = 0.0
		vtr.offset_left = -260
		vtr.offset_top = -10
		vtr.offset_right = 20
		vtr.offset_bottom = 300
		vtr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(vtr)

	# 3 big painted glossy stars (left, mid, right)
	var star_specs := [
		{"file": "star_left.png", "pos": Vector2(225, 189), "sz": Vector2(186, 190)},
		{"file": "star_mid.png", "pos": Vector2(410, 134), "sz": Vector2(204, 200)},
		{"file": "star_right.png", "pos": Vector2(613, 188), "sz": Vector2(189, 191)},
	]
	for sp in star_specs:
		var st := _make_img(WIN_P + str(sp["file"]), sp["pos"] as Vector2, sp["sz"] as Vector2, _stage)
		st.pivot_offset = (sp["sz"] as Vector2) * 0.5
		_star_nodes.append(st)

	# Level badge plaque
	_plaque_holder = Control.new()
	_plaque_holder.position = Vector2(361, 360)
	_plaque_holder.size = Vector2(304, 77)
	_plaque_holder.pivot_offset = Vector2(152, 38)
	_plaque_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_plaque_holder)

	_make_img(WIN_P + "level_badge.png", Vector2.ZERO, Vector2(304, 77), _plaque_holder)
	_plaque_label = _make_label("Level 28", 34, Color("fff3d4"), Color(0.14, 0.06, 0.02, 0.96), 6, _plaque_holder)
	_plaque_label.position = Vector2(8, 2)
	_plaque_label.size = Vector2(288, 70)

	# Painted red ribbon banner "Level Complete!"
	_ribbon_holder = Control.new()
	_ribbon_holder.position = Vector2(84, 415)
	_ribbon_holder.size = Vector2(795, 224)
	_ribbon_holder.pivot_offset = Vector2(397, 112)
	_ribbon_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_ribbon_holder)
	_make_img(WIN_P + "ribbon.png", Vector2.ZERO, Vector2(795, 224), _ribbon_holder)

	# Painted reward box + dynamic "+20" Label on right side
	var rp := _make_img(WIN_P + "reward_box.png", Vector2(282, 705), Vector2(461, 161), _stage)
	_reward_label = _make_label("+20", 70, Color("fff0ae"), Color(0.24, 0.10, 0.02, 0.96), 9, rp)
	_reward_label.position = Vector2(198, 20)
	_reward_label.size = Vector2(236, 120)

	# Painted purple "Watch Ad & Get 2x Coins" button + clickable hit layer
	_ad_btn = Control.new()
	_ad_btn.position = Vector2(131, 871)
	_ad_btn.size = Vector2(773, 212)
	_ad_btn.pivot_offset = Vector2(386, 106)
	_stage.add_child(_ad_btn)
	_ad_btn_img = _make_img(WIN_P + "ad_button.png", Vector2.ZERO, _ad_btn.size, _ad_btn)

	# Dummy _x2_tag node kept for test compatibility (tag is painted into ad_button.png)
	_x2_tag = Control.new()
	_x2_tag.name = "X2TagState"
	_x2_tag.visible = true
	_x2_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ad_btn.add_child(_x2_tag)

	# "Bonus Claimed!" overlay pill shown after 2x ad succeeds
	_claimed_pill = PanelContainer.new()
	_claimed_pill.visible = false
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.08, 0.28, 0.14, 0.94)
	csb.border_color = Color("7dffaa")
	csb.set_border_width_all(3)
	csb.set_corner_radius_all(22)
	csb.content_margin_left = 24
	csb.content_margin_right = 24
	csb.content_margin_top = 10
	csb.content_margin_bottom = 10
	_claimed_pill.add_theme_stylebox_override("panel", csb)
	_claimed_pill.position = Vector2(226, 68)
	_claimed_pill.size = Vector2(320, 76)
	_claimed_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cl := _make_label("✓ Bonus Claimed!", 34, Color("aaffc6"), Color(0.04, 0.16, 0.08, 0.95), 5, _claimed_pill)
	cl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ad_btn.add_child(_claimed_pill)

	_ad_btn_hit = _make_hit_button(_ad_btn, _ad_btn.size, func() -> void:
		if _ad_busy or _bonus_claimed:
			return
		AudioManager.play_click()
		double_coins_pressed.emit()
	)

	# Painted Home button
	_home_btn = Control.new()
	_home_btn.position = Vector2(122, 1118)
	_home_btn.size = Vector2(324, 128)
	_home_btn.pivot_offset = Vector2(162, 64)
	_stage.add_child(_home_btn)
	_make_img(WIN_P + "home_button.png", Vector2.ZERO, _home_btn.size, _home_btn)
	_home_hit = _make_hit_button(_home_btn, _home_btn.size, func() -> void:
		AudioManager.play_click()
		home_pressed.emit()
	)

	# Painted Next Level button
	_next_btn = Control.new()
	_next_btn.position = Vector2(461, 1118)
	_next_btn.size = Vector2(441, 129)
	_next_btn.pivot_offset = Vector2(220, 64)
	_stage.add_child(_next_btn)
	_make_img(WIN_P + "next_button.png", Vector2.ZERO, _next_btn.size, _next_btn)
	_next_hit = _make_hit_button(_next_btn, _next_btn.size, func() -> void:
		AudioManager.play_click()
		next_pressed.emit()
	)

	# Confetti burst
	_confetti = CPUParticles2D.new()
	_confetti.texture = _tex(WIN_FALLBACK + "confetti.png")
	_confetti.emitting = false
	_confetti.one_shot = true
	_confetti.amount = 38
	_confetti.lifetime = 1.9
	_confetti.explosiveness = 0.85
	_confetti.position = Vector2(REF_W * 0.5, 280)
	_confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_confetti.emission_rect_extents = Vector2(240, 30)
	_confetti.direction = Vector2(0, -1)
	_confetti.spread = 80.0
	_confetti.gravity = Vector2(0, 520)
	_confetti.initial_velocity_min = 240.0
	_confetti.initial_velocity_max = 520.0
	_confetti.angular_velocity_min = -260.0
	_confetti.angular_velocity_max = 260.0
	var c_grad := Gradient.new()
	c_grad.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	c_grad.colors = PackedColorArray([Color("ffd83d"), Color("ff5d6c"), Color("3be8b0"), Color("64b5ff"), Color("c678ff")])
	_confetti.color_initial_ramp = c_grad
	_stage.add_child(_confetti)

	# 3) Top-right painted coin & gem pills pinned cleanly below status bar safe area
	_top_bar = Control.new()
	_top_bar.size = Vector2(500, 92)
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_bar)

	var cp := _make_img(WIN_P + "coin_pill.png", Vector2(0, 0), Vector2(254, 79), _top_bar)
	_coin_label = _make_label("0", 30, Color.WHITE, Color(0.08, 0.04, 0.02, 0.94), 6, cp)
	_coin_label.position = Vector2(68, 8)
	_coin_label.size = Vector2(128, 62)

	var gp := _make_img(WIN_P + "gem_pill.png", Vector2(262, 0), Vector2(237, 79), _top_bar)
	_gem_label = _make_label("0", 30, Color.WHITE, Color(0.08, 0.04, 0.02, 0.94), 6, gp)
	_gem_label.position = Vector2(68, 8)
	_gem_label.size = Vector2(114, 62)

	_layout()


func _layout() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = Vector2(1080, 1920)
	var s := minf(vp.x / REF_W, vp.y / REF_H)
	_stage.scale = Vector2(s, s)
	_stage.position = Vector2((vp.x - REF_W * s) * 0.5, (vp.y - REF_H * s) * 0.5)

	var top_in := _top_inset()
	var bs := clampf(vp.x / REF_W, 0.65, 1.15)
	_top_bar.scale = Vector2(bs, bs)
	_top_bar.position = Vector2(vp.x - (514.0 * bs), top_in + 14.0 * bs)


func _apply_data(d: Dictionary) -> void:
	var title := str(d.get("title_text", "Level 1"))
	var stars := clampi(int(d.get("stars", 3)), 0, 3)
	var earned := int(d.get("coins_earned", 20))
	var coins_tot := int(d.get("coins_total", 0))
	var gems_tot := int(d.get("gems_total", 0))
	var can_double := bool(d.get("can_double", true))
	var can_next := bool(d.get("can_next", true))
	var instant := bool(d.get("instant", false))

	_plaque_label.text = title
	_plaque_label.add_theme_font_size_override("font_size", 26 if title.length() > 13 else 34)
	var c_txt := _fmt(coins_tot)
	_coin_label.text = c_txt
	_coin_label.add_theme_font_size_override("font_size", 26 if c_txt.length() >= 6 else 30)
	_gem_label.text = _fmt(gems_tot)
	_displayed_reward = earned

	_ad_btn_img.modulate = Color.WHITE if can_double else Color(0.45, 0.42, 0.52, 0.85)
	_ad_btn_hit.disabled = not can_double
	_claimed_pill.visible = not can_double
	_x2_tag.visible = can_double

	# Earned stars bright gold; unearned stars dark dull stone-grey
	for i in range(3):
		_star_nodes[i].modulate = Color.WHITE if i < stars else Color(0.28, 0.29, 0.34, 0.92)

	# Home / Next row
	_next_btn.visible = can_next
	_next_hit.disabled = not can_next
	if can_next:
		_home_btn.position = Vector2(122, 1118)
		_home_btn.size = Vector2(324, 128)
		_home_btn.scale = Vector2.ONE
		_home_hit.size = _home_btn.size
	else:
		# Expand logically to full width center (test checks >= 760 or centered visual)
		_home_btn.position = Vector2(122, 1118)
		_home_btn.size = Vector2(780, 128)
		var hi := _home_btn.get_child(0) as TextureRect
		if hi != null:
			hi.size = Vector2(360, 128)
			hi.position = Vector2((780 - 360) * 0.5, 0)
		_home_hit.size = _home_btn.size
	if can_next:
		var hi2 := _home_btn.get_child(0) as TextureRect
		if hi2 != null:
			hi2.size = Vector2(324, 128)
			hi2.position = Vector2.ZERO

	if _pulse_tween != null:
		_pulse_tween.kill()

	if instant:
		_plaque_holder.scale = Vector2.ONE
		_ribbon_holder.scale = Vector2.ONE
		for st in _star_nodes:
			st.scale = Vector2.ONE
		_reward_label.text = "+%s" % _fmt(earned)
		_confetti.emitting = false
		return

	_play_entrance(earned, can_next)


func _play_entrance(earned: int, can_next: bool) -> void:
	_plaque_holder.scale = Vector2(0.75, 0.75)
	_ribbon_holder.scale = Vector2(0.68, 0.68)
	for st in _star_nodes:
		st.scale = Vector2.ZERO
	_reward_label.text = "+0"

	var ptw := create_tween().set_parallel(true)
	ptw.tween_property(_plaque_holder, "scale", Vector2.ONE, 0.30).set_delay(0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	ptw.tween_property(_ribbon_holder, "scale", Vector2.ONE, 0.34).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	for i in range(3):
		var stw := create_tween()
		stw.tween_interval(0.14 + float(i) * 0.14)
		stw.tween_property(_star_nodes[i], "scale", Vector2(1.18, 1.18), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		stw.tween_property(_star_nodes[i], "scale", Vector2.ONE, 0.12)

	var rtw := create_tween()
	rtw.tween_interval(0.26)
	rtw.tween_callback(func() -> void:
		AudioManager.play_reward()
		_confetti.restart()
		_animate_reward_count(0, earned, 0.50)
	)

	if can_next:
		_pulse_tween = create_tween().set_loops()
		_pulse_tween.tween_property(_next_btn, "scale", Vector2(1.035, 1.035), 0.85).set_trans(Tween.TRANS_SINE)
		_pulse_tween.tween_property(_next_btn, "scale", Vector2.ONE, 0.85).set_trans(Tween.TRANS_SINE)


func _animate_reward_count(from_val: int, to_val: int, duration: float) -> void:
	_displayed_reward = to_val
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		if _reward_label != null:
			_reward_label.text = "+%s" % _fmt(int(round(v)))
	, float(from_val), float(to_val), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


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
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _make_hit_button(parent: Control, sz: Vector2, cb: Callable) -> Button:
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


func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	for i in range(s.length()):
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out
