class_name BoardController
extends Control
## Core puzzle board controller: grid state, drag/touch axis-lock, collision clamping,
## gate matching, exit animation, timer, boosters, Undo/Hint helpers, and REF_GAME
## golden-sandstone segmented frame rendering.

signal move_made(moves: int)
signal blocks_changed(remaining: int)
signal timer_updated(seconds_left: int)
signal level_won(stats: Dictionary)
signal level_lost(reason: String)
signal hammer_mode_changed(active: bool)
signal freeze_changed(seconds_left: float)

const AXIS_LOCK_THRESHOLD := 10.0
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
const REF_W := 901.0
const REF_H := 1600.0

var grid_width: int = 4
var grid_height: int = 4
var cell_size: float = 96.0
var board_origin_px: Vector2 = Vector2.ZERO

var pillars: Array[Vector2i] = []
var gates: Array[Dictionary] = []
var blocks: Array[BlockView] = []
var initial_color_totals: Dictionary = {}
var cleared_color_counts: Dictionary = {}

var moves_count: int = 0
var par_moves: int = 1
var time_limit: int = 0
var time_remaining: float = 0.0
var is_paused: bool = false
var is_finished: bool = false
var freeze_remaining: float = 0.0
var time_up_uses: int = 0
var continue_used: bool = false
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

# Lightweight undo history (stores move snapshots for non-exit slides)
var _undo_stack: Array[Dictionary] = []

# Visual asset cache
var _frame_tex: Texture2D = null
var _tile_tex: Texture2D = null
var _stone_tex: Texture2D = null
var _sparkle_tex: Texture2D = null

# Tutorial hand (level 1 only)
var _show_tutorial: bool = false
var _tutorial_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_recompute_layout)
	_frame_tex = load("res://assets/game/board_frame.png") if ResourceLoader.exists("res://assets/game/board_frame.png") else null
	_tile_tex = load("res://assets/game/tile_sand.png") if ResourceLoader.exists("res://assets/game/tile_sand.png") else null
	_stone_tex = load("res://assets/ui/board/blk_stone_a.png") if ResourceLoader.exists("res://assets/ui/board/blk_stone_a.png") else (load("res://assets/game/p_stone.png") if ResourceLoader.exists("res://assets/game/p_stone.png") else null)
	_sparkle_tex = load("res://assets/ui/win/confetti.png") if ResourceLoader.exists("res://assets/ui/win/confetti.png") else null


func load_level(level_data: Dictionary, p_max_moves_limit: int = -1) -> void:
	for b in blocks:
		if is_instance_valid(b):
			b.queue_free()
	blocks.clear()
	pillars.clear()
	gates.clear()
	_undo_stack.clear()
	initial_color_totals.clear()
	cleared_color_counts.clear()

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
	continue_used = false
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
		initial_color_totals[bv.color_name] = int(initial_color_totals.get(bv.color_name, 0)) + 1
		if not cleared_color_counts.has(bv.color_name):
			cleared_color_counts[bv.color_name] = 0

	move_made.emit(moves_count)
	blocks_changed.emit(blocks.size())
	timer_updated.emit(int(ceilf(time_remaining)))
	queue_redraw()


func _recompute_layout() -> void:
	# Match BoardSkin 901x1600 spec: grid = 73% width, frame ≈ 83% width, extra tall height between HUD & boosters
	var s := size.x / REF_W
	var hr := size.y / maxf(s, 0.001)
	var extra := maxf(0.0, hr - REF_H)
	var top_safe := (340.0) * s
	var bottom_safe := (380.0) * s
	var target_grid_w := size.x * 0.73
	var avail_h := maxf(240.0, size.y - top_safe - bottom_safe)
	cell_size = floorf(minf(target_grid_w / float(grid_width), avail_h / float(grid_height)))
	var board_px := Vector2(grid_width * cell_size, grid_height * cell_size)
	# Vertical center inside free area (matches GRID_Y=480..1138 on 901x1600, extra*0.5 on taller phones)
	var free_top := (320.0 + extra * 0.5) * s
	var free_bot := (1220.0 + extra * 0.5) * s
	var center_y := (free_top + free_bot) * 0.5
	board_origin_px = Vector2((size.x - board_px.x) * 0.5, center_y - board_px.y * 0.5).floor()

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


func continue_with_time(seconds: int = 45) -> bool:
	if continue_used:
		return false
	continue_used = true
	time_remaining = float(seconds)
	if time_limit == 0:
		time_limit = seconds
	is_finished = false
	is_paused = false
	timer_updated.emit(int(ceilf(time_remaining)))
	return true


