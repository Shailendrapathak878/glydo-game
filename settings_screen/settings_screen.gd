class_name SettingsScreen
extends Control
## The SETTINGS popup. Instance settings_screen.tscn (hidden), call open() from the gear button.
## Emits setting_changed(key, value) for sfx / music / haptic / colorblind, language_changed, closed.

signal closed
signal setting_changed(key: String, value: bool)
signal language_changed(language: String)
signal contact_support_requested
signal privacy_policy_requested

## Placeholders: set your real values (empty = the button shows a toast instead of opening anything).
@export var support_email := ""
@export var privacy_url := ""
@export var open_links := true
@export var instant := false

# panel rectangle in the 672x1492 target
const PANEL_W := 570.0
const PANEL_H := 814.0
const OVER_TOP := 114.0         # ribbon + gear stand this far above the panel
const OVER_BOTTOM := 29.0       # the CLOSE button hangs this far below the panel
const SCROLL_TOP := 68.0
const NUDGE := 32.0

var toggles := {}
var _dim: ColorRect
var _popup: Control
var _panel: Control
var _scroll: ScrollContainer
var _corners: Array[TextureRect] = []
var _banner: TextureRect
var _title: Label
var _close_x: TextureRect
var _close_btn: SetPanel
var _lang_label: Label
var _lang_list: Control
var _toast: Label
var _toast_tw: Tween
var _anim: Tween
var _is_open := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()
	resized.connect(_layout)

func is_open() -> bool:
	return _is_open

