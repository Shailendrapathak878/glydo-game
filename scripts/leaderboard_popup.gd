class_name LeaderboardPopup
extends Control
## GLYDO Leaderboard popup, built to match the 756x1344 reference mockup.
## Layout is authored in REFERENCE PIXELS and scaled by min(viewport_width / 756, viewport_height / 1060).
## Usage:   var lb = LeaderboardPopup.new(); add_child(lb); lb.setup({...})  (see DEFAULTS)
## Signals: closed, tab_changed(tab)  -- tab is "global" or "daily".

signal closed
signal tab_changed(tab: String)

const REF_W := 756.0
const REF_H := 1344.0
const MIN_HR := 1060.0
const FONT_HEAVY := "res://assets/fonts/Inter-ExtraBold.otf"
const FONT_BODY := "res://assets/fonts/Inter-Medium.otf"
const ASSET_DIR := "res://assets/ui/leaderboard/"
const SHOW_PLAQUE_CROWN := false  # the crown above the plaque in the mockup belongs to the HUD behind it

const GOLD := Color("f1c75a")
const GOLD_TXT := Color("f4c860")
const CREAM := Color("fff1c9")
const NAVY := Color("2b2850")

const DEFAULTS := {
	"tab": "global",
	"season_text": "Season Ends: 3d 12h",
	"podium": [
		{"name": "Maya", "score": 2180, "avatar": "avatar_maya"},
		{"name": "Aarav", "score": 2450, "avatar": "avatar_aarav"},
		{"name": "Leo", "score": 1960, "avatar": "avatar_leo"},
	],
	"entries": [
		{"rank": 4, "name": "Sofia", "score": 1850, "avatar": "avatar_sofia"},
		{"rank": 5, "name": "Kai", "score": 1740, "avatar": "avatar_kai"},
		{"rank": 6, "name": "Emma", "score": 1680, "avatar": "avatar_emma"},
		{"rank": 7, "name": "Liam", "score": 1620, "avatar": "avatar_sofia"},
		{"rank": 8, "name": "Aria", "score": 1596, "avatar": "avatar_kai"},
		{"rank": 9, "name": "Noah", "score": 1568, "avatar": "avatar_emma"},
	],
	"player": {"rank": 42, "name": "Player", "score": 790, "avatar": "avatar_player"},
}

const FALLBACK_COLORS := [
	Color("6e5fa8"),
	Color("4c78a8"),
	Color("59a18e"),
	Color("c47d4e"),
	Color("a85c78"),
	Color("6d8e4e"),
]

var _s := 1.0
var _data: Dictionary = {}
var _stage: Control
var _root: Control
var _extra := 0.0          # extra panel height (ref px) on tall screens
var _panel_h := 880.0
var _dy := 0.0
var _fonts := {}
var _tex_cache := {}
var _tab := "global"
var _scroll: ScrollContainer
var _list_box: VBoxContainer
var _tab_ctrl: Control
var _season_lbl: Label
var _you_rank_lbl: Label
var _you_name_lbl: Label
var _you_pts_lbl: Label


class Box extends Control:
	var fn: Callable
	func _draw() -> void:
		if fn.is_valid():
			fn.call(self)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_rebuild)
	if _data.is_empty():
		setup({})
	else:
		_rebuild.call_deferred()


func setup(data: Dictionary) -> void:
	_data = DEFAULTS.duplicate(true)
	for k in data:
		_data[k] = data[k]
	_tab = str(_data["tab"])
	visible = true
	_rebuild()


func close_popup() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func get_active_tab() -> String:
	return _tab


func scroll_to_bottom() -> void:
	if _scroll != null:
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func get_element_rects_px() -> Dictionary:
	## Returns key element bounding rects in viewport pixels (for visual/layout QA).
	var ox := _stage.position.x if _stage != null else 0.0
	var to_px := func(r: Rect2) -> Rect2:
		return Rect2(ox + r.position.x * _s, (r.position.y + _dy) * _s, r.size.x * _s, r.size.y * _s)
	return {
		"panel": to_px.call(Rect2(75, 300, 608, _panel_h)),
		"plaque": to_px.call(Rect2(192, 266, 372, 74)),
		"close": to_px.call(Rect2(629, 281, 70, 70)),
		"tabs": to_px.call(Rect2(112, 377, 530, 66)),
		"season": to_px.call(Rect2(226, 460, 304, 46)),
		"podium": to_px.call(Rect2(126, 660, 502, 158)),
		"first_row": to_px.call(Rect2(113, 838, 528, 62)),
		"pinned_strip": to_px.call(Rect2(85, 1048 + _extra, 588, 120)),
		"you_bar": to_px.call(Rect2(111, 1072 + _extra, 533, 70)),
	}


