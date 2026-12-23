class_name PuzzleBlock
extends ColorRect
## Visual for one block (or one gate bar). The shape is a cell mask rendered by block.gdshader.
## `cell_px` may be non-square so gate bars can be thinner than a cell.

var cells: Array[Vector2i] = []
var color_key := "red"
var cell_px := Vector2(100, 100)
var margin := 14.0
var glyph: SymbolGlyph
var _mat: ShaderMaterial
var _mask_tex: ImageTexture
var grid := Vector2i(1, 1)

func _init() -> void:
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://gameplay/block.gdshader")
	material = _mat
	glyph = SymbolGlyph.new()
	add_child(glyph)

## `shape` are relative cells; the control covers their bounding box (+ margin for the shadow).
func setup(p_color: String, shape: Array, p_cell_px: Vector2, with_glyph := true) -> void:
	color_key = p_color
	cells.clear()
	var maxx := 0; var maxy := 0
	for c in shape:
		cells.append(c); maxx = maxi(maxx, c.x); maxy = maxi(maxy, c.y)
	grid = Vector2i(maxx + 1, maxy + 1)
	var img := Image.create_empty(grid.x, grid.y, false, Image.FORMAT_L8)
	for c in cells: img.set_pixel(c.x, c.y, Color.WHITE)
	_mask_tex = ImageTexture.create_from_image(img)
	_mat.set_shader_parameter("mask", _mask_tex)
	_mat.set_shader_parameter("grid", grid)
	var pal: Array = GpTheme.COLORS[p_color]
	_mat.set_shader_parameter("c_top", pal[0]); _mat.set_shader_parameter("c_bot", pal[1]); _mat.set_shader_parameter("c_edge", pal[2])
	glyph.tint = GpTheme.SYMBOL_COLOR[p_color]
	glyph.symbol = LevelData.SYMBOLS[p_color]
	glyph.visible = with_glyph
	set_cell_px(p_cell_px)

func set_cell_px(p: Vector2) -> void:
	cell_px = p
	margin = round(minf(p.x, p.y) * 0.14)
	size = Vector2(grid.x * p.x, grid.y * p.y) + Vector2(margin, margin) * 2.0
	_mat.set_shader_parameter("cell_px", p)
	_mat.set_shader_parameter("size_px", size)
	_mat.set_shader_parameter("margin", margin)
	_mat.set_shader_parameter("inset", maxf(2.0, minf(p.x, p.y) * 0.035))
	_mat.set_shader_parameter("radius", minf(p.x, p.y) * 0.17)
	_mat.set_shader_parameter("shadow_off", minf(p.x, p.y) * 0.05)
	_place_glyph()

func _place_glyph() -> void:
	# symbol sits in the cell nearest to the centroid of the shape
	var cen := Vector2.ZERO
	for c in cells: cen += Vector2(c) + Vector2(0.5, 0.5)
	cen /= maxf(cells.size(), 1)
	var best := cells[0]; var bd := 1e9
	for c in cells:
		var d := (Vector2(c) + Vector2(0.5, 0.5)).distance_to(cen)
		if d < bd: bd = d; best = c
	var center := Vector2(margin, margin) + (Vector2(best) + Vector2(0.5, 0.5)) * cell_px
	# a rectangle keeps its symbol in the middle of the whole shape
	if cells.size() == grid.x * grid.y:
		center = Vector2(margin, margin) + Vector2(grid) * cell_px / 2.0
	var s := minf(cell_px.x, cell_px.y) * 0.46
	glyph.size = Vector2(s, s)
	glyph.position = center - glyph.size / 2.0
	glyph.queue_redraw()

func set_glow(v: float) -> void:
	_mat.set_shader_parameter("glow", v)

func set_dim(v: float) -> void:
	_mat.set_shader_parameter("dim", v)

## Top-left of the first cell, in this control's own coordinates.
func origin() -> Vector2:
	return Vector2(margin, margin)
