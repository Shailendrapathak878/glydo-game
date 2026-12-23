extends Control
## "DOUBLE REWARD?" modal popup (REF_B) shown on top of Daily Rewards ONLY
## when the player taps the single big golden CLAIM button.

signal claim_2x_pressed
signal claim_1x_pressed
signal closed

const RW_UI := "res://assets/rewards/"
const LB_UI := "res://assets/ui/leaderboard/"
const FONT_PATH := "res://assets/fonts/Poppins-ExtraBold.ttf"
const REF_W := 756.0

var _font: Font
var _tex_cache: Dictionary = {}
var _panel: Control
var _reward_icon: TextureRect
var _reward_lbl: Label
var _btn_2x: Button
var _btn_1x: Button
var _toast_lbl: Label
var _built := false
var _busy := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font
	get_viewport().size_changed.connect(_layout)
	_build_ui()
	_built = true
	_layout()


func open(double_text: String, icon_file: String, instant: bool = false) -> void:
	_busy = false
	visible = true
	if _btn_2x != null:
		_btn_2x.disabled = false
	if _btn_1x != null:
		_btn_1x.disabled = false
	if _reward_lbl != null:
		_reward_lbl.text = double_text
	if _reward_icon != null:
		_reward_icon.texture = _tex(RW_UI + icon_file)
	if _toast_lbl != null:
		_toast_lbl.modulate.a = 0.0
	_layout()
	if not instant:
		var target_s := get_viewport_rect().size.x / REF_W
		_panel.scale = Vector2(target_s * 0.90, target_s * 0.90)
		_panel.modulate.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_panel, "scale", Vector2(target_s, target_s), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_panel, "modulate:a", 1.0, 0.18)


func set_busy(busy: bool) -> void:
	_busy = busy
	if _btn_2x != null:
		_btn_2x.disabled = busy
	if _btn_1x != null:
		_btn_1x.disabled = busy


func show_toast(msg: String) -> void:
	if _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_lbl.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(_toast_lbl, "modulate:a", 0.0, 0.30)


func close_popup() -> void:
	visible = false
	closed.emit()