# ----------------------------------------------------------------- helpers
func _font(path: String) -> Font:
	if not _fonts.has(path):
		_fonts[path] = load(path) if ResourceLoader.exists(path) else null
	return _fonts[path]


func _tex(n: String) -> Texture2D:
	if not _tex_cache.has(n):
		var p := ASSET_DIR + n + ".png"
		_tex_cache[n] = load(p) if ResourceLoader.exists(p) else null
	return _tex_cache[n]


func _lerpc(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, clampf(t, 0.0, 1.0))


func _fallback_color(seed_str: String) -> Color:
	var h := absi(seed_str.hash())
	return FALLBACK_COLORS[h % FALLBACK_COLORS.size()]


func _rr_pts(r: Rect2, rad: float, seg := 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for i in 4:
		for j in seg + 1:
			var a := -PI / 2.0 + (i + float(j) / seg) * PI / 2.0
			pts.append(cs[i] + Vector2(cos(a), sin(a)) * rad)
	return pts


func _grad_rr(ci: CanvasItem, r: Rect2, rad: float, stops: Array) -> void:
	## stops: [[t, Color], ...] vertical gradient inside a rounded rect
	var pts := _rr_pts(r, rad)
	var cols := PackedColorArray()
	for p in pts:
		var t: float = (p.y - r.position.y) / maxf(r.size.y, 1.0)
		var c: Color = stops[stops.size() - 1][1]
		for i in range(stops.size() - 1):
			if t <= stops[i + 1][0]:
				var t0: float = stops[i][0]
				var t1: float = stops[i + 1][0]
				c = _lerpc(stops[i][1], stops[i + 1][1], (t - t0) / maxf(t1 - t0, 0.0001))
				break
		cols.append(c)
	ci.draw_polygon(pts, cols)


func _outline_rr(ci: CanvasItem, r: Rect2, rad: float, col: Color, w: float) -> void:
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


func _lbl(parent: Node, text: String, size: int, col: Color, rect: Rect2, align := HORIZONTAL_ALIGNMENT_LEFT,
		heavy := true, outline := 0, ocol := Color(0, 0, 0, 0.55), ellipsis := false) -> Label:
	var l := Label.new()
	l.text = text
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ellipsis:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var f := _font(FONT_HEAVY if heavy else FONT_BODY)
	if f:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", ocol)
	parent.add_child(l)
	return l


func _gold_text(parent: Node, text: String, size: int, rect: Rect2, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	# faux gold gradient: dark shadow, gold body, lighter top half clipped
	_lbl(parent, text, size, Color("6b3a10"), Rect2(rect.position + Vector2(0, 2), rect.size), align, true, 0)
	_lbl(parent, text, size, Color("f6d98a"), rect, align, true, 0)
	var clip := Control.new()
	clip.position = rect.position + Vector2(0, rect.size.y * 0.5)
	clip.size = Vector2(rect.size.x, rect.size.y * 0.5)
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(clip)
	_lbl(clip, text, size, Color("e3a93a"), Rect2(Vector2(0, -rect.size.y * 0.5), rect.size), align, true, 0)


func _avatar(parent: Node, key: String, c: Vector2, r: float, ring: Array, fallback_name: String = "") -> void:
	## ring: [outer_color, inner_color, ring_width]; r = photo radius
	var w: float = ring[2]
	var t := _tex(key)
	var fb_col := _fallback_color(fallback_name if not fallback_name.is_empty() else key)
	_box(parent, Rect2(c - Vector2(r + w + 3, r + w + 3), Vector2(2 * (r + w + 3), 2 * (r + w + 3))), func(ci):
		var o := Vector2(r + w + 3, r + w + 3)
		ci.draw_circle(o + Vector2(0, 2), r + w, Color(0, 0, 0, 0.35))
		ci.draw_arc(o, r + w * 0.5, 0, TAU, 64, ring[0], w, true)
		ci.draw_arc(o, r + w * 0.15, 0, TAU, 64, ring[1], maxf(w * 0.3, 1.0), true)
		if t == null:
			ci.draw_circle(o, r, fb_col))
	if t:
		var tr := TextureRect.new()
		tr.texture = t
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.position = c - Vector2(r, r)
		tr.size = Vector2(2 * r, 2 * r)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(tr)
	elif not fallback_name.is_empty():
		_lbl(parent, fallback_name.substr(0, 1).to_upper(), maxi(12, int(r * 1.0)), Color.WHITE,
			Rect2(c - Vector2(r, r), Vector2(2 * r, 2 * r)), HORIZONTAL_ALIGNMENT_CENTER, true, 0)


func _rebuild() -> void:
	if _data.is_empty():
		return
	var sz := size if size.x > 10.0 else get_viewport_rect().size
	if sz.x < 10.0:
		return
	for ch in get_children():
		ch.queue_free()
	_scroll = null
	_list_box = null
	_season_lbl = null
	_you_rank_lbl = null
	_you_name_lbl = null
	_you_pts_lbl = null

	_s = minf(sz.x / REF_W, sz.y / MIN_HR)
	var hr := sz.y / _s
	_extra = maxf(0.0, (hr - REF_H) * 0.55)
	_panel_h = 880.0 + _extra
	var top := (hr - _panel_h) * 0.5 + 68.0     # = 300 on a 756x1344 screen
	_dy = top - 300.0

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.06, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	_stage = Control.new()
	_stage.scale = Vector2(_s, _s)
	_stage.position = Vector2((sz.x - REF_W * _s) * 0.5, 0.0)
	_stage.size = Vector2(REF_W, hr)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	_root = Control.new()           # everything below uses reference coords of the 1344 layout
	_root.position = Vector2(0, _dy)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_root)

	_build_panel(_root, _panel_h)
	_build_plaque(_root)
	_build_close(_root)
	_build_tabs(_root)
	_build_season(_root)
	_build_podium(_root)
	_build_list(_root)
	_build_pinned(_root)


# ----------------------------------------------------------------- panel
func _build_panel(root_node: Control, panel_h: float) -> void:
	var r := Rect2(75, 300, 608, panel_h)
	_box(root_node, Rect2(r.position - Vector2(30, 30), r.size + Vector2(60, 70)), func(ci):
		var o := Vector2(30, 30)
		var rr := Rect2(o, r.size)
		_grad_rr(ci, Rect2(rr.position + Vector2(0, 8), rr.size), 12, [[0, Color(0, 0, 0, 0.0)], [1, Color(0, 0, 0, 0.45)]])
		_grad_rr(ci, rr, 10, [[0, Color("d9a24a")], [0.5, Color("a8672a")], [1, Color("c28b3c")]])      # bronze/gold outer
		_grad_rr(ci, rr.grow(-6), 7, [[0, Color("5c3820")], [1, Color("3c2414")]])                           # dark bevel
		_grad_rr(ci, rr.grow(-9), 5, [[0, Color("34315e")], [0.45, Color("2c2a52")], [1, Color("201e40")]])  # navy inner
		_outline_rr(ci, rr.grow(-9.5), 5, Color("f1c75a", 0.55), 1.5)
		# corner brackets (bronze L plates + rivets)
		for i in 4:
			var sx := -1.0 if i % 2 == 1 else 1.0
			var sy := -1.0 if i >= 2 else 1.0
			var cx := rr.position.x if sx > 0 else rr.end.x
			var cy := rr.position.y if sy > 0 else rr.end.y
			var a := Vector2(cx, cy)
			var pts := PackedVector2Array([a + Vector2(-4 * sx, -4 * sy), a + Vector2(54 * sx, -4 * sy), a + Vector2(54 * sx, 12 * sy),
				a + Vector2(22 * sx, 12 * sy), a + Vector2(12 * sx, 22 * sy), a + Vector2(12 * sx, 54 * sy), a + Vector2(-4 * sx, 54 * sy)])
			ci.draw_colored_polygon(pts, Color("c88c3e"))
			ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("f3d078"), 1.5, true)
			ci.draw_circle(a + Vector2(24 * sx, 4 * sy), 4.5, Color("f6dc8c"))
			ci.draw_circle(a + Vector2(24 * sx, 4 * sy), 2.4, Color("8a5420"))
			ci.draw_circle(a + Vector2(4 * sx, 24 * sy), 4.5, Color("f6dc8c"))
			ci.draw_circle(a + Vector2(4 * sx, 24 * sy), 2.4, Color("8a5420")))


