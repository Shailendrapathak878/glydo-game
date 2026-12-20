class_name BlockView
extends Control
## Visual representation of a single sliding puzzle block (1x1, 1x2, 2x1, 1x3, 2x2, L, T).

const COLOR_MAP := {
	"coral": Color("#E05A47"),
	"teal": Color("#1E9E89"),
	"amber": Color("#E8A838"),
	"indigo": Color("#4A63B8"),
	"plum": Color("#9B4D8C"),
}

var block_id: String = ""
var color_name: String = "coral"
var inner_color: Variant = null
var axis_lock: Variant = null
var grid_origin: Vector2i = Vector2i.ZERO
var cells: Array[Vector2i] = []
var cell_size: float = 96.0
var is_exiting: bool = false
var is_hammer_target: bool = false

var _tween: Tween = null


func setup(def: Dictionary, p_cell_size: float) -> void:
	block_id = str(def.get("id", "block"))
	color_name = str(def.get("color", "coral"))
	inner_color = def.get("inner_color", null)
	axis_lock = def.get("axis_lock", null)
	var orig: Array = def.get("origin", [0, 0])
	grid_origin = Vector2i(int(orig[0]), int(orig[1]))
	cells.clear()
	for c in def.get("cells", [[0, 0]]):
		cells.append(Vector2i(int(c[0]), int(c[1])))
	cell_size = p_cell_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_bounds()
	queue_redraw()


func _update_bounds() -> void:
	var max_x := 0
	var max_y := 0
	for c in cells:
		max_x = max(max_x, c.x)
		max_y = max(max_y, c.y)
	custom_minimum_size = Vector2((max_x + 1) * cell_size, (max_y + 1) * cell_size)
	size = custom_minimum_size


func contains_local_point(local_pt: Vector2) -> bool:
	for c in cells:
		var r := Rect2(Vector2(c.x, c.y) * cell_size, Vector2(cell_size, cell_size))
		if r.has_point(local_pt):
			return true
	return false


func snap_to_position(target_pos: Vector2, duration: float = 0.08) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", target_pos, duration)


func animate_exit(delta_px: Vector2, on_done: Callable) -> void:
	is_exiting = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "position", position + delta_px, 0.22)
	_tween.tween_property(self, "modulate:a", 0.0, 0.20)
	_tween.chain().tween_callback(func() -> void:
		if on_done.is_valid():
			on_done.call()
	)


func animate_smash(on_done: Callable) -> void:
	is_exiting = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "scale", Vector2(1.25, 1.25), 0.16)
	_tween.tween_property(self, "modulate:a", 0.0, 0.16)
	_tween.chain().tween_callback(func() -> void:
		if on_done.is_valid():
			on_done.call()
	)


func crack_shell(new_color: String) -> void:
	color_name = new_color
	inner_color = null
	queue_redraw()