func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.02, 0.06, 0.56)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	# Popup frame (~68% screen width: 514 x 512 ref px)
	_panel = Control.new()
	_panel.size = Vector2(514, 512)
	_panel.pivot_offset = _panel.size * 0.5
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var bg := NinePatchRect.new()
	bg.texture = _tex(LB_UI + "panel_frame.png")
	bg.patch_margin_left = 48
	bg.patch_margin_right = 48
	bg.patch_margin_top = 48
	bg.patch_margin_bottom = 48
	bg.size = _panel.size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(bg)

	# 2X gold hexagon badge sitting behind/above title plaque
	var b2x := _make_img(RW_UI + "badge_2x.png", Vector2(257 - 44, -84), Vector2(88, 76), _panel)
	var b2l := _make_label("2X", 34, Color("fff8dc"), Color(0.32, 0.14, 0.02, 0.96), 5, b2x)
	b2l.position = Vector2(0, 6)
	b2l.size = Vector2(88, 62)

	# Brown title plaque "DOUBLE REWARD?"
	var tp := _make_img(LB_UI + "title_plaque.png", Vector2(257 - 208, -36), Vector2(416, 94), _panel)
	var tl := _make_label("DOUBLE REWARD?", 24, Color("fff2c0"), Color(0.18, 0.08, 0.02, 0.96), 5, tp)
	tl.position = Vector2(56, 18)
	tl.size = Vector2(304, 56)

	# Red round close (X)
	var xh := Control.new()
	xh.position = Vector2(514 - 36, -18)
	xh.size = Vector2(54, 54)
	xh.pivot_offset = Vector2(27, 27)
	_panel.add_child(xh)
	_make_img(LB_UI + "btn_close.png", Vector2.ZERO, Vector2(54, 54), xh)
	_make_hit_btn(xh, Vector2(54, 54), func() -> void:
		if _busy:
			return
		AudioManager.play_click()
		close_popup()
	).name = "CloseButton"

	# Body prompt text
	var body_lbl := _make_label("Want to double your reward?", 23, Color("fff3d4"), Color(0.10, 0.06, 0.16, 0.9), 4, _panel)
	body_lbl.position = Vector2(24, 56)
	body_lbl.size = Vector2(466, 38)

	# Dark reward box
	var rbox := Panel.new()
	rbox.position = Vector2(36, 102)
	rbox.size = Vector2(442, 160)
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color("#26274F")
	rsb.border_color = Color("#C99E46")
	rsb.set_border_width_all(3)
	rsb.set_corner_radius_all(18)
	rbox.add_theme_stylebox_override("panel", rsb)
	rbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(rbox)

	var r_hdr := _make_label("2X REWARD", 18, Color("ffd85e"), Color(0.12, 0.06, 0.02, 0.9), 3, rbox)
	r_hdr.position = Vector2(0, 8)
	r_hdr.size = Vector2(442, 26)

	_reward_icon = _make_img(RW_UI + "icon_coins_gems.png", Vector2(158, 32), Vector2(126, 86), rbox)
	_reward_lbl = _make_label("500 Coins + 10 Gems!", 24, Color("fff6dc"), Color(0.12, 0.06, 0.16, 0.95), 4, rbox)
	_reward_lbl.position = Vector2(14, 118)
	_reward_lbl.size = Vector2(414, 34)

	# Button 1: CLAIM 2X (WATCH AD)
	var b2_h := Control.new()
	b2_h.position = Vector2(48, 286)
	b2_h.size = Vector2(418, 86)
	b2_h.pivot_offset = Vector2(209, 43)
	_panel.add_child(b2_h)
	var b2_bg := _make_img(RW_UI + "btn_claim.png", Vector2.ZERO, b2_h.size, b2_h)
	b2_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_make_img(RW_UI + "icon_clapper.png", Vector2(24, 19), Vector2(52, 48), b2_h)
	var b2_t := _make_label("CLAIM 2X (WATCH AD)", 24, Color("3c1c04"), Color(1, 0.96, 0.72, 0.6), 2, b2_h)
	b2_t.position = Vector2(78, 12)
	b2_t.size = Vector2(320, 34)
	var b2_s := _make_label("▶ Watch Ad for Double Reward!", 15, Color("5a2e08"), Color(0, 0, 0, 0), 0, b2_h)
	b2_s.position = Vector2(78, 46)
	b2_s.size = Vector2(320, 26)
	_btn_2x = _make_hit_btn(b2_h, b2_h.size, func() -> void:
		if _busy:
			return
		AudioManager.play_click()
		claim_2x_pressed.emit()
	)
	_btn_2x.name = "Claim2XButton"

	# Button 2: CLAIM 1X
	var b1_h := Control.new()
	b1_h.position = Vector2(48, 390)
	b1_h.size = Vector2(418, 78)
	b1_h.pivot_offset = Vector2(209, 39)
	_panel.add_child(b1_h)
	var b1_bg := _make_img(RW_UI + "btn_1x_indigo.png", Vector2.ZERO, b1_h.size, b1_h)
	b1_bg.stretch_mode = TextureRect.STRETCH_SCALE
	var b1_t := _make_label("CLAIM 1X", 26, Color.WHITE, Color(0.10, 0.08, 0.22, 0.94), 4, b1_h)
	b1_t.position = Vector2(16, 10)
	b1_t.size = Vector2(386, 32)
	var b1_s := _make_label("No thanks, claim normal reward", 15, Color("c4c8f0"), Color(0, 0, 0, 0), 0, b1_h)
	b1_s.position = Vector2(16, 44)
	b1_s.size = Vector2(386, 22)
	_btn_1x = _make_hit_btn(b1_h, b1_h.size, func() -> void:
		if _busy:
			return
		AudioManager.play_click()
		claim_1x_pressed.emit()
	)
	_btn_1x.name = "Claim1XButton"

	# Ad-fail toast inside popup
	_toast_lbl = _make_label("", 20, Color("ffe26a"), Color(0.12, 0.04, 0.04, 0.98), 5, _panel)
	_toast_lbl.position = Vector2(20, 474)
	_toast_lbl.size = Vector2(474, 34)
	_toast_lbl.modulate.a = 0.0


func _layout() -> void:
	if not is_inside_tree() or _panel == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = Vector2(1080, 1920)
	var s := vp.x / REF_W
	_panel.scale = Vector2(s, s)
	_panel.position = (vp - _panel.size) * 0.5 + Vector2(0.0, 20.0 * s)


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
			create_tween().tween_property(parent, "scale", Vector2(0.95, 0.95), 0.06)
	)
	b.button_up.connect(func() -> void:
		create_tween().tween_property(parent, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	b.pressed.connect(cb)
	return b
