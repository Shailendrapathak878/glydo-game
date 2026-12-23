extends Control
class_name GlydoLeaderboardScreen
## GLYDO - Leaderboard popup (reference-matched, 756 x 1344 design space).
##
## UI only. Feed it data with set_data(); listen to the signals.
##
##   var lb := GlydoLeaderboardScreen.show_on(self)          # demo data
##   lb.set_data({...})                                       # see demo_data()
##   lb.tab_changed.connect(func(i): reload(i))               # 0 Global, 1 Daily
##   lb.close_pressed.connect(...)
##
## Avatars: pass a Texture2D, or one of the bundled keys
## (av_maya, av_aarav, av_leo, av_sofia, av_kai, av_emma, av_player). With no
## avatar the row shows a purple circle with the first letter of the name.

signal close_pressed
signal tab_changed(index: int)
signal row_pressed(index: int)
signal refresh_requested(index: int)

@export_range(0.0, 0.9) var dim_alpha: float = 0.25
@export var free_on_close: bool = true
@export var play_open_animation: bool = true
@export var show_tabs: bool = true

const DW := 756.0
const REF_H := 1344.0
const TOP_Y := 196.0
const BOTTOM_Y := 1190.0
const A := "res://assets/leaderboard/"
const FONT_BOLD := "res://assets/fonts/glydo_bold.ttf"
const FONT_MED := "res://assets/fonts/glydo_medium.ttf"

const PANEL_RECT := Rect2(70, 292, 616, 898)
const POS := {
	"banner": Vector2(160, 202), "tab_active": Vector2(111, 374), "season_ribbon": Vector2(227, 464),
	"podium_silver": Vector2(126, 678), "podium_gold": Vector2(284, 661), "podium_bronze": Vector2(474, 686),
	"ring_silver": Vector2(155, 575), "ring_gold": Vector2(310, 512), "ring_bronze": Vector2(483, 586),
	"you_tag": Vector2(332, 1057),
}
const CLOSE_POS := Vector2(630.5, 280.5)
const TRACK := Rect2(111, 376, 532, 68)
const LIST_RECT := Rect2(108, 826, 542, 222)
const ROW_X := 112.0
const ROW_W := 530.0
const ROW_H := 64.0
const ROW_PITCH := 76.0
const YOU_RECT := Rect2(110, 1068, 536, 76)

const COL_GOLD := Color8(232, 192, 112)
const COL_GOLD_TXT := Color8(255, 228, 150)
const COL_PANEL := Color8(39, 32, 63)
const COL_OUT := Color8(98, 58, 20, 235)
# podium avatar centres / radii / name+score centres
const PODIUM := [
	{"rank": 1, "c": Vector2(378, 611.5), "r": 53.0, "name": Vector2(378, 765), "score": Vector2(378, 795)},
	{"rank": 2, "c": Vector2(214, 633.5), "r": 48.0, "name": Vector2(214, 769), "score": Vector2(214, 797)},
	{"rank": 3, "c": Vector2(542, 644.5), "r": 48.0, "name": Vector2(542, 770), "score": Vector2(542, 799)},
]
const BUNDLED_AVATARS := ["av_maya", "av_aarav", "av_leo", "av_sofia", "av_kai", "av_emma", "av_player"]

var _u := 1.0
var _ox := 0.0
var _oy := 0.0
var _font_bold: Font
var _font_med: Font
var _root: Control
var _content: Control
var _closing := false
var _data := {}
var _tab := 0
var _tab_img: TextureRect
var _tab_lbls: Array = []
var _is_loading := false
var _season_lbl: Label = null
var _refresh_timer: Timer = null
var _last_date_key := ""


static func demo_data() -> Dictionary:
	return {
		"tab": 0, "season_text": "Season Ends: 3d 12h",
		"top3": [
			{"name": "Aarav", "score": 2450, "avatar": "av_aarav"},
			{"name": "Maya", "score": 2180, "avatar": "av_maya"},
			{"name": "Leo", "score": 1960, "avatar": "av_leo"},
		],
		"rows": [
			{"rank": 4, "name": "Sofia", "score": 1850, "avatar": "av_sofia"},
			{"rank": 5, "name": "Kai", "score": 1740, "avatar": "av_kai"},
			{"rank": 6, "name": "Emma", "score": 1680, "avatar": "av_emma"},
			{"rank": 7, "name": "Liam", "score": 1620, "avatar": ""},
		],
		"me": {"rank": 42, "name": "Player", "score": 790, "avatar": "av_player", "suffix": " pts"},
	}


