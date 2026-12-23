class_name JourneyPath
extends Control
## Dotted connector between chapter cards (drawn, no texture). Native coords relative to the row.

const DASHES := [[Vector2(129, 75), Vector2(209, 73)], [Vector2(324, 64), Vector2(399, 60)]]

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _draw() -> void:
	var col := Color("9b8e86")
	var w := PTheme.d(5.0)
	for seg in DASHES:
		var a: Vector2 = seg[0] * PTheme.S
		var b: Vector2 = seg[1] * PTheme.S
		var length := a.distance_to(b)
		var step := PTheme.d(15)
		var dash := PTheme.d(9)
		var dir := (b - a).normalized()
		var t := 0.0
		while t < length:
			var p0 := a + dir * t
			var p1 := a + dir * minf(t + dash, length)
			draw_line(p0, p1, col, w, true)
			draw_circle(p0, w / 2.0, col)
			draw_circle(p1, w / 2.0, col)
			t += step