func open() -> void:
	if _is_open: return
	_is_open = true
	_load_values()
	_hide_language_list()
	visible = true
	_layout()
	_scroll.scroll_vertical = 0
	if _anim: _anim.kill()
	if instant:
		_popup.scale = Vector2.ONE; _popup.modulate.a = 1.0; _dim.modulate.a = 1.0
		return
	_popup.scale = Vector2(0.9, 0.9); _popup.modulate.a = 0.0; _dim.modulate.a = 0.0
	_anim = create_tween().set_parallel()
	_anim.tween_property(_dim, "modulate:a", 1.0, 0.2)
	_anim.tween_property(_popup, "modulate:a", 1.0, 0.18)
	_anim.tween_property(_popup, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func close() -> void:
	if not _is_open: return
	_is_open = false
	if _anim: _anim.kill()
	if instant:
		visible = false; closed.emit(); return
	_anim = create_tween().set_parallel()
	_anim.tween_property(_dim, "modulate:a", 0.0, 0.15)
	_anim.tween_property(_popup, "modulate:a", 0.0, 0.15)
	_anim.tween_property(_popup, "scale", Vector2(0.92, 0.92), 0.15).set_ease(Tween.EASE_IN)
	_anim.chain().tween_callback(func():
		visible = false
		closed.emit())

func _load_values() -> void:
	for k in toggles: toggles[k].set_on(SettingsRepository.get_bool(k), false)
	_lang_label.text = SettingsRepository.language()

# ---------------------------------------------------------------- build
func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.03, 0.09, 0.55)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim); _dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed: close())
	_popup = Control.new(); _popup.mouse_filter = Control.MOUSE_FILTER_PASS; add_child(_popup)
	_panel = SetTheme.panel(SetTheme.d(15), SetTheme.d(8), Color("272a52"), Color("1d1f3d"), Color("d2a35e"), Color("93622b"))
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.add_child(_panel)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.add_child(_scroll)
	_scroll.get_v_scroll_bar().modulate.a = 0.0
	_scroll.get_v_scroll_bar().custom_minimum_size.x = 0
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", int(SetTheme.d(39)))
	margin.add_theme_constant_override("margin_right", int(SetTheme.d(38)))
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(margin)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 0)
	margin.add_child(body)
	body.add_child(_spacer(11))

	var s1 := SettingsSection.new().setup("AUDIO & SOUND", 171, 185)
	s1.add_row(79, "speaker", "Sound Effects", 141); toggles["sfx"] = _toggle(s1, 79, "sfx")
	s1.add_separator(113)
	s1.add_row(146, "music", "Music", 60); toggles["music"] = _toggle(s1, 146, "music")
	body.add_child(s1); body.add_child(_spacer(19))
	var s2 := SettingsSection.new().setup("GAMEPLAY & ACCESSIBILITY", 290, 186)
	s2.add_row(80, "haptic", "Haptic Feedback", 150); toggles["haptic"] = _toggle(s2, 80, "haptic")
	s2.add_separator(113)
	s2.add_row(146, "colorblind", "Colorblind Symbols", 200); toggles["colorblind"] = _toggle(s2, 146, "colorblind")
	body.add_child(s2); body.add_child(_spacer(19))
	var s3 := SettingsSection.new().setup("PREFERENCES & SUPPORT", 266.5, 195)
	s3.add_row(80, "globe", "Language", 90)
	var dd := _dropdown()
	dd.position = Vector2(SetTheme.d(350), SetTheme.d(58)); dd.size = Vector2(SetTheme.d(123), SetTheme.d(44))
	s3.add_child(dd)
	s3.add_separator(115)
	s3.add_child(_support_button("mail", "Contact Support", 151, 19, 220, 52, _on_contact))
	s3.add_child(_support_button("shield", "Privacy Policy", 125, 254, 219, 64, _on_privacy))
	body.add_child(s3); body.add_child(_spacer(43))
	var ver := SetTheme.label("GLYDO v%s" % _version(), SetTheme.fit_size("GLYDO v1.0", 93.5, 700), Color("c9b08a"), HORIZONTAL_ALIGNMENT_CENTER, 700)
	ver.custom_minimum_size.y = SetTheme.d(24)
	body.add_child(ver); body.add_child(_spacer(90))

	var corner_tex := [SetTheme.tex("frames/corner_tl"), SetTheme.flipped(SetTheme.tex("frames/corner_tl"), true, false), SetTheme.tex("frames/corner_bl"), SetTheme.tex("frames/corner_br")]
	for i in 4:
		var c := TextureRect.new()
		c.texture = corner_tex[i]
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_SCALE
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.size = c.texture.get_size()
		_panel.add_child(c); _corners.append(c)

	_banner = SetTheme.image("frames/title_banner"); _popup.add_child(_banner)
	_title = SetTheme.label("SETTINGS", SetTheme.fit_size("SETTINGS", 212, 900), Color("fbe7ae"), HORIZONTAL_ALIGNMENT_CENTER, 900)
	_title.add_theme_color_override("font_shadow_color", Color("5a3410")); _title.add_theme_constant_override("shadow_offset_y", int(SetTheme.d(3)))
	SetTheme_gold(_title)
	_popup.add_child(_title)
	_close_x = SetTheme.image("buttons/close_x"); _close_x.mouse_filter = Control.MOUSE_FILTER_STOP
	_close_x.pivot_offset = _close_x.size / 2.0
	_close_x.gui_input.connect(func(e): _tap(e, _close_x, close))
	_popup.add_child(_close_x)

	_close_btn = SetTheme.panel(SetTheme.d(35), SetTheme.d(4), Color("f27a52"), Color("bd4632"), Color("e8c27a"), Color("b07a3a"))
	_close_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	var cl := SetTheme.label("CLOSE", SetTheme.fit_size("CLOSE", 86, 900), Color("fff0cf"), HORIZONTAL_ALIGNMENT_CENTER, 900, 7)
	cl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _close_btn.add_child(cl)
	_close_btn.gui_input.connect(func(e): _tap(e, _close_btn, close))
	_popup.add_child(_close_btn)

	_toast = SetTheme.label("", SetTheme.fit_size("Privacy Policy", 125, 800), Color("fff0cf"), HORIZONTAL_ALIGNMENT_CENTER, 800, 7)
	_toast.modulate.a = 0.0
	_popup.add_child(_toast)

func _version() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	return v if not v.is_empty() else "1.0"

func SetTheme_gold(l: Label) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://settings_screen/gold_text.gdshader")
	m.set_shader_parameter("height", float(l.get_theme_font_size("font_size")) * 1.4)
	m.set_shader_parameter("top", Vector3(1.0, 0.95, 0.72)); m.set_shader_parameter("bottom", Vector3(0.9, 0.66, 0.25))
	l.material = m

func _spacer(h: float) -> Control:
	var c := Control.new(); c.custom_minimum_size.y = SetTheme.d(h); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; return c

func _toggle(sec: SettingsSection, cy: float, key: String) -> SettingsToggle:
	var t := sec.add_toggle(cy)
	t.toggled.connect(func(on: bool): _on_toggled(key, on))
	return t

func _tap(e: InputEvent, node: Control, action: Callable) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: node.scale = Vector2(0.94, 0.94)
		else:
			node.scale = Vector2.ONE
			if Rect2(Vector2.ZERO, node.size).has_point(e.position): action.call()

