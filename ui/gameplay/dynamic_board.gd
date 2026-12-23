extends Control

signal move_requested(index: int, dir: Vector2i)
signal moved
signal block_exited(color: String)

const UI = preload("res://ui/gameplay/ui_style.gd")
const FRAME = 40.0

var demo_input := false # false: your engine decides moves, then calls set_level()
var level := {}
var cell := 100.0
var origin := Vector2.ZERO
var selected := -1
var press := Vector2.ZERO

func _ready() -> void:
	resized.connect(queue_redraw)

func set_level(data: Dictionary) -> void:
	level = data.duplicate(true)
	selected = -1
	queue_redraw()

func _rect(c: Vector2i) -> Rect2:
	return Rect2(origin + Vector2(c) * cell, Vector2(cell, cell))

func _draw() -> void:
	if level.is_empty():
		return
	var grid = Vector2(level.cols, level.rows)
	cell = floorf(minf(minf((size.x - FRAME * 2) / grid.x, (size.y - FRAME * 2) / grid.y), 180.0))
	origin = ((size - grid * cell) / 2).floor()
	draw_style_box(UI.tex("board/frame", 52), Rect2(origin, grid * cell).grow(FRAME))
	for y in level.rows:
		for x in level.cols:
			draw_style_box(UI.tex("board/tile", 24), _rect(Vector2i(x, y)).grow(-1))
	for s in level.stones:
		draw_style_box(UI.tex("blocks/stone"), _rect(s).grow(-4))
	for g in level.gates:
		var vertical: bool = g.side in ["left", "right"]
		var span = Vector2(FRAME, g.length * cell) if vertical else Vector2(g.length * cell, FRAME)
		var at = Vector2(g.start, g.start) * cell + origin
		match g.side:
			"left": at.x = origin.x - FRAME
			"right": at.x = origin.x + grid.x * cell
			"top": at.y = origin.y - FRAME
			"bottom": at.y = origin.y + grid.y * cell
		draw_style_box(UI.tex("blocks/" + g.color, 18), Rect2(at, span))
		var post = Vector2(FRAME + 10, 16) if vertical else Vector2(16, FRAME + 10)
		for k in [0, 1]:
			var p = at + (Vector2(-5, k * span.y - 8) if vertical else Vector2(k * span.x - 8, -5))
			draw_style_box(UI.tex("buttons/play", 6), Rect2(p, post))
		UI.symbol(self, g.color, at + span / 2, FRAME * 0.28)
	for i in level.blocks.size():
		_draw_block(level.blocks[i], i == selected)

func _draw_block(b: Dictionary, glow: bool) -> void:
	var col: Color = UI.COLORS[b.color]
	var edge = Color.WHITE if glow else col.darkened(0.35)
	var box = _rect(b.cells[0])
	for c in b.cells:
		box = box.merge(_rect(c))
	if glow:
		draw_style_box(UI.box(Color(1, 1, 1, 0.25), 30, 6, Color.WHITE), box.grow(3))
	if roundi(box.get_area() / (cell * cell)) == b.cells.size():
		draw_style_box(UI.tex("blocks/" + b.color), box.grow(-3))
		UI.symbol(self, b.color, box.get_center(), cell * 0.22)
		return
	# L/T shapes: outline pass, then fill pass, so L and T shapes read as one piece
	for pass_id in 2:
		var inset = 4.0 if pass_id == 0 else 10.0
		var fill = edge if pass_id == 0 else col
		for c in b.cells:
			var r = _rect(c).grow(-inset)
			draw_style_box(UI.box(fill, 14, 0), r)
			for d in [Vector2i.RIGHT, Vector2i.DOWN]:
				if c + d in b.cells:
					var a = r.get_center()
					var z = _rect(c + d).grow(-inset).get_center()
					var half = r.size / 2
					var bridge = Rect2(a - Vector2(0, half.y), Vector2(z.x - a.x, r.size.y)) if d.x == 1 else Rect2(a - Vector2(half.x, 0), Vector2(r.size.x, z.y - a.y))
					draw_rect(bridge, fill)
	var centre = Vector2.ZERO
	for c in b.cells:
		var r = _rect(c)
		centre += r.get_center()
		if not (c + Vector2i.UP in b.cells):
			draw_rect(Rect2(r.position + Vector2(20, 16), Vector2(cell - 40, cell * 0.12)), Color(1, 1, 1, 0.3))
	centre /= b.cells.size()
	if not (Vector2i(((centre - origin) / cell).floor()) in b.cells):
		centre = _rect(b.cells[0]).get_center()
	UI.symbol(self, b.color, centre, cell * 0.2)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			press = e.position
			selected = -1
			var c = Vector2i(((e.position - origin) / cell).floor())
			for i in level.blocks.size():
				if c in level.blocks[i].cells:
					selected = i
		elif selected >= 0:
			var d: Vector2 = e.position - press
			if d.length() > cell * 0.3:
				var dir = Vector2i(int(signf(d.x)), 0) if absf(d.x) > absf(d.y) else Vector2i(0, int(signf(d.y)))
				move_requested.emit(selected, dir)
				if demo_input:
					_demo_move(selected, dir)
			selected = -1
		queue_redraw()

# DEMO RULES ONLY: one cell per swipe; replace with your engine.
func _demo_move(i: int, dir: Vector2i) -> void:
	var b = level.blocks[i]
	var next := []
	var leaving := false
	for c in b.cells:
		var n: Vector2i = c + dir
		if not Rect2i(0, 0, level.cols, level.rows).has_point(n):
			leaving = true
		elif n in level.stones:
			return
		else:
			for j in level.blocks.size():
				if j != i and n in level.blocks[j].cells:
					return
		next.append(n)
	if leaving:
		var side = {Vector2i.LEFT: "left", Vector2i.RIGHT: "right", Vector2i.UP: "top", Vector2i.DOWN: "bottom"}[dir]
		for g in level.gates:
			if g.side == side and g.color == b.color and b.cells.all(func(c): var v = c.y if dir.x != 0 else c.x; return v >= g.start and v < g.start + g.length):
				level.blocks.remove_at(i)
				moved.emit()
				block_exited.emit(b.color)
				return
	else:
		b.cells = next
		moved.emit()