func _build_plaque(root_node: Control) -> void:
	var r := Rect2(192, 266, 372, 74)
	# laurels (procedural leaves along an arc on both sides of the plaque)
	_box(root_node, Rect2(130, 240, 496, 140), func(ci):
		for side in [-1, 1]:
			var edge := 62.0 if side < 0 else 434.0
			for i in 9:
				var t := float(i) / 8.0
				var ang := lerpf(-1.2, 1.2, t)
				var pp := Vector2(edge + side * (-2.0 + 16.0 * cos(ang)) * -1.0, 78.0 + sin(ang) * 40.0)
				var rot: float = -PI / 2.0 + side * (0.9 + ang * 0.35)
				var xf := Transform2D(rot, pp)
				var lp := PackedVector2Array()
				for k in 11:
					var u := float(k) / 10.0
					lp.append(xf * Vector2(u * 30.0, sin(u * PI) * 7.5))
				for k in range(10, -1, -1):
					var u := float(k) / 10.0
					lp.append(xf * Vector2(u * 30.0, -sin(u * PI) * 7.5))
				ci.draw_colored_polygon(lp, _lerpc(Color("f6d46a"), Color("b97a22"), t)))
	# plaque body
	_box(root_node, r.grow(10), func(ci):
		var o := Vector2(10, 10)
		var rr := Rect2(o, r.size)
		_grad_rr(ci, Rect2(rr.position + Vector2(0, 5), rr.size), 36, [[0, Color(0, 0, 0, 0.0)], [1, Color(0, 0, 0, 0.45)]])
		_grad_rr(ci, rr.grow(2), 38, [[0, Color("f6d77a")], [0.5, Color("c98d34")], [1, Color("8a5420")]])
		_grad_rr(ci, rr.grow(-3), 34, [[0, Color("7a4a24")], [0.5, Color("5a3318")], [1, Color("3f2210")]])
		_outline_rr(ci, rr.grow(-6), 31, Color("d9a24a", 0.7), 1.5))
	_gold_text(root_node, "LEADERBOARD", 46, Rect2(r.position + Vector2(0, 2), r.size - Vector2(0, 4)))
	if SHOW_PLAQUE_CROWN:
		_crown(root_node, Vector2(378, 236), 1.1)


