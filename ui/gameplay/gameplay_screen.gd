extends Control

signal booster_pressed(id: String)

const UI = preload("res://ui/gameplay/ui_style.gd")
const Board = preload("res://ui/gameplay/dynamic_board.gd")

var board: Control
var labels := {}
var size_n := 6
var moves := 0
var time_left := 89.0
var history := []
var start := {}

func _ready() -> void:
	var look = Theme.new()
	if ResourceLoader.exists(UI.ART + "font.ttf"):
		look.default_font = load(UI.ART + "font.ttf")
	look.set_color("font_color", "Label", Color("ffe9b0"))
	look.set_color("font_color", "Button", Color("fff3d0"))
	look.set_constant("outline_size", "Button", 6)
	look.set_color("font_outline_color", "Button", Color("2a1606"))
	theme = look
	var bg = TextureRect.new()
	bg.texture = _art("backgrounds/temple")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)
	bg.set_anchors_preset(PRESET_FULL_RECT)
	var margin = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_preset(PRESET_FULL_RECT)
	var safe = DisplayServer.get_display_safe_area()
	var screen = DisplayServer.screen_get_size()
	var top = 0.0
	if OS.has_feature("mobile"):
		top = safe.position.y * get_viewport_rect().size.y / screen.y
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16 + (int(top) if side == "top" else 0))
	var col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)

	var ad = _row(col, 160)
	var ad_box = PanelContainer.new()
	ad_box.size_flags_horizontal = SIZE_EXPAND_FILL
	ad_box.add_theme_stylebox_override("panel", UI.tex("banners/ad"))
	ad.add_child(ad_box)
	var inner = HBoxContainer.new()
	ad_box.add_child(inner)
	inner.add_child(_label("AD", 24))
	var words = _label("Play More Puzzle Games!\nNew Levels Everyday", 30)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	inner.add_child(words)
	inner.add_child(_button("Play Now ›", func(): _say("Demo banner tapped"), "buttons/play"))
	var close = _button("✕", func(): ad.hide(), "banners/ad")
	close.size_flags_vertical = SIZE_SHRINK_BEGIN
	inner.add_child(close)

	var head = _row(col, 120)
	head.add_child(_icon_button("pause", _pause))
	labels.level = _button("", _next_size)
	labels.level.size_flags_horizontal = SIZE_EXPAND_FILL
	labels.level.add_theme_font_size_override("font_size", 52)
	head.add_child(labels.level)
	head.add_child(_icon_button("info", func(): _say("Swipe blocks into matching gates")))

	var info = _row(col, 90)
	for key in ["timer", "moves", "stars"]:
		var chip = _button("", func(): pass)
		chip.size_flags_horizontal = SIZE_EXPAND_FILL
		chip.mouse_filter = MOUSE_FILTER_IGNORE
		info.add_child(chip)
		labels[key] = chip
	labels.timer.icon = _art("icons/timer")
	labels.moves.icon = _art("icons/swap")
	for chip in [labels.timer, labels.moves]:
		chip.expand_icon = true
	var stars = HBoxContainer.new()
	stars.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.stars.add_child(stars)
	stars.set_anchors_preset(PRESET_FULL_RECT)
	for i in 3:
		var star = TextureRect.new()
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.custom_minimum_size = Vector2(72, 72)
		star.size_flags_vertical = SIZE_SHRINK_CENTER
		stars.add_child(star)
	labels.star_row = stars

	var side_row = _row(col, 150)
	side_row.custom_minimum_size.y = 190
	var goal_box = _panel(side_row)
	labels.goal = RichTextLabel.new()
	labels.goal.bbcode_enabled = true
	labels.goal.fit_content = true
	labels.goal.autowrap_mode = TextServer.AUTOWRAP_OFF
	labels.goal.add_theme_font_size_override("normal_font_size", 28)
	goal_box.add_child(labels.goal)
	var gap = Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	side_row.add_child(gap)
	labels.best = _button("", func(): pass)
	labels.best.icon = _art("icons/crown")
	labels.best.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	labels.best.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	labels.best.expand_icon = true
	labels.best.custom_minimum_size.x = 180
	side_row.add_child(labels.best)

	board = Board.new()
	board.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(board)
	board.moved.connect(func(): moves += 1; _refresh())
	board.move_requested.connect(func(_i, _d): history.append([board.level.duplicate(true), moves]))
	board.block_exited.connect(func(c): _say(c.capitalize() + " goal complete!"))

	var bar = _row(col, 180)
	var badges = {"Undo": "3", "Hint": "3", "Freeze": "1", "Hammer": "video", "Swap": "video"}
	for id in ["Undo", "Restart", "Hint", "Hammer", "Freeze", "Swap"]:
		var btn = _button(id, _boost.bind(id))
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 27)
		btn.icon = _art("icons/" + id.to_lower())
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.expand_icon = true
		bar.add_child(btn)
		if id in badges:
			var badge: Control
			if badges[id] == "video":
				badge = TextureRect.new()
				badge.texture = _art("icons/video")
				badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			else:
				badge = _label(badges[id], 28)
				badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				badge.add_theme_color_override("font_color", Color("3d2410"))
				badge.add_theme_stylebox_override("normal", UI.box(UI.GOLD, 26, 3))
			badge.mouse_filter = MOUSE_FILTER_IGNORE
			btn.add_child(badge)
			badge.set_anchors_preset(PRESET_TOP_RIGHT)
			badge.offset_left = -46
			badge.offset_right = 6
			badge.offset_top = -18
			badge.offset_bottom = 34
	var tip_box = _panel(col)
	tip_box.custom_minimum_size.y = 80
	labels.tip = _label("", 30)
	labels.tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_box.add_child(labels.tip)
	_load(_demo_level(size_n))

