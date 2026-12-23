extends Control
## Ornate GLYDO Loss / "TIME'S UP!" & "OUT OF MOVES!" popup matching REF (756x1344).
## No close X button; Back press is blocked while open so players choose an action.
## Reuses the shared ornate frame from res://assets/ui/leaderboard/panel_frame.png.

signal continue_pressed
signal restart_pressed
signal exit_pressed

const FAIL_UI := "res://assets/fail/"
const LB_UI := "res://assets/ui/leaderboard/"
const FONT_PATH := "res://assets/fonts/Poppins-ExtraBold.ttf"
const REF_W := 756.0
const CONTINUE_TIME_SEC := 45
const CONTINUE_MOVES := 5

var _font: Font
var _tex_cache: Dictionary = {}
var _built := false
var _is_open := false
var _reason := "TIME_UP"
var _continue_available := true
var _action_busy := false

# Key nodes
var _scrim: ColorRect
var _panel: Control
var _clock_img: TextureRect
var _title_lbl: Label
var _sub_lbl: Label
var _info_title_lbl: Label
var _hourglass_img: TextureRect
var _goals_vbox: VBoxContainer
var _cont_holder: Control
var _cont_img: TextureRect
var _cont_title_lbl: Label
var _cont_sub_lbl: Label
var _cont_tag_lbl: Label
var _cont_hit: Button
var _restart_holder: Control
var _exit_holder: Control
var _tip_icon: TextureRect
var _tip_lbl: Label
var _toast_lbl: Label
var _pulse_tw: Tween


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font
	get_viewport().size_changed.connect(_layout)
	_build_ui()
	_built = true
	visible = false
	_layout()


func is_open() -> bool:
	return _is_open and visible


func open(data: Dictionary, instant: bool = false) -> void:
	_is_open = true
	_action_busy = false
	_reason = str(data.get("reason", "TIME_UP"))
	var level_id := int(data.get("level", 1))
	var goals: Array = data.get("goals_remaining", [])
	var blocks_left := int(data.get("blocks_left", 0))
	_continue_available = bool(data.get("continue_available", true))

	var is_moves := (_reason == "OUT_OF_MOVES")
	_clock_img.texture = _tex(FAIL_UI + ("medallion_moves_wings.png" if is_moves else "alarm_clock_wings.png"))
	_title_lbl.text = "OUT OF MOVES!" if is_moves else "TIME'S UP!"
	_title_lbl.add_theme_font_size_override("font_size", 36 if is_moves else 46)
	_sub_lbl.text = "LEVEL %d • FAILED" % level_id
	_info_title_lbl.text = "NO MOVES LEFT!" if is_moves else "OUT OF TIME!"
	_hourglass_img.visible = not is_moves

	# Rebuild goal remaining rows (max 3 + '+N more', or 'Blocks left: N')
	for ch in _goals_vbox.get_children():
		ch.queue_free()
	if goals.is_empty():
		var bl := _make_label("Blocks left: %d" % blocks_left, 23, Color("fff3d4"), Color(0.16, 0.08, 0.02, 0.94), 4, _goals_vbox)
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	else:
		var shown := mini(3, goals.size())
		for i in range(shown):
			var g: Dictionary = goals[i]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var shape_name := str(g.get("shape", "circle"))
			var chip := TextureRect.new()
			chip.texture = _tex(FAIL_UI + "chip_goal_%s.png" % shape_name)
			chip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			chip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			chip.custom_minimum_size = Vector2(30, 30)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(chip)
			var cnt := int(g.get("count", 1))
			var pretty := _pretty_shape(shape_name, cnt)
			var rl := _make_label("%d %s left" % [cnt, pretty], 21, Color("fff4d4"), Color(0.16, 0.08, 0.02, 0.94), 4, row)
			rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_goals_vbox.add_child(row)
		if goals.size() > 3:
			var more := _make_label("+%d more" % (goals.size() - 3), 18, Color("ffd97a"), Color(0.16, 0.08, 0.02, 0.92), 3, _goals_vbox)
			more.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	# Continue button state
	_cont_hit.disabled = not _continue_available
	if _continue_available:
		_cont_img.texture = _tex(FAIL_UI + "btn_gold.png")
		_cont_title_lbl.text = ("CONTINUE (+%d Moves)" % CONTINUE_MOVES) if is_moves else ("CONTINUE (+%ds)" % CONTINUE_TIME_SEC)
		_cont_title_lbl.add_theme_font_size_override("font_size", 28 if is_moves else 34)
		_cont_title_lbl.add_theme_color_override("font_color", Color("3c1c04"))
		_cont_sub_lbl.text = "WATCH AD TO GET MORE MOVES & RESUME" if is_moves else "WATCH AD TO RESET TIMER & RESUME GAME"
		_cont_tag_lbl.text = "ADDS MOVES • KEEPS BOARD SITUATION" if is_moves else "RESETS TIMER • KEEPS BOARD SITUATION"
	else:
		_cont_img.texture = _tex(FAIL_UI + "btn_disabled.png")
		_cont_title_lbl.text = "CONTINUE (USED)"
		_cont_title_lbl.add_theme_font_size_override("font_size", 31)
		_cont_title_lbl.add_theme_color_override("font_color", Color("d8d6e4"))
		_cont_sub_lbl.text = "Already used for this attempt"
		_cont_tag_lbl.text = "TRY RESTARTING THE LEVEL"

	_tip_lbl.text = "Tip: Use Undo and Hint to save your moves!" if is_moves else "Tip: Use the Freeze booster to stop the timer!"
	_toast_lbl.modulate.a = 0.0
	visible = true
	_layout()

	if instant:
		var s := _scale_factor()
		_scrim.color.a = 0.62
		_panel.scale = Vector2(s, s)
		_panel.modulate.a = 1.0
		_start_idle_pulse()
	else:
		_play_entrance()


