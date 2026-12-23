class_name BlockView
extends Control
## Glossy 3D candy/gem sliding puzzle block (1x1, 1x2, 2x1, 1x3, 2x2, L, T).
## Renders seamless unified multi-cell shapes with vertical shading, top specular
## highlight, crisp white outline shape icons, hint pulse ring, and drag lift.

const COLOR_MAP := {
	"coral": Color("#C2101A"),
	"teal": Color("#0FA58F"),
	"amber": Color("#F39A0C"),
	"indigo": Color("#1238D6"),
	"plum": Color("#A617C9"),
}
const COLOR_STOPS := {
	"coral": [Color("#FF4A3D"), Color("#C2101A"), Color("#8C0A12")],
	"teal": [Color("#2FE0C0"), Color("#0FA58F"), Color("#0A7466")],
	"amber": [Color("#FFC233"), Color("#F39A0C"), Color("#B86A05")],
	"indigo": [Color("#2F6BFF"), Color("#1238D6"), Color("#0A2394")],
	"plum": [Color("#E23BFF"), Color("#A617C9"), Color("#720A8C")],
}
const CREAM_SYM := Color("#FFF4E0")

var block_id: String = ""
var color_name: String = "coral"
var inner_color: Variant = null
var axis_lock: Variant = null
var grid_origin: Vector2i = Vector2i.ZERO
var cells: Array[Vector2i] = []
var cell_size: float = 96.0
var is_exiting: bool = false
var is_hammer_target: bool = false
var is_hint_active: bool = false
var is_dragging: bool = false

var _tween: Tween = null
var _hint_time: float = 0.0
static var _sprite_cache: Dictionary = {}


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


func _process(delta: float) -> void:
	if is_hint_active and not is_exiting:
		_hint_time += delta
		queue_redraw()


func set_dragging(active: bool) -> void:
	if is_dragging == active:
		return
	is_dragging = active
	pivot_offset = size * 0.5
	z_index = 10 if active else 0
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.04, 1.04) if active else Vector2.ONE, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	queue_redraw()


func set_hint_active(active: bool) -> void:
	is_hint_active = active
	_hint_time = 0.0
	queue_redraw()


func _update_bounds() -> void:
	var max_x := 0
	var max_y := 0
	for c in cells:
		max_x = max(max_x, c.x)
		max_y = max(max_y, c.y)
	custom_minimum_size = Vector2((max_x + 1) * cell_size, (max_y + 1) * cell_size)
	size = custom_minimum_size
	pivot_offset = size * 0.5


func contains_local_point(local_pt: Vector2) -> bool:
	for c in cells:
		var r := Rect2(Vector2(c.x, c.y) * cell_size, Vector2(cell_size, cell_size))
		if r.has_point(local_pt):
			return true
	return false


func snap_to_position(target_pos: Vector2, duration: float = 0.10) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position", target_pos, duration)


func animate_exit(delta_px: Vector2, on_done: Callable) -> void:
	is_exiting = true
	is_hint_active = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "position", position + delta_px, 0.22)
	_tween.tween_property(self, "scale", Vector2(0.86, 0.86), 0.22)
	_tween.tween_property(self, "modulate:a", 0.0, 0.20)
	_tween.chain().tween_callback(func() -> void:
		if on_done.is_valid():
			on_done.call()
	)


func animate_smash(on_done: Callable) -> void:
	is_exiting = true
	is_hint_active = false
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "scale", Vector2(1.28, 1.28), 0.16)
	_tween.tween_property(self, "modulate:a", 0.0, 0.16)
	_tween.chain().tween_callback(func() -> void:
		if on_done.is_valid():
			on_done.call()
	)


func crack_shell(new_color: String) -> void:
	color_name = new_color
	inner_color = null
	queue_redraw()