# Entry point for real level data.
func _load(data: Dictionary) -> void:
	start = data.duplicate(true)
	history.clear()
	moves = 0
	time_left = data.get("time", 90)
	board.set_level(data)
	board.modulate.a = 0
	create_tween().tween_property(board, "modulate:a", 1.0, 0.35)
	_say("Use boosters to solve tricky levels!")
	_refresh()

func _demo_level(n: int) -> Dictionary:
	return {"number": 12, "cols": n, "rows": n, "time": 89, "par": 7, "best": 7,
		"stones": [Vector2i(2, 2), Vector2i(n - 1, n - 1)],
		"blocks": [{"color": "red", "cells": [Vector2i(0, 0), Vector2i(0, 1)]},
			{"color": "blue", "cells": [Vector2i(1, n - 2), Vector2i(2, n - 2)]},
			{"color": "yellow", "cells": [Vector2i(n - 2, 1)]}],
		"gates": [{"color": "red", "side": "right", "start": 0, "length": 2},
			{"color": "blue", "side": "bottom", "start": 1, "length": 2},
			{"color": "yellow", "side": "left", "start": 1, "length": 1}]}

func _process(delta: float) -> void:
	if board and not board.level.blocks.is_empty():
		time_left = maxf(0, time_left - delta)
		var t = ceili(time_left)
		labels.timer.text = "%02d:%02d" % [t / 60, t % 60]
		labels.timer.modulate = Color("ff6b5e") if t <= 10 else Color.WHITE
		board.mouse_filter = MOUSE_FILTER_IGNORE if t == 0 else MOUSE_FILTER_STOP

func _refresh() -> void:
	var lv = board.level
	labels.level.text = "LEVEL %d" % lv.number
	labels.moves.text = "Moves: %d/%d" % [moves, lv.par]
	var won: bool = lv.blocks.is_empty() and moves <= lv.par
	for star in labels.star_row.get_children():
		star.texture = _art("icons/star" if won else "icons/star_empty")
	if won:
		labels.star_row.modulate = Color(2, 2, 2)
		create_tween().tween_property(labels.star_row, "modulate", Color.WHITE, 0.6)
	labels.best.text = "Best\n%d" % lv.best
	var goal := "[center]Goal"
	for b in start.blocks:
		var left = lv.blocks.any(func(x): return x.color == b.color)
		goal += "\n[img=32]%sblocks/%s.png[/img] %d/1" % [UI.ART, b.color, 0 if left else 1]
	labels.goal.text = goal + "[/center]"

func _boost(id: String) -> void:
	booster_pressed.emit(id.to_lower())
	if id == "Restart":
		_load(start)
	elif id == "Undo" and not history.is_empty():
		var last = history.pop_back()
		board.set_level(last[0])
		moves = last[1]
		_refresh()
	elif id != "Undo":
		_say(id + ": connect to your booster logic")

func _next_size() -> void:
	size_n = 4 if size_n == 8 else size_n + 1
	_load(_demo_level(size_n))

func _pause() -> void:
	set_process(not is_processing())
	board.visible = is_processing()
	_say("" if board.visible else "Paused")

func _say(text: String) -> void:
	labels.tip.text = text

func _row(parent: Control, h: int) -> HBoxContainer:
	var r = HBoxContainer.new()
	r.custom_minimum_size.y = h
	r.add_theme_constant_override("separation", 10)
	parent.add_child(r)
	return r

func _label(text: String, font := 30) -> Label:
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font)
	return l

func _art(path: String) -> Texture2D:
	return load(UI.ART + path + ".png")

func _panel(parent: Control) -> PanelContainer:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.tex("hud/panel"))
	parent.add_child(p)
	return p

func _icon_button(id: String, action: Callable) -> Button:
	var b = _button("", action)
	b.icon = _art("icons/" + id)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(120, 120)
	return b

func _button(text: String, action: Callable, skin := "hud/panel") -> Button:
	var b = Button.new()
	b.text = text
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override("font_size", 30)
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, UI.tex(skin))
	b.button_down.connect(func(): b.pivot_offset = b.size / 2; create_tween().tween_property(b, "scale", Vector2.ONE * 0.92, 0.06))
	b.button_up.connect(func(): create_tween().tween_property(b, "scale", Vector2.ONE, 0.1))
	b.pressed.connect(action)
	return b