func _support_button(icon: String, text: String, text_w: float, x: float, w: float, text_x: float, action: Callable) -> Control:
	var b := SetTheme.brown_button(SetTheme.d(12))
	b.position = Vector2(SetTheme.d(x), SetTheme.d(129)); b.size = Vector2(SetTheme.d(w), SetTheme.d(47))
	b.mouse_filter = Control.MOUSE_FILTER_STOP; b.pivot_offset = b.size / 2.0
	var ic := SetTheme.image("icons/" + icon)
	ic.position = Vector2(SetTheme.d(14 if icon == "mail" else 25), (b.size.y - ic.size.y) / 2.0); b.add_child(ic)
	var l := SetTheme.label(text, SetTheme.fit_size(text, text_w, 800), Color("fbebc7"), HORIZONTAL_ALIGNMENT_LEFT, 800)
	l.add_theme_color_override("font_shadow_color", Color(0.2, 0.1, 0.03, 0.7)); l.add_theme_constant_override("shadow_offset_y", int(SetTheme.d(1.5)))
	l.position = Vector2(SetTheme.d(text_x), 0); l.size = Vector2(SetTheme.d(w - text_x), b.size.y); b.add_child(l)
	b.gui_input.connect(func(e): _tap(e, b, action))
	return b

func _dropdown() -> Control:
	var b := SetTheme.brown_button(SetTheme.d(12))
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	_lang_label = SetTheme.label("English", SetTheme.fit_size("English", 64, 800), Color("fbebc7"), HORIZONTAL_ALIGNMENT_LEFT, 800)
	_lang_label.position = Vector2(SetTheme.d(14), 0); _lang_label.size = Vector2(SetTheme.d(90), SetTheme.d(44)); b.add_child(_lang_label)
	var arrow := Control.new(); arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.position = Vector2(SetTheme.d(100), SetTheme.d(17)); arrow.size = Vector2(SetTheme.d(14), SetTheme.d(10))
	arrow.draw.connect(func():
		arrow.draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(arrow.size.x, 0), Vector2(arrow.size.x / 2.0, arrow.size.y)]), Color("fbebc7")))
	b.add_child(arrow)
	b.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed \
				and Rect2(Vector2.ZERO, b.size).has_point(e.position):
			_toggle_language_list(b))
	return b

# ---------------------------------------------------------------- actions
func _on_toggled(key: String, on: bool) -> void:
	SettingsRepository.set_value(key, on)
	SettingsRepository.apply_audio()
	if key == "haptic" and on and OS.has_feature("mobile"):
		Input.vibrate_handheld(30)
	setting_changed.emit(key, on)

func _toggle_language_list(anchor: Control) -> void:
	if _lang_list != null:
		_hide_language_list(); return
	var rows := SettingsRepository.LANGUAGES
	var rh := SetTheme.d(40)
	_lang_list = SetTheme.panel(SetTheme.d(10), SetTheme.d(2.5), Color("2b2e58"), Color("1f2144"), Color("d2a35e"), Color("93622b"))
	_lang_list.mouse_filter = Control.MOUSE_FILTER_STOP
	_lang_list.size = Vector2(anchor.size.x + SetTheme.d(20), rh * rows.size() + SetTheme.d(10))
	_popup.add_child(_lang_list)
	var to_popup := _popup.get_global_transform().affine_inverse()
	var p: Vector2 = to_popup * anchor.get_global_position()
	_lang_list.position = Vector2(p.x + anchor.size.x - _lang_list.size.x, p.y - _lang_list.size.y - SetTheme.d(6))
	for i in rows.size():
		var l := SetTheme.label(rows[i], SetTheme.fit_size("English", 64, 800), Color("fbebc7") if rows[i] != SettingsRepository.language() else SetTheme.GOLD_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 800)
		l.position = Vector2(0, SetTheme.d(5) + rh * i); l.size = Vector2(_lang_list.size.x, rh)
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		var lang: String = rows[i]
		l.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
				select_language(lang))
		_lang_list.add_child(l)

func _hide_language_list() -> void:
	if _lang_list != null:
		_lang_list.queue_free(); _lang_list = null

func select_language(lang: String) -> void:
	SettingsRepository.set_value("language", lang)
	_lang_label.text = lang
	_hide_language_list()
	language_changed.emit(lang)

