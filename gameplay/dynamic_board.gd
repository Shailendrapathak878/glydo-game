class_name DynamicBoard
extends Control
## The playable board. Reads cols/rows from the level, derives the cell size from the space it is
## given, and builds floor tiles, frame, gates, stones and blocks as separate nodes.
## Input: drag a block to slide it; tools (hammer / swap) change what a tap does.

signal moved(total_moves: int)
signal block_exited(color: String)
signal solved
signal tool_used(tool: String)

const MAX_CELL := 150.0
const MIN_CELL := 44.0
const GAP := 3.0

var model := BoardModel.new()
var cell := 100.0
var frame: BoardFrame
var tool_mode := ""            # "", "hammer", "swap"
var input_enabled := true

var _floor: Control
var _gates_layer: Control
var _stone_layer: Control
var _block_layer: Control
var _blocks := {}              # id -> PuzzleBlock
var _stones := {}              # Vector2i -> TextureRect
var _gates: Array[GateComponent] = []
var _drag := {}
var _swap_first := 0
var _avail := Vector2(900, 900)

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_floor = Control.new(); _floor.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_floor)
	frame = BoardFrame.new(); add_child(frame)
	_gates_layer = Control.new(); _gates_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_gates_layer)
	_stone_layer = Control.new(); _stone_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_stone_layer)
	_block_layer = Control.new(); _block_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_block_layer)

## Largest cell that fits `avail`, capped so small grids are not blown up.
static func cell_for(avail: Vector2, cols: int, rows: int) -> float:
	var c := minf((avail.x - BoardFrame.RAIL * 2.0) / cols, (avail.y - BoardFrame.RAIL * 2.0) / rows)
	return floorf(clampf(c, MIN_CELL, MAX_CELL))

static func outer_for(cell_px: float, cols: int, rows: int) -> Vector2:
	return BoardFrame.outer_size(Vector2(cols, rows) * cell_px)

func load_level(lv: LevelData, avail: Vector2) -> void:
	model.load_level(lv)
	_drag.clear(); tool_mode = ""; _swap_first = 0
	relayout(avail)

func relayout(avail: Vector2) -> void:
	_avail = avail
	cell = cell_for(avail, model.cols, model.rows)
	size = outer_for(cell, model.cols, model.rows)
	pivot_offset = size / 2.0
	frame.layout(size)
	_build_floor()
	_build_gates()
	_build_pieces()

func grid_origin() -> Vector2:
	return Vector2(BoardFrame.RAIL, BoardFrame.RAIL)

## Rectangle of the playable cells (local coordinates).
func grid_rect() -> Rect2:
	return Rect2(grid_origin(), Vector2(model.cols, model.rows) * cell)

func cell_pos(c: Vector2i) -> Vector2:
	return grid_origin() + Vector2(c) * cell

func _build_floor() -> void:
	for n in _floor.get_children(): n.queue_free()
	for r in model.rows:
		for c in model.cols:
			var t := BoardCell.new()
			t.setup(c, r)
			t.position = cell_pos(Vector2i(c, r)) + Vector2(GAP, GAP) / 2.0
			t.size = Vector2(cell - GAP, cell - GAP)
			_floor.add_child(t)

func _build_gates() -> void:
	for n in _gates_layer.get_children(): n.queue_free()
	_gates.clear()
	var o := grid_origin()
	var half := (GateComponent.THICK - BoardFrame.RAIL) / 2.0
	for g in model.gates:
		var gc := GateComponent.new()
		_gates_layer.add_child(gc)
		gc.setup(g, cell)
		var along := float(g.start) * cell
		match g.side:
			LevelData.Side.TOP: gc.position = Vector2(o.x + along, -half)
			LevelData.Side.BOTTOM: gc.position = Vector2(o.x + along, size.y - BoardFrame.RAIL - half)
			LevelData.Side.LEFT: gc.position = Vector2(-half, o.y + along)
			LevelData.Side.RIGHT: gc.position = Vector2(size.x - BoardFrame.RAIL - half, o.y + along)
		_gates.append(gc)

func _build_pieces() -> void:
	for n in _block_layer.get_children(): n.queue_free()
	for n in _stone_layer.get_children(): n.queue_free()
	_blocks.clear(); _stones.clear()
	var stone_tex := [GpTheme.tex("blocks/stone_a"), GpTheme.tex("blocks/stone_b")]
	for s in model.stones:
		_add_stone(s, stone_tex[(s.x + s.y) % 2])
	for id in model.blocks:
		if model.exited.has(id): continue
		_add_block(id)

func _add_stone(c: Vector2i, t: Texture2D) -> void:
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset := cell * 0.03
	r.position = cell_pos(c) + Vector2(inset, inset)
	r.size = Vector2(cell - inset * 2.0, cell - inset * 2.0)
	r.pivot_offset = r.size / 2.0
	_stone_layer.add_child(r)
	_stones[c] = r

func _add_block(id: int) -> PuzzleBlock:
	var b := PuzzleBlock.new()
	_block_layer.add_child(b)
	b.setup(model.blocks[id].color, model.blocks[id].cells, Vector2(cell, cell))
	b.position = cell_pos(model.blocks[id].pos) - b.origin()
	_blocks[id] = b
	return b

