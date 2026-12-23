extends Control
class_name GlydoProfileScreen
## GLYDO - Player Profile popup (reference-matched, 756 x 1344 design space).
##
## UI only. Feed it data with set_profile(); listen to the signals.
##
##   var p := GlydoProfileScreen.show_on(self, {...})   # see demo_profile()
##   p.close_pressed.connect(...)   # popup frees itself by default
##   p.edit_name_pressed.connect(...)
##   p.edit_avatar_pressed.connect(...)
##   p.theme_pressed.connect(func(i): ...)   # equip / buy theme i
##
## Panel, ribbon, buttons, icons, medals are PNGs from res://assets/profile/.
## All text, cards, XP bar, ticks and the EQUIPPED ribbon are drawn in code so
## the numbers stay dynamic.

signal close_pressed
signal edit_name_pressed
signal edit_avatar_pressed
signal theme_pressed(index: int)
signal badge_pressed(index: int)

@export_range(0.0, 0.9) var dim_alpha: float = 0.15
@export var free_on_close: bool = true
@export var play_open_animation: bool = true
@export var demo_on_start: bool = false

const DW := 756.0
const REF_H := 1344.0
const TOP_Y := 128.0       # star top
const BOTTOM_Y := 1266.0   # CLOSE button bottom
const A := "res://assets/profile/"
const FONT_BOLD := "res://assets/fonts/glydo_bold.ttf"
const FONT_MED := "res://assets/fonts/glydo_medium.ttf"

# static sprite positions in the reference (top-left, design px)
const POS := {
	"banner": Vector2(163, 134), "btn_close_x": Vector2(631, 209),
	"avatar_ring": Vector2(258, 276), "edit_badge": Vector2(402, 373),
	"rank_plate": Vector2(240, 470), "btn_close": Vector2(261, 1196),
}
const AVATAR_CENTER := Vector2(377, 346)
const AVATAR_R := 58.5

const PANEL_RECT := Rect2(73, 226, 610, 1012)
const CARD_RECT := Rect2(107, 343, 542, 261)
const STAT_X := [108.0, 292.0, 476.0]
const STAT_Y := [662.0, 744.0]
const STAT_SIZE := Vector2(170, 68)
const BADGES_RECT := Rect2(108, 847, 538, 146)
const BADGE_CX := [184.0, 312.0, 442.0, 571.0]
const BADGE_TOP := 873.0
const THEME_X := [119.0, 296.0, 473.0]
const THEME_Y := 1056.0
const THEME_SIZE := Vector2(163, 108)

const COL_GOLD := Color8(211, 168, 100)
const COL_GOLD_TXT := Color8(252, 226, 160)
const COL_OUT := Color8(96, 56, 20, 235)
const COL_LABEL := Color8(170, 172, 205)
const COL_PANEL := Color8(32, 33, 65)

# stat definitions: key, icon, caption, format
const STATS := [
	["levels", "ic_levels", "Levels Cleared"], ["perfect", "ic_perfect", "Perfect Clears"],
	["streak", "ic_streak", "Daily Streak"], ["blocks", "ic_blocks", "Blocks Cleared"],
	["challenges", "ic_trophy", "Challenges Won"], ["solver", "ic_solver", "Best Solver"],
]

var _u := 1.0
var _ox := 0.0
var _oy := 0.0
var _font_bold: Font
var _font_med: Font
var _root: Control
var _content: Control
var _closing := false
var _data := {}
var _avatar_tex: Texture2D


static func demo_profile() -> Dictionary:
	return {
		"name": "Player", "level": 17, "rank_title": "MASTER SLIDER", "rank": 4,
		"xp": 7850, "xp_max": 10000,
		"stats": {"levels": 112, "levels_total": 1000, "perfect": 42, "streak": 7,
			"blocks": 546, "challenges": 14, "solver_top_pct": 5},
		"badges": [
			{"title": "First Slide", "icon": "badge_first", "earned": true},
			{"title": "Speed Demon", "icon": "badge_speed", "earned": true},
			{"title": "Streak Master", "icon": "badge_streak", "earned": true},
			{"title": "Theme Collector", "icon": "badge_theme", "earned": true},
		],
		"themes_total": 10,
		"themes": [
			{"name": "Classic Stone", "thumb": "theme_classic", "equipped": true, "unlocked": true},
			{"name": "Jaipur Terracotta", "thumb": "theme_jaipur", "equipped": false, "unlocked": true},
			{"name": "Ceramic Rangoli", "thumb": "theme_rangoli", "equipped": false, "unlocked": true},
		],
	}


