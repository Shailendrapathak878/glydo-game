class_name TimeUpPopup
extends Control
## "TIME'S UP!" / lose popup built from the reference mockup (756x1344).
##
## Everything is laid out in REFERENCE PIXELS (measured on the 756 px wide mockup) and scaled by
## `_s = viewport_width / 756`, so the proportions stay identical on every phone. Heights are computed
## from the content (goal rows, continue button on/off), the finished group is centered and, on very
## short screens, scaled down to fit.
##
## STATUS: written without being able to run Godot (no engine in the authoring sandbox). Treat it as a
## first draft: run it, compare against the reference and fix what differs. Procedural parts (frame,
## ribbons, goal icons) are placeholders that should be replaced by clean sprites in
## res://assets/ui/timeup/clean/ (same file names as the crops); `_tex()` prefers the clean folder.
##
## Usage:
##   var popup := TimeUpPopup.new()
##   add_child(popup)                       # it fills its parent (full rect)
##   popup.setup({"level_text": "LEVEL 12 • FAILED", "goals": [{"shape": "circle", "color": "coral", "count": 1}],
##                "can_continue": true, "continue_title": "CONTINUE (+45s)"})
##   popup.continue_pressed.connect(...)   # also restart_pressed, home_pressed

signal continue_pressed
signal restart_pressed
signal home_pressed

const REF_W := 756.0
const PANEL_W := 575.0
const OVERHANG := 168.0          # clock + banner stick out above the panel top by this much
const ASSET_DIR := "res://assets/ui/timeup/"
const CLEAN_DIR := "res://assets/ui/timeup/clean/"
const FONT_HEAVY := "res://assets/fonts/Inter-ExtraBold.otf"   # headings, buttons (OFL); falls back to the theme font
const FONT_BODY := "res://assets/fonts/Inter-Medium.otf"        # subtitles, goal rows, tip (OFL)

const C_GOLD_LIGHT := Color("#FFEFB0")
const C_GOLD := Color("#F4C34F")
const C_GOLD_DARK := Color("#C98A22")
const C_OUTLINE := Color("#4A2509")
const C_TEXT_DARK := Color("#5A2E0C")
const C_CREAM := Color("#F6E7C8")

const DEFAULTS := {
	"title": "TIME'S UP!",
	"level_text": "LEVEL 1 • FAILED",
	"headline": "OUT OF TIME!",
	"goals": [],
	"can_continue": true,
	"continue_title": "CONTINUE (+45s)",
	"continue_sub": "WATCH AD TO RESET TIMER & RESUME GAME",
	"pill_text": "RESETS TIMER • KEEPS BOARD SITUATION",
	"restart_title": "RESTART LEVEL",
	"restart_sub": "Try again from the beginning",
	"home_title": "EXIT TO HOME",
	"home_sub": "Go back to main menu",
	"tip": "Tip: Use the Freeze booster to stop the timer!",
}

const COLOR_MAP := {
	"coral": Color("#D93B3B"), "teal": Color("#17B8A6"), "amber": Color("#F2B134"),
	"indigo": Color("#4A63B8"), "plum": Color("#9A4FB5"),
}
const COLOR_FILE := {"coral": "red", "teal": "teal", "amber": "yellow", "indigo": "blue", "plum": "purple"}

var _data: Dictionary = {}
var _s := 1.0
var _group: Control
var _busy := false
var _intro_played := false
var _toast_lbl: Label = null
var _loop_tweens: Array[Tween] = []


func _kill_loops() -> void:
	for tw in _loop_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_loop_tweens.clear()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_viewport().size_changed.connect(_rebuild)
	_rebuild()


func is_open() -> bool:
	return visible


func close_popup() -> void:
	_kill_loops()
	visible = false