func _crown(parent: Node, c: Vector2, sc: float) -> void:
	_box(parent, Rect2(c - Vector2(40 * sc, 30 * sc), Vector2(80 * sc, 50 * sc)), func(ci):
		var o := Vector2(40 * sc, 30 * sc)
		var pts := PackedVector2Array([o + Vector2(-26, 14) * sc, o + Vector2(-30, -16) * sc, o + Vector2(-14, -2) * sc, o + Vector2(0, -26) * sc,
			o + Vector2(14, -2) * sc, o + Vector2(30, -16) * sc, o + Vector2(26, 14) * sc])
		ci.draw_colored_polygon(pts, Color("f2c24a"))
		ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color("fff0a8"), 1.5, true)
		ci.draw_rect(Rect2(o + Vector2(-26, 14) * sc, Vector2(52, 7) * sc), Color("c98d34"))
		ci.draw_circle(o + Vector2(0, 8) * sc, 3.2 * sc, Color("e0402e")))


func _build_close(root_node: Control) -> void:
	var c := Vector2(664, 316)
	var b := _box(root_node, Rect2(c - Vector2(40, 40), Vector2(80, 80)), func(ci):
		var o := Vector2(40, 40)
		ci.draw_circle(o + Vector2(0, 3), 35, Color(0, 0, 0, 0.4))
		ci.draw_circle(o, 35, Color("e9b655"))
		ci.draw_circle(o, 31.5, Color("8a5420"))
		ci.draw_circle(o, 29, Color("b3141f"))
		ci.draw_circle(o + Vector2(0, -3), 24, Color("e0343c"))
		ci.draw_circle(o + Vector2(0, -8), 15, Color("f46a62", 0.55))
		ci.draw_line(o + Vector2(-11, -11), o + Vector2(11, 11), Color("fff1d8"), 8, true)
		ci.draw_line(o + Vector2(11, -11), o + Vector2(-11, 11), Color("fff1d8"), 8, true))
	var btn := Button.new()
	btn.flat = true
	btn.position = Vector2(-4, -4)
	btn.size = Vector2(88, 88)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func(): close_popup())
	b.add_child(btn)


