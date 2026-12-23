class_name GpTheme
extends RefCounted
## Shared look for the gameplay screen. GS converts pixels of the 899x1599 target image to the
## 1080x1920 design space.

const GS := 1080.0 / 899.0
const FONT := preload("res://gameplay/Nunito.ttf")
const GOLD_SHADER := preload("res://gameplay/gold_text.gdshader")
const A := "res://assets/ui/gameplay/"

const CREAM := Color("fff1c9")
const GOLD := Color("ffd45e")
const OUTLINE := Color("1a0d05")

## Block palettes: [top, bottom, edge]
const COLORS := {
	"red": [Color("f2343a"), Color("b10f1d"), Color("5e0610")],
	"blue": [Color("3a6cf5"), Color("1630b4"), Color("0a1458")],
	"yellow": [Color("ffc531"), Color("f08c10"), Color("7a3d06")],
	"green": [Color("18dcb8"), Color("0a9784"), Color("04473f")],
	"purple": [Color("cf3ae0"), Color("8a17a8"), Color("440a56")],
}
const SYMBOL_COLOR := {"red": Color("fdeaf0"), "blue": Color("eaf1ff"), "yellow": Color("fff6d6"), "green": Color("e4fbff"), "purple": Color("fbe9ff")}

static func d(v: float) -> float:
	return v * GS

static func tex(path: String) -> Texture2D:
	return load(A + path + ".png")

static func font(weight := 800) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FONT
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f

static func fit_size(sample: String, target_native: float, weight := 800) -> int:
	var w := font(weight).get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
	return int(round(100.0 * d(target_native) / w))

static func label(text: String, size: int, color := CREAM, outline := 0, align := HORIZONTAL_ALIGNMENT_LEFT, weight := 800) -> Label:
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

static func image(path: String, scale := 1.0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size = t.texture.get_size() * scale
	t.custom_minimum_size = t.size
	return t

static func flipped(t: Texture2D, flip_h: bool, flip_v: bool, rot90 := false) -> Texture2D:
	var img := t.get_image()
	if flip_h: img.flip_x()
	if flip_v: img.flip_y()
	if rot90: img.rotate_90(CLOCKWISE)
	return ImageTexture.create_from_image(img)

static func gold_gradient(l: Label, top := Color("fff6c8"), bottom := Color("ffc24a")) -> void:
	var m := ShaderMaterial.new()
	m.shader = GOLD_SHADER
	m.set_shader_parameter("height", float(l.get_theme_font_size("font_size")) * 1.4)
	m.set_shader_parameter("top", Vector3(top.r, top.g, top.b))
	m.set_shader_parameter("bottom", Vector3(bottom.r, bottom.g, bottom.b))
	l.material = m

static func panel(radius: float, border: float, top: Color, bottom: Color) -> GpPanel:
	var p := GpPanel.new()
	p.radius = radius; p.border = border; p.top_color = top; p.bottom_color = bottom
	return p