static func show_on(host: Node, data: Dictionary = {}) -> GlydoProfileScreen:
	var scn: PackedScene = load("res://scenes/profile_screen.tscn")
	var p: GlydoProfileScreen = scn.instantiate()
	p._data = data if not data.is_empty() else demo_profile()
	host.add_child(p)
	return p


func set_profile(data: Dictionary) -> void:
	_data = data
	if _root != null:
		_build()


## Replace the avatar picture (any square-ish texture; shown inside the round ring).
func set_avatar(tex: Texture2D) -> void:
	_avatar_tex = tex
	if _root != null:
		_build()


func close() -> void:
	if _closing:
		return
	_closing = true
	close_pressed.emit()
	if free_on_close:
		var tw := create_tween()
		tw.tween_property(_content, "modulate:a", 0.0, 0.14)
		tw.parallel().tween_property(_root, "modulate:a", 0.0, 0.14)
		tw.tween_callback(queue_free)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font_bold = _load_font(FONT_BOLD, 0.35)
	_font_med = _load_font(FONT_MED, 0.15)
	if _data.is_empty() and demo_on_start:
		_data = demo_profile()
	if _data.is_empty():
		_data = demo_profile()
	get_viewport().size_changed.connect(_on_resized)
	_build()
	if play_open_animation:
		_content.pivot_offset = _content.size * 0.5
		_content.scale = Vector2.ONE * 0.94
		_content.modulate.a = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_content, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_content, "modulate:a", 1.0, 0.14)


func _unhandled_input(event: InputEvent) -> void:
	if not _closing and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _closing:
		close()


func _on_resized() -> void:
	if _root != null:
		_build.call_deferred()


# ---------------------------------------------------------------- helpers
func _compute_layout() -> void:
	var vp := size if size.x > 1.0 else get_viewport_rect().size
	var k := vp.x / DW
	var hd := vp.y / k
	var fit := minf(1.0, (hd - 40.0) / (BOTTOM_Y - TOP_Y))
	_u = k * fit
	_ox = (vp.x - DW * _u) * 0.5
	var hd_fit := vp.y / _u
	var off := (hd_fit - REF_H) * 0.5
	off = clampf(off, 20.0 - TOP_Y, hd_fit - 20.0 - BOTTOM_Y)
	_oy = off * _u


func _p(v: Vector2) -> Vector2:
	return Vector2(_ox + v.x * _u, _oy + v.y * _u)


func _load_font(path: String, embolden: float) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = embolden * 2.0
	return fv


func _tex(n: String) -> Texture2D:
	var path := A + n + ".png"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	push_warning("GlydoProfileScreen: missing texture " + path)
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1, 0.6))
	return ImageTexture.create_from_image(img)


func _ref_size(tex: Texture2D) -> Vector2:
	return Vector2(tex.get_width(), tex.get_height()) * 0.5   # PNGs are 2x


func _img(parent: Control, name: String, ref_pos: Vector2) -> TextureRect:
	var tex := _tex(name)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.position = _p(ref_pos)
	tr.size = _ref_size(tex) * _u
	parent.add_child(tr)
	return tr


func _img_center(parent: Control, name: String, ref_center: Vector2) -> TextureRect:
	var tex := _tex(name)
	return _img(parent, name, ref_center - _ref_size(tex) * 0.5)


func _label(parent: Control, text: String, size_ref: float, col: Color, ref_pos: Vector2,
		bold: bool = true, outline: float = 0.0, out_col: Color = COL_OUT, align: int = 1) -> Label:
	## align: 0 left (ref_pos = left-centre), 1 centre (ref_pos = centre)
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font = _font_bold if bold else _font_med
	ls.font_size = maxi(8, roundi(size_ref * _u))
	ls.font_color = col
	if outline > 0.0:
		ls.outline_size = maxi(1, roundi(outline * _u))
		ls.outline_color = out_col
	l.label_settings = ls
	l.text = text
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := 560.0 * _u
	var h := size_ref * 1.7 * _u
	l.size = Vector2(w, h)
	if align == 0:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.position = _p(ref_pos) - Vector2(0, h * 0.5)
	else:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = _p(ref_pos) - Vector2(w, h) * 0.5
	parent.add_child(l)
	return l


func _text_width(text: String, size_ref: float, bold: bool = true) -> float:
	var f: Font = _font_bold if bold else _font_med
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(size_ref * _u)).x / _u


