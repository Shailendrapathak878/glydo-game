class_name LevelData
extends RefCounted
## One puzzle level. Positions are grid cells (x = column, y = row, origin top-left).
## Replace LevelLibrary.get_level() with a loader for GLYDO's real level files; keep this shape.

enum Side { TOP, RIGHT, BOTTOM, LEFT }
const SYMBOLS := {"red": "circle", "blue": "square", "yellow": "triangle", "green": "diamond", "purple": "plus"}

class BlockDef:
	var id := 0
	var color := "red"
	var cells: Array[Vector2i] = []   # relative cells
	var pos := Vector2i.ZERO          # top-left of the bounding box on the board
	var axis_lock := ""               # "", "x", or "y"
	var inner_color := ""             # optional revealed color after first gate exit

class GateDef:
	var side: int = Side.RIGHT
	var start := 0                    # first cell along the edge
	var length := 1
	var color := "red"
	var switch_color := ""            # optional dual-layer gate color
	var switch_after := 0             # number of clears before switching color

var number := 1
var cols := 6
var rows := 6
var blocks: Array[BlockDef] = []
var stones: Array[Vector2i] = []
var gates: Array[GateDef] = []
var par_moves := 10
var best_moves := 0
var time_limit := 0                   # seconds, 0 = count up only

func add_block(color: String, cells: Array, pos: Vector2i) -> BlockDef:
	var b := BlockDef.new()
	b.id = blocks.size() + 1
	b.color = color
	for c in cells: b.cells.append(c)
	b.pos = pos
	blocks.append(b)
	return b

func add_gate(side: int, start: int, length: int, color: String) -> void:
	var g := GateDef.new()
	g.side = side; g.start = start; g.length = length; g.color = color
	gates.append(g)

## colour -> how many clears of that colour are needed (including inner_color layers)
func goals() -> Dictionary:
	var out := {}
	for b in blocks:
		out[b.color] = out.get(b.color, 0) + 1
		if not b.inner_color.is_empty():
			out[b.inner_color] = out.get(b.inner_color, 0) + 1
	return out
