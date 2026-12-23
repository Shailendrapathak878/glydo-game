class_name SetPanel
extends ColorRect
## Rounded gradient panel with gold border (set_panel.gdshader). radius_bottom < 0 = same as radius.

@export var radius := 20.0: set = _a
@export var radius_bottom := -1.0: set = _b
@export var border := 0.0: set = _c
@export var top_color := Color("272a50"): set = _d
@export var bottom_color := Color("1d1f3c"): set = _e
@export var border_top := Color("d4a45e"): set = _f
@export var border_bottom := Color("94632b"): set = _g

var _mat: ShaderMaterial

func _init() -> void:
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://settings_screen/set_panel.gdshader")
	material = _mat
	resized.connect(_sync)

func _ready() -> void:
	_sync()

func _sync() -> void:
	_mat.set_shader_parameter("size", size)
	_mat.set_shader_parameter("radius", radius)
	_mat.set_shader_parameter("radius_b", radius_bottom)
	_mat.set_shader_parameter("border", border)
	_mat.set_shader_parameter("top_color", top_color)
	_mat.set_shader_parameter("bottom_color", bottom_color)
	_mat.set_shader_parameter("border_top", border_top)
	_mat.set_shader_parameter("border_bottom", border_bottom)

func _a(v: float) -> void: radius = v; _s()
func _b(v: float) -> void: radius_bottom = v; _s()
func _c(v: float) -> void: border = v; _s()
func _d(v: Color) -> void: top_color = v; _s()
func _e(v: Color) -> void: bottom_color = v; _s()
func _f(v: Color) -> void: border_top = v; _s()
func _g(v: Color) -> void: border_bottom = v; _s()
func _s() -> void:
	if _mat: _sync()
