class_name BoardSkinHud
extends Control
## Exact 901x1600 BoardSkin visual HUD layer for GLYDO's live BoardController gameplay.
## Renders: top full-width Ad Banner, title-case Level plaque + laurels, Pause/Info round
## gold buttons, Timer/Moves/Stars pills, Goal & Best panels, stone ledge, 6 dark-wood
## booster buttons (count & pink video badges), tip pill, and corner foliage.
## Extra height on taller phones (9:20, 9:21) goes between HUD and boosters.

signal pause_pressed
signal info_pressed
signal booster_pressed(id: String)
signal ad_closed

const REF_W := 901.0
const REF_H := 1600.0
const FONT_HEAVY := "res://assets/fonts/Inter-ExtraBold.otf"
const FONT_BODY := "res://assets/fonts/Inter-Medium.otf"
const ASSET_DIR := "res://assets/ui/board/"
const GOLD := Color("f1c75a")
const CREAM := Color("fff1c9")

const COLORS := {
	"coral": [Color("ff4a3d"), Color("c2101a"), Color("8c0a12")],
	"red": [Color("ff4a3d"), Color("c2101a"), Color("8c0a12")],
	"teal": [Color("2fe0c0"), Color("0fa58f"), Color("0a7466")],
	"amber": [Color("ffc233"), Color("f39a0c"), Color("b86a05")],
	"orange": [Color("ffc233"), Color("f39a0c"), Color("b86a05")],
	"indigo": [Color("2f6bff"), Color("1238d6"), Color("0a2394")],
	"blue": [Color("2f6bff"), Color("1238d6"), Color("0a2394")],
	"plum": [Color("e23bff"), Color("a617c9"), Color("720a8c")],
	"magenta": [Color("e23bff"), Color("a617c9"), Color("720a8c")],
}

var show_ad := true
var level_title := "Level 1"
var time_text := "00:00"
var moves := 0
var max_moves := 0
var stars := 3
var best_val := "-"
var goals: Array = []          # [{color, symbol, text}]
var tip_text := "Use boosters to solve tricky levels!"
var boosters: Array = [
	{"id": "undo", "label": "Undo", "count": 3},
	{"id": "restart", "label": "Restart"},
	{"id": "hint", "label": "Hint", "count": 3},
	{"id": "hammer", "label": "Hammer", "video": true},
	{"id": "freeze", "label": "Freeze", "video": true},
	{"id": "swap", "label": "Swap", "video": true},
]

var _s := 1.0
var _fonts := {}
var _tex_cache := {}
var _dirty := false


class Box extends Control:
	var fn: Callable
	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_rebuild)
	_rebuild.call_deferred()


func mark_dirty_and_rebuild() -> void:
	if _dirty:
		return
	_dirty = true
	call_deferred("_do_rebuild")


func _do_rebuild() -> void:
	_dirty = false
	_rebuild()


func get_element_rects_px() -> Dictionary:
	## Key layout bounding boxes in viewport pixels (for visual QA).
	var hr := (size.y / _s) if _s > 0.0 else REF_H
	var extra := maxf(0.0, hr - REF_H)
	var to_px := func(r: Rect2) -> Rect2:
		return Rect2(r.position.x * _s, r.position.y * _s, r.size.x * _s, r.size.y * _s)
	return {
		"banner": to_px.call(Rect2(55, 0, 807, 132)),
		"level_plaque": to_px.call(Rect2(290, 158, 322, 72)),
		"stat_pills": to_px.call(Rect2(138, 244, 630, 72)),
		"goal_panel": to_px.call(Rect2(10, 316, 125, 168)),
		"best_panel": to_px.call(Rect2(772, 304, 116, 144)),
		"boosters": to_px.call(Rect2(18, 1286 + extra, 872, 150)),
		"tip_pill": to_px.call(Rect2(178, 1456 + extra, 548, 74)),
	}


func _font(p: String) -> Font:
	if not _fonts.has(p):
		_fonts[p] = load(p) if ResourceLoader.exists(p) else null
	return _fonts[p]


func _tex(n: String) -> Texture2D:
	if not _tex_cache.has(n):
		var p := ASSET_DIR + n + ".png"
		_tex_cache[n] = load(p) if ResourceLoader.exists(p) else null
	return _tex_cache[n]