static func show_on(host: Node, data: Dictionary = {}) -> GlydoLeaderboardScreen:
	var scn: PackedScene = load("res://scenes/leaderboard_screen.tscn")
	var p: GlydoLeaderboardScreen = scn.instantiate()
	p._data = data if not data.is_empty() else demo_data()
	host.add_child(p)
	return p


func set_data(data: Dictionary) -> void:
	_data = data
	_tab = int(data.get("tab", _tab))
	_is_loading = false
	if _root != null:
		_build()


func set_loading(active: bool) -> void:
	_is_loading = active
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
	if _data.is_empty():
		_data = demo_data()
	_tab = int(_data.get("tab", 0))
	get_viewport().size_changed.connect(_on_resized)
	_last_date_key = LeaderboardData.get_today_key()
	_refresh_timer = Timer.new()
	_refresh_timer.wait_time = 60.0
	_refresh_timer.autostart = true
	_refresh_timer.timeout.connect(_on_minute_tick)
	add_child(_refresh_timer)
	_build()
	if play_open_animation:
		_content.pivot_offset = _content.size * 0.5
		_content.scale = Vector2.ONE * 0.95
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


func _on_minute_tick() -> void:
	if _closing:
		return
	var today := LeaderboardData.get_today_key()
	if _tab == 1:
		var txt := LeaderboardData._compute_timer_text(true)
		_data["season_text"] = txt
		if is_instance_valid(_season_lbl):
			_season_lbl.text = txt
		if today != _last_date_key:
			_last_date_key = today
			refresh_requested.emit(_tab)
	elif today != _last_date_key:
		_last_date_key = today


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
	push_warning("GlydoLeaderboardScreen: missing texture " + path)
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1, 0.6))
	return ImageTexture.create_from_image(img)


func _ref_size(tex: Texture2D) -> Vector2:
	return Vector2(tex.get_width(), tex.get_height()) * 0.5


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


func _label(parent: Control, text: String, size_ref: float, col: Color, ref_pos: Vector2,
		bold: bool = true, outline: float = 0.0, out_col: Color = COL_OUT, align: int = 1) -> Label:
	## align: 0 left (ref_pos = left-centre), 1 centre, 2 right (ref_pos = right-centre)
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
	var w := 420.0 * _u
	var h := size_ref * 1.7 * _u
	l.size = Vector2(w, h)
	match align:
		0:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			l.position = _p(ref_pos) - Vector2(0, h * 0.5)
		2:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			l.position = _p(ref_pos) - Vector2(w, h * 0.5)
		_:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.position = _p(ref_pos) - Vector2(w, h) * 0.5
	parent.add_child(l)
	return l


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


func _nine(parent: Control, name: String, rect: Rect2, margin_ref: float) -> void:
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
	np.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	np.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	np.size = rect.size * 2.0
	np.scale = Vector2.ONE * (_u * 0.5)
	holder.add_child(np)


func _press(parent: Control, rect_px: Rect2, target: Control, cb: Callable) -> void:
	var c := Control.new()
	c.position = rect_px.position
	c.size = rect_px.size
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(c)
	c.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if target != null:
				target.pivot_offset = target.size * 0.5
				create_tween().tween_property(target, "scale", Vector2.ONE * (0.95 if ev.pressed else 1.0), 0.07)
			if not ev.pressed and c.get_global_rect().has_point(ev.global_position):
				cb.call()
	)


func _avatar_tex(key: Variant) -> Texture2D:
	if key is Texture2D:
		return key
	var k := str(key)
	if k != "" and ResourceLoader.exists(A + k + ".png"):
		return _tex(k)
	return null


## circular avatar centred at centre_px (pixels in parent's space), radius r (design px).
## Bundled avatar PNGs are already round (native size); custom textures are clipped by a shader.
func _avatar_at(parent: Control, key: Variant, name: String, centre_px: Vector2, r: float) -> void:
	var tex := _avatar_tex(key)
	if tex == null:
		var disc := _Disc.new()
		disc.letter = name.substr(0, 1).to_upper()
		disc.font = _font_bold
		disc.size = Vector2(r, r) * 2.0 * _u
		disc.position = centre_px - disc.size * 0.5
		disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(disc)
		return
	var av := TextureRect.new()
	av.texture = tex
	av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	av.stretch_mode = TextureRect.STRETCH_SCALE
	av.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if key is Texture2D:
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		av.size = Vector2(r, r) * 2.0 * _u
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nvoid fragment(){ vec4 c = texture(TEXTURE, UV); float a = 1.0 - smoothstep(0.47, 0.5, length(UV - vec2(0.5))); COLOR = vec4(c.rgb, c.a * a); }"
		var mat := ShaderMaterial.new()
		mat.shader = sh
		av.material = mat
	else:
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		av.size = Vector2(r, r) * 2.0 * _u
	av.position = centre_px - av.size * 0.5
	parent.add_child(av)


