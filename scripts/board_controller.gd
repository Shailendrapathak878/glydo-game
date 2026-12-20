class_name BoardController
extends Control
## Core puzzle board controller: grid state, drag/touch axis-lock, collision clamping,
## gate matching, exit animation, timer, boosters, and tutorial hand.

signal move_made(moves: int)
signal blocks_changed(remaining: int)
signal timer_updated(seconds_left: int)
signal level_won(stats: Dictionary)
signal level_lost(reason: String)
signal hammer_mode_changed(active: bool)
signal freeze_changed(seconds_left: float)

const AXIS_LOCK_THRESHOLD := 10.0
const COLOR_MAP := {
	"coral": Color("#E05A47"),
	"teal": Color("#1E9E89"),
	"amber": Color("#E8A838"),
	"indigo": Color("#4A63B8"),
	"plum": Color("#9B4D8C"),
}

var grid_width: int = 4
var grid_height: int = 4
var cell_size: float = 96.0
var board_origin_px: Vector2 = Vector2.ZERO

var pillars: Array[Vector2i] = []
var gates: Array[Dictionary] = []
var blocks: Array[BlockView] = []

var moves_count: int = 0
var par_moves: int = 1
var time_limit: int = 0
var time_remaining: float = 0.0
var is_paused: bool = false
var is_finished: bool = false
var freeze_remaining: float = 0.0
var time_up_uses: int = 0
var hammer_mode: bool = false
var max_moves_limit: int = -1

# Drag state
var _dragging_block: BlockView = null
var _drag_start_px: Vector2 = Vector2.ZERO
var _drag_block_start_px: Vector2 = Vector2.ZERO
var _drag_axis: String = "" # "", "x", "y"
var _drag_min_offset: float = 0.0
var _drag_max_offset: float = 0.0
var _drag_start_grid: Vector2i = Vector2i.ZERO
var _collided_this_drag: bool = false

# Tutorial hand (level 1 only)
var _show_tutorial: bool = false
var _tutorial_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_recompute_layout)


func load_level(level_data: Dictionary, p_max_moves_limit: int = -1) -> void:
	for b in blocks:
		if is_instance_valid(b):
			b.queue_free()
	blocks.clear()
	pillars.clear()
	gates.clear()

	grid_width = int(level_data.get("width", 4))
	grid_height = int(level_data.get("height", 4))
	par_moves = int(level_data.get("par_moves", 1))
	time_limit = int(level_data.get("time_limit", 0))
	time_remaining = float(time_limit)
	moves_count = 0
	is_paused = false
	is_finished = false
	freeze_remaining = 0.0
	time_up_uses = 0
	hammer_mode = false
	max_moves_limit = p_max_moves_limit
	_dragging_block = null
	_show_tutorial = (int(level_data.get("id", 0)) == 1 and bool(level_data.get("show_tutorial", true)))
	_tutorial_time = 0.0

	for p in level_data.get("pillars", []):
		pillars.append(Vector2i(int(p[0]), int(p[1])))

	for g in level_data.get("gates", []):
		var gd: Dictionary = g.duplicate(true)
		gd["uses"] = 0
		gates.append(gd)

	_recompute_layout()

	for b_def in level_data.get("blocks", []):
		var bv := BlockView.new()
		add_child(bv)
		bv.setup(b_def, cell_size)
		bv.position = _grid_to_px(bv.grid_origin)
		blocks.append(bv)

	move_made.emit(moves_count)
	blocks_changed.emit(blocks.size())
	timer_updated.emit(int(ceilf(time_remaining)))
	queue_redraw()


