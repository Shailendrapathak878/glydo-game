extends Control
class_name GlydoPauseScreen
## GLYDO - Pause popup (reference-matched).
##
## Drop-in popup. Add it on top of the game scene:
##     var p := GlydoPauseScreen.show_on(self, current_level)
##     p.resume_pressed.connect(_on_resume)
##     p.restart_pressed.connect(_on_restart)
##     p.home_pressed.connect(_on_home)
##     p.settings_pressed.connect(_on_settings)
##
## Everything is built in code from the PNGs in res://assets/pause/ so the
## layout always follows the reference (672 x 1492 design space, scaled to width).
## Game logic is NOT touched here - only signals are emitted.

signal resume_pressed
signal restart_pressed
signal settings_pressed
signal home_pressed
signal sound_toggled(on: bool)
signal music_toggled(on: bool)
signal vibration_toggled(on: bool)

## Level number shown in the "LEVEL N - PAUSED" ribbon.
@export var level: int = 1:
	set(v):
		level = v
		_refresh_level_text()
## Darkness of the backdrop behind the popup (reference is lightly dimmed).
@export_range(0.0, 0.9) var dim_alpha: float = 0.35
## Pause the SceneTree while the popup is open. Turn OFF if your game already
## pauses itself when this popup is shown.
@export var pause_tree: bool = true
@export var play_open_animation: bool = true
@export var free_on_close: bool = true

# ---------------------------------------------------------------- design data
const DW := 672.0                 # reference width (design units)
const REF_H := 1492.0             # reference height
const CONTENT_TOP := 357.0        # emblem top
const CONTENT_BOTTOM := 1302.0    # panel bottom
const A := "res://assets/pause/"
const FONT_BOLD := "res://assets/fonts/glydo_bold.ttf"
const FONT_MED := "res://assets/fonts/glydo_medium.ttf"

const PANEL_POS := Vector2(90, 529)
const PANEL_SIZE := Vector2(492, 774)
const EMBLEM_POS := Vector2(226, 357)
const RIBBON_POS := Vector2(147, 470)
const SUB_POS := Vector2(221, 589)
const CLOSE_CENTER := Vector2(562, 544)
const TOGGLE_Y := 1225.0
const TOGGLE_X := [248.0, 335.0, 423.0]

# button base, top-left in design space, icon offset inside button
const BTN_X := 135.0
const BTN_Y := {"resume": 653.0, "restart": 784.0, "settings": 916.0, "home": 1048.0}
const ICON_REL := {
	"resume": Vector2(42, 26),
	"restart": Vector2(35, 23),
	"settings": Vector2(23, 24),
	"home": Vector2(33, 22),
}
const TITLE_REL_X := 114.0
const TITLE_CY := 43.0
const SUBTITLE_CY := 77.0

const COL_TITLE := Color8(252, 236, 176)
const COL_SUB := Color8(255, 247, 224)
const COL_OUTLINE := Color8(92, 52, 20, 235)
const COL_RIBBON_TXT_TOP := Color8(255, 244, 205)
const COL_SUB_TXT := Color8(74, 46, 20)
const COL_PANEL := Color8(44, 40, 72)

# ------------------------------------------------------------------- runtime
var _u := 1.0
var _ox := 0.0
var _oy := 0.0
var _font_bold: Font
var _font_med: Font
var _dim: ColorRect
var _content: Control
var _sub_label: Label
var _ribbon: Control
var _emblem: Control
var _buttons: Array[Control] = []
var _toggle_state := {"sound": true, "music": true, "vibration": true}
var _toggle_btn := {}
var _toggle_icon := {}
var _toggle_slash := {}
var _closing := false
var _idle_tween: Tween


static func show_on(host: Node, level_number: int = 1) -> GlydoPauseScreen:
	var scn: PackedScene = load("res://scenes/pause_screen.tscn")
	var p: GlydoPauseScreen = scn.instantiate()
	p.level = level_number
	host.add_child(p)
	return p