func _round_avatar(parent: Control, key: Variant, name: String, ref_center: Vector2, r: float) -> void:
	_avatar_at(parent, key, name, _p(ref_center), r)


# ---------------------------------------------------------------- build
func _build() -> void:
	if _root != null:
		_root.queue_free()
	_tab_lbls.clear()
	_compute_layout()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0.03, dim_alpha)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	_content = Control.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	var c := _content
	_panel(c, PANEL_RECT.grow(-6), COL_PANEL, Color8(37, 32, 62), Color(0, 0, 0, 0), 0.0, 6.0)
	_build_tabs(c)
	_build_season(c)
	_build_podium(c)
	_build_rows(c)
	_build_you(c)
	_nine(c, "panel_frame", PANEL_RECT, 100.0)   # frame above the list/strip so corner plates stay visible
	# banner + close on top
	_img(c, "banner", POS["banner"])
	_label(c, "LEADERBOARD", 43.0, COL_GOLD_TXT, Vector2(377, 303), true, 3.0, Color8(96, 56, 18, 240))
	var cx := _img(c, "btn_close_x", CLOSE_POS)
	_press(c, Rect2(cx.position, cx.size), cx, close)


func _build_tabs(c: Control) -> void:
	if not show_tabs:
		var tab_w := 268.0
		_tab_img = _img(c, "tab_active", Vector2((DW - tab_w) * 0.5, POS["tab_active"].y))
		_tab_lbls.append(_label(c, "GLOBAL", 29.0, Color8(255, 246, 214), Vector2(DW * 0.5, 410), true, 1.4, Color8(132, 76, 12, 230)))
		return
	_panel(c, TRACK, Color8(13, 27, 64), Color8(18, 30, 70), Color8(64, 68, 140), 2.0, 34.0)
	var tab_w := 268.0
	var x := TRACK.position.x - 0.0 if _tab == 0 else TRACK.end.x + 0.0 - tab_w + 1.0
	_tab_img = _img(c, "tab_active", Vector2(x, POS["tab_active"].y))
	var names := ["GLOBAL", "DAILY"]
	var centres := [245.0, 509.0]
	for i in 2:
		var active := i == _tab
		var col := Color8(255, 246, 214) if active else Color8(128, 148, 218)
		var l := _label(c, names[i], 29.0, col, Vector2(centres[i], 410), true, 1.4 if active else 0.0, Color8(132, 76, 12, 230))
		_tab_lbls.append(l)
		var idx := i
		_press(c, Rect2(_p(Vector2(111 + 264 * i, 376)), Vector2(268, 68) * _u), null, func() -> void: _select_tab(idx))


func _select_tab(i: int) -> void:
	if not show_tabs or i == _tab:
		return
	_tab = i
	_data["tab"] = i
	tab_changed.emit(i)
	_build()
	if _content != null:
		_content.modulate.a = 0.85
		create_tween().tween_property(_content, "modulate:a", 1.0, 0.15)


func _build_season(c: Control) -> void:
	for side in [0, 1]:
		var ln := _FadeLine.new()
		var x0 := 130.0 if side == 0 else 535.0
		ln.position = _p(Vector2(x0, 484))
		ln.size = Vector2(92.0 * _u, maxf(1.0, _u))
		ln.fade_left = side == 0
		ln.col = COL_GOLD
		ln.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(ln)
	_img(c, "season_ribbon", POS["season_ribbon"])
	_season_lbl = _label(c, str(_data.get("season_text", "")), 20.0, Color.WHITE, Vector2(392, 482), true, 0.0)


