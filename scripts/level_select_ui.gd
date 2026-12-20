extends Control
## Level Selection screen with star ratings and progression unlock state.

var _grid: GridContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	refresh()


func refresh() -> void:
	for child in _grid.get_children():
		child.queue_free()

	var count := LevelManager.get_level_count()
	for i in range(1, count + 1):
		var unlocked := SaveManager.is_level_unlocked(i)
		var stars := SaveManager.get_level_stars(i)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(210, 170)
		var star_txt := ""
		for s in range(3):
			star_txt += "★" if s < stars else "☆"

		btn.text = "%d\n%s" % [i, star_txt if unlocked else "LOCKED"]
		btn.disabled = not unlocked
		UITheme.style_button(btn, UITheme.TEAL if stars > 0 else UITheme.INDIGO, 22, 28)
		var lvl_id := i
		btn.pressed.connect(func() -> void:
			AudioManager.play_click()
			GameManager.start_campaign_level(lvl_id)
		)
		_grid.add_child(btn)


func _build_ui() -> void:
	add_child(UITheme.make_gradient_bg())

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	margin.add_child(vbox)

	var top := HBoxContainer.new()
	vbox.add_child(top)

	var back := Button.new()
	back.text = "< Back"
	back.custom_minimum_size = Vector2(160, 72)
	UITheme.style_button(back, Color("#2A3163"), 16, 24)
	back.pressed.connect(func() -> void:
		AudioManager.play_click()
		GameManager.go_home()
	)
	top.add_child(back)

	var title := Label.new()
	title.text = "SELECT LEVEL"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", UITheme.GOLD)
	top.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 20)
	_grid.add_theme_constant_override("v_separation", 20)
	scroll.add_child(_grid)
