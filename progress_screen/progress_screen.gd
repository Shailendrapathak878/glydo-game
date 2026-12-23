class_name ProgressScreen
extends Control
## The "YOUR PROGRESS" popup. Add progress_screen.tscn to the scene tree (hidden by default),
## then call open() from the Progress tab. Emits closed / coins_changed / chapter_selected.

signal closed
signal coins_changed(total: int)
signal chapter_selected(chapter_id: String)

# Panel rectangle in the 756x1344 target (native px)
const PANEL_X := 72.5
const PANEL_Y := 300.0
const PANEL_W := 610.0
const PANEL_H := 888.0
const BANNER_OVERHANG := 95.0 # banner top is this far above the panel
const SCROLL_TOP := 50.0
const SIDE_MARGIN_L := 38.5
const SIDE_MARGIN_R := 37.5
const VERTICAL_NUDGE := 35.0 # design px: the design sits slightly below the screen centre

## true = skip the open/close animations (screenshots, tests)
@export var instant := false

var _dim: ColorRect
var _popup: Control
var _panel: Control
var _scroll: ScrollContainer
var _body: VBoxContainer
var _profile: PlayerProgressCard
var _chapter_row: Control
var _ach_box: VBoxContainer
var _toast: Label
var _toast_tween: Tween
var _anim: Tween
var _is_open := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()
	resized.connect(_layout)

func is_open() -> bool:
	return _is_open

func open() -> void:
	if _is_open:
		return
	_is_open = true
	refresh()
	visible = true
	_layout()
	_scroll.scroll_vertical = 0
	if _anim: _anim.kill()
	if instant:
		_popup.scale = Vector2.ONE; _popup.modulate.a = 1.0; _dim.modulate.a = 1.0
		return
	_popup.scale = Vector2(0.88, 0.88); _popup.modulate.a = 0.0; _dim.modulate.a = 0.0
	_anim = create_tween().set_parallel()
	_anim.tween_property(_dim, "modulate:a", 1.0, 0.2)
	_anim.tween_property(_popup, "modulate:a", 1.0, 0.18)
	_anim.tween_property(_popup, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func close() -> void:
	if not _is_open:
		return
	_is_open = false
	if _anim: _anim.kill()
	if instant:
		visible = false; closed.emit(); return
	_anim = create_tween().set_parallel()
	_anim.tween_property(_dim, "modulate:a", 0.0, 0.16)
	_anim.tween_property(_popup, "modulate:a", 0.0, 0.16)
	_anim.tween_property(_popup, "scale", Vector2(0.9, 0.9), 0.16).set_ease(Tween.EASE_IN)
	_anim.chain().tween_callback(func():
		visible = false
		closed.emit())

## Re-reads everything from ProgressRepository and rebuilds the cards.
func refresh() -> void:
	_profile.bind(ProgressRepository.player())
	for c in _chapter_row.get_children():
		if c is ChapterCard:
			c.queue_free()
	var chs := ProgressRepository.chapters()
	var anchors := [0.0, 0.5, 1.0]
	for i in chs.size():
		var card := ChapterCard.new()
		_chapter_row.add_child(card)
		card.bind(chs[i])
		card.pressed.connect(func(id: String): chapter_selected.emit(id))
		var w := PTheme.d(ChapterCard.W)
		card.anchor_left = anchors[i]; card.anchor_right = anchors[i]
		card.anchor_top = 0.0; card.anchor_bottom = 0.0
		match i:
			0: card.offset_left = -PTheme.d(19)
			1: card.offset_left = -w / 2.0
			2: card.offset_left = PTheme.d(18) - w
		card.offset_right = card.offset_left + w
		card.offset_top = 0.0
		card.offset_bottom = PTheme.d(ChapterCard.H)
	for c in _ach_box.get_children():
		c.queue_free()
	for a in ProgressRepository.achievements():
		var ac := AchievementCard.new()
		_ach_box.add_child(ac)
		ac.bind(a)
		ac.claim_requested.connect(_on_claim)

func _on_claim(id: String) -> void:
	var gained := ProgressRepository.claim(id)
	if gained <= 0:
		refresh() # nothing to claim (already claimed): just show the truth
		return
	refresh()
	coins_changed.emit(ProgressRepository.coins())
	_show_toast("+%d coins" % gained)

func _show_toast(msg: String) -> void:
	_toast.text = msg
	_toast.modulate.a = 1.0
	if _toast_tween: _toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.3)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.3)