func _on_contact() -> void:
	contact_support_requested.emit()
	if not open_links: return
	if support_email.is_empty(): toast("Support e-mail not set yet"); return
	var err := OS.shell_open("mailto:%s?subject=GLYDO%%20Support" % support_email)
	if err != OK:
		DisplayServer.clipboard_set(support_email)
		toast("Copied: %s" % support_email)

func _on_privacy() -> void:
	privacy_policy_requested.emit()
	if not open_links: return
	if privacy_url.is_empty(): return
	var err := OS.shell_open(privacy_url)
	if err != OK:
		toast("Could not open browser link")

func toast(msg: String) -> void:
	_toast.text = msg
	_toast.modulate.a = 1.0
	if _toast_tw: _toast_tw.kill()
	_toast_tw = create_tween()
	_toast_tw.tween_interval(1.5)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.3)

# ---------------------------------------------------------------- layout
func _safe_insets() -> Vector2:
	if not OS.has_feature("mobile"): return Vector2.ZERO
	var sa := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.screen_get_size())
	if win.x <= 0 or win.y <= 0: return Vector2.ZERO
	return Vector2(sa.position.y / win.y * size.y, (win.y - sa.end.y) / win.y * size.y)

func _layout() -> void:
	if _popup == null: return
	var vp := size
	var inset := _safe_insets()
	var pw := SetTheme.d(PANEL_W)
	var margin := SetTheme.d(14)
	var avail := vp.y - inset.x - inset.y - margin * 2.0
	var ot := SetTheme.d(OVER_TOP); var ob := SetTheme.d(OVER_BOTTOM)
	var ph := minf(SetTheme.d(PANEL_H), maxf(avail - ot - ob, SetTheme.d(500)))
	var assembly := ph + ot + ob
	var top := (vp.y - assembly) / 2.0 + NUDGE
	top = clampf(top, inset.x + margin, maxf(vp.y - inset.y - margin - assembly, inset.x + margin))
	_popup.size = Vector2(pw, ph)
	_popup.position = Vector2((vp.x - pw) / 2.0, top + ot)
	_popup.pivot_offset = _popup.size / 2.0
	_panel.position = Vector2.ZERO; _panel.size = Vector2(pw, ph)
	_scroll.position = Vector2(0, SetTheme.d(SCROLL_TOP)); _scroll.size = Vector2(pw, ph - SetTheme.d(SCROLL_TOP) - SetTheme.d(10))
	var L := SetAssetLayout.NATIVE
	var tl: Rect2 = L["frames/corner_tl"]; var bl: Rect2 = L["frames/corner_bl"]; var br: Rect2 = L["frames/corner_br"]
	_corners[0].position = Vector2(SetTheme.d(tl.position.x - 50.0), SetTheme.d(tl.position.y - 402.0))
	_corners[1].position = Vector2(pw - _corners[0].position.x - _corners[1].size.x, _corners[0].position.y)
	_corners[2].position = Vector2(SetTheme.d(bl.position.x - 50.0), ph - SetTheme.d(1216.0 - bl.position.y))
	_corners[3].position = Vector2(pw - SetTheme.d(620.0 - br.position.x), ph - SetTheme.d(1216.0 - br.position.y))
	var bn: Rect2 = L["frames/title_banner"]
	_banner.position = Vector2(SetTheme.d(bn.position.x - 50.0), SetTheme.d(bn.position.y - 402.0)); _banner.size = _banner.custom_minimum_size
	_title.size = Vector2(SetTheme.d(240), SetTheme.d(52)); _title.position = Vector2(SetTheme.d(221 - 50.0 - 14.0), SetTheme.d(372.0 - 402.0 - 2.0))
	var cx: Rect2 = L["buttons/close_x"]
	_close_x.position = Vector2(SetTheme.d(cx.position.x - 50.0), SetTheme.d(cx.position.y - 402.0)); _close_x.size = _close_x.custom_minimum_size
	_close_x.pivot_offset = _close_x.size / 2.0
	_close_btn.size = Vector2(SetTheme.d(248), SetTheme.d(71)); _close_btn.pivot_offset = _close_btn.size / 2.0
	_close_btn.position = Vector2((pw - _close_btn.size.x) / 2.0 + SetTheme.d(0.0), ph + SetTheme.d(OVER_BOTTOM) - _close_btn.size.y)
	_toast.size = Vector2(pw, SetTheme.d(50)); _toast.position = Vector2(0, ph - SetTheme.d(130))
