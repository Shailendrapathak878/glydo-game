class_name SetTheme
extends RefCounted
## Look helpers for the Settings screen. N = pixels of the 672x1492 target; d() converts to the 1080-wide design space.

const S := 1080.0 / 672.0
const FONT := preload("res://settings_screen/Nunito.ttf")
const A := "res://assets/ui/settings/"
const CREAM := Color("f3e3c3")
const GOLD_TEXT := Color("f2d9a0")
const OUTLINE := Color("2a1608")

static func d(v: float) -> float:
	return v * S

static func tex(path: String) -> Texture2D:
	return load(A + path + ".png")

static func font(weight := 800) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FONT
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f

## Font size at which `sample` is `target_native` px wide in the target.
static func fit_size(sample: String, target_native: float, weight := 800) -> int:
	var w := font(weight).get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
	return int(round(100.0 * d(target_native) / w))

static func label(text: String, size: int, color := CREAM, align := HORIZONTAL_ALIGNMENT_LEFT, weight := 700, outline := 0) -> Label:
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

static func flipped(t: Texture2D, flip_h: bool, flip_v: bool) -> Texture2D:
	var img := t.get_image()
	if flip_h: img.flip_x()
	if flip_v: img.flip_y()
	return ImageTexture.create_from_image(img)

static func panel(radius: float, border: float, top: Color, bottom: Color, bt := Color("d4a45e"), bb := Color("94632b")) -> SetPanel:
	var p := SetPanel.new()
	p.radius = radius; p.border = border; p.top_color = top; p.bottom_color = bottom; p.border_top = bt; p.border_bottom = bb
	return p

## Brown plate used for buttons and the dropdown.
static func brown_button(radius: float) -> SetPanel:
	return panel(radius, d(2.5), Color("bd8b4f"), Color("8c5a33"), Color("e0b673"), Color("a8763f"))