func _panel(parent: Control, rect: Rect2, top: Color, bottom: Color, border: Color, bw: float, radius: float) -> _GradPanel:
	var gp := _GradPanel.new()
	gp.top = top
	gp.bottom = bottom
	gp.border = border
	gp.bw = bw * _u
	gp.radius = radius * _u
	gp.position = _p(rect.position)
	gp.size = rect.size * _u
	gp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(gp)
	return gp


func _nine(parent: Control, name: String, rect: Rect2, margin_ref: float, edge_tile: bool = true) -> Control:
	# built at 2x texture size then scaled down so patch margins scale with the screen
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = _p(rect.position)
	holder.size = rect.size * _u
	parent.add_child(holder)
	var np := NinePatchRect.new()
	np.texture = _tex(name)
	np.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	np.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := int(margin_ref * 2.0)
	np.patch_margin_left = m
	np.patch_margin_right = m
	np.patch_margin_top = m
	np.patch_margin_bottom = m
	if edge_tile:
		np.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
		np.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	np.size = rect.size * 2.0
	np.scale = Vector2.ONE * (_u * 0.5)
	holder.add_child(np)
	return holder


func _press(parent: Control, rect_px: Rect2, target: Control, cb: Callable) -> void:
	var c := Control.new()
	c.position = rect_px.position
	c.size = rect_px.size
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(c)
	c.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if target != null:
				target.pivot_offset = target.size * 0.5
				create_tween().tween_property(target, "scale", Vector2.ONE * (0.94 if ev.pressed else 1.0), 0.07)
			if not ev.pressed and c.get_global_rect().has_point(ev.global_position):
				cb.call()
	)


func _header(parent: Control, text: String, cy: float, swirl_dx: Array) -> void:
	_label(parent, text, 20.4, COL_GOLD, Vector2(377, cy), true, 0.0)
	var wtxt := _text_width(text, 20.4)
	var half := wtxt * 0.5 + 16.0
	for side in [-1, 1]:
		var sw := _img(parent, "orn_swirl", Vector2.ZERO)
		var sz := sw.size / _u
		var cx: float = 377.0 + float(side) * (half + sz.x * 0.5)
		sw.position = _p(Vector2(cx - sz.x * 0.5, cy - sz.y * 0.5))
		if side > 0:
			sw.flip_h = true
		var ln := _FadeLine.new()
		var x0: float = 120.0 if side < 0 else cx + sz.x * 0.5 + 10.0
		var x1: float = cx - sz.x * 0.5 - 10.0 if side < 0 else 636.0
		ln.position = _p(Vector2(x0, cy))
		ln.size = Vector2((x1 - x0) * _u, maxf(1.0, _u))
		ln.fade_left = side < 0
		ln.col = COL_GOLD
		ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(ln)


# ---------------------------------------------------------------- build
func _build() -> void:
	if _root != null:
		_root.queue_free()
	_compute_layout()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0.0, 0.03, dim_alpha)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	_content = Control.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	var c := _content
	# ---- main panel
	_panel(c, PANEL_RECT.grow(-6), Color8(31, 32, 64), Color8(33, 34, 67), Color(0, 0, 0, 0), 0.0, 10.0)
	_nine(c, "panel_frame", PANEL_RECT, 100.0)
	# ---- banner
	_img(c, "banner", POS["banner"])
	_label(c, "PLAYER PROFILE", 38.0, COL_GOLD_TXT, Vector2(377, 218), true, 3.0, Color8(112, 66, 26, 240))
	var cx := _img(c, "btn_close_x", POS["btn_close_x"])
	_press(c, Rect2(cx.position, cx.size), cx, close)
	# ---- profile card
	_panel(c, CARD_RECT.grow(-4), Color8(50, 49, 91), Color8(41, 41, 75), Color(0, 0, 0, 0), 0.0, 12.0)
	_nine(c, "card_frame", CARD_RECT, 60.0)
	_build_avatar(c)
	var nm: String = str(_data.get("name", "Player"))
	_label(c, nm, 29.0, Color.WHITE, Vector2(376, 446), true, 0.0)
	var nw := _text_width(nm, 29.0)
	var pen := _img(c, "pencil_gold", Vector2(376.0 + nw * 0.5 + 14.0, 434.0))
	_press(c, Rect2(pen.position - Vector2(10, 10) * _u, pen.size + Vector2(20, 20) * _u), null, func() -> void: edit_name_pressed.emit())
	_img(c, "rank_plate", POS["rank_plate"])
	var rt := "%s \u2022 RANK %d" % [str(_data.get("rank_title", "")), int(_data.get("rank", 1))]
	_label(c, rt, 18.0, Color8(255, 230, 170), Vector2(377, 490), true, 1.5, Color8(92, 54, 22, 230))
	_build_xp(c)
	# ---- stats
	_header(c, "PLAYER STATS", 637.0, [])
	_build_stats(c)
	# ---- badges
	_build_badges(c)
	# ---- themes
	_build_themes(c)
	# ---- close button
	var cb := _img(c, "btn_close", POS["btn_close"])
	_label(c, "CLOSE", 29.0, COL_GOLD_TXT, Vector2(377, 1226), true, 3.0, Color8(122, 40, 20, 240))
	_press(c, Rect2(cb.position, cb.size), cb, close)


