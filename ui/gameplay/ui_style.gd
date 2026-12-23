extends RefCounted

const GOLD = Color("f4b83a")
const BROWN = Color("3d2410")
const COLORS = {"red": Color("e5242c"), "blue": Color("1f55e0"), "yellow": Color("f6ab12"), "green": Color("12b79a"), "purple": Color("b21fc4")}

static func box(bg: Color, radius := 24, border := 5, edge := GOLD) -> StyleBoxFlat:
	var s = StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = edge
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 5)
	s.set_content_margin_all(10)
	return s

static func symbol(c: CanvasItem, kind: String, p: Vector2, r: float) -> void:
	var w = r * 0.28
	var col = Color("fff6dc")
	match kind:
		"red":
			c.draw_arc(p, r, 0, TAU, 40, col, w, true)
		"blue":
			c.draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), col, false, w)
		"yellow":
			c.draw_polyline(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, r * 0.8), p + Vector2(-r, r * 0.8), p + Vector2(0, -r)]), col, w, true)
		"green":
			c.draw_polyline(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0), p + Vector2(0, -r)]), col, w, true)
		"purple":
			c.draw_line(p - Vector2(r, 0), p + Vector2(r, 0), col, w)
			c.draw_line(p - Vector2(0, r), p + Vector2(0, r), col, w)

const ART = "res://assets/ui/gameplay/"

static func tex(path: String, margin := 40) -> StyleBoxTexture:
	var s = StyleBoxTexture.new()
	s.texture = load(ART + path + ".png")
	s.set_texture_margin_all(margin)
	s.set_content_margin_all(12)
	return s
