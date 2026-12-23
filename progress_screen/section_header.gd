class_name SectionHeader
extends Control
## "~ TITLE ~" with gold lines on both sides. Native height 24.

func setup(title: String, sample_w_native: float, flourish: String) -> void:
	custom_minimum_size.y = PTheme.d(24)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := PTheme.label(title, PTheme.fit_size(title, sample_w_native), PTheme.GOLD, 0, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_y", 2)
	PTheme.gold_gradient(l, Color("f2c981"), Color("d9a24f"))
	add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var left := PTheme.image("decorations/" + flourish)
	var right := PTheme.image("decorations/" + flourish)
	right.flip_h = true
	add_child(left); add_child(right)
	var half_text := sample_w_native / 2.0 + 9.0
	left.position = Vector2(size.x / 2.0 - PTheme.d(half_text) - left.custom_minimum_size.x, 0)
	right.position = Vector2(size.x / 2.0 + PTheme.d(half_text), 0)
	for r in [left, right]:
		r.set_meta("half", half_text)
	_lines(true); _lines(false)
	resized.connect(_layout)
	_layout()

var _line_l: TextureRect
var _line_r: TextureRect

func _lines(is_left: bool) -> void:
	var t := TextureRect.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color("c9954f"), Color("c9954f00")] if is_left else [Color("c9954f00"), Color("c9954f")])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	if is_left:
		g.colors = PackedColorArray([Color("c9954f00"), Color("c9954f")])
	else:
		g.colors = PackedColorArray([Color("c9954f"), Color("c9954f00")])
	t.texture = gt
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	if is_left: _line_l = t
	else: _line_r = t

func _layout() -> void:
	var cx := size.x / 2.0
	var fl_w := PTheme.d(53)
	var half := PTheme.d(get_child(1).get_meta("half"))
	var h := PTheme.d(2)
	var y := size.y / 2.0 - h / 2.0
	for i in [1, 2]:
		var ch: Control = get_child(i)
		ch.position.y = (size.y - ch.custom_minimum_size.y) / 2.0
	get_child(1).position.x = cx - half - fl_w
	get_child(2).position.x = cx + half
	var margin := PTheme.d(8)
	_line_l.position = Vector2(margin, y)
	_line_l.size = Vector2(maxf(cx - half - fl_w - PTheme.d(6) - margin, 0), h)
	_line_r.position = Vector2(cx + half + fl_w + PTheme.d(6), y)
	_line_r.size = Vector2(maxf(size.x - margin - _line_r.position.x, 0), h)