func _draw() -> void:
	if cells.is_empty():
		return

	var base_color: Color = COLOR_MAP.get(color_name, Color("#E05A47"))
	var dark_color := base_color.darkened(0.28)
	var light_color := base_color.lightened(0.26)
	var pad := maxf(4.0, cell_size * 0.055)
	var radius := maxf(10.0, cell_size * 0.16)

	var cell_set := {}
	for c in cells:
		cell_set[c] = true

	# 1. Drop shadow
	for c in cells:
		var r := Rect2(Vector2(c.x * cell_size + pad, c.y * cell_size + pad + 5.0), Vector2(cell_size - pad * 2.0, cell_size - pad * 2.0))
		_draw_rounded_rect(r, radius, Color(0, 0, 0, 0.35))

	# 2. Main body + connectors for adjacent cells
	for c in cells:
		var x0 := c.x * cell_size + pad
		var y0 := c.y * cell_size + pad
		var w := cell_size - pad * 2.0
		var r := Rect2(Vector2(x0, y0), Vector2(w, w))
		_draw_rounded_rect(r, radius, dark_color)
		var inner_r := Rect2(Vector2(x0, y0), Vector2(w, w - 4.0))
		_draw_rounded_rect(inner_r, radius * 0.9, base_color)

		# Connect to right neighbor
		if cell_set.has(Vector2i(c.x + 1, c.y)):
			draw_rect(Rect2(Vector2(x0 + w * 0.5, y0), Vector2(cell_size, w - 4.0)), base_color)
			draw_rect(Rect2(Vector2(x0 + w * 0.5, y0 + w - 4.0), Vector2(cell_size, 4.0)), dark_color)
		# Connect to bottom neighbor
		if cell_set.has(Vector2i(c.x, c.y + 1)):
			draw_rect(Rect2(Vector2(x0, y0 + w * 0.5), Vector2(w, cell_size)), base_color)

	# 3. Gloss highlight on top-most cells
	for c in cells:
		if not cell_set.has(Vector2i(c.x, c.y - 1)):
			var hx := c.x * cell_size + pad + 6.0
			var hy := c.y * cell_size + pad + 5.0
			var hw := cell_size - (pad + 6.0) * 2.0
			_draw_rounded_rect(Rect2(Vector2(hx, hy), Vector2(hw, maxf(6.0, cell_size * 0.14))), 5.0, Color(light_color.r, light_color.g, light_color.b, 0.55))

	# 4. Cracked/ice shell rim if inner_color exists
	if inner_color != null:
		for c in cells:
			var r := Rect2(Vector2(c.x * cell_size + pad + 2.0, c.y * cell_size + pad + 2.0), Vector2(cell_size - (pad + 2.0) * 2.0, cell_size - (pad + 2.0) * 2.0))
			draw_rect(r, Color(0.88, 0.95, 1.0, 0.38), false, 3.0)

	# 5. Center symbol (using centroid cell)
	var center_cell := cells[0]
	var center := Vector2((center_cell.x + 0.5) * cell_size, (center_cell.y + 0.5) * cell_size)
	_draw_symbol(center, color_name, cell_size * 0.22, Color(1, 1, 1, 0.88))

	# 6. Inner color core badge for layered blocks
	if inner_color != null:
		var ic: Color = COLOR_MAP.get(str(inner_color), Color.WHITE)
		var badge_pos := center + Vector2(cell_size * 0.22, cell_size * 0.22)
		draw_circle(badge_pos, cell_size * 0.12, Color.WHITE)
		draw_circle(badge_pos, cell_size * 0.09, ic)

	# 7. Axis lock indicator
	if axis_lock == "x":
		_draw_axis_arrows(center, true)
	elif axis_lock == "y":
		_draw_axis_arrows(center, false)


func _draw_symbol(center: Vector2, p_color: String, r: float, col: Color) -> void:
	match p_color:
		"coral":
			draw_arc(center, r, 0.0, TAU, 24, col, 3.5, true)
		"teal":
			var pts := PackedVector2Array([
				center + Vector2(0, -r),
				center + Vector2(r, 0),
				center + Vector2(0, r),
				center + Vector2(-r, 0),
				center + Vector2(0, -r),
			])
			draw_polyline(pts, col, 3.5, true)
		"amber":
			var pts := PackedVector2Array([
				center + Vector2(0, -r),
				center + Vector2(r * 0.95, r * 0.8),
				center + Vector2(-r * 0.95, r * 0.8),
				center + Vector2(0, -r),
			])
			draw_polyline(pts, col, 3.5, true)
		"indigo":
			var sq := Rect2(center - Vector2(r * 0.8, r * 0.8), Vector2(r * 1.6, r * 1.6))
			draw_rect(sq, col, false, 3.5)
		"plum":
			draw_line(center - Vector2(r, 0), center + Vector2(r, 0), col, 4.0, true)
			draw_line(center - Vector2(0, r), center + Vector2(0, r), col, 4.0, true)


func _draw_axis_arrows(center: Vector2, horizontal: bool) -> void:
	var col := Color(1, 1, 1, 0.72)
	var d := cell_size * 0.34
	var s := 6.0
	if horizontal:
		draw_polyline(PackedVector2Array([center + Vector2(-d + s, -s), center + Vector2(-d, 0), center + Vector2(-d + s, s)]), col, 2.5)
		draw_polyline(PackedVector2Array([center + Vector2(d - s, -s), center + Vector2(d, 0), center + Vector2(d - s, s)]), col, 2.5)
	else:
		draw_polyline(PackedVector2Array([center + Vector2(-s, -d + s), center + Vector2(0, -d), center + Vector2(s, -d + s)]), col, 2.5)
		draw_polyline(PackedVector2Array([center + Vector2(-s, d - s), center + Vector2(0, d), center + Vector2(s, d - s)]), col, 2.5)


func _draw_rounded_rect(rect: Rect2, rad: float, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rad))
	draw_style_box(sb, rect)
