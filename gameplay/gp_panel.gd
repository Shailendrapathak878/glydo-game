class_name GpPanel
extends ColorRect
## Rounded gradient panel with gold border, drawn by gp_panel.gdshader (resolution independent).

@export var radius := 20.0: set = _set_radius
@export var border := 0.0: set = _set_border
@export var top_color := Color("5a3a1c"): set = _set_top
@export var bottom_color := Color("34200f"): set = _set_bottom
@export var border_top := Color("ffd45e"): set = _set_bt
@export var border_bottom := Color("c9822a"): set = _set_bb
@export var fill := -1.0: set = _set_fill

var _mat: ShaderMaterial

func _init() -> void:
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://gameplay/gp_panel.gdshader")
	material = _mat
	resized.connect(_sync)

func _ready() -> void:
	_sync()

func _sync() -> void:
	_mat.set_shader_parameter("size", size)
	_mat.set_shader_parameter("radius", radius)
	_mat.set_shader_parameter("border", border)
	_mat.set_shader_parameter("top_color", top_color)
	_mat.set_shader_parameter("bottom_color", bottom_color)
	_mat.set_shader_parameter("border_top", border_top)
	_mat.set_shader_parameter("border_bottom", border_bottom)
	_mat.set_shader_parameter("fill", fill)

func _set_radius(v: float) -> void: radius = v; _s()
func _set_border(v: float) -> void: border = v; _s()
func _set_top(v: Color) -> void: top_color = v; _s()
func _set_bottom(v: Color) -> void: bottom_color = v; _s()
func _set_bt(v: Color) -> void: border_top = v; _s()
func _set_bb(v: Color) -> void: border_bottom = v; _s()
func _set_fill(v: float) -> void: fill = v; _s()
func _s() -> void:
	if _mat: _sync()