func _tex_path(p: String) -> Texture2D:
	if not _tex_cache.has(p):
		_tex_cache[p] = load(p) if ResourceLoader.exists(p) else null
	return _tex_cache[p]


func _lerpc(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, clampf(t, 0.0, 1.0))


func _rr_pts(r: Rect2, rad: float, seg := 8) -> PackedVector2Array:
	rad = minf(rad, minf(r.size.x, r.size.y) * 0.5 - 0.01)
	var pts := PackedVector2Array()
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for i in 4:
		for j in seg + 1:
			var a := -PI / 2.0 + (i + float(j) / seg) * PI / 2.0
			pts.append(cs[i] + Vector2(cos(a), sin(a)) * rad)
	return pts


func _grad_rr(ci: CanvasItem, r: Rect2, rad: float, stops: Array) -> void:
	var pts := _rr_pts(r, rad)
	var cols := PackedColorArray()
	for p in pts:
		var t: float = (p.y - r.position.y) / maxf(r.size.y, 1.0)
		var c: Color = stops[stops.size() - 1][1]
		for i in range(stops.size() - 1):
			if t <= stops[i + 1][0]:
				c = _lerpc(stops[i][1], stops[i + 1][1], (t - stops[i][0]) / maxf(stops[i + 1][0] - stops[i][0], 0.0001))
				break
		cols.append(c)
	ci.draw_polygon(pts, cols)


func _outline(ci: CanvasItem, r: Rect2, rad: float, col: Color, w: float) -> void:
	var pts := _rr_pts(r, rad)
	pts.append(pts[0])
	ci.draw_polyline(pts, col, w, true)


func _box(parent: Node, rect: Rect2, fn: Callable) -> Box:
	var b := Box.new()
	b.position = rect.position
	b.size = rect.size
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.fn = fn
	parent.add_child(b)
	return b


func _lbl(parent: Node, text: String, sz: int, col: Color, rect: Rect2, align := HORIZONTAL_ALIGNMENT_CENTER,
		heavy := true, outline := 0, ocol := Color(0, 0, 0, 0.6)) -> Label:
	var l := Label.new()
	l.text = text
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := _font(FONT_HEAVY if heavy else FONT_BODY)
	if f:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", ocol)
	parent.add_child(l)
	return l


func _tex_rect(parent: Node, key: String, rect: Rect2) -> void:
	var t := _tex(key)
	if t == null:
		return
	var tr := TextureRect.new()
	tr.texture = t
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.position = rect.position
	tr.size = rect.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


func _tex_path_rect(parent: Node, path: String, rect: Rect2) -> void:
	var t := _tex_path(path)
	if t == null:
		return
	var tr := TextureRect.new()
	tr.texture = t
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.position = rect.position
	tr.size = rect.size
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


func _symbol(ci: CanvasItem, kind: String, c: Vector2, r: float, col := Color("fff4e0")) -> void:
	var w := maxf(r * 0.28, 3.0)
	match kind:
		"circle":
			ci.draw_arc(c, r, 0, TAU, 36, col, w, true)
		"diamond":
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 1.1), c + Vector2(r * 1.1, 0), c + Vector2(0, r * 1.1), c + Vector2(-r * 1.1, 0), c + Vector2(0, -r * 1.1)]), col, w, true)
		"triangle":
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 1.05), c + Vector2(r * 1.1, r * 0.85), c + Vector2(-r * 1.1, r * 0.85), c + Vector2(0, -r * 1.05)]), col, w, true)
		"square":
			ci.draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2), col, false, w)
		"plus":
			ci.draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), col, w, true)
			ci.draw_line(c + Vector2(0, -r), c + Vector2(0, r), col, w, true)


func _star(ci: CanvasItem, c: Vector2, r: float, filled: bool) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.47))
	if filled:
		var cols := PackedColorArray()
		for p in pts:
			cols.append(_lerpc(Color("ffe680"), Color("e79a1c"), (p.y - (c.y - r)) / (r * 2.0)))
		ci.draw_polygon(pts, cols)
		ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("8a5420"), 2.0, true)
	else:
		ci.draw_colored_polygon(pts, Color("3c2818"))
		ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("7a5a38"), 2.0, true)