func _build_tabs(root_node: Control) -> void:
	var r := Rect2(112, 377, 530, 66)
	_tab_ctrl = _box(root_node, r, func(ci):
		var o := Vector2.ZERO
		var rr := Rect2(o, r.size)
		_grad_rr(ci, rr, 33, [[0, Color("2a2c55")], [1, Color("15162c")]])
		_outline_rr(ci, rr.grow(-1), 32, Color("4a4d86"), 2)
		var gx := 0.0 if _tab == "global" else 264.0
		var g := Rect2(gx, 0, 266, 66)
		_grad_rr(ci, g.grow(1), 34, [[0, Color("fff0a0")], [0.12, Color("f8d557")], [0.55, Color("eaa526")], [1, Color("b86a10")]])
		_grad_rr(ci, Rect2(g.position + Vector2(4, 4), g.size - Vector2(8, 12)), 26, [[0, Color("fbe27a")], [0.5, Color("f1b933")], [1, Color("e39a1f")]])
		_outline_rr(ci, g.grow(0.5), 33, Color("ffe9a0"), 2))
	_lbl(_tab_ctrl, "GLOBAL", 28, Color("fff6e0") if _tab == "global" else Color("8f9bd6"), Rect2(0, 0, 266, 64), HORIZONTAL_ALIGNMENT_CENTER, true, 4 if _tab == "global" else 0, Color("8a4b08"))
	_lbl(_tab_ctrl, "DAILY", 28, Color("fff6e0") if _tab == "daily" else Color("8f9bd6"), Rect2(264, 0, 266, 64), HORIZONTAL_ALIGNMENT_CENTER, true, 4 if _tab == "daily" else 0, Color("8a4b08"))
	for i in 2:
		var bt := Button.new()
		bt.flat = true
		bt.focus_mode = Control.FOCUS_NONE
		bt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		bt.position = Vector2(i * 264, 0)
		bt.size = Vector2(266, 66)
		var key := "global" if i == 0 else "daily"
		bt.pressed.connect(func():
			if _tab != key:
				_tab = key
				if tab_changed.get_connections().size() > 0:
					tab_changed.emit(key)
				else:
					_rebuild())
		_tab_ctrl.add_child(bt)


func _build_season(root_node: Control) -> void:
	_box(root_node, Rect2(120, 460, 516, 50), func(ci):
		var lc := Color("3d4072")
		ci.draw_line(Vector2(8, 24), Vector2(100, 24), lc, 2)
		ci.draw_line(Vector2(416, 24), Vector2(508, 24), lc, 2)
		# ribbon tails (notched) + body
		var tl := PackedVector2Array([Vector2(106, 8), Vector2(142, 8), Vector2(142, 42), Vector2(106, 42), Vector2(116, 25)])
		var tr := PackedVector2Array([Vector2(410, 8), Vector2(374, 8), Vector2(374, 42), Vector2(410, 42), Vector2(400, 25)])
		ci.draw_colored_polygon(tl, Color("7a4522"))
		ci.draw_colored_polygon(tr, Color("7a4522"))
		_grad_rr(ci, Rect2(134, 0, 248, 46), 4, [[0, Color("b57841")], [0.5, Color("985d31")], [1, Color("7d4a25")]])
		_outline_rr(ci, Rect2(135, 1, 246, 44), 4, Color("e0ad5a", 0.8), 1.5)
		ci.draw_arc(Vector2(158, 23), 10, 0, TAU, 28, Color("f1d28c"), 2.2, true)
		ci.draw_line(Vector2(158, 23), Vector2(158, 16), Color("f1d28c"), 2.2, true)
		ci.draw_line(Vector2(158, 23), Vector2(164, 26), Color("f1d28c"), 2.2, true))
	_season_lbl = _lbl(root_node, str(_data["season_text"]), 20, CREAM, Rect2(298, 466, 204, 38), HORIZONTAL_ALIGNMENT_LEFT, true, 0, Color(0, 0, 0, 0), true)