func close_popup() -> void:
	_is_open = false
	if _pulse_tw != null:
		_pulse_tw.kill()
	visible = false


func set_busy(busy: bool) -> void:
	_action_busy = busy
	if _cont_hit != null:
		_cont_hit.disabled = busy or not _continue_available


func show_toast(msg: String) -> void:
	if _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_lbl.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(_toast_lbl, "modulate:a", 0.0, 0.30)


func _scale_factor() -> float:
	var vp := get_viewport_rect().size
	if vp.x <= 1.0:
		return 1.0
	return vp.x / REF_W


func _pretty_shape(shape_name: String, count: int) -> String:
	var base := shape_name.capitalize()
	if base == "Plus":
		return "Plus"
	return base if count == 1 else base + "s"


func _play_entrance() -> void:
	var s := _scale_factor()
	_scrim.color.a = 0.0
	_panel.scale = Vector2(s * 0.88, s * 0.88)
	_panel.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_scrim, "color:a", 0.62, 0.20)
	tw.tween_property(_panel, "scale", Vector2(s, s), 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.20)

	# Alarm clock ring-shake ±8° x 6 oscillations
	if _clock_img != null:
		var stw := create_tween()
		for i in range(3):
			stw.tween_property(_clock_img, "rotation_degrees", 8.0, 0.055)
			stw.tween_property(_clock_img, "rotation_degrees", -8.0, 0.055)
		stw.tween_property(_clock_img, "rotation_degrees", 0.0, 0.06)

	_start_idle_pulse()


func _start_idle_pulse() -> void:
	if _pulse_tw != null:
		_pulse_tw.kill()
	if _continue_available and _cont_holder != null:
		_pulse_tw = create_tween().set_loops()
		_pulse_tw.tween_property(_cont_holder, "scale", Vector2(1.028, 1.028), 0.85).set_trans(Tween.TRANS_SINE)
		_pulse_tw.tween_property(_cont_holder, "scale", Vector2.ONE, 0.85).set_trans(Tween.TRANS_SINE)