func _pill(parent: Node, r: Rect2) -> void:
	_box(parent, r.grow(8), func(ci):
		var rr := Rect2(Vector2(8, 8), r.size)
		_grad_rr(ci, Rect2(rr.position + Vector2(0, 4), rr.size), r.size.y * 0.5, [[0, Color(0, 0, 0, 0.35)], [1, Color(0, 0, 0, 0.35)]])
		_grad_rr(ci, rr, r.size.y * 0.5, [[0, Color("f7d070")], [0.5, Color("c98c3c")], [1, Color("8a5420")]])
		_grad_rr(ci, rr.grow(-4), r.size.y * 0.5 - 4, [[0, Color("5d3519")], [1, Color("3b200e")]])
		_outline(ci, rr.grow(-5), r.size.y * 0.5 - 5, Color("d9a24a", 0.55), 1.5))


func _pill_panel(parent: Node, r: Rect2) -> void:
	_box(parent, r.grow(8), func(ci):
		var rr := Rect2(Vector2(8, 8), r.size)
		_grad_rr(ci, Rect2(rr.position + Vector2(0, 4), rr.size), 18, [[0, Color(0, 0, 0, 0.35)], [1, Color(0, 0, 0, 0.35)]])
		_grad_rr(ci, rr, 18, [[0, Color("f7d070")], [0.5, Color("c98c3c")], [1, Color("8a5420")]])
		_grad_rr(ci, rr.grow(-4), 15, [[0, Color("4a2c16")], [1, Color("2f1a0c")]])
		_outline(ci, rr.grow(-5), 14, Color("d9a24a", 0.5), 1.5))


func _round_btn(parent: Node, c: Vector2, r: float, kind: String, on_press: Callable) -> void:
	var b := _box(parent, Rect2(c - Vector2(r + 8, r + 8), Vector2(r + 8, r + 8) * 2), func(ci):
		var o := Vector2(r + 8, r + 8)
		ci.draw_circle(o + Vector2(0, 4), r, Color(0, 0, 0, 0.45))
		ci.draw_circle(o, r, Color("f4c860"))
		ci.draw_circle(o, r - 4, Color("a9701f"))
		ci.draw_circle(o, r - 8, Color("6a3c18"))
		ci.draw_circle(o + Vector2(0, -2), r - 10, Color("7a4620"))
		ci.draw_arc(o, r - 11, PI * 1.1, PI * 1.9, 24, Color("c98c3c", 0.8), 2.0, true)
		if kind == "pause":
			_grad_rr(ci, Rect2(o + Vector2(-17, -22), Vector2(12, 44)), 4, [[0, Color("ffe27a")], [1, Color("e79a1c")]])
			_grad_rr(ci, Rect2(o + Vector2(5, -22), Vector2(12, 44)), 4, [[0, Color("ffe27a")], [1, Color("e79a1c")]]))
	if kind == "info":
		_lbl(b, "i", int(r * 1.15), Color("ffd45a"), Rect2(0, 0, (r + 8) * 2, (r + 8) * 2 - 4))
	var btn := Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.size = b.size
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(on_press)
	b.add_child(btn)


func _rebuild() -> void:
	var sz := size if size.x > 10.0 else get_viewport_rect().size
	if sz.x < 10.0:
		return
	for ch in get_children():
		ch.queue_free()
	_s = sz.x / REF_W
	var hr := sz.y / _s
	var extra := maxf(0.0, hr - REF_H)

	var stage := Control.new()
	stage.scale = Vector2(_s, _s)
	stage.size = Vector2(REF_W, hr)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)

	_build_hud(stage)
	if show_ad:
		_build_banner(stage)
	var bot := Control.new()
	bot.position = Vector2(0, extra)
	bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(bot)
	_build_bottom(bot)