# ----------------------------------------------------------------- podium
func _block(root_node: Control, x0: float, x1: float, ytop: float, ybot: float, top_c: Color, front_a: Color, front_b: Color, edge: Color, lift: float) -> void:
	_box(root_node, Rect2(x0 - 10, ytop - 6, x1 - x0 + 20, ybot - ytop + 16), func(ci):
		var o := Vector2(10, 6)
		var w := x1 - x0
		var th := 22.0                     # top-face height
		var topf := PackedVector2Array([o + Vector2(lift, 0), o + Vector2(w - lift, 0), o + Vector2(w, th), o + Vector2(0, th)])
		ci.draw_colored_polygon(topf, top_c)
		ci.draw_polyline(topf + PackedVector2Array([topf[0]]), edge.lightened(0.35), 1.5, true)
		var fr := Rect2(o + Vector2(0, th), Vector2(w, ybot - ytop - th))
		_grad_rr(ci, fr, 2, [[0, front_a], [1, front_b]])
		ci.draw_rect(Rect2(fr.position, Vector2(12, fr.size.y)), edge.darkened(0.25))
		ci.draw_rect(Rect2(fr.position + Vector2(w - 12, 0), Vector2(12, fr.size.y)), edge.darkened(0.25))
		ci.draw_rect(Rect2(fr.position + Vector2(12, 0), Vector2(2, fr.size.y)), edge.lightened(0.3))
		ci.draw_rect(Rect2(fr.position + Vector2(w - 14, 0), Vector2(2, fr.size.y)), edge.lightened(0.3))
		ci.draw_rect(Rect2(o + Vector2(0, ybot - ytop - 4), Vector2(w, 4)), edge.darkened(0.4)))


func _medal(parent: Node, c: Vector2, num: int, sc: float, a: Color, b: Color, rim: Color) -> void:
	_box(parent, Rect2(c - Vector2(40, 40) * sc, Vector2(80, 80) * sc), func(ci):
		var o := Vector2(40, 40) * sc
		for side in [-1, 1]:                # laurel leaves
			for i in 6:
				var t := float(i) / 5.0
				var ang: float = lerpf(-1.1, 1.1, t) + (PI if side < 0 else 0.0)
				var p := o + Vector2(cos(ang), sin(ang) * 1.0) * 31 * sc + Vector2(0, 5 * sc)
				var rot: float = ang + 0.9 * side
				var lf := PackedVector2Array()
				for k in 8:
					var u := float(k) / 7.0
					lf.append(Vector2(u * 11 * sc, sin(u * PI) * 3.4 * sc))
				for k in range(7, -1, -1):
					var u := float(k) / 7.0
					lf.append(Vector2(u * 11 * sc, -sin(u * PI) * 3.4 * sc))
				var xf := Transform2D(rot + (PI if side < 0 else 0.0), p)
				var lp := PackedVector2Array()
				for q in lf:
					lp.append(xf * q)
				ci.draw_colored_polygon(lp, rim)
		var hexp := PackedVector2Array()
		for i in 6:
			var an := -PI / 2.0 + i * TAU / 6.0
			hexp.append(o + Vector2(cos(an), sin(an)) * 25 * sc)
		ci.draw_colored_polygon(hexp, rim.darkened(0.25))
		var hx2 := PackedVector2Array()
		for i in 6:
			var an := -PI / 2.0 + i * TAU / 6.0
			hx2.append(o + Vector2(cos(an), sin(an)) * 21.5 * sc)
		var cols := PackedColorArray()
		for p in hx2:
			cols.append(_lerpc(a, b, (p.y - (o.y - 22 * sc)) / (44 * sc)))
		ci.draw_polygon(hx2, cols)
		ci.draw_polyline(hx2 + PackedVector2Array([hx2[0]]), rim.lightened(0.45), 1.5, true))
	_lbl(parent, str(num), int(34 * sc), Color("fff4d0") if num != 2 else Color("f2f5f8"), Rect2(c - Vector2(25, 25) * sc, Vector2(50, 46) * sc), HORIZONTAL_ALIGNMENT_CENTER, true, 3, Color(0.25, 0.14, 0.04, 0.8))