func _recompute_layout() -> void:
	var top_safe := 230.0
	var bottom_safe := 150.0
	var avail_w := maxf(320.0, size.x - 64.0)
	var avail_h := maxf(320.0, size.y - top_safe - bottom_safe)
	cell_size = floorf(minf(avail_w / float(grid_width), avail_h / float(grid_height)))
	var board_px := Vector2(grid_width * cell_size, grid_height * cell_size)
	var usable_center_y := top_safe + (size.y - top_safe - bottom_safe) * 0.5
	board_origin_px = Vector2((size.x - board_px.x) * 0.5, usable_center_y - board_px.y * 0.5).floor()

	for b in blocks:
		if is_instance_valid(b) and not b.is_exiting:
			b.cell_size = cell_size
			b._update_bounds()
			b.position = _grid_to_px(b.grid_origin)
			b.queue_redraw()
	queue_redraw()


func _process(delta: float) -> void:
	if _show_tutorial and not is_paused and not is_finished:
		_tutorial_time += delta
		queue_redraw()

	if is_paused or is_finished:
		return

	if freeze_remaining > 0.0:
		freeze_remaining = maxf(0.0, freeze_remaining - delta)
		freeze_changed.emit(freeze_remaining)
		return

	if time_limit > 0:
		var prev_sec := int(ceilf(time_remaining))
		time_remaining = maxf(0.0, time_remaining - delta)
		var new_sec := int(ceilf(time_remaining))
		if new_sec != prev_sec:
			timer_updated.emit(new_sec)
		if time_remaining <= 0.0:
			is_finished = true
			level_lost.emit("Time's Up!")


func set_paused(paused: bool) -> void:
	is_paused = paused


func add_extra_time(seconds: int = 30) -> bool:
	if time_up_uses >= 2:
		return false
	time_up_uses += 1
	time_remaining += float(seconds)
	if time_limit == 0:
		time_limit = seconds
	is_finished = false
	timer_updated.emit(int(ceilf(time_remaining)))
	return true


func activate_freeze(seconds: float = 15.0) -> void:
	freeze_remaining = seconds
	freeze_changed.emit(freeze_remaining)


func toggle_hammer_mode(active: bool) -> void:
	hammer_mode = active
	hammer_mode_changed.emit(hammer_mode)


func _gui_input(event: InputEvent) -> void:
	if is_paused or is_finished:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_pointer_down(mb.position)
			else:
				_on_pointer_up()
	elif event is InputEventMouseMotion:
		if _dragging_block != null:
			_on_pointer_move((event as InputEventMouseMotion).position)
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_on_pointer_down(st.position)
		else:
			_on_pointer_up()
	elif event is InputEventScreenDrag:
		if _dragging_block != null:
			_on_pointer_move((event as InputEventScreenDrag).position)


func _on_pointer_down(pos: Vector2) -> void:
	var hit := _find_block_at(pos)
	if hit == null or hit.is_exiting:
		return

	if hammer_mode:
		hammer_mode = false
		hammer_mode_changed.emit(false)
		_play_sfx("play_crack")
		_remove_block_after_smash(hit)
		return

	_dragging_block = hit
	_drag_start_px = pos
	_drag_block_start_px = hit.position
	_drag_start_grid = hit.grid_origin
	_drag_axis = ""
	_collided_this_drag = false
	_show_tutorial = false

	# If block has an axis lock, pre-lock immediately
	if hit.axis_lock == "x" or hit.axis_lock == "y":
		_drag_axis = str(hit.axis_lock)
		_compute_slide_bounds(hit, _drag_axis)


func _on_pointer_move(pos: Vector2) -> void:
	if _dragging_block == null:
		return

	var delta := pos - _drag_start_px
	if _drag_axis.is_empty():
		if delta.length() < AXIS_LOCK_THRESHOLD:
			return
		_drag_axis = "x" if absf(delta.x) >= absf(delta.y) else "y"
		if _dragging_block.axis_lock != null and str(_dragging_block.axis_lock) != _drag_axis:
			_drag_axis = str(_dragging_block.axis_lock)
		_compute_slide_bounds(_dragging_block, _drag_axis)

	if _drag_axis == "x":
		var raw := delta.x
		var clamped := clampf(raw, _drag_min_offset, _drag_max_offset)
		if absf(raw - clamped) > 4.0 and not _collided_this_drag:
			_collided_this_drag = true
			_play_sfx("play_collide")
		_dragging_block.position = Vector2(_drag_block_start_px.x + clamped, _drag_block_start_px.y)
	else:
		var raw := delta.y
		var clamped := clampf(raw, _drag_min_offset, _drag_max_offset)
		if absf(raw - clamped) > 4.0 and not _collided_this_drag:
			_collided_this_drag = true
			_play_sfx("play_collide")
		_dragging_block.position = Vector2(_drag_block_start_px.x, _drag_block_start_px.y + clamped)