func _build_hud(stage: Control) -> void:
	# Clean alpha top corner leaves
	_tex_path_rect(stage, "res://assets/ui/gameplay/backgrounds/leaves_top_left.png", Rect2(0, 0, 140, 180))
	_tex_path_rect(stage, "res://assets/ui/gameplay/backgrounds/leaves_top_right.png", Rect2(761, 0, 140, 180))

	# Level plaque + laurels (title case: "Level 1", "Level 28")
	_box(stage, Rect2(250, 140, 400, 110), func(ci):
		for side in [-1, 1]:
			var edge := 42.0 if side < 0 else 358.0
			for i in 8:
				var t := float(i) / 7.0
				var ang := lerpf(-1.2, 1.2, t)
				var pp := Vector2(edge + side * (2.0 + 14.0 * cos(ang)), 58.0 + sin(ang) * 30.0)
				var rot: float = -PI / 2.0 + side * (0.9 + ang * 0.35)
				var xf := Transform2D(rot, pp)
				var lp := PackedVector2Array()
				for k in 11:
					var u := float(k) / 10.0
					lp.append(xf * Vector2(u * 30.0, sin(u * PI) * 9.0))
				for k in range(10, -1, -1):
					var u := float(k) / 10.0
					lp.append(xf * Vector2(u * 30.0, -sin(u * PI) * 9.0))
				ci.draw_colored_polygon(lp, _lerpc(Color("f6d46a"), Color("b97a22"), t)))
	_pill(stage, Rect2(290, 158, 322, 72))
	_lbl(stage, level_title, 44, CREAM, Rect2(290, 158, 322, 70), HORIZONTAL_ALIGNMENT_CENTER, true, 3, Color("2a1408"))

	_round_btn(stage, Vector2(70, 231), 46, "pause", func() -> void: pause_pressed.emit())
	_round_btn(stage, Vector2(843, 232), 42, "info", func() -> void: info_pressed.emit())

	# Stat pills: Timer, Moves, Stars
	for p in [Rect2(138, 244, 212, 72), Rect2(366, 244, 182, 72), Rect2(558, 244, 210, 66)]:
		_pill(stage, p)
	_box(stage, Rect2(150, 250, 60, 62), func(ci):
		var c := Vector2(30, 34)
		ci.draw_circle(c, 24, Color("f4c860"))
		ci.draw_circle(c, 20, Color("5d3519"))
		ci.draw_line(c, c + Vector2(0, -13), Color("ffd45a"), 3, true)
		ci.draw_line(c, c + Vector2(9, 5), Color("ffd45a"), 3, true))
	_lbl(stage, time_text, 38, Color.WHITE, Rect2(222, 244, 128, 72), HORIZONTAL_ALIGNMENT_LEFT)
	_box(stage, Rect2(380, 254, 70, 52), func(ci):
		for k in 2:
			var y := 16.0 + k * 22.0
			var dir := 1.0 if k == 0 else -1.0
			var x0 := 8.0 if k == 0 else 48.0
			ci.draw_line(Vector2(x0, y), Vector2(x0 + dir * 34.0, y), Color("ffc233"), 6, true)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(x0 + dir * 34.0, y - 9), Vector2(x0 + dir * 46.0, y), Vector2(x0 + dir * 34.0, y + 9)]), Color("ffc233")))
	_lbl(stage, "Moves", 22, CREAM, Rect2(440, 248, 100, 30), HORIZONTAL_ALIGNMENT_CENTER, false)
	var mv_str := "%d / %d" % [moves, max_moves] if max_moves > 0 else "%d" % moves
	_lbl(stage, mv_str, 32, Color.WHITE, Rect2(440, 268, 100, 40))
	_box(stage, Rect2(570, 248, 190, 60), func(ci):
		for i in 3:
			_star(ci, Vector2(40 + i * 56, 32), 25, i < stars))

	# Goal panel
	var g_count := maxi(1, goals.size())
	var g_h := maxf(168.0, 68.0 + float(g_count) * 48.0)
	_pill_panel(stage, Rect2(10, 316, 125, g_h))
	_lbl(stage, "Goal", 28, Color("f4d27a"), Rect2(10, 322, 125, 44))
	var gy := 372.0
	for g in goals:
		var gg: Dictionary = g
		var col: Array = COLORS.get(str(gg.get("color", "coral")), COLORS["coral"])
		_box(stage, Rect2(20, gy, 44, 44), func(ci):
			_grad_rr(ci, Rect2(2, 2, 40, 40), 8, [[0, col[0]], [1, col[2]]])
			_outline(ci, Rect2(2, 2, 40, 40), 8, Color("fff1d0", 0.8), 2)
			_symbol(ci, str(gg.get("symbol", "circle")), Vector2(22, 22), 9.0))
		_lbl(stage, str(gg.get("text", "0")), 26, Color.WHITE, Rect2(72, gy, 62, 44), HORIZONTAL_ALIGNMENT_LEFT, false)
		gy += 48.0

	# Best panel
	_pill_panel(stage, Rect2(772, 304, 116, 144))
	_box(stage, Rect2(800, 312, 62, 44), func(ci):
		var o := Vector2(31, 22)
		var pts := PackedVector2Array([o + Vector2(-22, 14), o + Vector2(-26, -14), o + Vector2(-11, -2), o + Vector2(0, -20), o + Vector2(11, -2), o + Vector2(26, -14), o + Vector2(22, 14)])
		ci.draw_colored_polygon(pts, Color("f2c24a"))
		ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("fff0a8"), 1.5, true)
		ci.draw_rect(Rect2(o + Vector2(-22, 14), Vector2(44, 6)), Color("c98d34")))
	_lbl(stage, "Best", 28, Color("f4d27a"), Rect2(772, 358, 116, 36))
	_lbl(stage, best_val, 38, Color.WHITE, Rect2(772, 394, 116, 46))


