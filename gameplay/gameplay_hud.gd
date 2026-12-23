class_name GameplayHud
extends Control
## Level banner, pause/info buttons, timer / moves / stars bar, Goal panel, Best panel.
## All values are pushed in through set_* functions; the HUD owns no game state.

signal pause_pressed
signal info_pressed

const NATIVE_TOP := 158.0       # y of the level banner in the 899x1599 target

var _banner: GpPanel
var _level_label: Label
var _laurels: Array[TextureRect] = []
var _pause: GpPanel
var _info: GpPanel
var _timer_pill: GpPanel
var _moves_pill: GpPanel
var _stars_pill: GpPanel
var _timer_label: Label
var _moves_title: Label
var _moves_label: Label
var _stars: Array[TextureRect] = []
var _goal: GpPanel
var _goal_rows: Control
var _goal_title: Label
var _blocks_label: Label
var _best: GpPanel
var _best_label: Label
var _vp_w := 1080.0
var _goal_count := 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()

func _y(native_y: float) -> float:
	return GpTheme.d(native_y - NATIVE_TOP)

func _brown(r: float, b: float) -> GpPanel:
	var p := GpTheme.panel(GpTheme.d(r), GpTheme.d(b), Color("5b3a1d"), Color("2c190b"))
	p.border_top = Color("ffd75f"); p.border_bottom = Color("c98429")
	return p