func _on_pointer_up() -> void:
	if _dragging_block == null:
		return

	var block := _dragging_block
	_dragging_block = null

	var offset_px := block.position - board_origin_px
	var new_grid := Vector2i(roundi(offset_px.x / cell_size), roundi(offset_px.y / cell_size))
	var moved := (new_grid != _drag_start_grid)
	block.grid_origin = new_grid

	# Check if block is at a matching gate and can exit
	var matching_gate := _find_matching_exit_gate(block)
	if not matching_gate.is_empty():
		moves_count += 1
		move_made.emit(moves_count)
		_handle_gate_exit(block, matching_gate)
		return

	if moved:
		moves_count += 1
		move_made.emit(moves_count)
		_play_sfx("play_slide")

	block.snap_to_position(_grid_to_px(new_grid), 0.08)
	_check_move_limit()


func _compute_slide_bounds(block: BlockView, axis: String) -> void:
	var other_occ := _get_occupied_set(block)
	var min_steps := 0
	var max_steps := 0

	if axis == "x":
		while _can_place_block(block, block.grid_origin + Vector2i(min_steps - 1, 0), other_occ):
			min_steps -= 1
		while _can_place_block(block, block.grid_origin + Vector2i(max_steps + 1, 0), other_occ):
			max_steps += 1
	else:
		while _can_place_block(block, block.grid_origin + Vector2i(0, min_steps - 1), other_occ):
			min_steps -= 1
		while _can_place_block(block, block.grid_origin + Vector2i(0, max_steps + 1), other_occ):
			max_steps += 1

	_drag_min_offset = float(min_steps) * cell_size
	_drag_max_offset = float(max_steps) * cell_size


func _can_place_block(block: BlockView, origin: Vector2i, other_occ: Dictionary) -> bool:
	for c in block.cells:
		var wx := origin.x + c.x
		var wy := origin.y + c.y
		if wx < 0 or wx >= grid_width or wy < 0 or wy >= grid_height:
			return false
		if other_occ.has(Vector2i(wx, wy)):
			return false
	return true


func _get_occupied_set(exclude: BlockView) -> Dictionary:
	var occ := {}
	for p in pillars:
		occ[p] = true
	for b in blocks:
		if b == exclude or not is_instance_valid(b) or b.is_exiting:
			continue
		for c in b.cells:
			occ[b.grid_origin + c] = true
	return occ


func _gate_active_color(g: Dictionary) -> String:
	var sw: Variant = g.get("switch_color", null)
	var sw_after := int(g.get("switch_after", 0))
	if sw != null and sw_after > 0 and int(g.get("uses", 0)) >= sw_after:
		return str(sw)
	return str(g["color"])


