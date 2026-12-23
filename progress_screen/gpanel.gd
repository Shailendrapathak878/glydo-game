class_name GPanel
extends ColorRect
## Rounded gradient panel / progress bar drawn by panel.gdshader (resolution independent).

@export var radius := 20.0: set = _set_radius
@export var border := 0.0: set = _set_border
@export var top_color := Color("564a7e"): set = _set_top
@export var bottom_color := Color("413966"): set = _set_bottom
@export var border_top := Color("d9a95c"): set = _set_bt
@export var border_bottom := Color("a8763a"): set = _set_bb
## 0..1 draws a progress fill; -1 = plain panel
@export var fill := -1.0: set = _set_fill

var _mat: ShaderMaterial

func _init() -> void:
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://progress_screen/panel.gdshader")
	material = _mat
	resized.connect(_sync)

func _ready() -> void:
	_sync()

func set_fill_colors(top: Color, mid: Color, bot: Color) -> void:
	_mat.set_shader_parameter("fill_top", top)
	_mat.set_shader_parameter("fill_mid", mid)
	_mat.set_shader_parameter("fill_bot", bot)

func _sync() -> void:
	_mat.set_shader_parameter("size", size)
	_mat.set_shader_parameter("radius", radius)
	_mat.set_shader_parameter("border", border)
	_mat.set_shader_parameter("top_color", top_color)
	_mat.set_shader_parameter("bottom_color", bottom_color)
	_mat.set_shader_parameter("border_top", border_top)
	_mat.set_shader_parameter("border_bottom", border_bottom)
	_mat.set_shader_parameter("fill", fill)

func _set_radius(v: float) -> void: radius = v; _sync_safe()
func _set_border(v: float) -> void: border = v; _sync_safe()
func _set_top(v: Color) -> void: top_color = v; _sync_safe()
func _set_bottom(v: Color) -> void: bottom_color = v; _sync_safe()
func _set_bt(v: Color) -> void: border_top = v; _sync_safe()
func _set_bb(v: Color) -> void: border_bottom = v; _sync_safe()
func _set_fill(v: float) -> void: fill = v; _sync_safe()
func _sync_safe() -> void:
	if _mat: _sync()