func _get_painted_sprite_tex() -> Texture2D:
	if inner_color != null or axis_lock != null:
		return null
	var n := cells.size()
	var max_x := 0
	var max_y := 0
	for c in cells:
		max_x = maxi(max_x, c.x)
		max_y = maxi(max_y, c.y)
	var path := ""
	if color_name == "coral" and n == 3 and max_x == 2 and max_y == 0:
		path = "res://assets/game/p_red.png"
	elif color_name == "indigo" and n == 3 and max_x == 2 and max_y == 0:
		path = "res://assets/game/p_blue.png"
	elif color_name == "teal" and n == 3 and max_x == 0 and max_y == 2:
		path = "res://assets/game/p_teal.png"
	elif color_name == "amber" and n == 4 and max_x == 1 and max_y == 1:
		path = "res://assets/game/p_orange.png"
	elif color_name == "plum" and n == 4 and max_x == 2 and max_y == 1:
		var has_stem := false
		for c in cells:
			if c == Vector2i(1, 1):
				has_stem = true
		if has_stem:
			path = "res://assets/game/p_purple.png"
	if path.is_empty():
		return null
	if _sprite_cache.has(path):
		return _sprite_cache[path] as Texture2D
	var tx: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_sprite_cache[path] = tx
	return tx


func _draw() -> void:
	if cells.is_empty():
		return

	var stops: Array = COLOR_STOPS.get(color_name, COLOR_STOPS["coral"])
	var c_hi: Color = stops[0]
	var c_mid: Color = stops[1]
	var c_dark: Color = stops[2]
	var pad := maxf(4.0, cell_size * 0.045)
	var radius := maxf(14.0, cell_size * 0.22)
	var inner_inset := maxf(5.0, cell_size * 0.064)

	var cell_set := {}
	for c in cells:
		cell_set[c] = true

	# 1. Soft drop shadow (deeper when dragging)
	var sh_off := 10.0 if is_dragging else 6.0
	var sh_a := 0.48 if is_dragging else 0.35
	for c in cells:
		var r := Rect2(Vector2(c.x * cell_size + pad, c.y * cell_size + pad + sh_off), Vector2(cell_size - pad * 2.0, cell_size - pad * 2.0))
		_draw_rounded_rect(r, radius, Color(0, 0, 0, sh_a))
		if cell_set.has(Vector2i(c.x + 1, c.y)):
			draw_rect(Rect2(Vector2(r.position.x + r.size.x * 0.5, r.position.y), Vector2(cell_size, r.size.y)), Color(0, 0, 0, sh_a))
		if cell_set.has(Vector2i(c.x, c.y + 1)):
			draw_rect(Rect2(Vector2(r.position.x, r.position.y + r.size.y * 0.5), Vector2(r.size.x, cell_size)), Color(0, 0, 0, sh_a))

	# 2. Layer 1: bright rim + dark bottom bevel (unified silhouette)
	for c in cells:
		var x0 := c.x * cell_size + pad
		var y0 := c.y * cell_size + pad
		var w := cell_size - pad * 2.0
		_draw_rounded_rect(Rect2(Vector2(x0, y0), Vector2(w, w)), radius, c_dark)
		if cell_set.has(Vector2i(c.x + 1, c.y)):
			draw_rect(Rect2(Vector2(x0 + w * 0.45, y0), Vector2(cell_size * 0.65, w)), c_dark)
		if cell_set.has(Vector2i(c.x, c.y + 1)):
			draw_rect(Rect2(Vector2(x0, y0 + w * 0.45), Vector2(w, cell_size * 0.65)), c_dark)
		if cell_set.has(Vector2i(c.x + 1, c.y)) and cell_set.has(Vector2i(c.x, c.y + 1)) and cell_set.has(Vector2i(c.x + 1, c.y + 1)):
			draw_rect(Rect2(Vector2(x0 + w * 0.45, y0 + w * 0.45), Vector2(cell_size * 0.65, cell_size * 0.65)), c_dark)

	# 3. Layer 2: outer highlight shell leaving bottom bevel
	for c in cells:
		var x0 := c.x * cell_size + pad
		var y0 := c.y * cell_size + pad
		var w := cell_size - pad * 2.0
		var face_h := w - (inner_inset * 0.9 if not cell_set.has(Vector2i(c.x, c.y + 1)) else 0.0)
		_draw_rounded_rect(Rect2(Vector2(x0 + 1.5, y0 + 1.5), Vector2(w - 3.0, face_h - 1.5)), radius * 0.92, c_hi.lightened(0.20))
		if cell_set.has(Vector2i(c.x + 1, c.y)):
			var ch := w - (inner_inset * 0.9 if not cell_set.has(Vector2i(c.x, c.y + 1)) and not cell_set.has(Vector2i(c.x + 1, c.y + 1)) else 0.0)
			draw_rect(Rect2(Vector2(x0 + w * 0.45, y0 + 1.5), Vector2(cell_size * 0.65, ch - 1.5)), c_hi.lightened(0.20))
		if cell_set.has(Vector2i(c.x, c.y + 1)):
			draw_rect(Rect2(Vector2(x0 + 1.5, y0 + w * 0.45), Vector2(w - 3.0, cell_size * 0.65)), c_hi.lightened(0.20))

	# 4. Layer 3: saturated glossy body face
	for c in cells:
		var x0 := c.x * cell_size + pad + inner_inset
		var y0 := c.y * cell_size + pad + inner_inset
		var w := cell_size - (pad + inner_inset) * 2.0
		var top_r := radius * 0.78
		_draw_rounded_rect(Rect2(Vector2(x0, y0), Vector2(w, w)), top_r, c_mid)
		# Upper brighter half for plump 3D gloss
		_draw_rounded_rect(Rect2(Vector2(x0, y0), Vector2(w, w * 0.56)), top_r, c_hi)
		if cell_set.has(Vector2i(c.x + 1, c.y)):
			draw_rect(Rect2(Vector2(x0 + w * 0.4, y0), Vector2(cell_size * 0.78, w)), c_mid)
			draw_rect(Rect2(Vector2(x0 + w * 0.4, y0), Vector2(cell_size * 0.78, w * 0.56)), c_hi)
		if cell_set.has(Vector2i(c.x, c.y + 1)):
			draw_rect(Rect2(Vector2(x0, y0 + w * 0.4), Vector2(w, cell_size * 0.78)), c_mid)
		if cell_set.has(Vector2i(c.x + 1, c.y)) and cell_set.has(Vector2i(c.x, c.y + 1)) and cell_set.has(Vector2i(c.x + 1, c.y + 1)):
			draw_rect(Rect2(Vector2(x0 + w * 0.4, y0 + w * 0.4), Vector2(cell_size * 0.78, cell_size * 0.78)), c_mid)

	# 5. Crisp bright outline & white top gloss line on exposed top edges
	for c in cells:
		if not cell_set.has(Vector2i(c.x, c.y - 1)):
			var hx := c.x * cell_size + pad + 18.0
			var hy := c.y * cell_size + pad + 9.0
			var hw := maxf(10.0, cell_size - (pad + 18.0) * 2.0)
			if cell_set.has(Vector2i(c.x + 1, c.y)) and not cell_set.has(Vector2i(c.x + 1, c.y - 1)):
				hw += cell_size * 0.72
			draw_line(Vector2(hx, hy), Vector2(hx + hw, hy), Color(1.0, 1.0, 1.0, 0.58), maxf(3.0, cell_size * 0.036), true)

	# 6. Cracked/ice shell rim if inner_color exists
	if inner_color != null:
		for c in cells:
			var r := Rect2(Vector2(c.x * cell_size + pad + 3.0, c.y * cell_size + pad + 3.0), Vector2(cell_size - (pad + 3.0) * 2.0, cell_size - (pad + 3.0) * 2.0))
			_draw_rounded_outline(r, radius * 0.85, Color(0.88, 0.96, 1.0, 0.65), 3.5)

	# 7. Pulsing white hint ring when Hint booster targets this block
	if is_hint_active:
		var pulse := 0.55 + 0.45 * sin(_hint_time * 8.0)
		var ring_col := Color(1.0, 0.98, 0.84, pulse)
		for c in cells:
			var rr := Rect2(Vector2(c.x * cell_size + pad - 2.0, c.y * cell_size + pad - 2.0), Vector2(cell_size - pad * 2.0 + 4.0, cell_size - pad * 2.0 + 4.0))
			_draw_rounded_outline(rr, radius + 2.0, ring_col, 5.0)

	# 8. Thick cream-white outline shape icon centered on best centroid cell (~27% of cell height)
	var center := _shape_icon_center()
	_draw_symbol(center, color_name, minf(cell_size * 0.26, 31.0), CREAM_SYM)

	# 9. Inner color core badge for layered blocks
	if inner_color != null:
		var ic: Color = COLOR_MAP.get(str(inner_color), Color.WHITE)
		var badge_pos := center + Vector2(cell_size * 0.25, cell_size * 0.23)
		draw_circle(badge_pos, cell_size * 0.13, Color.WHITE)
		draw_circle(badge_pos, cell_size * 0.095, ic)

	# 10. Axis lock indicator
	if axis_lock == "x":
		_draw_axis_arrows(center, true)
	elif axis_lock == "y":
		_draw_axis_arrows(center, false)