func _find_matching_exit_gate(block: BlockView) -> Dictionary:
	for g in gates:
		if _gate_active_color(g) != block.color_name:
			continue
		var side := str(g["side"])
		var start := int(g["start"])
		var length := int(g["length"])

		# Block must be flush with the gate boundary and fit completely within gate span
		if side == "left":
			var min_x := 999
			var fits := true
			for c in block.cells:
				var wx := block.grid_origin.x + c.x
				var wy := block.grid_origin.y + c.y
				min_x = mini(min_x, wx)
				if wy < start or wy >= start + length:
					fits = false
					break
			if fits and min_x == 0:
				return g
		elif side == "right":
			var max_x := -1
			var fits := true
			for c in block.cells:
				var wx := block.grid_origin.x + c.x
				var wy := block.grid_origin.y + c.y
				max_x = maxi(max_x, wx)
				if wy < start or wy >= start + length:
					fits = false
					break
			if fits and max_x == grid_width - 1:
				return g
		elif side == "top":
			var min_y := 999
			var fits := true
			for c in block.cells:
				var wx := block.grid_origin.x + c.x
				var wy := block.grid_origin.y + c.y
				min_y = mini(min_y, wy)
				if wx < start or wx >= start + length:
					fits = false
					break
			if fits and min_y == 0:
				return g
		elif side == "bottom":
			var max_y := -1
			var fits := true
			for c in block.cells:
				var wx := block.grid_origin.x + c.x
				var wy := block.grid_origin.y + c.y
				max_y = maxi(max_y, wy)
				if wx < start or wx >= start + length:
					fits = false
					break
			if fits and max_y == grid_height - 1:
				return g
	return {}


func _handle_gate_exit(block: BlockView, gate: Dictionary) -> void:
	gate["uses"] = int(gate.get("uses", 0)) + 1

	if block.inner_color != null:
		# Cracked shell breaks -> reveals inner color, stays on board!
		var next_col := str(block.inner_color)
		block.crack_shell(next_col)
		block.snap_to_position(_grid_to_px(block.grid_origin), 0.08)
		_play_sfx("play_crack")
		queue_redraw()
		_check_move_limit()
		return

	_play_sfx("play_gate_exit")
	var dir_px := Vector2.ZERO
	var side := str(gate["side"])
	if side == "left":
		dir_px = Vector2(-cell_size * 2.2, 0)
	elif side == "right":
		dir_px = Vector2(cell_size * 2.2, 0)
	elif side == "top":
		dir_px = Vector2(0, -cell_size * 2.2)
	elif side == "bottom":
		dir_px = Vector2(0, cell_size * 2.2)

	block.animate_exit(dir_px, func() -> void:
		blocks.erase(block)
		if is_instance_valid(block):
			block.queue_free()
		blocks_changed.emit(blocks.size())
		queue_redraw()
		_check_win_or_limit()
	)


func _remove_block_after_smash(block: BlockView) -> void:
	block.animate_smash(func() -> void:
		blocks.erase(block)
		if is_instance_valid(block):
			block.queue_free()
		blocks_changed.emit(blocks.size())
		_check_win_or_limit()
	)


func _check_win_or_limit() -> void:
	if blocks.is_empty() and not is_finished:
		is_finished = true
		_play_sfx("play_win")
		level_won.emit({
			"moves": moves_count,
			"par_moves": par_moves,
			"time_remaining": int(ceilf(time_remaining)),
		})
	else:
		_check_move_limit()


func _check_move_limit() -> void:
	if max_moves_limit > 0 and moves_count >= max_moves_limit and not blocks.is_empty() and not is_finished:
		is_finished = true
		level_lost.emit("Out of Moves!")


func _find_block_at(pos: Vector2) -> BlockView:
	for i in range(blocks.size() - 1, -1, -1):
		var b := blocks[i]
		if is_instance_valid(b) and not b.is_exiting:
			if b.contains_local_point(pos - b.position):
				return b
	return null


func _grid_to_px(grid_pos: Vector2i) -> Vector2:
	return board_origin_px + Vector2(grid_pos.x * cell_size, grid_pos.y * cell_size)


