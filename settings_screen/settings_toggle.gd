class_name SettingsToggle
extends Control
## ON/OFF switch: green track with gold rim and a sliding gold knob. Native size 92 x 41.

signal toggled(on: bool)

const W := 92.0
const H := 41.0

var on := true
var _track: SetPanel
var _label: Label
var _knob: TextureRect
var _tween: Tween

func _init() -> void:
	custom_minimum_size = Vector2(SetTheme.d(W), SetTheme.d(H))
	size = custom_minimum_size
	pivot_offset = size / 2.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	_track = SetTheme.panel(SetTheme.d(H / 2.0), SetTheme.d(3.2), Color("3fb257"), Color("23853d"), Color("d9ad66"), Color("9b6a30"))
	add_child(_track)
	_track.size = size
	_label = SetTheme.label("ON", SetTheme.fit_size("ON", 29.5), Color("f4fff0"), HORIZONTAL_ALIGNMENT_CENTER, 900, 4)
	add_child(_label)
	_knob = SetTheme.image("buttons/toggle_knob")
	add_child(_knob)
	_apply(false)

func set_on(v: bool, animate := false) -> void:
	on = v
	_apply(animate)

func _apply(animate: bool) -> void:
	var pad := SetTheme.d(4.0)
	var kx := size.x - _knob.size.x - pad if on else pad
	var ky := (size.y - _knob.size.y) / 2.0
	_label.text = "ON" if on else "OFF"
	_label.size = Vector2(size.x - _knob.size.x - pad * 3.0, size.y)
	_label.position = Vector2(pad * 1.5, 0) if on else Vector2(_knob.size.x + pad * 1.5, 0)
	_track.top_color = Color("3fb257") if on else Color("5a5f82")
	_track.bottom_color = Color("23853d") if on else Color("3a3e5e")
	if _tween: _tween.kill()
	if animate:
		_tween = create_tween()
		_tween.tween_property(_knob, "position", Vector2(kx, ky), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_knob.position = Vector2(kx, ky)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			scale = Vector2(0.95, 0.95)
		else:
			scale = Vector2.ONE
			if Rect2(Vector2.ZERO, size).has_point(e.position):
				on = not on
				_apply(true)
				toggled.emit(on)