func _build_banner(stage: Control) -> void:
	_box(stage, Rect2(40, -20, 840, 170), func(ci):
		var r := Rect2(15, 0, 810, 152)
		_grad_rr(ci, r.grow(4), 32, [[0, Color("d9a24a", 0.0)], [1, Color("f4c860", 0.7)]])
		_grad_rr(ci, r, 30, [[0, Color("4b2aa8")], [0.6, Color("6a2bc4")], [1, Color("8a2bd6")]])
		_outline(ci, r.grow(-1), 29, Color("c9a6ff", 0.6), 2))
	_tex_rect(stage, "ad_badge", Rect2(62, 6, 52, 36))
	_tex_rect(stage, "banner_logo", Rect2(124, 18, 88, 94))
	_lbl(stage, "Play More", 38, Color.WHITE, Rect2(240, 6, 330, 44), HORIZONTAL_ALIGNMENT_LEFT)
	_lbl(stage, "Puzzle Games!", 38, Color.WHITE, Rect2(240, 40, 330, 44), HORIZONTAL_ALIGNMENT_LEFT)
	_lbl(stage, "New Levels Everyday", 24, Color("e6dcff"), Rect2(240, 84, 330, 34), HORIZONTAL_ALIGNMENT_LEFT, false)
	_box(stage, Rect2(600, 32, 244, 74), func(ci):
		_grad_rr(ci, Rect2(8, 6, 230, 62), 31, [[0, Color(0, 0, 0, 0.3)], [1, Color(0, 0, 0, 0.3)]])
		_grad_rr(ci, Rect2(6, 2, 230, 62), 31, [[0, Color("ffd45a")], [0.5, Color("f5a623")], [1, Color("e07a10")]])
		_outline(ci, Rect2(7, 3, 228, 60), 30, Color("fff0a0", 0.8), 2))
	_lbl(stage, "Play Now ›", 32, Color("3b1a00"), Rect2(606, 34, 232, 64), HORIZONTAL_ALIGNMENT_CENTER)
	_lbl(stage, "×", 44, Color.WHITE, Rect2(814, 0, 48, 46), HORIZONTAL_ALIGNMENT_CENTER)
	var close_btn := Button.new()
	close_btn.flat = true
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.position = Vector2(810, 0)
	close_btn.size = Vector2(56, 52)
	close_btn.pressed.connect(func() -> void: ad_closed.emit())
	stage.add_child(close_btn)