func _draw() -> void:
	var board_px := Vector2(grid_width * cell_size, grid_height * cell_size)
	var frame_pad := 18.0
	var active_theme := _get_active_theme()

	var frame_col := Color("#5C3B24")
	var tray_col := Color("#231915")
	var cell_col := Color("#2F221C")
	if active_theme == "royal_indigo":
		frame_col = Color("#2C3566")
		tray_col = Color("#13172E")
		cell_col = Color("#1D2345")
	elif active_theme == "obsidian_gold":
		frame_col = Color("#26262C")
		tray_col = Color("#121216")
		cell_col = Color("#1E1E24")

	# 1. Outer wooden/themed frame with brass rim
	var outer := Rect2(board_origin_px - Vector2(frame_pad, frame_pad), board_px + Vector2(frame_pad * 2.0, frame_pad * 2.0))
	_draw_box(outer, 24, frame_col, Color("#D4A64A"), 3)

	# 2. Inner recessed board tray
	var inner := Rect2(board_origin_px - Vector2(4, 4), board_px + Vector2(8, 8))
	_draw_box(inner, 12, tray_col, Color(0, 0, 0, 0.5), 1)

	# 3. Grid cells
	for y in range(grid_height):
		for x in range(grid_width):
			var cr := Rect2(board_origin_px + Vector2(x * cell_size + 3, y * cell_size + 3), Vector2(cell_size - 6, cell_size - 6))
			_draw_box(cr, 10, cell_col, Color(1, 1, 1, 0.04), 1)

	# 4. Stone pillars
	for p in pillars:
		var pr := Rect2(board_origin_px + Vector2(p.x * cell_size + 6, p.y * cell_size + 6), Vector2(cell_size - 12, cell_size - 12))
		_draw_box(pr, 12, Color("#4D525E"), Color("#7D8596"), 2)
		draw_line(pr.position + Vector2(10, 10), pr.end - Vector2(10, 10), Color(0, 0, 0, 0.35), 3.0)
		draw_line(Vector2(pr.end.x - 10, pr.position.y + 10), Vector2(pr.position.x + 10, pr.end.y - 10), Color(0, 0, 0, 0.35), 3.0)

	# 5. Gates on board boundaries
	for g in gates:
		var g_col: Color = COLOR_MAP.get(_gate_active_color(g), Color.WHITE)
		var side := str(g["side"])
		var start := int(g["start"])
		var length := int(g["length"])
		var gw := 14.0
		var gr := Rect2()
		if side == "left":
			gr = Rect2(board_origin_px + Vector2(-gw - 2.0, start * cell_size + 6.0), Vector2(gw, length * cell_size - 12.0))
		elif side == "right":
			gr = Rect2(board_origin_px + Vector2(board_px.x + 2.0, start * cell_size + 6.0), Vector2(gw, length * cell_size - 12.0))
		elif side == "top":
			gr = Rect2(board_origin_px + Vector2(start * cell_size + 6.0, -gw - 2.0), Vector2(length * cell_size - 12.0, gw))
		elif side == "bottom":
			gr = Rect2(board_origin_px + Vector2(start * cell_size + 6.0, board_px.y + 2.0), Vector2(length * cell_size - 12.0, gw))
		_draw_box(gr, 7, g_col, Color("#F6D37A"), 2)

	# 6. Level 1 tutorial hand indicator
	if _show_tutorial and not blocks.is_empty():
		var first := blocks[0]
		if is_instance_valid(first):
			var phase := fmod(_tutorial_time, 1.6) / 1.6
			var start_c := _grid_to_px(first.grid_origin) + Vector2(cell_size * 0.5, cell_size * 0.5)
			var end_c := start_c + Vector2(cell_size * 2.5, 0)
			var hand_pos := start_c.lerp(end_c, phase)
			draw_circle(hand_pos, 22.0, Color(1, 1, 1, 0.25))
			draw_circle(hand_pos, 13.0, Color(1, 1, 1, 0.85))


func _draw_box(rect: Rect2, rad: int, bg: Color, border: Color, border_w: int) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(rad)
	draw_style_box(sb, rect)


func _play_sfx(method_name: String) -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am != null and am.has_method(method_name):
		am.call(method_name)


func _get_active_theme() -> String:
	var sm := get_node_or_null("/root/SaveManager")
	if sm != null:
		return str(sm.data.get("active_theme", "classic_wood"))
	return "classic_wood"
