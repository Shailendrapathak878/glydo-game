extends Control
## Animated Splash Screen using the official GLYDO logo, dark navy-to-purple gradient,
## golden progress bar, and smooth fade transition into Main.

const LOGO_PATH := "res://assets/textures/glydo_logo.png"
const MAIN_SCENE := "res://scenes/main.tscn"
const LOAD_TIME := 1.6

var _icon: TextureRect
var _bar: ProgressBar
var _status: Label
var _fade: ColorRect


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	_play()


func _build() -> void:
	add_child(UITheme.make_gradient_bg())

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.12, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	# Official GLYDO logo centered
	_icon = TextureRect.new()
	if ResourceLoader.exists(LOGO_PATH):
		_icon.texture = load(LOGO_PATH)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2(580, 580)
	_icon.size = Vector2(580, 580)
	_icon.set_anchors_preset(Control.PRESET_CENTER)
	_icon.position = Vector2(-290, -390)
	_icon.pivot_offset = Vector2(290, 290)
	add_child(_icon)

	# Golden loading bar
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 100.0
	_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.custom_minimum_size = Vector2(540, 26)
	_bar.size = Vector2(540, 26)
	_bar.position = Vector2(-270, -230)
	var bgs := StyleBoxFlat.new()
	bgs.bg_color = Color(0.1, 0.12, 0.3, 0.9)
	bgs.border_color = Color(0.4, 0.45, 0.9)
	bgs.set_border_width_all(3)
	bgs.set_corner_radius_all(14)
	var fl := StyleBoxFlat.new()
	fl.bg_color = Color("#FFC21A")
	fl.set_corner_radius_all(14)
	_bar.add_theme_stylebox_override("background", bgs)
	_bar.add_theme_stylebox_override("fill", fl)
	add_child(_bar)

	_status = Label.new()
	_status.text = "Loading..."
	_status.add_theme_font_size_override("font_size", 28)
	_status.add_theme_color_override("font_color", Color("#DFE4FF"))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_status.size = Vector2(540, 40)
	_status.position = Vector2(-270, -185)
	add_child(_status)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)


func _play() -> void:
	_icon.modulate.a = 0.0
	_icon.scale = Vector2(0.55, 0.55)
	_bar.modulate.a = 0.0
	_status.modulate.a = 0.0

	var t := create_tween()
	t.tween_property(_fade, "color:a", 0.0, 0.30)
	t.set_parallel(true)
	t.tween_property(_icon, "modulate:a", 1.0, 0.45)
	t.tween_property(_icon, "scale", Vector2.ONE, 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_bar, "modulate:a", 1.0, 0.35).set_delay(0.45)
	t.tween_property(_status, "modulate:a", 1.0, 0.35).set_delay(0.45)
	t.tween_property(_bar, "value", 100.0, LOAD_TIME).set_delay(0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	t.set_parallel(false)
	t.tween_callback(_go_main)

	var d := create_tween().set_loops()
	for txt in ["Loading", "Loading.", "Loading..", "Loading..."]:
		d.tween_callback(func() -> void: _status.text = txt)
		d.tween_interval(0.28)


func _go_main() -> void:
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.30)
	t.tween_callback(func() -> void: get_tree().change_scene_to_file(MAIN_SCENE))
