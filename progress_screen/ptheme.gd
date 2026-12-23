class_name PTheme
extends RefCounted
## Shared look: scale helper, fonts, labels, colours. Native = pixels of the 756x1344 target
## image; design = 1080x1920 reference space (native * S).

const S := 1080.0 / 756.0
const FONT := preload("res://progress_screen/Nunito.ttf")
const GOLD_SHADER := preload("res://progress_screen/gold_text.gdshader")
const A := "res://assets/ui/progress/"

const WHITE := Color("ffffff")
const GOLD := Color("e9b866")
const GOLD_LABEL := Color("d8b27a")
const OUTLINE := Color("1b1230")

static func d(v: float) -> float:
	return v * S

static func dv(x: float, y: float) -> Vector2:
	return Vector2(x * S, y * S)

static func tex(path: String) -> Texture2D:
	return load(A + path + ".png")

static func font(weight := 800) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FONT
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f

## Font size at which `sample` is `target_native` px wide in the target design.
static func fit_size(sample: String, target_native: float, weight := 800) -> int:
	var f := font(weight)
	var w := f.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
	return int(round(100.0 * d(target_native) / w))

static func label(text: String, size: int, color := WHITE, outline := 0, align := HORIZONTAL_ALIGNMENT_LEFT, weight := 800) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", OUTLINE)
		l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func gold_gradient(l: Label, top := Color("fff0b8"), bottom := Color("e0a345")) -> void:
	var m := ShaderMaterial.new()
	m.shader = GOLD_SHADER
	m.set_shader_parameter("height", float(l.get_theme_font_size("font_size")) * 1.4)
	m.set_shader_parameter("top", Vector3(top.r, top.g, top.b))
	m.set_shader_parameter("bottom", Vector3(bottom.r, bottom.g, bottom.b))
	l.material = m

static func image(path: String, size_native := Vector2.ZERO) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.custom_minimum_size = t.texture.get_size() if size_native == Vector2.ZERO else dv(size_native.x, size_native.y)
	return t

static func spacer(h_native: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = d(h_native)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
