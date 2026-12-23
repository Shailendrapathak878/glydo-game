class_name SymbolGlyph
extends Control
## Draws one of the five block symbols (circle, square, triangle, diamond, plus) centred in this control.

var symbol := "circle": set = _set_symbol
var tint := Color("fdeaf0")

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _set_symbol(v: String) -> void:
	symbol = v
	queue_redraw()

func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size / 2.0
	var w := s * 0.17
	var sh := Color(0, 0, 0, 0.28)
	for pass_i in 2:
		var off := Vector2(0, s * 0.035) if pass_i == 0 else Vector2.ZERO
		var col := sh if pass_i == 0 else tint
		match symbol:
			"circle":
				draw_arc(c + off, s * 0.5 - w / 2.0, 0, TAU, 40, col, w, true)
			"square":
				var h := s * 0.5 - w / 2.0
				draw_rect(Rect2(c + off - Vector2(h, h), Vector2(h, h) * 2.0), col, false, w)
			"triangle":
				var r := s * 0.58
				var pts := PackedVector2Array([c + off + Vector2(0, -r * 0.82), c + off + Vector2(r * 0.88, r * 0.55), c + off + Vector2(-r * 0.88, r * 0.55), c + off + Vector2(0, -r * 0.82)])
				draw_polyline(pts, col, w * 0.85, true)
			"diamond":
				var r2 := s * 0.52
				var pd := PackedVector2Array([c + off + Vector2(0, -r2), c + off + Vector2(r2, 0), c + off + Vector2(0, r2), c + off + Vector2(-r2, 0), c + off + Vector2(0, -r2)])
				draw_polyline(pd, col, w * 0.85, true)
			"plus":
				var a := s * 0.5
				draw_line(c + off + Vector2(-a, 0), c + off + Vector2(a, 0), col, w, true)
				draw_line(c + off + Vector2(0, -a), c + off + Vector2(0, a), col, w, true)