func _build_podium(c: Control) -> void:
	if _is_loading:
		_label(c, "Loading...", 26.0, Color8(220, 224, 255), Vector2(378, 720), true)
		return
	var top3: Array = _data.get("top3", [])
	var rows: Array = _data.get("rows", [])
	if top3.is_empty() and rows.is_empty():
		var msg := _label(c, "No scores yet today.\nBe the first!", 26.0, Color8(220, 226, 255), Vector2(378, 720), true)
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	# glow behind the champion
	var glow := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(1.0, 0.78, 0.3, 0.34), Color(1.0, 0.7, 0.2, 0.10), Color(1.0, 0.6, 0.1, 0.0)])
	gr.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gt.gradient = gr
	glow.texture = gt
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.size = Vector2(330, 330) * _u
	glow.position = _p(Vector2(378, 650)) - glow.size * 0.5
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(glow)
	# blocks: silver, bronze, then gold on top
	_img(c, "podium_silver", POS["podium_silver"])
	_img(c, "podium_bronze", POS["podium_bronze"])
	_img(c, "podium_gold", POS["podium_gold"])
	var rings := {1: "ring_gold", 2: "ring_silver", 3: "ring_bronze"}
	for p in PODIUM:
		var rank: int = p["rank"]
		var idx := 0 if rank == 1 else (1 if rank == 2 else 2)
		if idx >= top3.size():
			continue
		var d: Dictionary = top3[idx]
		var nm := str(d.get("name", ""))
		_round_avatar(c, d.get("avatar", ""), nm, p["c"], p["r"])
		_img(c, rings[rank], POS[rings[rank]])
		_label(c, nm, 22.0, Color.WHITE, p["name"], true)
		_label(c, _fmt(int(d.get("score", 0))), 23.0, Color8(244, 200, 96), p["score"], true)
	# sparkles around the champion
	for sp in [Vector2(300, 597), Vector2(440, 556), Vector2(457, 603), Vector2(297, 631)]:
		var s := _Sparkle.new()
		s.size = Vector2(14, 14) * _u
		s.position = _p(sp) - s.size * 0.5
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(s)


func _build_rows(c: Control) -> void:
	var rows: Array = _data.get("rows", [])
	var sc := ScrollContainer.new()
	sc.position = _p(LIST_RECT.position)
	sc.size = LIST_RECT.size * _u
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.clip_contents = true
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	c.add_child(sc)
	sc.get_v_scroll_bar().modulate.a = 0.0
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(LIST_RECT.size.x * _u, (10.0 + ROW_PITCH * maxi(rows.size(), 1) + 70.0) * _u)
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(holder)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y := 10.0 + ROW_PITCH * i
		var rp := Vector2(ROW_X - LIST_RECT.position.x, y)
		var row := _GradPanel.new()
		row.top = Color8(65, 67, 108)
		row.bottom = Color8(51, 51, 89)
		row.border = Color8(84, 84, 134)
		row.bw = 2.0 * _u
		row.radius = 12.0 * _u
		row.position = rp * _u
		row.size = Vector2(ROW_W, ROW_H) * _u
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		holder.add_child(row)
		var cy := rp.y + ROW_H * 0.5
		var base := LIST_RECT.position
		_row_text(holder, "#%d" % int(r.get("rank", i + 4)), Vector2(154 - base.x, cy), 22.0, Color8(231, 190, 110), 1)
		_row_avatar(holder, r.get("avatar", ""), str(r.get("name", "")), Vector2(220.5 - base.x, cy))
		_row_text(holder, str(r.get("name", "")), Vector2(260 - base.x, cy), 24.0, Color.WHITE, 0)
		_row_text(holder, _fmt(int(r.get("score", 0))), Vector2(621 - base.x, cy), 24.0, Color8(240, 196, 100), 2)
		var idx := i
		row.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				row_pressed.emit(idx))


## text/avatar helpers that place children in a local (non-offset) coordinate space
func _row_text(parent: Control, text: String, local_ref: Vector2, size_ref: float, col: Color, align: int) -> void:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font = _font_bold
	ls.font_size = maxi(8, roundi(size_ref * _u))
	ls.font_color = col
	l.label_settings = ls
	l.text = text
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := 300.0 * _u
	var h := size_ref * 1.7 * _u
	l.size = Vector2(w, h)
	var p := local_ref * _u
	match align:
		0:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			l.position = p - Vector2(0, h * 0.5)
		2:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			l.position = p - Vector2(w, h * 0.5)
		_:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.position = p - Vector2(w, h) * 0.5
	parent.add_child(l)


func _row_avatar(parent: Control, key: Variant, name: String, local_ref: Vector2) -> void:
	_avatar_at(parent, key, name, local_ref * _u, 21.0)
	var ring := TextureRect.new()
	var rt := _tex("ring_small")
	ring.texture = rt
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_SCALE
	ring.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.size = _ref_size(rt) * _u
	ring.position = local_ref * _u - ring.size * 0.5
	parent.add_child(ring)