func _build_avatar(c: Control) -> void:
	var tex: Texture2D = _avatar_tex if _avatar_tex != null else _tex("avatar_default")
	var av := TextureRect.new()
	av.texture = tex
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	av.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := AVATAR_R + 1.5
	av.position = _p(AVATAR_CENTER - Vector2(r, r))
	av.size = Vector2(r, r) * 2.0 * _u
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ vec4 c = texture(TEXTURE, UV); vec2 d = UV - vec2(0.5); float a = 1.0 - smoothstep(0.485, 0.5, length(d)); COLOR = vec4(c.rgb, c.a * a); }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	av.material = mat
	c.add_child(av)
	_img(c, "avatar_ring", POS["avatar_ring"])
	var eb := _img(c, "edit_badge", POS["edit_badge"])
	_press(c, Rect2(eb.position, eb.size), eb, func() -> void: edit_avatar_pressed.emit())


func _build_xp(c: Control) -> void:
	var xp := int(_data.get("xp", 0))
	var xm := maxi(1, int(_data.get("xp_max", 1)))
	var frac := clampf(float(xp) / float(xm), 0.0, 1.0)
	var track := Rect2(137, 525, 481, 33)
	_panel(c, track, Color8(36, 35, 69), Color8(42, 41, 75), Color8(196, 160, 112), 3.0, 16.5)
	var inner := Rect2(141, 529, 473, 25)
	if frac > 0.0:
		var fill := _XPFill.new()
		fill.position = _p(inner.position)
		fill.size = Vector2(maxf(inner.size.y, inner.size.x * frac), inner.size.y) * _u
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(fill)
	_label(c, "%s / %s XP" % [_fmt(xp), _fmt(xm)], 18.0, Color.WHITE, Vector2(377, 541), true, 1.5, Color8(24, 62, 92, 220))
	var lvl := int(_data.get("level", 1))
	_label(c, "Level %d \u2022 %s XP to Next Rank" % [lvl, _fmt(maxi(0, xm - xp))], 14.0, Color8(150, 152, 190), Vector2(377, 575), false)


func _build_stats(c: Control) -> void:
	var st: Dictionary = _data.get("stats", {})
	var vals := [
		"%s / %s" % [_fmt(int(st.get("levels", 0))), _fmt(int(st.get("levels_total", 1000)))],
		_fmt(int(st.get("perfect", 0))),
		"%d Days" % int(st.get("streak", 0)) if int(st.get("streak", 0)) != 1 else "1 Day",
		_fmt(int(st.get("blocks", 0))),
		_fmt(int(st.get("challenges", 0))),
		"Top %d%%" % int(st.get("solver_top_pct", 100)),
	]
	for i in 6:
		var col := i % 3
		var row := i / 3
		var rp := Vector2(STAT_X[col], STAT_Y[row])
		_panel(c, Rect2(rp, STAT_SIZE), Color8(53, 51, 101), Color8(43, 45, 84), Color8(68, 68, 106), 2.0, 14.0)
		_img_center(c, STATS[i][1], rp + Vector2(30, 34))
		_label(c, STATS[i][2], 13.6, COL_LABEL, rp + Vector2(61, 22), false, 0.0, COL_OUT, 0)
		_label(c, vals[i], 20.0, Color.WHITE, rp + Vector2(61, 44), true, 0.0, COL_OUT, 0)