func continue_with_moves(extra_moves: int = 5) -> bool:
	if continue_used:
		return false
	continue_used = true
	if max_moves_limit > 0:
		max_moves_limit += extra_moves
	is_finished = false
	is_paused = false
	move_made.emit(moves_count)
	return true


func get_goals_remaining() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var shape_map := {
		"coral": "circle",
		"teal": "diamond",
		"amber": "triangle",
		"indigo": "square",
		"plum": "plus",
	}
	for col in initial_color_totals.keys():
		var left := maxi(0, int(initial_color_totals[col]) - int(cleared_color_counts.get(col, 0)))
		if left > 0:
			out.append({
				"color": str(col),
				"shape": str(shape_map.get(str(col), "circle")),
				"count": left,
			})
	return out


func activate_freeze(seconds: float = 15.0) -> void:
	freeze_remaining = seconds
	freeze_changed.emit(freeze_remaining)


func toggle_hammer_mode(active: bool) -> void:
	hammer_mode = active
	hammer_mode_changed.emit(hammer_mode)


func undo_last_move() -> bool:
	if is_finished or is_paused or _undo_stack.is_empty():
		return false
	var snap: Dictionary = _undo_stack.pop_back()
	var bid := str(snap.get("id", ""))
	var prev_pos: Vector2i = snap.get("origin", Vector2i.ZERO)
	for b in blocks:
		if is_instance_valid(b) and b.block_id == bid and not b.is_exiting:
			b.grid_origin = prev_pos
			b.snap_to_position(_grid_to_px(prev_pos), 0.12)
			moves_count = max(0, int(snap.get("moves", moves_count - 1)))
			move_made.emit(moves_count)
			return true
	return false


func highlight_hint_block() -> bool:
	if is_finished or blocks.is_empty():
		return false
	for b in blocks:
		if is_instance_valid(b):
			b.set_hint_active(false)
	# Prefer a block whose color currently has an active matching gate
	var target: BlockView = null
	for b in blocks:
		if not is_instance_valid(b) or b.is_exiting:
			continue
		for g in gates:
			if _gate_active_color(g) == b.color_name:
				target = b
				break
		if target != null:
			break
	if target == null:
		target = blocks[0]
	if is_instance_valid(target):
		target.set_hint_active(true)
		return true
	return false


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
	hit.set_dragging(true)
	hit.set_hint_active(false)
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
	block.set_dragging(false)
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
		_undo_stack.append({"id": block.block_id, "origin": _drag_start_grid, "moves": moves_count})
		if _undo_stack.size() > 20:
			_undo_stack.pop_front()
		moves_count += 1
		move_made.emit(moves_count)
		_play_sfx("play_slide")

	block.snap_to_position(_grid_to_px(new_grid), 0.10)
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
		block.snap_to_position(_grid_to_px(block.grid_origin), 0.10)
		_play_sfx("play_crack")
		queue_redraw()
		_check_move_limit()
		return

	_play_sfx("play_gate_exit")
	_spawn_exit_sparkles(block.position + block.size * 0.5, COLOR_MAP.get(block.color_name, Color.GOLD))
	cleared_color_counts[block.color_name] = int(cleared_color_counts.get(block.color_name, 0)) + 1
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


func _spawn_exit_sparkles(at_pos: Vector2, col: Color) -> void:
	if _sparkle_tex == null:
		return
	var p := CPUParticles2D.new()
	p.texture = _sparkle_tex
	p.position = at_pos
	p.one_shot = true
	p.amount = 14
	p.lifetime = 0.45
	p.explosiveness = 0.9
	p.spread = 180.0
	p.initial_velocity_min = 90.0
	p.initial_velocity_max = 220.0
	p.gravity = Vector2(0, 120)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	p.color = col.lightened(0.35)
	add_child(p)
	p.emitting = true
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		if is_instance_valid(p):
			p.queue_free()
	)