func _build_you(c: Control) -> void:
	# dark strip under the list (hides rows that scroll beneath)
	var strip := ColorRect.new()
	strip.color = Color8(46, 44, 78)
	strip.position = _p(Vector2(84, 1047))
	strip.size = Vector2(588, 124) * _u
	strip.mouse_filter = Control.MOUSE_FILTER_STOP
	c.add_child(strip)
	var line := ColorRect.new()
	line.color = Color8(62, 62, 112)
	line.position = strip.position
	line.size = Vector2(strip.size.x, maxf(1.0, _u))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(line)
	line.position = Vector2.ZERO
	var me: Dictionary = _data.get("me", {})
	var bar := _GradPanel.new()
	bar.top = Color8(76, 188, 182)
	bar.bottom = Color8(40, 100, 108)
	bar.border = Color8(238, 188, 100)
	bar.bw = 3.0 * _u
	bar.radius = 16.0 * _u
	bar.position = _p(YOU_RECT.position)
	bar.size = YOU_RECT.size * _u
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(bar)
	var cy := 1106.0
	var me_score := int(me.get("score", 0))
	var me_rank := int(me.get("rank", 0))
	var rank_text := "#--" if (me_rank <= 0 or (_tab == 1 and me_score == 0)) else ("#%d" % me_rank)
	_label(c, rank_text, 23.0, Color8(255, 226, 140), Vector2(154, cy), true)
	var nm := str(me.get("name", "Player"))
	_round_avatar(c, me.get("avatar", ""), nm, Vector2(221, cy), 21.0)
	_img_ring_small(c, Vector2(221, cy))
	_label(c, nm, 25.0, Color.WHITE, Vector2(260, cy), true, 0.0, COL_OUT, 0)
	_label(c, _fmt(me_score) + str(me.get("suffix", " pts")), 24.0, Color8(255, 226, 140), Vector2(621, cy), true, 0.0, COL_OUT, 2)
	if _tab == 1 and me_score == 0:
		_label(c, "Play a level to enter today's board", 15.0, Color8(200, 212, 245, 220), Vector2(378, 1156), false)
	_img(c, "you_tag", POS["you_tag"])


func _img_ring_small(c: Control, centre: Vector2) -> void:
	var rt := _tex("ring_small")
	var s := _ref_size(rt)
	_img(c, "ring_small", centre - s * 0.5)


# ================================================================= inner classes
class _GradPanel extends Control:
	var top := Color.WHITE
	var bottom := Color.WHITE
	var border := Color(0, 0, 0, 0)
	var bw := 0.0
	var radius := 8.0

	func _draw() -> void:
		var r := radius
		var base := StyleBoxFlat.new()
		base.bg_color = top.lerp(bottom, 0.5)
		base.set_corner_radius_all(int(r))
		draw_style_box(base, Rect2(Vector2.ZERO, size))
		if top != bottom:
			var tg := StyleBoxFlat.new()
			tg.bg_color = Color(top.r, top.g, top.b, 0.6)
			tg.corner_radius_top_left = int(r)
			tg.corner_radius_top_right = int(r)
			draw_style_box(tg, Rect2(Vector2.ZERO, Vector2(size.x, size.y * 0.5)))
			var bg := StyleBoxFlat.new()
			bg.bg_color = Color(bottom.r, bottom.g, bottom.b, 0.6)
			bg.corner_radius_bottom_left = int(r)
			bg.corner_radius_bottom_right = int(r)
			draw_style_box(bg, Rect2(Vector2(0, size.y * 0.5), Vector2(size.x, size.y * 0.5)))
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
			draw_rect(Rect2(Vector2(size.x * t0, 0), Vector2(size.x / n + 1.0, maxf(1.0, size.y))), Color(col.r, col.g, col.b, 0.7 * a))


class _Sparkle extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5
		var col := Color(1.0, 0.9, 0.55, 0.9)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.18, -r * 0.18), c + Vector2(r, 0), c + Vector2(r * 0.18, r * 0.18),
			c + Vector2(0, r), c + Vector2(-r * 0.18, r * 0.18), c + Vector2(-r, 0), c + Vector2(-r * 0.18, -r * 0.18)]), col)


class _Disc extends Control:
	var letter := "?"
	var font: Font

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, size.x * 0.5, Color8(112, 76, 176))
		var fs := int(size.y * 0.55)
		var ts := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, Vector2(c.x - ts.x * 0.5, c.y + fs * 0.35), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
