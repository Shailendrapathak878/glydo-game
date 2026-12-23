class_name BoardFrame
extends Control
## Golden stone rail around the grid: four tiled rails + four bent corners. Rail thickness is fixed
## (RAIL) so the frame simply grows with the grid.

const RAIL := 56.0
const CORNER := 76.0

var _top: TextureRect
var _bottom: TextureRect
var _left: TextureRect
var _right: TextureRect
var _corners: Array[TextureRect] = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rh: Texture2D = GpTheme.tex("board/rail_h")
	var rv: Texture2D = GpTheme.tex("board/rail_v")
	_top = _rail(rh); _bottom = _rail(GpTheme.flipped(rh, false, true))
	_right = _rail(rv); _left = _rail(GpTheme.flipped(rv, true, false))
	var cor: Texture2D = GpTheme.tex("board/frame_corner")
	for f in [[false, false], [true, false], [false, true], [true, true]]:
		var c := TextureRect.new()
		c.texture = cor if not (f[0] or f[1]) else GpTheme.flipped(cor, f[0], f[1])
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_SCALE
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.size = Vector2(CORNER, CORNER)
		add_child(c); _corners.append(c)

func _rail(t: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r

## Frame outer size from the grid's inner size.
static func outer_size(inner: Vector2) -> Vector2:
	return inner + Vector2(RAIL, RAIL) * 2.0

func layout(outer: Vector2) -> void:
	size = outer
	_corners[0].position = Vector2.ZERO
	_corners[1].position = Vector2(outer.x - CORNER, 0)
	_corners[2].position = Vector2(0, outer.y - CORNER)
	_corners[3].position = Vector2(outer.x - CORNER, outer.y - CORNER)
	_top.position = Vector2(CORNER, 0); _top.size = Vector2(outer.x - 2.0 * CORNER, RAIL)
	_bottom.position = Vector2(CORNER, outer.y - RAIL); _bottom.size = _top.size
	_left.position = Vector2(0, CORNER); _left.size = Vector2(RAIL, outer.y - 2.0 * CORNER)
	_right.position = Vector2(outer.x - RAIL, CORNER); _right.size = _left.size