func show_toast(msg: String) -> void:
	if _group == null:
		return
	if _toast_lbl == null or not is_instance_valid(_toast_lbl):
		_toast_lbl = _label(msg, 22.0, C_GOLD_LIGHT, C_OUTLINE, 4.0)
		_toast_lbl.position = Vector2(20, _group.size.y / _s - 38.0) * _s
		_toast_lbl.size = Vector2(PANEL_W - 40, 34) * _s
		_group.add_child(_toast_lbl)
	else:
		_toast_lbl.text = msg
	_toast_lbl.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(_toast_lbl, "modulate:a", 0.0, 0.30)


func setup(data: Dictionary, instant: bool = false) -> void:
	_data = data
	_busy = false
	if instant:
		_intro_played = true
	else:
		_intro_played = false
	visible = true
	if is_inside_tree():
		_rebuild()


## Call with false again after a rewarded ad failed so the buttons work again.
func set_busy(value: bool) -> void:
	_busy = value


# --------------------------------------------------------------------------------------------------
# Build
# --------------------------------------------------------------------------------------------------
func _rebuild() -> void:
	_kill_loops()
	for c in get_children():
		remove_child(c)
		c.queue_free()

	var vp := get_viewport_rect().size
	_s = vp.x / REF_W
	var d: Dictionary = DEFAULTS.duplicate(true)
	d.merge(_data, true)
	var goals: Array = d["goals"]
	var can_continue: bool = d["can_continue"]

	# vertical layout in panel-relative reference pixels (matches the mockup: panel top = 0, bottom = 792)
	var wood_y := 100.0
	var wood_h := 212.0 + maxf(0.0, float(goals.size()) - 2.0) * 36.0
	var y := wood_y + wood_h + 30.0
	var cont_y := y
	if can_continue:
		y += 106.0 + 44.0
	var rest_y := y
	y += 96.0 + 24.0
	var home_y := y
	y += 96.0 + 26.0
	var tip_y := y
	y += 26.0 + 34.0
	var panel_h := y

	var scrim := ColorRect.new()
	scrim.color = Color(0, 0, 0, 0.66)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.position = Vector2.ZERO
	scrim.size = vp
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	_group = Control.new()
	_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_group.size = Vector2(PANEL_W, panel_h + OVERHANG) * _s
	_group.pivot_offset = _group.size * 0.5
	var fit := minf(1.0, vp.y * 0.97 / _group.size.y)
	_group.scale = Vector2(fit, fit)
	_group.position = (vp - _group.size) * 0.5
	add_child(_group)

	var frame := FrameDeco.new()
	frame.s = _s
	_add_p(frame, 0, 0, PANEL_W, panel_h)

	if can_continue:
		var glow := _make_glow(Color(1.0, 0.78, 0.25, 0.42))
		_add_p(glow, 10, cont_y - 60, PANEL_W - 20, 230)

	_build_wood(wood_y, wood_h, goals, d)

	if can_continue:
		var cont_t_str: String = str(d["continue_title"])
		var cont_t_px := 26.0 if cont_t_str.length() > 15 else 34.0
		var cbtn := _make_sliced_button("continue", 475.0, 106.0, cont_t_str, d["continue_sub"], cont_t_px, 14.5)
		_add_p(cbtn, 50, cont_y, 475, 106)
		cbtn.pressed.connect(func() -> void: _press(continue_pressed))
		_pulse(cbtn)
		var pill := RibbonShape.new()
		pill.kind = "point"
		pill.face_top = Color("#D4AA66")
		pill.face_bottom = Color("#B58747")
		pill.border = Color("#7A4A22")
		pill.border_w = 2.0 * _s
		_add_p(pill, 95, cont_y + 95, 400, 28)
		var pill_lbl := _label(d["pill_text"], 16.0, C_TEXT_DARK, Color(0, 0, 0, 0), 0.0)
		pill_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		pill.add_child(pill_lbl)

	var rbtn := _make_sliced_button("restart", 471.0, 96.0, d["restart_title"], d["restart_sub"], 34.0, 17.0)
	_add_p(rbtn, 52, rest_y, 471, 96)
	rbtn.pressed.connect(func() -> void: _press(restart_pressed))

	var hbtn := _make_sliced_button("exit", 471.0, 96.0, d["home_title"], d["home_sub"], 34.0, 17.0)
	_add_p(hbtn, 52, home_y, 471, 96)
	hbtn.pressed.connect(func() -> void: _press(home_pressed))

	var tip_box := HBoxContainer.new()
	tip_box.alignment = BoxContainer.ALIGNMENT_CENTER
	tip_box.add_theme_constant_override("separation", int(8.0 * _s))
	var flake := _tex("icon_snowflake")
	if flake != null:
		var fr := TextureRect.new()
		fr.texture = flake
		fr.custom_minimum_size = Vector2(26, 26) * _s
		fr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tip_box.add_child(fr)
	tip_box.add_child(_label(d["tip"], 19.0, Color("#E6E9FF"), Color("#1A1836"), 2.0, false))
	_add_p(tip_box, 20, tip_y, PANEL_W - 40, 26)

	# banner, sub-ribbon, clock (drawn last = on top of the panel top edge)
	var banner := RibbonShape.new()
	banner.kind = "tail"
	banner.tail_frac = 0.093
	banner.body_h = 112.0 * _s
	banner.sag = 14.0 * _s
	banner.tail_drop = 34.0 * _s
	banner.notch = 18.0 * _s
	banner.face_top = Color("#C48A47")
	banner.face_bottom = Color("#8E5A28")
	banner.tail_color = Color("#7B4B22")
	banner.border = Color("#F4D27A")
	banner.border_w = 4.0 * _s
	_add_p(banner, 48, -76, 497, 160)
	var title_str: String = str(d["title"])
	var title_px := 42.0 if title_str.length() > 10 else 60.0
	var title := _gold_label(title_str, title_px)
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.offset_top = 6.0 * _s
	title.offset_bottom = -(160.0 - 112.0) * _s + 6.0 * _s
	banner.add_child(title)

	var sub := RibbonShape.new()
	sub.kind = "tail"
	sub.tail_frac = 0.05
	sub.body_h = 38.0 * _s
	sub.sag = 0.0
	sub.tail_drop = 5.0 * _s
	sub.notch = 10.0 * _s
	sub.face_top = Color("#D8AE6C")
	sub.face_bottom = Color("#B98648")
	sub.tail_color = Color("#8A5A2B")
	sub.border = Color("#7A4A22")
	sub.border_w = 2.0 * _s
	_add_p(sub, 148, 25, 272, 48)
	var sub_lbl := _label(d["level_text"], 24.0, C_TEXT_DARK, Color(0, 0, 0, 0), 0.0)
	sub_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	sub_lbl.offset_bottom = -10.0 * _s
	sub.add_child(sub_lbl)

	var clock := TextureRect.new()
	clock.texture = _tex("alarm_wings")
	clock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clock.stretch_mode = TextureRect.STRETCH_SCALE
	_add_p(clock, 172, -168, 240, 118)
	_bob(clock)

	if not _intro_played:
		_intro_played = true
		_play_intro(fit)