func _build_badges(c: Control) -> void:
	_panel(c, BADGES_RECT, Color8(26, 26, 54), Color8(26, 26, 54), Color8(55, 55, 89), 2.0, 12.0)
	# header sits on the border: cover the border line behind it
	var cover := ColorRect.new()
	cover.color = Color8(26, 26, 54)
	cover.position = _p(Vector2(238, 840))
	cover.size = Vector2(278, 16) * _u
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(cover)
	_header(c, "EARNED BADGES", 848.0, [])
	var badges: Array = _data.get("badges", [])
	for i in mini(4, badges.size()):
		var b: Dictionary = badges[i]
		var ic := _img(c, str(b.get("icon", "badge_first")), Vector2.ZERO)
		var sz := ic.size / _u
		ic.position = _p(Vector2(BADGE_CX[i] - sz.x * 0.5, BADGE_TOP + (92.0 - sz.y) * 0.5))
		var earned: bool = b.get("earned", true)
		if not earned:
			ic.modulate = Color(0.32, 0.32, 0.38, 0.85)
		_label(c, str(b.get("title", "")), 14.2, Color.WHITE if earned else Color8(130, 130, 160), Vector2(BADGE_CX[i], 972), true)
		var idx := i
		_press(c, Rect2(_p(Vector2(BADGE_CX[i] - 62, 868)), Vector2(124, 120) * _u), null, func() -> void: badge_pressed.emit(idx))


func _build_themes(c: Control) -> void:
	var themes: Array = _data.get("themes", [])
	var unlocked := 0
	for t in themes:
		if t.get("unlocked", true):
			unlocked += 1
	_header(c, "THEMES UNLOCKED (%d / %d)" % [unlocked, int(_data.get("themes_total", 10))], 1030.0, [])
	for i in mini(3, themes.size()):
		var t: Dictionary = themes[i]
		var pos := Vector2(THEME_X[i], THEME_Y)
		var th := _img(c, str(t.get("thumb", "theme_classic")), pos)
		th.size = THEME_SIZE * _u
		var is_unlocked: bool = t.get("unlocked", true)
		var overlay := _ThemeOverlay.new()
		overlay.position = th.position
		overlay.size = th.size
		overlay.u = _u
		overlay.title = str(t.get("name", ""))
		overlay.equipped = t.get("equipped", false)
		overlay.owned = is_unlocked
		overlay.font = _font_bold
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(overlay)
		var idx := i
		_press(c, Rect2(th.position, th.size), null, func() -> void: theme_pressed.emit(idx))


func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		cnt += 1
		if cnt % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if n < 0 else "") + out


# ================================================================= inner classes
class _GradPanel extends Control:
	var top := Color.WHITE
	var bottom := Color.WHITE
	var border := Color(0, 0, 0, 0)
	var bw := 0.0
	var radius := 8.0

	func _draw() -> void:
		var r := radius
		var steps := 24
		# vertical gradient inside the rounded rect: draw clipped horizontal bands
		var base := StyleBoxFlat.new()
		base.bg_color = top.lerp(bottom, 0.5)
		base.set_corner_radius_all(int(r))
		draw_style_box(base, Rect2(Vector2.ZERO, size))
		if top != bottom:
			var tg := StyleBoxFlat.new()
			tg.bg_color = Color(top.r, top.g, top.b, 0.55)
			tg.corner_radius_top_left = int(r)
			tg.corner_radius_top_right = int(r)
			draw_style_box(tg, Rect2(Vector2.ZERO, Vector2(size.x, size.y * 0.5)))
			var bg := StyleBoxFlat.new()
			bg.bg_color = Color(bottom.r, bottom.g, bottom.b, 0.55)
			bg.corner_radius_bottom_left = int(r)
			bg.corner_radius_bottom_right = int(r)
			draw_style_box(bg, Rect2(Vector2(0, size.y * 0.5), Vector2(size.x, size.y * 0.5)))
		steps = steps
		if bw > 0.0 and border.a > 0.0:
			var bd := StyleBoxFlat.new()
			bd.draw_center = false
			bd.border_color = border
			bd.set_border_width_all(maxi(1, int(bw)))
			bd.set_corner_radius_all(int(r))
			draw_style_box(bd, Rect2(Vector2.ZERO, size))


class _FadeLine extends Control:
	var col := Color.WHITE
	var fade_left := true

	func _draw() -> void:
		var n := 24
		for i in n:
			var t0 := float(i) / n
			var a := t0 if fade_left else 1.0 - t0
			var c := Color(col.r, col.g, col.b, 0.75 * a)
			draw_rect(Rect2(Vector2(size.x * t0, 0), Vector2(size.x / n + 1.0, maxf(1.0, size.y))), c)


class _XPFill extends Control:
	func _draw() -> void:
		var r := size.y * 0.5
		var base := StyleBoxFlat.new()
		base.bg_color = Color8(34, 150, 186)
		base.set_corner_radius_all(int(r))
		draw_style_box(base, Rect2(Vector2.ZERO, size))
		var mid := StyleBoxFlat.new()
		mid.bg_color = Color8(52, 196, 210)
		mid.corner_radius_top_left = int(r)
		mid.corner_radius_top_right = int(r)
		draw_style_box(mid, Rect2(Vector2(0, 0), Vector2(size.x, size.y * 0.58)))
		var hi := StyleBoxFlat.new()
		hi.bg_color = Color(1, 1, 1, 0.20)
		hi.set_corner_radius_all(int(r * 0.6))
		draw_style_box(hi, Rect2(Vector2(r * 0.5, size.y * 0.1), Vector2(size.x - r, size.y * 0.28)))
		var tip := StyleBoxFlat.new()
		tip.bg_color = Color8(96, 238, 224, 200)
		tip.set_corner_radius_all(int(r))
		draw_style_box(tip, Rect2(Vector2(maxf(0.0, size.x - r * 2.2), 0), Vector2(minf(size.x, r * 2.2), size.y)))


class _ThemeOverlay extends Control:
	var u := 1.0
	var title := ""
	var equipped := false
	var owned := true
	var font: Font

	func _draw() -> void:
		# bottom label with soft dark band
		var bh := size.y * 0.27
		var band := StyleBoxFlat.new()
		band.bg_color = Color(0, 0, 0, 0.16)
		band.corner_radius_bottom_left = int(12 * u)
		band.corner_radius_bottom_right = int(12 * u)
		draw_style_box(band, Rect2(Vector2(3 * u, size.y - bh - 2 * u), Vector2(size.x - 6 * u, bh)))
		var fs := roundi(14.0 * u)
		var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var tp := Vector2((size.x - tw.x) * 0.5, size.y - bh * 0.5 + fs * 0.08 - 2 * u + fs * 0.35)
		draw_string_outline(font, tp, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, int(3 * u)), Color(0.05, 0.05, 0.1, 0.9))
		draw_string(font, tp, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		if not owned:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.5))
			var c := size * 0.5 - Vector2(0, 8 * u)
			var body := StyleBoxFlat.new()
			body.bg_color = Color8(220, 220, 235)
			body.set_corner_radius_all(int(4 * u))
			draw_style_box(body, Rect2(c + Vector2(-13, 0) * u, Vector2(26, 20) * u))
			draw_arc(c + Vector2(0, 0), 9 * u, PI, TAU, 16, Color8(220, 220, 235), 4 * u, true)
		if equipped:
			var pts := PackedVector2Array([Vector2(0, 10) * u, Vector2(0, 40) * u, Vector2(38, 0) * u, Vector2(66, 0) * u])
			# diagonal green band
			var band_pts := PackedVector2Array([Vector2(0, 26), Vector2(30, 0), Vector2(62, 0), Vector2(0, 62)])
			for i in band_pts.size():
				band_pts[i] = band_pts[i] * u
			draw_colored_polygon(band_pts, Color8(34, 160, 84))
			draw_polyline(PackedVector2Array([band_pts[0], band_pts[3]]), Color8(20, 110, 60), 2 * u)
			draw_set_transform(Vector2(20, 22) * u, -PI / 4.0)
			var f2 := roundi(9.5 * u)
			var ew := font.get_string_size("EQUIPPED", HORIZONTAL_ALIGNMENT_LEFT, -1, f2).x
			draw_string(font, Vector2(-ew * 0.5, f2 * 0.35), "EQUIPPED", HORIZONTAL_ALIGNMENT_LEFT, -1, f2, Color.WHITE)
			draw_set_transform(Vector2.ZERO, 0.0)
			pts = pts
		elif owned:
			# check mark top-right
			var p := Vector2(size.x - 40 * u, 9 * u)
			var tick := PackedVector2Array([p + Vector2(2, 12) * u, p + Vector2(12, 22) * u, p + Vector2(30, 2) * u])
			draw_polyline(tick, Color(0.03, 0.25, 0.08, 0.95), 9 * u, true)
			draw_polyline(tick, Color8(70, 214, 70), 6 * u, true)