func set_toggle_states(sound_on: bool, music_on: bool, vibration_on: bool) -> void:
	_toggle_state["sound"] = sound_on
	_toggle_state["music"] = music_on
	_toggle_state["vibration"] = vibration_on
	for key in _toggle_btn.keys():
		_apply_toggle_visual(key)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font_bold = _load_font(FONT_BOLD, 0.35)
	_font_med = _load_font(FONT_MED, 0.15)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_build()
	if pause_tree:
		get_tree().paused = true
	if play_open_animation:
		_play_open()


func _exit_tree() -> void:
	if pause_tree and _closing == false and is_inside_tree():
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if _closing:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_resume()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closing:
		_on_resume()


# ------------------------------------------------------------------ building
func _on_viewport_resized() -> void:
	if _content == null:
		return
	_build()


func _compute_layout() -> void:
	var vp := get_viewport_rect().size
	var k := vp.x / DW
	var hd := vp.y / k
	var content_h := CONTENT_BOTTOM - CONTENT_TOP
	var fit := minf(1.0, (hd - 48.0) / content_h)
	_u = k * fit
	_ox = (vp.x - DW * _u) * 0.5
	var hd_fit := vp.y / _u
	var off := (hd_fit - REF_H) * 0.5
	off = clampf(off, 24.0 - CONTENT_TOP, hd_fit - 24.0 - CONTENT_BOTTOM)
	_oy = off * _u


func _pt(p: Vector2) -> Vector2:
	return Vector2(_ox + p.x * _u, _oy + p.y * _u)


func _load_font(path: String, embolden: float) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = embolden * 2.0
	return fv


func _tex(n: String) -> Texture2D:
	var path := A + n + ".png"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	push_warning("GlydoPauseScreen: missing texture " + path)
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1, 0.6))
	return ImageTexture.create_from_image(img)


