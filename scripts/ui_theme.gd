class_name UITheme
extends RefCounted
## Shared visual styling helpers for GLYDO's dark navy & deep purple premium mobile UI.

const BG_TOP := Color("#111633")
const BG_BOTTOM := Color("#231542")
const CARD_BG := Color("#1E2248")
const CARD_BORDER := Color("#3D4580")
const GOLD := Color("#F2C14E")
const CORAL := Color("#E05A47")
const TEAL := Color("#1E9E89")
const INDIGO := Color("#4A63B8")
const TEXT_PRIMARY := Color("#F6F7FB")
const TEXT_MUTED := Color("#A8B2D1")


static func make_panel_style(bg: Color = CARD_BG, border: Color = CARD_BORDER, radius: int = 20, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


static func style_button(btn: Button, bg: Color, radius: int = 18, font_size: int = 28) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = bg.lightened(0.25)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(radius)
	normal.shadow_color = Color(0, 0, 0, 0.35)
	normal.shadow_size = 6
	normal.shadow_offset = Vector2(0, 4)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	normal.content_margin_top = 12
	normal.content_margin_bottom = 12

	var hover := normal.duplicate()
	hover.bg_color = bg.lightened(0.08)

	var pressed := normal.duplicate()
	pressed.bg_color = bg.darkened(0.15)
	pressed.shadow_offset = Vector2(0, 1)

	var disabled := normal.duplicate()
	disabled.bg_color = Color("#2A2E45")
	disabled.border_color = Color("#3A3F5C")

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color("#777E9C"))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func make_gradient_bg() -> TextureRect:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([BG_TOP, BG_BOTTOM])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	var tr := TextureRect.new()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr
