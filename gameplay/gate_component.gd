class_name GateComponent
extends Control
## An exit gate: a coloured bar with a gold stone cap at both ends, sitting in the frame rail.

const THICK := 88.0
const CAP_LEN := 29.0

var def: LevelData.GateDef
var bar: PuzzleBlock
var _cap_a: TextureRect
var _cap_b: TextureRect

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(g: LevelData.GateDef, cell: float) -> void:
	def = g
	for c in get_children(): c.queue_free()
	var horizontal := g.side == LevelData.Side.TOP or g.side == LevelData.Side.BOTTOM
	var length := g.length * cell
	var cap: Texture2D = GpTheme.tex("gates/gate_cap")
	if not horizontal:
		cap = GpTheme.flipped(cap, false, false, true)
	bar = PuzzleBlock.new()
	add_child(bar)
	var n := maxi(g.length, 1)
	var cells: Array = []
	for i in n: cells.append(Vector2i(i, 0) if horizontal else Vector2i(0, i))
	var bar_len := length - CAP_LEN * 2.0
	var cp := Vector2(bar_len / n, THICK * 0.9) if horizontal else Vector2(THICK * 0.9, bar_len / n)
	bar.setup(g.color, cells, cp, false)
	bar.glyph.visible = true
	# one symbol in the middle of the bar
	var s := THICK * 0.4
	bar.glyph.size = Vector2(s, s)
	bar.glyph.position = bar.size / 2.0 - bar.glyph.size / 2.0
	var outer := Vector2(length, THICK) if horizontal else Vector2(THICK, length)
	size = outer
	bar.position = (Vector2(CAP_LEN, (THICK - cp.y) / 2.0) if horizontal else Vector2((THICK - cp.x) / 2.0, CAP_LEN)) - bar.origin()
	for i in 2:
		var t := TextureRect.new()
		t.texture = cap
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if horizontal:
			t.size = Vector2(CAP_LEN, THICK); t.position = Vector2(0 if i == 0 else length - CAP_LEN, 0)
		else:
			t.size = Vector2(THICK, CAP_LEN); t.position = Vector2(0, 0 if i == 0 else length - CAP_LEN)
		add_child(t)
