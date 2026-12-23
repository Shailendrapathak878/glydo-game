class_name SettingsSection
extends Control
## One framed block ("AUDIO & SOUND" ...): brown header plate with flourishes, dark body, rows added by the caller.
## All coordinates are native px of the 672x1492 target, relative to the card's top-left.

const W := 493.0
const HEADER_H := 44.0

var card: SetPanel
var _header: SetPanel

func setup(title: String, title_native_w: float, height_native: float) -> SettingsSection:
	custom_minimum_size = Vector2(SetTheme.d(W), SetTheme.d(height_native))
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_PASS
	card = SetTheme.panel(SetTheme.d(13), SetTheme.d(3), Color("2d2f50"), Color("292b49"), Color("c19457"), Color("8b5f31"))
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_header = SetTheme.panel(SetTheme.d(13), SetTheme.d(3), Color("8c5d39"), Color("6c4128"), Color("cfa466"), Color("a0703a"))
	_header.radius_bottom = 0.0
	_header.size = Vector2(SetTheme.d(W), SetTheme.d(HEADER_H))
	add_child(_header)
	var fs := SetTheme.fit_size(title, title_native_w, 800)
	var l := SetTheme.label(title, fs, SetTheme.GOLD_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 800)
	l.add_theme_color_override("font_shadow_color", Color(0.15, 0.07, 0.02, 0.7))
	l.add_theme_constant_override("shadow_offset_y", int(SetTheme.d(1.5)))
	l.size = Vector2(SetTheme.d(title_native_w + 20.0), SetTheme.d(HEADER_H))
	l.position = Vector2((SetTheme.d(W) - l.size.x) / 2.0, 0)
	_header.add_child(l)
	for side in 2:
		var f := SetTheme.image("decorations/flourish_left")
		f.flip_h = side == 1
		var gap := SetTheme.d(10)
		f.position.y = (SetTheme.d(HEADER_H) - f.size.y) / 2.0
		f.position.x = (SetTheme.d(W) / 2.0 - SetTheme.d(title_native_w) / 2.0 - gap - f.size.x) if side == 0 else (SetTheme.d(W) / 2.0 + SetTheme.d(title_native_w) / 2.0 + gap)
		_header.add_child(f)
	return self

## Row with icon + label. `cy` = centre of the row in native px below the card top.
func add_row(cy: float, icon: String, text: String, label_w: float) -> void:
	var ic := SetTheme.image("icons/" + icon)
	ic.position = Vector2(SetTheme.d(21), SetTheme.d(cy) - ic.size.y / 2.0)
	add_child(ic)
	var l := SetTheme.label(text, SetTheme.fit_size("Colorblind Symbols", 200, 700), SetTheme.CREAM, HORIZONTAL_ALIGNMENT_LEFT, 700)
	l.position = Vector2(SetTheme.d(68), SetTheme.d(cy - 22)); l.size = Vector2(SetTheme.d(260), SetTheme.d(44))
	add_child(l)

func add_toggle(cy: float) -> SettingsToggle:
	var t := SettingsToggle.new()
	t.position = Vector2(SetTheme.d(381), SetTheme.d(cy) - t.size.y / 2.0)
	add_child(t)
	return t

func add_separator(y: float) -> void:
	var c := ColorRect.new()
	c.color = Color("22234a")
	c.position = Vector2(SetTheme.d(19), SetTheme.d(y)); c.size = Vector2(SetTheme.d(455), maxf(2.0, SetTheme.d(1.4)))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