func _build_wood(y: float, h: float, goals: Array, d: Dictionary) -> void:
	var wood := WoodPanel.new()
	wood.s = _s
	_add_p(wood, 45, y, 485, h)

	for k in [["wood_corner_tl", 0.0, -5.0], ["wood_corner_tr", 435.0, -5.0], ["wood_corner_bl", 0.0, h - 45.0], ["wood_corner_br", 435.0, h - 45.0]]:
		var t := _tex(k[0])
		if t != null:
			var tr := TextureRect.new()
			tr.texture = t
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_SCALE
			tr.position = Vector2(k[1], k[2]) * _s
			tr.size = Vector2(50, 50) * _s
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			wood.add_child(tr)

	var ch := _tex("sad_block_hourglass")
	if ch != null:
		var cr := TextureRect.new()
		cr.texture = ch
		cr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cr.stretch_mode = TextureRect.STRETCH_SCALE
		cr.position = Vector2(40.0, (h - 130.0) * 0.5) * _s
		cr.size = Vector2(150, 130) * _s
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wood.add_child(cr)

	var hl_str: String = str(d["headline"])
	var head := _gold_label(hl_str, 30.0 if hl_str.length() > 12 else 36.0)
	head.position = Vector2(203, 28) * _s
	head.size = Vector2(232, 44) * _s
	wood.add_child(head)

	if not goals.is_empty():
		var pill := RibbonShape.new()
		pill.kind = "point"
		pill.face_top = Color("#6B4A2A")
		pill.face_bottom = Color("#4C3320")
		pill.border = Color("#C9953A")
		pill.border_w = 2.0 * _s
		pill.position = Vector2(205, 78) * _s
		pill.size = Vector2(180, 30) * _s
		wood.add_child(pill)
		var pl := _label("Goal Remaining:", 20.0, C_GOLD, Color("#2A170A"), 3.0)
		pl.set_anchors_preset(Control.PRESET_FULL_RECT)
		pill.add_child(pl)

	for i in range(goals.size()):
		var g: Dictionary = goals[i]
		var shape: String = str(g.get("shape", "circle"))
		var color_name: String = str(g.get("color", "coral"))
		var count: int = int(g.get("count", 1))
		var row_y := 118.0 + float(i) * 36.0
		var icon_tex := _tex("goal_icon_%s_%s" % [shape, COLOR_FILE.get(color_name, "red")])
		if icon_tex != null:
			var ir := TextureRect.new()
			ir.texture = icon_tex
			ir.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ir.stretch_mode = TextureRect.STRETCH_SCALE
			ir.position = Vector2(201, row_y) * _s
			ir.size = Vector2(36, 32) * _s
			wood.add_child(ir)
		else:
			var gi := GoalIcon.new()
			gi.shape = shape
			gi.col = COLOR_MAP.get(color_name, Color("#D93B3B"))
			gi.position = Vector2(201, row_y) * _s
			gi.size = Vector2(36, 32) * _s
			wood.add_child(gi)
		var noun := shape.capitalize() + ("" if count == 1 else "s")
		var rl := _label("%d %s left" % [count, noun], 24.0, C_CREAM, Color("#2A170A"), 2.0, false)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		rl.position = Vector2(246, row_y - 1.0) * _s
		rl.size = Vector2(200, 34) * _s
		wood.add_child(rl)