func _build() -> void:
	_banner = _brown(36, 4); add_child(_banner)
	for side in 2:
		var l := GpTheme.image("hud/laurel_left" if side == 0 else "hud/laurel_right")
		add_child(l); _laurels.append(l)
	_level_label = GpTheme.label("LEVEL 1", GpTheme.fit_size("LEVEL 28", 176), GpTheme.CREAM, 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
	_level_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5)); _level_label.add_theme_constant_override("shadow_offset_y", 3)
	_banner.add_child(_level_label)

	_pause = _round_button(49)
	for i in 2:
		var bar := GpTheme.panel(GpTheme.d(4), 0, Color("ffd45e"), Color("f0a222"))
		bar.size = Vector2(GpTheme.d(12), GpTheme.d(40)); bar.position = Vector2(GpTheme.d(34 + i * 17), GpTheme.d(29))
		_pause.add_child(bar)
	_info = _round_button(43)
	var i_label := GpTheme.label("i", int(GpTheme.d(54)), GpTheme.GOLD, 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
	i_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _info.add_child(i_label)
	_pause.gui_input.connect(func(e): _button_input(e, _pause, pause_pressed))
	_info.gui_input.connect(func(e): _button_input(e, _info, info_pressed))

	_timer_pill = _brown(37, 3.5); add_child(_timer_pill)
	var clock := GpTheme.image("hud/clock"); _timer_pill.add_child(clock)
	clock.position = Vector2(GpTheme.d(168 - 138), GpTheme.d(36 - 20) - clock.size.y / 2.0 + GpTheme.d(20) - GpTheme.d(1))
	_timer_label = GpTheme.label("00:00", GpTheme.fit_size("01:25", 90), Color("fff6dc"), 0, HORIZONTAL_ALIGNMENT_LEFT, 900)
	_timer_pill.add_child(_timer_label)
	_moves_pill = _brown(37, 3.5); add_child(_moves_pill)
	var arrows := GpTheme.image("hud/moves_arrows"); _moves_pill.add_child(arrows)
	arrows.position = Vector2(GpTheme.d(22), GpTheme.d(37) - arrows.size.y / 2.0)
	_moves_title = GpTheme.label("Moves", GpTheme.fit_size("Moves", 69), Color("fff6dc"), 0, HORIZONTAL_ALIGNMENT_CENTER, 800)
	_moves_label = GpTheme.label("0/0", GpTheme.fit_size("0/12", 56), Color("fff6dc"), 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
	_moves_pill.add_child(_moves_title); _moves_pill.add_child(_moves_label)
	_stars_pill = _brown(37, 3.5); add_child(_stars_pill)
	for i in 3:
		var s := GpTheme.image("hud/star"); _stars_pill.add_child(s); _stars.append(s)

	_goal = GpTheme.panel(GpTheme.d(18), GpTheme.d(3), Color("33200f"), Color("1d110a"))
	_goal.border_top = Color("ffd45e"); _goal.border_bottom = Color("d58f2a")
	add_child(_goal)
	_goal_title = GpTheme.label("Goal", GpTheme.fit_size("Goal", 63), GpTheme.GOLD, 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
	_goal.add_child(_goal_title)
	_goal_rows = Control.new(); _goal_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE; _goal.add_child(_goal_rows)
	_blocks_label = GpTheme.label("", GpTheme.fit_size("Blocks: 3", 62), Color("d9b982"), 0, HORIZONTAL_ALIGNMENT_CENTER, 800)
	_goal.add_child(_blocks_label)

	_best = GpTheme.panel(GpTheme.d(18), GpTheme.d(3), Color("33200f"), Color("1d110a"))
	_best.border_top = Color("ffd45e"); _best.border_bottom = Color("d58f2a")
	add_child(_best)
	var crown := GpTheme.image("hud/crown"); _best.add_child(crown)
	crown.position = Vector2((GpTheme.d(115) - crown.size.x) / 2.0, GpTheme.d(12))
	var best_t := GpTheme.label("Best", GpTheme.fit_size("Best", 58), GpTheme.GOLD, 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
	best_t.position = Vector2(0, GpTheme.d(56)); best_t.size = Vector2(GpTheme.d(115), GpTheme.d(36))
	_best.add_child(best_t)
	_best_label = GpTheme.label("0", GpTheme.fit_size("10", 42), Color("fff6dc"), 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
	_best_label.position = Vector2(0, GpTheme.d(94)); _best_label.size = Vector2(GpTheme.d(115), GpTheme.d(46))
	_best.add_child(_best_label)

func _round_button(r_native: float) -> GpPanel:
	var p := GpTheme.panel(GpTheme.d(r_native), GpTheme.d(4), Color("7a4a20"), Color("34200f"))
	p.border_top = Color("ffd75f"); p.border_bottom = Color("c98429")
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.size = Vector2.ONE * GpTheme.d(r_native * 2.0)
	p.pivot_offset = p.size / 2.0
	add_child(p)
	return p

func _button_input(e: InputEvent, b: Control, sig: Signal) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			b.scale = Vector2(0.92, 0.92)
		else:
			b.scale = Vector2.ONE
			if b.get_rect().grow(0).has_point(b.position + e.position * b.scale):
				sig.emit()

## Positions everything for a viewport `w` units wide (left items hug the left edge, right items the right).
func layout(w: float) -> void:
	_vp_w = w
	var cx := w / 2.0
	var X := func(nx: float) -> float: return cx + GpTheme.d(nx - 449.5)
	size = Vector2(w, GpTheme.d(330))
	_banner.size = Vector2(GpTheme.d(322), GpTheme.d(72)); _banner.position = Vector2(X.call(290.0), 0)
	_level_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_laurels[0].position = _banner.position + Vector2(GpTheme.d(-28), GpTheme.d(8))
	_laurels[1].position = _banner.position + Vector2(GpTheme.d(312), GpTheme.d(8))
	_pause.position = Vector2(GpTheme.d(20), _y(183.0))
	_info.position = Vector2(w - _info.size.x - GpTheme.d(15), _y(188.0))
	var by := _y(243.0); var bh := GpTheme.d(75)
	_timer_pill.size = Vector2(GpTheme.d(220), bh); _timer_pill.position = Vector2(X.call(138.0), by)
	_moves_pill.size = Vector2(GpTheme.d(183), bh); _moves_pill.position = Vector2(X.call(362.0), by)
	_stars_pill.size = Vector2(GpTheme.d(210), bh); _stars_pill.position = Vector2(X.call(555.0), by)
	_timer_label.position = Vector2(GpTheme.d(95), 0); _timer_label.size = Vector2(GpTheme.d(120), bh)
	_moves_title.position = Vector2(GpTheme.d(66), GpTheme.d(6)); _moves_title.size = Vector2(GpTheme.d(100), GpTheme.d(30))
	_moves_label.position = Vector2(GpTheme.d(66), GpTheme.d(33)); _moves_label.size = Vector2(GpTheme.d(100), GpTheme.d(36))
	for i in 3:
		_stars[i].position = Vector2(GpTheme.d(33 + i * 49) - _stars[i].size.x / 2.0 + GpTheme.d(14), bh / 2.0 - _stars[i].size.y / 2.0)
	_goal.position = Vector2(GpTheme.d(12), _y(315.0))
	_layout_goal()
	_best.size = Vector2(GpTheme.d(115), GpTheme.d(144)); _best.position = Vector2(w - GpTheme.d(899 - 885), _y(303.0))
	_best.position.x = w - GpTheme.d(115) - GpTheme.d(14)

func _layout_goal() -> void:
	var rows := maxi(_goal_count, 1)
	_goal.size = Vector2(GpTheme.d(123), GpTheme.d(48 + rows * 50 + 30))
	_goal_title.position = Vector2(0, GpTheme.d(4)); _goal_title.size = Vector2(_goal.size.x, GpTheme.d(40))
	_blocks_label.position = Vector2(0, _goal.size.y - GpTheme.d(30)); _blocks_label.size = Vector2(_goal.size.x, GpTheme.d(24))

## Rect of the Goal / Best panels in this node's parent coordinates (used to keep them off the board).
func panel_rects() -> Array[Rect2]:
	return [Rect2(position + _goal.position, _goal.size), Rect2(position + _best.position, _best.size)]

func bottom() -> float:
	return position.y + _timer_pill.position.y + _timer_pill.size.y

# ---------------------------------------------------------------- values
func set_level(n: int) -> void:
	_level_label.text = "LEVEL %d" % n

func set_time(seconds: int) -> void:
	_timer_label.text = "%02d:%02d" % [seconds / 60, seconds % 60]

func set_frozen(on: bool) -> void:
	_timer_label.add_theme_color_override("font_color", Color("9fe4ff") if on else Color("fff6dc"))

func set_moves(moves: int, limit: int) -> void:
	_moves_label.text = "%d/%d" % [moves, limit]
	_moves_label.add_theme_color_override("font_color", Color("ff8a7a") if moves > limit else Color("fff6dc"))

func set_stars(n: int) -> void:
	for i in 3:
		_stars[i].modulate = Color.WHITE if i < n else Color(0.28, 0.24, 0.22, 0.9)

func pop_star(i: int) -> void:
	var s := _stars[clampi(i, 0, 2)]
	s.pivot_offset = s.size / 2.0
	var tw := create_tween()
	tw.tween_property(s, "scale", Vector2(1.5, 1.5), 0.12)
	tw.tween_property(s, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK)

## goal: Array of {color, done, need}
func set_goal(goal: Array, blocks_left: int) -> void:
	_goal_count = goal.size()
	for n in _goal_rows.get_children(): n.queue_free()
	var fs := GpTheme.fit_size("0/2", 40)
	for i in goal.size():
		var g: Dictionary = goal[i]
		var pal: Array = GpTheme.COLORS[g.color]
		var icon := GpTheme.panel(GpTheme.d(7), GpTheme.d(1.5), pal[0], pal[1])
		icon.border_top = pal[2]; icon.border_bottom = pal[2]
		icon.size = Vector2(GpTheme.d(40), GpTheme.d(32)); icon.position = Vector2(GpTheme.d(8), GpTheme.d(50 + i * 50))
		_goal_rows.add_child(icon)
		var gl := SymbolGlyph.new(); gl.tint = GpTheme.SYMBOL_COLOR[g.color]; gl.symbol = LevelData.SYMBOLS[g.color]
		gl.size = Vector2(GpTheme.d(22), GpTheme.d(22)); gl.position = (icon.size - gl.size) / 2.0
		icon.add_child(gl)
		var t := GpTheme.label("%d/%d" % [g.done, g.need], fs, Color("fff6dc"), 0, HORIZONTAL_ALIGNMENT_LEFT, 900)
		t.position = Vector2(GpTheme.d(56), GpTheme.d(46 + i * 50)); t.size = Vector2(GpTheme.d(64), GpTheme.d(40))
		_goal_rows.add_child(t)
	_blocks_label.text = "Blocks: %d" % blocks_left
	_layout_goal()

func set_best(v: int) -> void:
	_best_label.text = str(v) if v > 0 else "-"