func _shape_icon_center() -> Vector2:
	# Pick centroid of cells; for L/T/linear shapes pick the cell closest to centroid
	var sum := Vector2.ZERO
	for c in cells:
		sum += Vector2(c.x + 0.5, c.y + 0.5)
	var avg := (sum / float(cells.size())) * cell_size
	# If centroid actually lies inside one of the cells, use exact centroid for crisp symmetry!
	if contains_local_point(avg):
		return avg
	var best_c := cells[0]
	var best_d := 999999.0
	for c in cells:
		var cp := Vector2(c.x + 0.5, c.y + 0.5) * cell_size
		var d := cp.distance_squared_to(avg)
		if d < best_d:
			best_d = d
			best_c = c
	return Vector2(best_c.x + 0.5, best_c.y + 0.5) * cell_size


func _draw_symbol(center: Vector2, p_color: String, r: float, col: Color) -> void:
	var w := maxf(5.0, cell_size * 0.068)
	var sh := Color(0.0, 0.0, 0.0, 0.28)
	var off := Vector2(0.0, 2.5)
	match p_color:
		"coral":
			draw_arc(center + off, r, 0.0, TAU, 32, sh, w + 1.5, true)
			draw_arc(center, r, 0.0, TAU, 32, col, w, true)
		"teal":
			var pts := PackedVector2Array([
				center + Vector2(0, -r),
				center + Vector2(r, 0),
				center + Vector2(0, r),
				center + Vector2(-r, 0),
				center + Vector2(0, -r),
			])
			var pts_s := PackedVector2Array()
			for p in pts:
				pts_s.append(p + off)
			draw_polyline(pts_s, sh, w + 1.5, true)
			draw_polyline(pts, col, w, true)
		"amber":
			var pts := PackedVector2Array([
				center + Vector2(0, -r * 0.95),
				center + Vector2(r * 0.98, r * 0.78),
				center + Vector2(-r * 0.98, r * 0.78),
				center + Vector2(0, -r * 0.95),
			])
			var pts_s := PackedVector2Array()
			for p in pts:
				pts_s.append(p + off)
			draw_polyline(pts_s, sh, w + 1.5, true)
			draw_polyline(pts, col, w, true)
		"indigo":
			var sq := Rect2(center - Vector2(r * 0.80, r * 0.80), Vector2(r * 1.60, r * 1.60))
			draw_rect(Rect2(sq.position + off, sq.size), sh, false, w + 1.5)
			draw_rect(sq, col, false, w)
		"plum":
			draw_line(center - Vector2(r, 0) + off, center + Vector2(r, 0) + off, sh, w + 2.0, true)
			draw_line(center - Vector2(0, r) + off, center + Vector2(0, r) + off, sh, w + 2.0, true)
			draw_line(center - Vector2(r, 0), center + Vector2(r, 0), col, w + 0.8, true)
			draw_line(center - Vector2(0, r), center + Vector2(0, r), col, w + 0.8, true)


func _draw_axis_arrows(center: Vector2, horizontal: bool) -> void:
	var col := Color(1, 1, 1, 0.82)
	var d := cell_size * 0.36
	var s := 7.0
	if horizontal:
		draw_polyline(PackedVector2Array([center + Vector2(-d + s, -s), center + Vector2(-d, 0), center + Vector2(-d + s, s)]), col, 3.0, true)
		draw_polyline(PackedVector2Array([center + Vector2(d - s, -s), center + Vector2(d, 0), center + Vector2(d - s, s)]), col, 3.0, true)
	else:
		draw_polyline(PackedVector2Array([center + Vector2(-s, -d + s), center + Vector2(0, -d), center + Vector2(s, -d + s)]), col, 3.0, true)
		draw_polyline(PackedVector2Array([center + Vector2(-s, d - s), center + Vector2(0, d), center + Vector2(s, d - s)]), col, 3.0, true)


func _draw_rounded_rect(rect: Rect2, rad: float, col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(int(rad))
	draw_style_box(sb, rect)


func _draw_rounded_outline(rect: Rect2, rad: float, col: Color, width: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = col
	sb.set_border_width_all(int(maxf(1.0, width)))
	sb.set_corner_radius_all(int(rad))
	draw_style_box(sb, rect)