# ------------------------------------------------------------------ UI build
func _build_ui() -> void:
	for ch in get_children():
		ch.queue_free()

	# Dim scrim blocking all board input behind popup
	_scrim = ColorRect.new()
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.color = Color(0.0, 0.0, 0.0, 0.62)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_scrim)

	# Main ornate panel (576 x 790 ref px: 76.2% W)
	_panel = Control.new()
	_panel.size = Vector2(576, 790)
	_panel.pivot_offset = _panel.size * 0.5
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var frame := NinePatchRect.new()
	frame.texture = _tex(LB_UI + "panel_frame.png")
	frame.patch_margin_left = 64
	frame.patch_margin_right = 64
	frame.patch_margin_top = 64
	frame.patch_margin_bottom = 64
	frame.size = _panel.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(frame)

	# Alarm clock with angel wings overlapping top center (~236w = 31.2% W)
	_clock_img = _make_img(FAIL_UI + "alarm_clock_wings.png", Vector2(288 - 118, -142), Vector2(236, 118), _panel)
	_clock_img.pivot_offset = Vector2(118, 59)

	# Main ribbon "TIME'S UP!" (476w = 63.0% W)
	var rib := _make_img(FAIL_UI + "ribbon_timesup.png", Vector2(288 - 242, -62), Vector2(484, 96), _panel)
	rib.stretch_mode = TextureRect.STRETCH_SCALE
	_title_lbl = _make_label("TIME'S UP!", 48, Color("fff0b4"), Color(0.24, 0.10, 0.02, 0.98), 7, rib)
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.10, 0.04, 0.0, 0.85))
	_title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_title_lbl.position = Vector2(46, 10)
	_title_lbl.size = Vector2(392, 72)

	# Sub ribbon "LEVEL N • FAILED"
	var sub_r := _make_img(FAIL_UI + "ribbon_sub.png", Vector2(288 - 150, 26), Vector2(300, 42), _panel)
	sub_r.stretch_mode = TextureRect.STRETCH_SCALE
	_sub_lbl = _make_label("LEVEL 1 • FAILED", 20, Color("ffe28a"), Color(0.18, 0.08, 0.02, 0.95), 4, sub_r)
	_sub_lbl.position = Vector2(24, 2)
	_sub_lbl.size = Vector2(252, 36)

	# Wooden plank info box (484 x 212 ref px: 64.0% W)
	var info := _make_img(FAIL_UI + "wood_plank_panel.png", Vector2(46, 100), Vector2(484, 212), _panel)
	info.stretch_mode = TextureRect.STRETCH_SCALE
	_make_img(FAIL_UI + "tile_sad.png", Vector2(24, 48), Vector2(118, 118), info)
	_hourglass_img = _make_img(FAIL_UI + "hourglass.png", Vector2(106, 98), Vector2(68, 82), info)

	_info_title_lbl = _make_label("OUT OF TIME!", 31, Color("ffd96a"), Color(0.20, 0.08, 0.02, 0.96), 5, info)
	_info_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_info_title_lbl.position = Vector2(182, 24)
	_info_title_lbl.size = Vector2(280, 40)

	var g_pill := Panel.new()
	g_pill.position = Vector2(182, 68)
	g_pill.size = Vector2(198, 30)
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color("#4a2b12")
	gsb.border_color = Color("#d8a446")
	gsb.set_border_width_all(2)
	gsb.set_corner_radius_all(12)
	g_pill.add_theme_stylebox_override("panel", gsb)
	g_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(g_pill)
	var gpl := _make_label("Goal Remaining:", 16, Color("ffe28a"), Color(0, 0, 0, 0), 0, g_pill)
	gpl.position = Vector2.ZERO
	gpl.size = g_pill.size

	_goals_vbox = VBoxContainer.new()
	_goals_vbox.position = Vector2(182, 108)
	_goals_vbox.size = Vector2(280, 92)
	_goals_vbox.add_theme_constant_override("separation", 6)
	_goals_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(_goals_vbox)

	# 1) CONTINUE button (476 x 98 ref px = 63.0% W x 13.0% W)
	_cont_holder = Control.new()
	_cont_holder.position = Vector2(50, 344)
	_cont_holder.size = Vector2(476, 98)
	_cont_holder.pivot_offset = Vector2(238, 49)
	_panel.add_child(_cont_holder)
	_cont_img = _make_img(FAIL_UI + "btn_gold.png", Vector2.ZERO, _cont_holder.size, _cont_holder)
	_cont_img.stretch_mode = TextureRect.STRETCH_SCALE
	_make_img(FAIL_UI + "icon_clapper.png", Vector2(26, 20), Vector2(58, 58), _cont_holder)
	_cont_title_lbl = _make_label("CONTINUE (+45s)", 34, Color("3c1c04"), Color(1, 0.96, 0.72, 0.65), 2, _cont_holder)
	_cont_title_lbl.position = Vector2(86, 10)
	_cont_title_lbl.size = Vector2(368, 42)
	_cont_sub_lbl = _make_label("WATCH AD TO RESET TIMER & RESUME GAME", 13, Color("5a2e08"), Color(0, 0, 0, 0), 0, _cont_holder)
	_cont_sub_lbl.position = Vector2(86, 54)
	_cont_sub_lbl.size = Vector2(368, 22)
	_cont_hit = _make_hit_btn(_cont_holder, _cont_holder.size, func() -> void:
		if _action_busy or not _continue_available:
			return
		AudioManager.play_click()
		continue_pressed.emit()
	)
	_cont_hit.name = "ContinueButton"

	# Small tag ribbon cleanly overlapping bottom edge of CONTINUE button (drawn on top!)
	var tag := Panel.new()
	tag.position = Vector2(288 - 188, 438)
	tag.size = Vector2(376, 28)
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#b88628")
	tsb.border_color = Color("#f6d272")
	tsb.set_border_width_all(2)
	tsb.set_corner_radius_all(8)
	tag.add_theme_stylebox_override("panel", tsb)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(tag)
	_cont_tag_lbl = _make_label("RESETS TIMER • KEEPS BOARD SITUATION", 13, Color("3c1c04"), Color(0, 0, 0, 0), 0, tag)
	_cont_tag_lbl.position = Vector2.ZERO
	_cont_tag_lbl.size = tag.size

	# 2) RESTART LEVEL button (476 x 98)
	_restart_holder = Control.new()
	_restart_holder.position = Vector2(50, 488)
	_restart_holder.size = Vector2(476, 98)
	_restart_holder.pivot_offset = Vector2(238, 49)
	_panel.add_child(_restart_holder)
	var r_img := _make_img(FAIL_UI + "btn_orange.png", Vector2.ZERO, _restart_holder.size, _restart_holder)
	r_img.stretch_mode = TextureRect.STRETCH_SCALE
	_make_img(FAIL_UI + "icon_restart.png", Vector2(28, 22), Vector2(54, 54), _restart_holder)
	var rt := _make_label("RESTART LEVEL", 32, Color("3c1c04"), Color(1, 0.96, 0.72, 0.55), 2, _restart_holder)
	rt.position = Vector2(88, 12)
	rt.size = Vector2(364, 44)
	var rs := _make_label("Try again from the beginning", 17, Color("5a2e08"), Color(0, 0, 0, 0), 0, _restart_holder)
	rs.position = Vector2(88, 56)
	rs.size = Vector2(364, 24)
	_make_hit_btn(_restart_holder, _restart_holder.size, func() -> void:
		if _action_busy:
			return
		_action_busy = true
		AudioManager.play_click()
		restart_pressed.emit()
	).name = "RestartButton"

	# 3) EXIT TO HOME button (476 x 98)
	_exit_holder = Control.new()
	_exit_holder.position = Vector2(50, 610)
	_exit_holder.size = Vector2(476, 98)
	_exit_holder.pivot_offset = Vector2(238, 49)
	_panel.add_child(_exit_holder)
	var e_img := _make_img(FAIL_UI + "btn_indigo.png", Vector2.ZERO, _exit_holder.size, _exit_holder)
	e_img.stretch_mode = TextureRect.STRETCH_SCALE
	_make_img(FAIL_UI + "icon_home.png", Vector2(28, 22), Vector2(54, 54), _exit_holder)
	var et := _make_label("EXIT TO HOME", 32, Color("fff4d4"), Color(0.10, 0.08, 0.22, 0.95), 4, _exit_holder)
	et.position = Vector2(88, 12)
	et.size = Vector2(364, 44)
	var es := _make_label("Go back to main menu", 17, Color("c4c8f0"), Color(0, 0, 0, 0), 0, _exit_holder)
	es.position = Vector2(88, 56)
	es.size = Vector2(364, 24)
	_make_hit_btn(_exit_holder, _exit_holder.size, func() -> void:
		if _action_busy:
			return
		_action_busy = true
		AudioManager.play_click()
		exit_pressed.emit()
	).name = "ExitButton"

	# Tip line with snowflake icon
	var tip_row := HBoxContainer.new()
	tip_row.position = Vector2(40, 728)
	tip_row.size = Vector2(496, 36)
	tip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tip_row.add_theme_constant_override("separation", 8)
	tip_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(tip_row)
	_tip_icon = TextureRect.new()
	_tip_icon.texture = _tex(FAIL_UI + "icon_snowflake.png")
	_tip_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tip_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tip_icon.custom_minimum_size = Vector2(28, 28)
	_tip_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_row.add_child(_tip_icon)
	_tip_lbl = _make_label("Tip: Use the Freeze booster to stop the timer!", 16, Color("dce2ff"), Color(0.08, 0.06, 0.16, 0.9), 3, tip_row)

	# Ad-fail toast inside popup
	_toast_lbl = _make_label("", 20, Color("ffe26a"), Color(0.14, 0.04, 0.04, 0.98), 5, _panel)
	_toast_lbl.position = Vector2(38, 766)
	_toast_lbl.size = Vector2(500, 34)
	_toast_lbl.modulate.a = 0.0


func _layout() -> void:
	if not is_inside_tree() or _panel == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = Vector2(1080, 1920)
	var s := vp.x / REF_W
	_panel.scale = Vector2(s, s)
	_panel.position = Vector2((vp.x - _panel.size.x) * 0.5, (vp.y - _panel.size.y) * 0.5 + 88.0 * s)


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


func _make_label(txt: String, fsize: int, col: Color, out_col: Color, out_sz: int, parent: Node) -> Label:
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
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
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