func _build_bottom(parent: Control) -> void:
	# Stone ledge (y >= 1236)
	_box(parent, Rect2(0, 1236, REF_W, 364), func(ci):
		_grad_rr(ci, Rect2(0, 0, REF_W, 364), 0, [[0, Color("3a3040")], [0.15, Color("2a2230")], [1, Color("17131c")]])
		ci.draw_line(Vector2(0, 2), Vector2(REF_W, 2), Color("8a7a60", 0.6), 3)
		for i in 7:
			ci.draw_line(Vector2(i * 150.0 + 40, 4), Vector2(i * 150.0 + 40, 50), Color(0, 0, 0, 0.3), 2))

	var xs := [18.0, 168.0, 316.0, 462.0, 608.0, 756.0]
	for idx in range(mini(boosters.size(), xs.size())):
		var d: Dictionary = boosters[idx]
		var bid := str(d.get("id", ""))
		var x: float = xs[idx]
		var r := Rect2(x, 1286, 134, 150)
		_box(parent, r.grow(8), func(ci):
			var rr := Rect2(Vector2(8, 8), r.size)
			_grad_rr(ci, Rect2(rr.position + Vector2(0, 5), rr.size), 30, [[0, Color(0, 0, 0, 0.4)], [1, Color(0, 0, 0, 0.4)]])
			_grad_rr(ci, rr, 30, [[0, Color("fbd978")], [0.5, Color("c98c3c")], [1, Color("8a5420")]])
			_grad_rr(ci, rr.grow(-5), 26, [[0, Color("6b3f1c")], [1, Color("40230e")]])
			_outline(ci, rr.grow(-6), 25, Color("e0ad5a", 0.55), 1.5))
		_tex_rect(parent, "icon_" + bid, Rect2(x + 22, 1302, 90, 84))
		_lbl(parent, str(d.get("label", "")), 24, Color.WHITE, Rect2(x, 1384, 134, 40), HORIZONTAL_ALIGNMENT_CENTER, true, 2)
		if d.has("count") and int(d["count"]) > 0:
			_box(parent, Rect2(x + 86, 1280, 52, 52), func(ci):
				ci.draw_circle(Vector2(26, 28), 24, Color(0, 0, 0, 0.35))
				ci.draw_circle(Vector2(26, 26), 24, Color("f4c860"))
				ci.draw_circle(Vector2(26, 26), 20, Color("e99f1c")))
			_lbl(parent, str(d["count"]), 30, Color("3b1a00"), Rect2(x + 86, 1280, 52, 52))
		elif bool(d.get("video", false)):
			_box(parent, Rect2(x + 86, 1280, 52, 52), func(ci):
				ci.draw_circle(Vector2(26, 26), 25, Color("ffe0f2"))
				ci.draw_circle(Vector2(26, 26), 22, Color("e0267f"))
				ci.draw_rect(Rect2(13, 18, 17, 15), Color.WHITE)
				ci.draw_colored_polygon(PackedVector2Array([Vector2(30, 24), Vector2(40, 18), Vector2(40, 33), Vector2(30, 28)]), Color.WHITE))
		var hit := Button.new()
		hit.flat = true
		hit.focus_mode = Control.FOCUS_NONE
		hit.position = r.position
		hit.size = r.size
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.pressed.connect(func() -> void: booster_pressed.emit(bid))
		parent.add_child(hit)

	# Tip pill
	_box(parent, Rect2(168, 1448, 568, 92), func(ci):
		var r := Rect2(10, 8, 548, 74)
		_grad_rr(ci, r.grow(3), 38, [[0, Color("f7d070")], [0.5, Color("c98c3c")], [1, Color("8a5420")]])
		_grad_rr(ci, r.grow(-2), 36, [[0, Color("4a2c16")], [1, Color("2c180a")]])
		ci.draw_circle(Vector2(50, 45), 23, Color("f4c860"))
		ci.draw_circle(Vector2(50, 45), 19, Color("8a5420")))
	_lbl(parent, "i", 30, Color("ffd45a"), Rect2(190, 1470, 56, 56))
	_lbl(parent, tip_text, 25, CREAM, Rect2(256, 1468, 470, 56), HORIZONTAL_ALIGNMENT_LEFT, true)

	# Clean alpha bottom corner foliage
	_tex_path_rect(parent, "res://assets/ui/gameplay/backgrounds/foliage_bottom_left.png", Rect2(0, 1440, 190, 160))
	_tex_path_rect(parent, "res://assets/ui/gameplay/backgrounds/foliage_bottom_right.png", Rect2(711, 1440, 190, 160))
