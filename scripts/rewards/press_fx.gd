extends Object
## Small squash on press, shared by every shop button.

static func attach(button: BaseButton, target: Control = null) -> void:
	var t: Control = target if target else button
	t.pivot_offset = t.size * 0.5
	button.button_down.connect(func(): _scale(t, 0.94, 0.07))
	button.button_up.connect(func(): _scale(t, 1.0, 0.16))

static func _scale(t: Control, to: float, time: float) -> void:
	t.create_tween().tween_property(t, "scale", Vector2.ONE * to, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