func _build_podium(root_node: Control) -> void:
	var p: Array = _data["podium"]
	if p.size() < 3:
		return
	# glow behind #1
	_box(root_node, Rect2(228, 520, 300, 240), func(ci):
		for i in 7:
			ci.draw_circle(Vector2(150, 110), 118 - i * 15, Color(1.0, 0.82, 0.35, 0.028 + i * 0.006)))
	# blocks: x0, x1, ytop, ybot
	_block(root_node, 126, 294, 678, 818, Color("b3bcc6"), Color("7d8a99"), Color("57646f"), Color("8d9aa8"), 14)
	_block(root_node, 462, 628, 688, 818, Color("c9896a"), Color("a5623f"), Color("7e4a30"), Color("b4764f"), 14)
	_block(root_node, 284, 472, 660, 818, Color("ecc860"), Color("dcae42"), Color("b9822a"), Color("e1b44a"), 14)
	# avatars (+ rings)
	_avatar(root_node, str(p[0]["avatar"]), Vector2(214, 632), 45, [Color("c7ced8"), Color("8e98a6"), 11], str(p[0]["name"]))
	_avatar(root_node, str(p[2]["avatar"]), Vector2(543, 643), 44, [Color("c88a62"), Color("8a4f33"), 10], str(p[2]["name"]))
	_avatar(root_node, str(p[1]["avatar"]), Vector2(378, 606), 50, [Color("f1c24a"), Color("a06a1c"), 12], str(p[1]["name"]))
	_crown(root_node, Vector2(378, 537), 1.05)
	for s in [Vector2(297, 598), Vector2(458, 598), Vector2(437, 556)]:
		_sparkle(root_node, s, 6.0)
	# medals
	_medal(root_node, Vector2(214, 722), 2, 0.92, Color("e8edf2"), Color("8791a0"), Color("b4bcc7"))
	_medal(root_node, Vector2(378, 716), 1, 1.1, Color("f6d36a"), Color("b9781e"), Color("e0aa3c"))
	_medal(root_node, Vector2(542, 730), 3, 0.86, Color("dc9a72"), Color("8f522f"), Color("b57148"))
	# names / scores
	var cfg := [[0, 214.0, 768.0, 797.0], [1, 378.0, 765.0, 794.0], [2, 543.0, 769.0, 798.0]]
	for c in cfg:
		var d: Dictionary = p[c[0]]
		_lbl(root_node, str(d["name"]), 24, Color.WHITE, Rect2(c[1] - 74, c[2] - 16, 148, 32), HORIZONTAL_ALIGNMENT_CENTER, true, 3, Color(0, 0, 0, 0.45), true)
		_gold_text(root_node, _fmt(int(d["score"])), 27, Rect2(c[1] - 80, c[3] - 16, 160, 32))


func _sparkle(parent: Node, c: Vector2, r: float) -> void:
	_box(parent, Rect2(c - Vector2(r, r) * 1.5, Vector2(r, r) * 3), func(ci):
		var o := Vector2(r, r) * 1.5
		var pts := PackedVector2Array([o + Vector2(0, -r), o + Vector2(r * 0.22, -r * 0.22), o + Vector2(r, 0), o + Vector2(r * 0.22, r * 0.22),
			o + Vector2(0, r), o + Vector2(-r * 0.22, r * 0.22), o + Vector2(-r, 0), o + Vector2(-r * 0.22, -r * 0.22)])
		ci.draw_colored_polygon(pts, Color("fff0b0", 0.9)))


# ----------------------------------------------------------------- list
func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return ("-" if n < 0 else "") + out


func _row(parent: Node, y: float, rank: int, nm: String, score: String, avatar: String, is_you := false) -> void:
	var r := Rect2(0, 0, 528, 62)
	var holder := _box(parent, Rect2(0, y, 528, 62), func(ci):
		if is_you:
			_grad_rr(ci, r, 11, [[0, Color("2e9a9a")], [1, Color("1f6074")]])
			_outline_rr(ci, r.grow(-0.5), 11, Color("f1c75a"), 2.0)
		else:
			_grad_rr(ci, r, 11, [[0, Color("46436f")], [1, Color("32325a")]])
			_outline_rr(ci, r.grow(-0.5), 11, Color("5a5790"), 1.5)
		ci.draw_line(Vector2(12, 2), Vector2(516, 2), Color(1, 1, 1, 0.08), 1.5))
	_lbl(holder, "#%d" % rank, 24, GOLD_TXT, Rect2(24, 0, 62, 62), HORIZONTAL_ALIGNMENT_LEFT)
	_avatar(holder, avatar, Vector2(107, 31), 21, [Color("d9a24a"), Color("7a4a20"), 4], nm)
	_lbl(holder, nm, 25, Color.WHITE, Rect2(146, 0, 210, 62), HORIZONTAL_ALIGNMENT_LEFT, true, 0, Color(0, 0, 0, 0), true)
	_lbl(holder, score, 25, GOLD_TXT, Rect2(330, 0, 178, 62), HORIZONTAL_ALIGNMENT_RIGHT)


