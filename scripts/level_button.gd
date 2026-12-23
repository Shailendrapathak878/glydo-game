extends TextureButton
class_name LevelButton
## Single paginated SELECT LEVEL tile: number + 3 stars (done/current/next) or padlock (locked).

signal level_pressed(level: int)

const FONT := preload("res://assets/fonts/Poppins-ExtraBold.ttf")
const TEX_DONE := preload("res://assets/ui/levels_grid/tile_done.png")
const TEX_CURRENT := preload("res://assets/ui/levels_grid/tile_current.png")
const TEX_NEXT := preload("res://assets/ui/levels_grid/tile_next.png")
const TEX_LOCKED := preload("res://assets/ui/levels_grid/tile_locked.png")
const STAR_ON := preload("res://assets/ui/levels_grid/star_on.png")
const STAR_OFF := preload("res://assets/ui/levels_grid/star_off.png")
const LOCK_TEX := preload("res://assets/ui/levels_grid/lock.png")

var level: int = 1
var _state: String = "locked"
var _star_count: int = 0
var _base_pos_x: float = 0.0
var _shaking: bool = false

@onready var num: Label = $Num
@onready var stars_box: Control = $Stars
@onready var lock: TextureRect = $Lock


func setup(lvl: int, state: String, star_count: int) -> void:
	level = lvl
	_state = state
	_star_count = clampi(star_count, 0, 3)
	if is_node_ready():
		_refresh()


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	_base_pos_x = position.x
	pressed.connect(func() -> void: level_pressed.emit(level))
	button_down.connect(func() -> void: _pop(0.95))
	button_up.connect(func() -> void: _pop(1.0))
	pivot_offset = size * 0.5
	num.add_theme_font_override("font", FONT)
	lock.texture = LOCK_TEX
	_refresh()


func set_base_x(x: float) -> void:
	position.x = x
	_base_pos_x = x


func shake() -> void:
	if _shaking:
		return
	_shaking = true
	var t := create_tween()
	for dx in [-12.0, 12.0, -8.0, 8.0, 0.0]:
		t.tween_property(self, "position:x", _base_pos_x + dx, 0.045)
	t.tween_callback(func() -> void: _shaking = false)


func _pop(s: float) -> void:
	create_tween().tween_property(self, "scale", Vector2(s, s), 0.08)


func _refresh() -> void:
	num.text = str(level)
	var fsz := 58 if level < 100 else (48 if level < 1000 else 42)
	num.add_theme_font_size_override("font_size", fsz)

	var is_locked := (_state == "locked")
	match _state:
		"done":
			texture_normal = TEX_DONE
		"current":
			texture_normal = TEX_CURRENT
		"next":
			texture_normal = TEX_NEXT
		_:
			texture_normal = TEX_LOCKED

	lock.visible = is_locked
	stars_box.visible = not is_locked

	if not is_locked:
		num.add_theme_color_override("font_color", Color(0.14, 0.07, 0.05))
		num.add_theme_color_override("font_outline_color", Color(1.0, 0.93, 0.75, 0.0))
		num.add_theme_constant_override("outline_size", 0)
	else:
		num.add_theme_color_override("font_color", Color(0.86, 0.87, 0.92))
		num.add_theme_color_override("font_outline_color", Color(0.12, 0.12, 0.18, 1.0))
		num.add_theme_constant_override("outline_size", 5)

	for i in range(3):
		(stars_box.get_child(i) as TextureRect).texture = STAR_ON if i < _star_count else STAR_OFF