func _remove_block_after_smash(block: BlockView) -> void:
	cleared_color_counts[block.color_name] = int(cleared_color_counts.get(block.color_name, 0)) + 1
	_spawn_exit_sparkles(block.position + block.size * 0.5, COLOR_MAP.get(block.color_name, Color.GOLD))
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
	var s := size.x / REF_W
	var board_px := Vector2(grid_width * cell_size, grid_height * cell_size)
	var frame_pad := 46.0 * s
	var f_rad := 68.0 * s
	var frame := Rect2(board_origin_px - Vector2(frame_pad, frame_pad), board_px + Vector2(frame_pad * 2.0, frame_pad * 2.0))

	# 1. Soft drop shadow + warm golden glow behind sandstone frame
	_draw_box(Rect2(frame.position + Vector2(0, 10.0 * s), frame.size), int(f_rad), Color(0, 0, 0, 0.48), Color(0, 0, 0, 0), 0)
	_draw_box(frame.grow(10.0 * s), int(f_rad + 6.0 * s), Color("ffd770", 0.22), Color(0, 0, 0, 0), 0)

	# 2. Sandstone/gold rounded band (thin ~46 ref-px) + bright rim + dark contour
	_draw_box(frame, int(f_rad), Color("cf903c"), Color("5a3414"), maxi(2, int(3.0 * s)))
	_draw_box(frame.grow(-3.0 * s), int(maxf(8.0, f_rad - 3.0 * s)), Color("cf903c"), Color("ffe08a"), maxi(2, int(3.0 * s)))

	# Subtle stone seam lines on the sandstone band
	var seam := Color("8a5a28", 0.55)
	var sx := frame.position.x + 70.0 * s
	while sx < frame.end.x - 60.0 * s:
		draw_line(Vector2(sx, frame.position.y + 6.0 * s), Vector2(sx, frame.position.y + frame_pad - 6.0 * s), seam, maxf(1.5, 2.0 * s))
		draw_line(Vector2(sx + 22.0 * s, frame.end.y - frame_pad + 6.0 * s), Vector2(sx + 22.0 * s, frame.end.y - 6.0 * s), seam, maxf(1.5, 2.0 * s))
		sx += 86.0 * s
	var sy := frame.position.y + 80.0 * s
	while sy < frame.end.y - 70.0 * s:
		draw_line(Vector2(frame.position.x + 6.0 * s, sy), Vector2(frame.position.x + frame_pad - 6.0 * s, sy), seam, maxf(1.5, 2.0 * s))
		draw_line(Vector2(frame.end.x - frame_pad + 6.0 * s, sy + 24.0 * s), Vector2(frame.end.x - 6.0 * s, sy + 24.0 * s), seam, maxf(1.5, 2.0 * s))
		sy += 92.0 * s

	# 3. Dark inner gap behind tiles
	var inner := Rect2(board_origin_px - Vector2(10.0 * s, 10.0 * s), board_px + Vector2(20.0 * s, 20.0 * s))
	_draw_box(inner, int(24.0 * s), Color("3a2412"), Color("7a4f2a"), maxi(1, int(2.0 * s)))

	# 4. Individual sandstone grid tiles with tiny dark grout (~6 ref-px)
	var grout := maxf(3.0, 6.0 * s)
	var tile_rad := maxi(6, int(9.5 * s))
	for y in range(grid_height):
		for x in range(grid_width):
			var cr := Rect2(board_origin_px + Vector2(x * cell_size + grout * 0.5, y * cell_size + grout * 0.5), Vector2(cell_size - grout, cell_size - grout))
			var jitter := 0.035 * sin(float(x) * 12.9 + float(y) * 7.7)
			var t_col := Color("b67d40").lightened(jitter)
			_draw_box(cr, tile_rad, t_col, Color("8a5a28", 0.35), 1)
			draw_line(cr.position + Vector2(8.0 * s, 2.5 * s), Vector2(cr.end.x - 8.0 * s, cr.position.y + 2.5 * s), Color(1.0, 0.90, 0.70, 0.22), maxf(1.5, 2.0 * s))
			draw_line(Vector2(cr.position.x + 8.0 * s, cr.end.y - 1.5 * s), Vector2(cr.end.x - 8.0 * s, cr.end.y - 1.5 * s), Color(0.25, 0.12, 0.02, 0.38), maxf(1.5, 2.0 * s))

	# 5. Cracked grey stone cobblestone pillars (unmovable obstacles)
	for p in pillars:
		var pr := Rect2(board_origin_px + Vector2(p.x * cell_size + 2.0 * s, p.y * cell_size + 2.0 * s), Vector2(cell_size - 4.0 * s, cell_size - 4.0 * s))
		_draw_box(Rect2(pr.position + Vector2(0, 4.0 * s), pr.size), int(12.0 * s), Color(0, 0, 0, 0.34), Color(0, 0, 0, 0), 0)
		if _stone_tex != null:
			draw_texture_rect(_stone_tex, pr, false)
		else:
			_draw_box(pr, int(12.0 * s), Color("#5A5F6E"), Color("#8E96A8"), 2)

	# 6. Sandstone/gold exit gate posts + protruding glossy colored bars with cream-white symbol
	for g in gates:
		var g_cname := _gate_active_color(g)
		var g_stops: Array = COLOR_STOPS.get(g_cname, COLOR_STOPS["coral"])
		var g_hi: Color = g_stops[0]
		var g_mid: Color = g_stops[1]
		var g_dark: Color = g_stops[2]
		var side := str(g["side"])
		var start := int(g["start"])
		var length := int(g["length"])
		var gr := Rect2()
		var post_a := Rect2()
		var post_b := Rect2()
		var pad_g := 10.0 * s
		if side == "top":
			gr = Rect2(board_origin_px + Vector2(start * cell_size + pad_g, -58.0 * s), Vector2(length * cell_size - pad_g * 2.0, 52.0 * s))
			post_a = Rect2(gr.position.x - 22.0 * s, gr.position.y - 6.0 * s, 24.0 * s, 64.0 * s)
			post_b = Rect2(gr.end.x - 2.0 * s, gr.position.y - 6.0 * s, 24.0 * s, 64.0 * s)
		elif side == "bottom":
			gr = Rect2(board_origin_px + Vector2(start * cell_size + pad_g, board_px.y + 6.0 * s), Vector2(length * cell_size - pad_g * 2.0, 52.0 * s))
			post_a = Rect2(gr.position.x - 22.0 * s, gr.position.y - 6.0 * s, 24.0 * s, 64.0 * s)
			post_b = Rect2(gr.end.x - 2.0 * s, gr.position.y - 6.0 * s, 24.0 * s, 64.0 * s)
		elif side == "left":
			gr = Rect2(board_origin_px + Vector2(-58.0 * s, start * cell_size + pad_g), Vector2(52.0 * s, length * cell_size - pad_g * 2.0))
			post_a = Rect2(gr.position.x - 6.0 * s, gr.position.y - 22.0 * s, 64.0 * s, 24.0 * s)
			post_b = Rect2(gr.position.x - 6.0 * s, gr.end.y - 2.0 * s, 64.0 * s, 24.0 * s)
		else:
			gr = Rect2(board_origin_px + Vector2(board_px.x + 6.0 * s, start * cell_size + pad_g), Vector2(52.0 * s, length * cell_size - pad_g * 2.0))
			post_a = Rect2(gr.position.x - 6.0 * s, gr.position.y - 22.0 * s, 64.0 * s, 24.0 * s)
			post_b = Rect2(gr.position.x - 6.0 * s, gr.end.y - 2.0 * s, 64.0 * s, 24.0 * s)
		# Glossy gate bar
		_draw_box(gr, int(14.0 * s), g_dark, Color("241206"), maxi(1, int(2.0 * s)))
		_draw_box(gr.grow(-3.0 * s), int(11.0 * s), g_mid, g_hi.lightened(0.25), maxi(1, int(2.0 * s)))
		_draw_gate_symbol(gr.get_center(), g_cname, minf(gr.size.x, gr.size.y) * 0.30)
		# Gold/sandstone gate posts
		for pst in [post_a, post_b]:
			_draw_box(pst, int(6.0 * s), Color("d9a24a"), Color("fff0b8", 0.85), maxi(1, int(2.0 * s)))

	# 7. Level 1 tutorial hand indicator
	if _show_tutorial and not blocks.is_empty():
		var first := blocks[0]
		if is_instance_valid(first):
			var phase := fmod(_tutorial_time, 1.6) / 1.6
			var start_c := _grid_to_px(first.grid_origin) + Vector2(cell_size * 0.5, cell_size * 0.5)
			var end_c := start_c + Vector2(cell_size * 2.5, 0)
			var hand_pos := start_c.lerp(end_c, phase)
			draw_circle(hand_pos, 26.0 * s, Color(1, 0.96, 0.72, 0.32))
			draw_circle(hand_pos, 15.0 * s, Color(1, 1, 1, 0.92))


func _draw_gate_symbol(center: Vector2, p_color: String, r: float) -> void:
	var col := Color(1, 1, 1, 0.96)
	var w := 3.5
	match p_color:
		"coral":
			draw_arc(center, r, 0.0, TAU, 24, col, w, true)
		"teal":
			draw_polyline(PackedVector2Array([
				center + Vector2(0, -r), center + Vector2(r, 0),
				center + Vector2(0, r), center + Vector2(-r, 0), center + Vector2(0, -r)
			]), col, w, true)
		"amber":
			draw_polyline(PackedVector2Array([
				center + Vector2(0, -r), center + Vector2(r, r * 0.8),
				center + Vector2(-r, r * 0.8), center + Vector2(0, -r)
			]), col, w, true)
		"indigo":
			draw_rect(Rect2(center - Vector2(r * 0.8, r * 0.8), Vector2(r * 1.6, r * 1.6)), col, false, w)
		"plum":
			draw_line(center - Vector2(r, 0), center + Vector2(r, 0), col, w + 0.5, true)
			draw_line(center - Vector2(0, r), center + Vector2(0, r), col, w + 0.5, true)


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