# --------------------------------------------------------------------------------------------------
# Widgets
# --------------------------------------------------------------------------------------------------
func _make_sliced_button(prefix: String, w: float, h: float, title: String, sub: String, title_px: float, sub_px: float) -> Button:
	var btn := Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	btn.size = Vector2(w, h) * _s
	btn.custom_minimum_size = btn.size
	btn.pivot_offset = btn.size * 0.5

	var cap_l := _tex("btn_%s_cap_l" % prefix)
	var icon := _tex("btn_%s_icon" % prefix)
	var mid := _tex("btn_%s_mid" % prefix)
	var cap_r := _tex("btn_%s_cap_r" % prefix)
	if cap_l != null and icon != null and mid != null and cap_r != null:
		_slice(btn, cap_l, 0.0, 28.0, h)
		_slice(btn, icon, 28.0, 64.0, h)
		_slice(btn, mid, 92.0, w - 120.0, h)
		_slice(btn, cap_r, w - 28.0, 28.0, h)
	else:
		var p := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#343359") if prefix == "exit" else Color("#F2A828")
		sb.border_color = Color("#C98A2E")
		sb.set_border_width_all(int(3.0 * _s))
		sb.set_corner_radius_all(int(20.0 * _s))
		p.add_theme_stylebox_override("panel", sb)
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(p)

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 104.0 * _s
	col.offset_right = -26.0 * _s
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", int(-2.0 * _s))
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var on_gold := prefix != "exit"
	var title_col := C_TEXT_DARK if on_gold else C_GOLD
	var sub_col := Color("#4E2A0C") if on_gold else C_CREAM
	var tl := _label(title, title_px, title_col, Color(1, 1, 1, 0.0), 0.0)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var sl := _label(sub, sub_px, sub_col, Color(1, 1, 1, 0.0), 0.0, false)
	sl.clip_text = true
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	col.add_child(tl)
	col.add_child(sl)
	btn.add_child(col)

	btn.button_down.connect(func() -> void: _tween_scale(btn, 0.97))
	btn.button_up.connect(func() -> void: _tween_scale(btn, 1.0))
	return btn