func _build_list(root_node: Control) -> void:
	var clip := Control.new()
	clip.position = Vector2(113, 838)
	clip.size = Vector2(528, 210 + _extra)
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_PASS
	root_node.add_child(clip)
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	clip.add_child(sc)
	_scroll = sc
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.custom_minimum_size = Vector2(528, 0)
	sc.add_child(vb)
	_list_box = vb
	for e in _data["entries"]:
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(528, 62)
		vb.add_child(cell)
		_row(cell, 0, int(e["rank"]), str(e["name"]), _fmt(int(e["score"])), str(e["avatar"]), bool(e.get("is_player", false)))
	var bottom_pad := Control.new()
	bottom_pad.custom_minimum_size = Vector2(528, 10)
	vb.add_child(bottom_pad)


func _build_pinned(root_node: Control) -> void:
	var y0 := 1048.0 + _extra
	_box(root_node, Rect2(85, y0, 588, 120), func(ci):
		_grad_rr(ci, Rect2(0, 0, 588, 120), 2, [[0, Color("34304f")], [1, Color("241f3c")]])
		ci.draw_line(Vector2(0, 0), Vector2(588, 0), Color("4a4670"), 2))
	var pl: Dictionary = _data["player"]
	var r := Rect2(111, 1072 + _extra, 533, 70)
	_box(root_node, r.grow(6), func(ci):
		var o := Vector2(6, 6)
		var rr := Rect2(o, r.size)
		_grad_rr(ci, rr.grow(1), 17, [[0, Color("fbe38a")], [0.5, Color("d9a232")], [1, Color("a8701c")]])
		_grad_rr(ci, rr.grow(-3), 14, [[0, Color("2e9a9a")], [0.5, Color("22737f")], [1, Color("1f6074")]])
		ci.draw_line(o + Vector2(18, 6), o + Vector2(r.size.x - 18, 6), Color(1, 1, 1, 0.22), 2))
	_you_rank_lbl = _lbl(root_node, "#%d" % int(pl["rank"]), 25, GOLD_TXT, Rect2(r.position.x + 20, r.position.y, 82, 70), HORIZONTAL_ALIGNMENT_LEFT)
	_avatar(root_node, str(pl["avatar"]), Vector2(221, r.position.y + 35), 21, [Color("d9a24a"), Color("7a4a20"), 4], str(pl["name"]))
	_you_name_lbl = _lbl(root_node, str(pl["name"]), 25, Color.WHITE, Rect2(259, r.position.y, 200, 70), HORIZONTAL_ALIGNMENT_LEFT, true, 0, Color(0, 0, 0, 0), true)
	_you_pts_lbl = _lbl(root_node, _fmt(int(pl["score"])) + " pts", 25, GOLD_TXT, Rect2(r.end.x - 210, r.position.y, 188, 70), HORIZONTAL_ALIGNMENT_RIGHT)
	var tg := Rect2(332, r.position.y - 18, 92, 32)
	_box(root_node, tg, func(ci):
		var pts := PackedVector2Array([Vector2(12, 0), Vector2(80, 0), Vector2(92, 16), Vector2(80, 32), Vector2(12, 32), Vector2(0, 16)])
		ci.draw_colored_polygon(pts, Color("a8701c"))
		var inner := PackedVector2Array([Vector2(13, 3), Vector2(79, 3), Vector2(88, 16), Vector2(79, 29), Vector2(13, 29), Vector2(4, 16)])
		var cols := PackedColorArray()
		for p in inner:
			cols.append(_lerpc(Color("fbe38a"), Color("d9a232"), p.y / 32.0))
		ci.draw_polygon(inner, cols))
	_lbl(root_node, "YOU", 20, Color("5a3410"), tg, HORIZONTAL_ALIGNMENT_CENTER)