# ---------------------------------------------------------------- build
func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.03, 0.02, 0.07, 0.62)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			close())

	_popup = Control.new()
	_popup.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_popup)

	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.add_child(_panel)

	var fill := GPanel.new()
	fill.radius = PTheme.d(16)
	fill.top_color = Color("25203c"); fill.bottom_color = Color("24203a")
	_panel.add_child(fill)
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.add_child(_scroll)
	_scroll.get_v_scroll_bar().modulate.a = 0.0 # hidden, touch-drag and wheel still work
	_scroll.get_v_scroll_bar().custom_minimum_size.x = 0

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", int(PTheme.d(SIDE_MARGIN_L)))
	margin.add_theme_constant_override("margin_right", int(PTheme.d(SIDE_MARGIN_R)))
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(margin)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 0)
	margin.add_child(_body)

	_body.add_child(PTheme.spacer(24))
	_profile = PlayerProgressCard.new()
	_body.add_child(_profile)
	_body.add_child(PTheme.spacer(29))
	_body.add_child(_header("CHAPTER JOURNEY", 233, "flourish_left"))
	_body.add_child(PTheme.spacer(17))
	_chapter_row = Control.new()
	_chapter_row.custom_minimum_size.y = PTheme.d(ChapterCard.H - 1.0)
	_chapter_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_body.add_child(_chapter_row)
	_chapter_row.add_child(JourneyPath.new())
	_body.add_child(PTheme.spacer(26.2))
	_body.add_child(_header("ACHIEVEMENTS", 190, "flourish_left2"))
	_body.add_child(PTheme.spacer(20.8))
	_ach_box = VBoxContainer.new()
	_ach_box.add_theme_constant_override("separation", int(PTheme.d(13)))
	_body.add_child(_ach_box)
	_body.add_child(PTheme.spacer(43))

	# frame: rails first, corner plates on top
	var rl := _rail("rail_left", false); var rr := _rail("rail_left", true)
	var rt := _rail("rail_top", false); var rb := _rail("rail_bottom", false)
	var corners := []
	for flip in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var c := PTheme.image("frames/corner_tl")
		c.flip_h = flip.x == 1; c.flip_v = flip.y == 1
		_panel.add_child(c)
		corners.append(c)
	set_meta("frame", {"rl": rl, "rr": rr, "rt": rt, "rb": rb, "corners": corners})

	# header: banner + title, close button
	var banner := PTheme.image("frames/title_banner")
	_popup.add_child(banner)
	banner.name = "Banner"
	var title := PTheme.label("YOUR PROGRESS", PTheme.fit_size("YOUR PROGRESS", 319), Color("ffe9a6"), 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
	title.add_theme_color_override("font_shadow_color", Color("3a1c06"))
	title.add_theme_constant_override("shadow_offset_y", int(PTheme.d(3)))
	PTheme.gold_gradient(title, Color("fff0bd"), Color("e2ab55"))
	banner.add_child(title)
	title.name = "Title"
	var close_btn := TextureButton.new()
	close_btn.texture_normal = PTheme.tex("buttons/close")
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.size = close_btn.texture_normal.get_size()
	close_btn.pivot_offset = close_btn.size / 2
	close_btn.button_down.connect(func(): close_btn.scale = Vector2(0.92, 0.92))
	close_btn.button_up.connect(func(): close_btn.scale = Vector2.ONE)
	close_btn.pressed.connect(close)
	_popup.add_child(close_btn)
	close_btn.name = "Close"

	_toast = PTheme.label("", PTheme.fit_size("Speed Escaper", 152), Color("ffe9a6"), 6, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.modulate.a = 0.0
	_popup.add_child(_toast)

func _header(t: String, w: float, flourish: String) -> SectionHeader:
	var h := SectionHeader.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.setup(t, w, flourish)
	return h

func _rail(name: String, flip: bool) -> TextureRect:
	var r := PTheme.image("frames/" + name)
	r.flip_h = flip
	_panel.add_child(r)
	return r

# ---------------------------------------------------------------- layout
func _safe_insets() -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var sa := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.screen_get_size())
	if win.x <= 0 or win.y <= 0:
		return Vector2.ZERO
	var vp := get_viewport_rect().size
	return Vector2(sa.position.y / win.y * vp.y, (win.y - sa.end.y) / win.y * vp.y)

func _layout() -> void:
	if _popup == null:
		return
	var vp := size
	var pw := PTheme.d(PANEL_W)
	var inset := _safe_insets()
	var margin := PTheme.d(16)
	var avail := vp.y - inset.x - inset.y - margin * 2.0
	var overhang := PTheme.d(BANNER_OVERHANG)
	var ph := minf(PTheme.d(PANEL_H), maxf(avail - overhang, PTheme.d(520)))
	var assembly := ph + overhang
	var top := (vp.y - assembly) / 2.0 + VERTICAL_NUDGE
	top = clampf(top, inset.x + margin, maxf(vp.y - inset.y - margin - assembly, inset.x + margin))
	_popup.size = Vector2(pw, ph)
	_popup.position = Vector2((vp.x - pw) / 2.0, top + overhang)
	_popup.pivot_offset = Vector2(pw, ph) / 2.0
	_panel.position = Vector2.ZERO
	_panel.size = Vector2(pw, ph)
	_scroll.position = Vector2(0, PTheme.d(SCROLL_TOP))
	_scroll.size = Vector2(pw, ph - PTheme.d(SCROLL_TOP) - PTheme.d(8))

	var f: Dictionary = get_meta("frame")
	var cs: Vector2 = f.corners[0].custom_minimum_size
	var ox := PTheme.d(2.5); var oy := PTheme.d(2.0)
	f.corners[0].position = Vector2(-ox, -oy)
	f.corners[1].position = Vector2(pw + ox - cs.x, -oy)
	f.corners[2].position = Vector2(-ox, ph + oy - cs.y)
	f.corners[3].position = Vector2(pw + ox - cs.x, ph + oy - cs.y)
	for c in f.corners: c.size = cs
	var rw := PTheme.d(16.0)
	f.rl.position = Vector2(0, cs.y - oy); f.rl.size = Vector2(rw, ph - 2.0 * (cs.y - oy))
	f.rr.position = Vector2(pw - rw, cs.y - oy); f.rr.size = f.rl.size
	var th := PTheme.d(14.0); var bh := PTheme.d(22.0)
	f.rt.position = Vector2(cs.x - ox, 0); f.rt.size = Vector2(pw - 2.0 * (cs.x - ox), th)
	f.rb.position = Vector2(cs.x - ox, ph - bh); f.rb.size = Vector2(pw - 2.0 * (cs.x - ox), bh)

	var banner: TextureRect = _popup.get_node("Banner")
	var b: Rect2 = AssetLayout.NATIVE["frames/title_banner"]
	banner.position = PTheme.dv(b.position.x - PANEL_X, b.position.y - PANEL_Y)
	banner.size = banner.custom_minimum_size
	var title: Label = banner.get_node("Title")
	title.position = PTheme.dv(219 - b.position.x, 284 - b.position.y)
	title.size = PTheme.dv(319, 42)
	var cl: Rect2 = AssetLayout.NATIVE["buttons/close"]
	var close_btn: TextureButton = _popup.get_node("Close")
	close_btn.position = PTheme.dv(cl.position.x - PANEL_X, cl.position.y - PANEL_Y)
	_toast.size = Vector2(pw, PTheme.d(40))
	_toast.position = Vector2(0, ph - PTheme.d(70))