func _make_img(tex: Texture2D, size_px: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size = size_px
	return tr


func _tex_design_size(tex: Texture2D) -> Vector2:
	# every PNG is stored at 2x of the design size
	return tex.get_size() * 0.5


func _label(parent: Control, text: String, rect_rel: Rect2, font_size: float, col: Color,
		font: Font, outline_px: float, outline_col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font = font
	ls.font_size = maxi(8, int(round(font_size * _u)))
	ls.font_color = col
	ls.outline_size = int(round(outline_px * _u))
	ls.outline_color = outline_col
	ls.shadow_size = 0
	l.label_settings = ls
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = rect_rel.position * _u
	l.size = rect_rel.size * _u
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	parent.add_child(l)
	return l


func _build() -> void:
	_compute_layout()
	if _idle_tween != null and _idle_tween.is_valid():
		_idle_tween.kill()
	for c in get_children():
		c.queue_free()
	_buttons.clear()
	_toggle_btn.clear()
	_toggle_icon.clear()
	_toggle_slash.clear()

	# backdrop: blocks touches to the game behind
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, dim_alpha)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	_content = Control.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.pivot_offset = _pt(PANEL_POS + PANEL_SIZE * 0.5)
	add_child(_content)

	_build_panel()
	_build_emblem_and_ribbons()
	_build_buttons()
	_build_toggles()
	_build_title_ribbon()
	_build_close()
	_refresh_level_text()


func _build_panel() -> void:
	# soft shadow + indigo interior
	var base := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_PANEL
	var r := int(round(14.0 * _u))
	sb.corner_radius_top_left = r
	sb.corner_radius_top_right = r
	sb.corner_radius_bottom_left = r
	sb.corner_radius_bottom_right = r
	sb.shadow_size = int(round(36.0 * _u))
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_offset = Vector2(0, 10.0 * _u)
	base.add_theme_stylebox_override("panel", sb)
	base.position = _pt(PANEL_POS + Vector2(3, 3))
	base.size = (PANEL_SIZE - Vector2(6, 6)) * _u
	base.mouse_filter = Control.MOUSE_FILTER_STOP
	_content.add_child(base)

	# subtle vertical gradient on the interior
	var g := Gradient.new()
	g.set_color(0, Color8(52, 48, 88, 255))
	g.set_color(1, Color8(38, 35, 64, 255))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 8
	gt.height = 256
	var gi := _make_img(gt, (PANEL_SIZE - Vector2(14, 14)) * _u)
	gi.position = _pt(PANEL_POS + Vector2(7, 7))
	gi.modulate = Color(1, 1, 1, 0.55)
	_content.add_child(gi)

	# ornate frame (9-slice, corner brackets from the reference)
	var ft := _tex("panel_frame")
	var np := NinePatchRect.new()
	np.texture = ft
	np.patch_margin_left = 156
	np.patch_margin_right = 156
	np.patch_margin_top = 156
	np.patch_margin_bottom = 156
	np.draw_center = false
	np.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	np.position = _pt(PANEL_POS)
	np.size = PANEL_SIZE * _u
	np.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(np)


func _build_emblem_and_ribbons() -> void:
	var et := _tex("emblem_pause")
	_emblem = _make_img(et, _tex_design_size(et) * _u)
	_emblem.position = _pt(EMBLEM_POS)
	_emblem.pivot_offset = _emblem.size * 0.5
	_content.add_child(_emblem)

	# thin fading lines either side of the sub ribbon (y ~ 607)
	_add_side_line(Vector2(150, 606), 78.0, true)
	_add_side_line(Vector2(447, 606), 78.0, false)

	var st := _tex("ribbon_sub")
	var sub := _make_img(st, _tex_design_size(st) * _u)
	sub.position = _pt(SUB_POS)
	_content.add_child(sub)
	_sub_label = _label(sub, "LEVEL 1 \u2022 PAUSED", Rect2(0, 0, st.get_size().x * 0.5, st.get_size().y * 0.5 - 1.0),
		21.0, COL_SUB_TXT, _font_bold, 0.0, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)


func _add_side_line(pos: Vector2, w: float, fade_left: bool) -> void:
	var g := Gradient.new()
	if fade_left:
		g.set_color(0, Color8(196, 150, 84, 0))
		g.set_color(1, Color8(196, 150, 84, 190))
	else:
		g.set_color(0, Color8(196, 150, 84, 190))
		g.set_color(1, Color8(196, 150, 84, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	gt.width = 128
	gt.height = 2
	var line := _make_img(gt, Vector2(w, 2.0) * _u)
	line.position = _pt(pos)
	_content.add_child(line)


func _build_title_ribbon() -> void:
	var rt := _tex("ribbon_paused")
	_ribbon = _make_img(rt, _tex_design_size(rt) * _u)
	_ribbon.position = _pt(RIBBON_POS)
	_content.add_child(_ribbon)
	# "PAUSED" centred on the ribbon face (reference text box x 232-440, y 488-533)
	var rect := Rect2(160.0 - RIBBON_POS.x, 478.0 - RIBBON_POS.y, 352.0, 64.0)
	_label(_ribbon, "PAUSED", rect, 52.0, COL_RIBBON_TXT_TOP, _font_bold, 3.0, Color8(104, 60, 22, 235),
		HORIZONTAL_ALIGNMENT_CENTER)


func _build_buttons() -> void:
	_make_menu_button("resume", "green", "play", "RESUME", "Continue playing", Callable(self, "_on_resume"))
	_make_menu_button("restart", "orange", "restart", "RESTART", "Try level again", Callable(self, "_on_restart"))
	_make_menu_button("settings", "blue", "settings", "SETTINGS", "Sound, music & haptics", Callable(self, "_on_settings"))
	_make_menu_button("home", "red", "home", "HOME", "Back to main menu", Callable(self, "_on_home"))


func _make_menu_button(key: String, colour: String, icon_name: String, title: String, subtitle: String, cb: Callable) -> void:
	var tex := _tex("btn_" + colour)
	var b := TextureButton.new()
	b.texture_normal = tex
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	b.focus_mode = Control.FOCUS_NONE
	b.position = _pt(Vector2(BTN_X, BTN_Y[key]))
	b.size = _tex_design_size(tex) * _u
	b.pivot_offset = b.size * 0.5
	_content.add_child(b)
	b.pressed.connect(cb)
	b.button_down.connect(_press_fx.bind(b, true))
	b.button_up.connect(_press_fx.bind(b, false))

	var it := _tex("icon_" + icon_name)
	var icon := _make_img(it, _tex_design_size(it) * _u)
	icon.position = ICON_REL[key] * _u
	b.add_child(icon)

	var bw := _tex_design_size(tex).x
	_label(b, title, Rect2(TITLE_REL_X, TITLE_CY - 28.0, bw - TITLE_REL_X - 20.0, 56.0), 37.0,
		COL_TITLE, _font_bold, 2.5, COL_OUTLINE)
	_label(b, subtitle, Rect2(TITLE_REL_X, SUBTITLE_CY - 17.0, bw - TITLE_REL_X - 20.0, 34.0), 20.5,
		COL_SUB, _font_med, 1.5, Color8(80, 44, 18, 150))
	_buttons.append(b)


func _build_toggles() -> void:
	var keys := ["sound", "music", "vibration"]
	var icons := ["sound", "music", "vibrate"]
	for i in range(3):
		var key: String = keys[i]
		var bt := _tex("toggle_base")
		var sz := _tex_design_size(bt) * _u
		var b := TextureButton.new()
		b.texture_normal = bt
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_SCALE
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		b.focus_mode = Control.FOCUS_NONE
		b.size = sz
		b.position = _pt(Vector2(TOGGLE_X[i], TOGGLE_Y)) - sz * 0.5
		b.pivot_offset = sz * 0.5
		_content.add_child(b)
		b.pressed.connect(_on_toggle.bind(key))
		b.button_down.connect(_press_fx.bind(b, true))
		b.button_up.connect(_press_fx.bind(b, false))

		var ic_size := Vector2(47, 47) * _u
		var ic := _make_img(_tex("icon_" + icons[i]), ic_size)
		ic.position = (sz - ic_size) * 0.5
		b.add_child(ic)

		var slash_shadow := Line2D.new()
		slash_shadow.points = PackedVector2Array([sz * Vector2(0.24, 0.22), sz * Vector2(0.78, 0.80)])
		slash_shadow.width = 6.5 * _u
		slash_shadow.default_color = Color(0.25, 0.1, 0.02, 0.8)
		slash_shadow.begin_cap_mode = Line2D.LINE_CAP_ROUND
		slash_shadow.end_cap_mode = Line2D.LINE_CAP_ROUND
		b.add_child(slash_shadow)
		var slash := Line2D.new()
		slash.points = PackedVector2Array([sz * Vector2(0.24, 0.20), sz * Vector2(0.78, 0.78)])
		slash.width = 4.0 * _u
		slash.default_color = Color8(255, 238, 200)
		slash.begin_cap_mode = Line2D.LINE_CAP_ROUND
		slash.end_cap_mode = Line2D.LINE_CAP_ROUND
		b.add_child(slash)

		_toggle_btn[key] = b
		_toggle_icon[key] = ic
		_toggle_slash[key] = [slash_shadow, slash]
		_apply_toggle_visual(key)


func _apply_toggle_visual(key: String) -> void:
	if not _toggle_btn.has(key):
		return
	var on: bool = _toggle_state[key]
	var b: TextureButton = _toggle_btn[key]
	b.modulate = Color(1, 1, 1, 1) if on else Color(0.62, 0.58, 0.58, 1)
	(_toggle_icon[key] as Control).modulate = Color(1, 1, 1, 1) if on else Color(1, 1, 1, 0.75)
	for s in _toggle_slash[key]:
		(s as Line2D).visible = not on


func _build_close() -> void:
	var ct := _tex("btn_close")
	var sz := _tex_design_size(ct) * _u
	var b := TextureButton.new()
	b.texture_normal = ct
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	b.focus_mode = Control.FOCUS_NONE
	b.size = sz
	b.position = _pt(CLOSE_CENTER) - sz * 0.5
	b.pivot_offset = sz * 0.5
	_content.add_child(b)
	b.pressed.connect(_on_resume)
	b.button_down.connect(_press_fx.bind(b, true))
	b.button_up.connect(_press_fx.bind(b, false))


func _refresh_level_text() -> void:
	if _sub_label != null and is_instance_valid(_sub_label):
		_sub_label.text = "LEVEL %d \u2022 PAUSED" % level


# ------------------------------------------------------------------ feedback
func _press_fx(b: Control, down: bool) -> void:
	if not is_instance_valid(b):
		return
	var t := b.create_tween()
	t.set_parallel(true)
	t.tween_property(b, "scale", Vector2(0.96, 0.96) if down else Vector2.ONE, 0.07)
	t.tween_property(b, "self_modulate", Color(0.9, 0.9, 0.9, 1) if down else Color.WHITE, 0.07)


func _play_open() -> void:
	_dim.color.a = 0.0
	_content.modulate.a = 0.0
	_content.scale = Vector2(0.9, 0.9)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(_dim, "color:a", dim_alpha, 0.2)
	t.tween_property(_content, "modulate:a", 1.0, 0.16)
	t.tween_property(_content, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# ribbon drops in, shield bounces, buttons slide up one by one
	var ry := _ribbon.position.y
	_ribbon.position.y = ry - 34.0 * _u
	t.tween_property(_ribbon, "position:y", ry, 0.34).set_delay(0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_emblem.scale = Vector2(0.7, 0.7)
	t.tween_property(_emblem, "scale", Vector2.ONE, 0.36).set_delay(0.04).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in range(_buttons.size()):
		var b := _buttons[i]
		var by := b.position.y
		b.position.y = by + 26.0 * _u
		b.modulate.a = 0.0
		var d := 0.10 + 0.06 * float(i)
		t.tween_property(b, "position:y", by, 0.24).set_delay(d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(b, "modulate:a", 1.0, 0.18).set_delay(d)
	# idle: shield breathes slightly
	_idle_tween = create_tween().set_loops()
	_idle_tween.tween_property(_emblem, "scale", Vector2(1.018, 1.018), 1.4).set_delay(0.6).set_trans(Tween.TRANS_SINE)
	_idle_tween.tween_property(_emblem, "scale", Vector2.ONE, 1.4).set_trans(Tween.TRANS_SINE)


# ------------------------------------------------------------------- actions
func _on_resume() -> void:
	_dismiss("resume_pressed")


func _on_restart() -> void:
	_dismiss("restart_pressed")


func _on_home() -> void:
	_dismiss("home_pressed")


func _on_settings() -> void:
	# the pause popup stays open under your settings popup
	settings_pressed.emit()


func _on_toggle(key: String) -> void:
	_toggle_state[key] = not _toggle_state[key]
	_apply_toggle_visual(key)
	var on: bool = _toggle_state[key]
	match key:
		"sound":
			sound_toggled.emit(on)
		"music":
			music_toggled.emit(on)
		"vibration":
			vibration_toggled.emit(on)


func _dismiss(signal_name: String) -> void:
	if _closing:
		return
	_closing = true
	for b in _buttons:
		(b as TextureButton).disabled = true
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(_content, "modulate:a", 0.0, 0.14)
	t.tween_property(_content, "scale", Vector2(0.94, 0.94), 0.14)
	t.tween_property(_dim, "color:a", 0.0, 0.14)
	await t.finished
	if pause_tree and is_inside_tree():
		get_tree().paused = false
	emit_signal(signal_name)
	if free_on_close:
		queue_free()
