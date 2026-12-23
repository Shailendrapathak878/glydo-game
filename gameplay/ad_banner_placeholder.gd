class_name AdBannerPlaceholder
extends Control
## Visual placeholder for the top advertisement banner. NOT an ad: it only reserves the space and shows
## demo artwork. For AdMob, add the real adaptive banner (platform view) over `get_ad_slot()`, then call
## set_placeholder_art(false) and keep reporting the real banner height via `height`.

signal banner_clicked
signal banner_closed

var height := 156.0                  # design px reserved for the banner (plus the safe-area top inset)
var _slot: Control
var _art: Control
var _tag: GpPanel
var _title: Label
var _sub: Label
var _play: GpPanel
var _close: Control
var _icon: TextureRect
var _bg: GpPanel

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bg = GpTheme.panel(GpTheme.d(26), GpTheme.d(2.5), Color("6a35c8"), Color("3b178a"))
	_bg.border_top = Color("a97bff"); _bg.border_bottom = Color("7b46e0")
	add_child(_bg)
	_art = Control.new(); _art.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_art)
	_slot = Control.new(); _slot.name = "AdSlot"; _slot.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_slot)
	_tag = GpTheme.panel(GpTheme.d(7), 0, Color("ffd82a"), Color("f2b200"))
	_art.add_child(_tag)
	var tl := GpTheme.label("Ad", GpTheme.fit_size("Ad", 30), Color("2b1a00"), 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
	tl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _tag.add_child(tl)
	_icon = GpTheme.image("banners/ad_game_icon", 0.98); _art.add_child(_icon)
	_title = GpTheme.label("Play More\nPuzzle Games!", GpTheme.fit_size("Puzzle Games!", 252), Color.WHITE, 0, HORIZONTAL_ALIGNMENT_LEFT, 900)
	_title.add_theme_constant_override("line_spacing", -14); _art.add_child(_title)
	_sub = GpTheme.label("New Levels Everyday", GpTheme.fit_size("New Levels Everyday", 245), Color("e6d9ff"), 0, HORIZONTAL_ALIGNMENT_LEFT, 600)
	_art.add_child(_sub)
	_play = GpTheme.panel(GpTheme.d(29), GpTheme.d(2.5), Color("ffcf2a"), Color("f58a0a"))
	_play.border_top = Color("fff0a0"); _play.border_bottom = Color("d96a00")
	_art.add_child(_play)
	var pl := GpTheme.label("Play Now >", GpTheme.fit_size("Play Now >", 190), Color("4a2300"), 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
	pl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _play.add_child(pl)
	_close = Control.new(); _close.mouse_filter = Control.MOUSE_FILTER_STOP; add_child(_close)
	_close.draw.connect(func():
		var c := _close.size / 2.0; var a := _close.size.x * 0.22
		_close.draw_line(c + Vector2(-a, -a), c + Vector2(a, a), Color.WHITE, GpTheme.d(3.5), true)
		_close.draw_line(c + Vector2(-a, a), c + Vector2(a, -a), Color.WHITE, GpTheme.d(3.5), true))
	_close.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			banner_closed.emit())
	gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			banner_clicked.emit())

func get_ad_slot() -> Control:
	return _slot

func set_placeholder_art(on: bool) -> void:
	_art.visible = on; _bg.visible = on

## Lays the banner out inside a viewport `w` wide, below `top_inset` (status bar / cutout).
func layout(w: float, top_inset: float) -> void:
	var mx := GpTheme.d(44)
	var h := GpTheme.d(130.0)
	height = h
	var top := top_inset
	position = Vector2(mx, top - GpTheme.d(30)); size = Vector2(w - mx * 2.0, h + GpTheme.d(30))
	_bg.position = Vector2.ZERO; _bg.size = size
	_slot.position = Vector2(0, GpTheme.d(30)); _slot.size = Vector2(size.x, h)
	var oy := GpTheme.d(30)
	_tag.position = Vector2(GpTheme.d(8), oy + GpTheme.d(8)); _tag.size = Vector2(GpTheme.d(50), GpTheme.d(32))
	_icon.position = Vector2(GpTheme.d(66), oy + GpTheme.d(18))
	_title.position = Vector2(GpTheme.d(190), oy + GpTheme.d(6)); _title.size = Vector2(GpTheme.d(330), GpTheme.d(86))
	_sub.position = Vector2(GpTheme.d(190), oy + GpTheme.d(96)); _sub.size = Vector2(GpTheme.d(330), GpTheme.d(30))
	_play.size = Vector2(GpTheme.d(229), GpTheme.d(58)); _play.position = Vector2(size.x - GpTheme.d(229) - GpTheme.d(26), oy + GpTheme.d(40))
	_close.size = Vector2(GpTheme.d(44), GpTheme.d(44)); _close.position = Vector2(size.x - GpTheme.d(48), oy + GpTheme.d(0))
	_close.queue_redraw()