func block_node(id: int) -> PuzzleBlock:
	return _blocks.get(id)

func sync_from_model() -> void:
	_build_pieces()

# ------------------------------------------------------------------ input
func _gui_input(e: InputEvent) -> void:
	if not input_enabled: return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: _press(e.position)
		else: _release()
	elif e is InputEventMouseMotion and not _drag.is_empty():
		_motion(e.position)

func cell_at(p: Vector2) -> Vector2i:
	var q := (p - grid_origin()) / cell
	return Vector2i(floori(q.x), floori(q.y))

func _press(p: Vector2) -> void:
	var c := cell_at(p)
	if tool_mode == "hammer":
		if model.smash(c):
			_smash_fx(c)
			tool_mode = ""
			tool_used.emit("hammer")
		return
	var id := model.block_at(c)
	if id == 0: return
	if tool_mode == "swap":
		if _swap_first == 0:
			_swap_first = id; _blocks[id].set_glow(1.0)
		elif model.swap(_swap_first, id):
			tool_mode = ""; _swap_first = 0
			sync_from_model(); tool_used.emit("swap")
		else:
			_blocks[_swap_first].set_glow(0.0); _swap_first = 0
		return
	_drag = {"id": id, "start": p, "axis": Vector2i.ZERO, "dir": Vector2i.ZERO, "offset": 0.0, "base": _blocks[id].position}
	_blocks[id].set_glow(1.0)
	_block_layer.move_child(_blocks[id], -1)

func _motion(p: Vector2) -> void:
	var d: Vector2 = p - _drag.start
	if _drag.axis == Vector2i.ZERO:
		if d.length() < 12.0: return
		_drag.axis = Vector2i(1, 0) if absf(d.x) >= absf(d.y) else Vector2i(0, 1)
	var proj: float = d.x if _drag.axis.x != 0 else d.y
	var dir: Vector2i = _drag.axis * (1 if proj >= 0.0 else -1)
	_drag.dir = dir
	var limit := float(model.max_steps(_drag.id, dir)) * cell
	var off := clampf(absf(proj), 0.0, limit)
	_drag.offset = off
	_blocks[_drag.id].position = _drag.base + Vector2(dir) * off

func _release() -> void:
	if _drag.is_empty(): return
	var id: int = _drag.id
	var dir: Vector2i = _drag.dir
	var steps := roundi(float(_drag.offset) / cell) if dir != Vector2i.ZERO else 0
	var base: Vector2 = _drag.base
	_drag.clear()
	if _blocks.has(id): _blocks[id].set_glow(0.0)
	if steps <= 0:
		if _blocks.has(id): _snap(id, base)
		return
	perform_move(id, dir, steps)

## Applies a move (from a drag, a hint or a test) and animates it.
func perform_move(id: int, dir: Vector2i, steps: int) -> bool:
	var b: PuzzleBlock = _blocks.get(id)
	if b == null: return false
	var leaving := model.leaves_board(id, dir, steps)
	if not model.move(id, dir, steps): 
		_snap(id, cell_pos(model.blocks[id].pos) - b.origin()); return false
	if leaving:
		var col: String = model.blocks[id].color
		if not model.exited.has(id):
			# Outer shell cracked and revealed inner_color — refresh visuals in place
			sync_from_model()
			block_exited.emit(col)
			moved.emit(model.moves)
			return true
		var travel := Vector2(dir) * cell * float(model._depth_along(id, dir) + 1)
		var tw := create_tween().set_parallel()
		tw.tween_property(b, "position", b.position + travel, 0.22).set_ease(Tween.EASE_IN)
		tw.tween_property(b, "modulate:a", 0.0, 0.22)
		tw.chain().tween_callback(b.queue_free)
		_blocks.erase(id)
		block_exited.emit(col)
		moved.emit(model.moves)
		if model.is_won(): solved.emit()
	else:
		_snap(id, cell_pos(model.blocks[id].pos) - b.origin())
		moved.emit(model.moves)
	return true

func _snap(id: int, to: Vector2) -> void:
	var b: PuzzleBlock = _blocks.get(id)
	if b == null: return
	var tw := create_tween()
	tw.tween_property(b, "position", to, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _smash_fx(c: Vector2i) -> void:
	var s: TextureRect = _stones.get(c)
	if s == null: return
	_stones.erase(c)
	var tw := create_tween().set_parallel()
	tw.tween_property(s, "scale", Vector2(1.35, 1.35), 0.2)
	tw.tween_property(s, "modulate:a", 0.0, 0.2)
	tw.chain().tween_callback(s.queue_free)

func hint_flash(id: int) -> void:
	var b: PuzzleBlock = _blocks.get(id)
	if b == null: return
	var tw := create_tween()
	for i in 3:
		tw.tween_method(b.set_glow, 0.0, 1.0, 0.18)
		tw.tween_method(b.set_glow, 1.0, 0.0, 0.18)

func play_intro() -> void:
	modulate.a = 0.0
	scale = Vector2(0.94, 0.94)
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 1.0, 0.25)
	tw.tween_property(self, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