func _slice(parent: Control, tex: Texture2D, x: float, w: float, h: float) -> void:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = Vector2(x, 0.0) * _s
	tr.size = Vector2(w, h) * _s
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


func _make_glow(c: Color) -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray([c, Color(c.r, c.g, c.b, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	tr.material = m
	return tr


func _label(text: String, px: float, col: Color, outline: Color, outline_px: float, heavy: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", int(round(px * _s)))
	l.add_theme_color_override("font_color", col)
	if outline_px > 0.0:
		l.add_theme_color_override("font_outline_color", outline)
		l.add_theme_constant_override("outline_size", int(round(outline_px * _s)))
	var f := _font(heavy)
	if f != null:
		l.add_theme_font_override("font", f)
	return l


## Fake vertical gold gradient: dark-gold copy offset 4 px below a light-gold copy, both with a dark outline.
func _gold_label(text: String, px: float) -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := _label(text, px, C_GOLD_DARK, C_OUTLINE, px * 0.13)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.offset_top = 4.0 * _s
	back.offset_bottom = 4.0 * _s
	box.add_child(back)
	var face := _label(text, px, C_GOLD_LIGHT, C_OUTLINE, px * 0.13)
	face.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_child(face)
	return box


func _font(heavy: bool) -> Font:
	var p := FONT_HEAVY if heavy else FONT_BODY
	if ResourceLoader.exists(p):
		return load(p) as Font
	return null


func _tex(asset_name: String) -> Texture2D:
	for dir in [CLEAN_DIR, ASSET_DIR]:
		var p: String = dir + asset_name + ".png"
		if ResourceLoader.exists(p):
			return load(p) as Texture2D
	return null


## Adds `node` to the group using PANEL-relative reference pixels (the panel starts OVERHANG below the group top).
func _add_p(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.position = Vector2(x, y + OVERHANG) * _s
	node.size = Vector2(w, h) * _s
	if node is Label or node is TextureRect:
		node.custom_minimum_size = node.size
	_group.add_child(node)


# --------------------------------------------------------------------------------------------------
# Behaviour and animation
# --------------------------------------------------------------------------------------------------
func _press(sig: Signal) -> void:
	if _busy:
		return
	_busy = true
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_click"):
		audio.play_click()
	sig.emit()
	get_tree().create_timer(0.6).timeout.connect(func() -> void: _busy = false)


func _tween_scale(node: Control, v: float) -> void:
	create_tween().tween_property(node, "scale", Vector2(v, v), 0.06)


func _pulse(node: Control) -> void:
	var t := create_tween().set_loops()
	t.tween_property(node, "modulate", Color(1.1, 1.06, 0.98), 0.9).set_trans(Tween.TRANS_SINE)
	t.tween_property(node, "modulate", Color(1, 1, 1), 0.9).set_trans(Tween.TRANS_SINE)
	_loop_tweens.append(t)


func _bob(node: Control) -> void:
	var y0 := node.position.y
	var t := create_tween().set_loops()
	t.tween_property(node, "position:y", y0 - 4.0 * _s, 1.1).set_trans(Tween.TRANS_SINE)
	t.tween_property(node, "position:y", y0, 1.1).set_trans(Tween.TRANS_SINE)
	_loop_tweens.append(t)


func _play_intro(fit: float) -> void:
	_group.modulate.a = 0.0
	_group.scale = Vector2(fit, fit) * 0.9
	var t := create_tween().set_parallel(true)
	t.tween_property(_group, "modulate:a", 1.0, 0.18)
	t.tween_property(_group, "scale", Vector2(fit, fit), 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --------------------------------------------------------------------------------------------------
# Procedural placeholders (replace with clean sprites from assets/ui/timeup/clean/ when available)
# --------------------------------------------------------------------------------------------------
class FrameDeco extends Control:
	var s := 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _box(r: Rect2, bg: Color, border: Color, bw: float, radius: float) -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(maxi(1, int(round(bw))))
		sb.set_corner_radius_all(int(round(radius)))
		draw_style_box(sb, r)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		_box(r, Color("#7A4F26"), Color("#F3C969"), 3.0 * s, 30.0 * s)
		_box(r.grow(-6.0 * s), Color("#A8702F"), Color("#D9A24A"), 2.0 * s, 26.0 * s)
		_box(r.grow(-17.0 * s), Color("#33241C"), Color("#C98A2E"), 2.0 * s, 20.0 * s)
		_box(r.grow(-24.0 * s), Color("#27234B"), Color("#8E6A34"), 2.0 * s, 15.0 * s)
		var dark := StyleBoxFlat.new()
		dark.bg_color = Color(0.1, 0.05, 0.12, 0.28)
		dark.corner_radius_bottom_left = int(14.0 * s)
		dark.corner_radius_bottom_right = int(14.0 * s)
		var inner := r.grow(-26.0 * s)
		draw_style_box(dark, Rect2(inner.position + Vector2(0, inner.size.y * 0.55), Vector2(inner.size.x, inner.size.y * 0.45)))
		for cx in [0, 1]:
			for cy in [0, 1]:
				_bracket(cx, cy)

	func _bracket(cx: int, cy: int) -> void:
		var sx := 1.0 if cx == 0 else -1.0
		var sy := 1.0 if cy == 0 else -1.0
		var o := Vector2(0.0 if cx == 0 else size.x, 0.0 if cy == 0 else size.y) + Vector2(sx, sy) * 7.0 * s
		var l := 72.0 * s
		var pts := PackedVector2Array([o + Vector2(0, sy * l), o, o + Vector2(sx * l, 0)])
		draw_polyline(pts, Color("#8A5A22"), 13.0 * s, true)
		draw_polyline(pts, Color("#D9A24A"), 8.0 * s, true)
		draw_polyline(pts, Color("#F3D58A"), 2.5 * s, true)
		var g := o + Vector2(sx, sy) * 20.0 * s
		draw_circle(g, 17.0 * s, Color("#8A5A22"))
		draw_circle(g, 14.0 * s, Color("#D9A24A"))
		draw_circle(g, 9.5 * s, Color("#6F5AA0"))
		draw_circle(g - Vector2(2, 2) * s, 3.2 * s, Color("#EDE6FF"))


class WoodPanel extends Control:
	var s := 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var rim := StyleBoxFlat.new()
		rim.bg_color = Color("#553C2C")
		rim.border_color = Color("#8B8890")
		rim.set_border_width_all(int(round(7.0 * s)))
		rim.set_corner_radius_all(int(round(10.0 * s)))
		draw_style_box(rim, r)
		var y := 24.0 * s
		while y < size.y - 12.0 * s:
			draw_line(Vector2(10.0 * s, y), Vector2(size.x - 10.0 * s, y), Color(0, 0, 0, 0.22), 2.0 * s)
			draw_line(Vector2(10.0 * s, y + 2.0 * s), Vector2(size.x - 10.0 * s, y + 2.0 * s), Color(1, 0.8, 0.5, 0.06), 1.0 * s)
			y += 26.0 * s


## kind "tail": arched ribbon body with folded, notched tails. kind "point": pill with pointed ends.
class RibbonShape extends Control:
	var kind := "tail"
	var tail_frac := 0.15
	var body_h := 100.0
	var sag := 0.0
	var tail_drop := 30.0
	var notch := 16.0
	var face_top := Color("#C99655")
	var face_bottom := Color("#94602C")
	var tail_color := Color("#6E4220")
	var border := Color("#F4D27A")
	var border_w := 3.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if kind == "point":
			_draw_point()
		else:
			_draw_tail()

	func _draw_point() -> void:
		var w := size.x
		var h := size.y
		var pts := PackedVector2Array([Vector2(0, h * 0.5), Vector2(h * 0.5, 0), Vector2(w - h * 0.5, 0), Vector2(w, h * 0.5), Vector2(w - h * 0.5, h), Vector2(h * 0.5, h)])
		var cols := PackedColorArray()
		for p in pts:
			cols.append(face_top.lerp(face_bottom, clampf(p.y / h, 0.0, 1.0)))
		draw_polygon(pts, cols)
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, border, border_w, true)

	func _draw_tail() -> void:
		var w := size.x
		var tw := w * tail_frac
		var x0 := tw
		var x1 := w - tw
		# tails first so the body overlaps their inner edge
		var left := PackedVector2Array([
			Vector2(0, tail_drop), Vector2(x0 + 6.0, sag + 10.0), Vector2(x0 + 6.0, body_h + sag + 10.0),
			Vector2(0, body_h + tail_drop), Vector2(notch, body_h * 0.5 + tail_drop)])
		var right := PackedVector2Array()
		for p in left:
			right.append(Vector2(w - p.x, p.y))
		for poly in [left, right]:
			draw_colored_polygon(poly, tail_color)
			var cl: PackedVector2Array = poly.duplicate()
			cl.append(poly[0])
			draw_polyline(cl, border.darkened(0.45), border_w, true)
		var n := 28
		var top := PackedVector2Array()
		var bot := PackedVector2Array()
		for i in range(n + 1):
			var t := float(i) / float(n)
			var k := pow(2.0 * t - 1.0, 2.0)
			var x := lerpf(x0, x1, t)
			top.append(Vector2(x, sag * k))
			bot.append(Vector2(x, body_h + sag * k))
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for p in top:
			pts.append(p)
			cols.append(face_top)
		for i in range(bot.size() - 1, -1, -1):
			pts.append(bot[i])
			cols.append(face_bottom)
		draw_polygon(pts, cols)
		draw_polyline(top, border, border_w, true)
		draw_polyline(bot, border, border_w, true)
		draw_line(top[0], bot[0], border, border_w, true)
		draw_line(top[n], bot[n], border, border_w, true)


class GoalIcon extends Control:
	var shape := "circle"
	var col := Color("#D93B3B")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.border_color = col.lightened(0.35)
		sb.set_border_width_all(maxi(1, int(size.y * 0.07)))
		sb.set_corner_radius_all(int(size.y * 0.22))
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var c := size * 0.5
		var u := size.y * 0.24
		var lw := maxf(2.0, size.y * 0.09)
		var white := Color.WHITE
		match shape:
			"circle":
				draw_arc(c, u, 0.0, TAU, 32, white, lw, true)
			"square":
				draw_rect(Rect2(c - Vector2(u, u), Vector2(u, u) * 2.0), white, false, lw)
			"triangle":
				draw_polyline(PackedVector2Array([c + Vector2(0, -u), c + Vector2(u, u), c + Vector2(-u, u), c + Vector2(0, -u)]), white, lw, true)
			_:
				var v := u * 1.15
				draw_polyline(PackedVector2Array([c + Vector2(0, -v), c + Vector2(v, 0), c + Vector2(0, v), c + Vector2(-v, 0), c + Vector2(0, -v)]), white, lw, true)
