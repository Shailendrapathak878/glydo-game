class_name GameplayControls
extends Control
## The six booster buttons (Undo, Restart, Hint, Hammer, Freeze, Swap) and the instruction banner.
## Counts and ad-gating are pushed in with set_booster(); the buttons only emit `booster_pressed(id)`.

signal booster_pressed(id: String)

const IDS := ["undo", "restart", "hint", "hammer", "freeze", "swap"]
const NAMES := {"undo": "Undo", "restart": "Restart", "hint": "Hint", "hammer": "Hammer", "freeze": "Freeze", "swap": "Swap"}
const BTN_H := 168.0
const BANNER_H := 84.0
const GAP_BANNER := 28.0

var _buttons := {}
var _badges := {}
var _banner: GpPanel
var _banner_label: Label
var _tip: Label
var _ids_state := {}
var _w := 1080.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in IDS:
		var b := GpTheme.panel(GpTheme.d(24), GpTheme.d(3.5), Color("6b4421"), Color("3a2210"))
		b.border_top = Color("ffd45e"); b.border_bottom = Color("d58a24")
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(b)
		var ic := GpTheme.image("icons/" + id)
		ic.name = "icon"; b.add_child(ic)
		var l := GpTheme.label(NAMES[id], GpTheme.fit_size("Restart", 87), GpTheme.CREAM, 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
		l.name = "label"; l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6)); l.add_theme_constant_override("shadow_offset_y", 2)
		b.add_child(l)
		var badge := Control.new(); badge.name = "badge"; badge.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(badge)
		b.gui_input.connect(_on_btn_input.bind(id))
		_buttons[id] = b; _badges[id] = badge
		_ids_state[id] = {"count": -1, "ad": false}
	_banner = GpTheme.panel(GpTheme.d(35), GpTheme.d(3.5), Color("4a2d16"), Color("2a180c"))
	_banner.border_top = Color("ffd45e"); _banner.border_bottom = Color("c98429")
	add_child(_banner)
	var dot := GpTheme.image("hud/info_dot"); dot.name = "dot"; _banner.add_child(dot)
	_banner_label = GpTheme.label("Use boosters to solve tricky levels!", GpTheme.fit_size("Use boosters to solve tricky levels!", 441), Color("fff1c9"), 0, HORIZONTAL_ALIGNMENT_CENTER, 800)
	_banner.add_child(_banner_label)
	_tip = _banner_label

func total_height() -> float:
	return GpTheme.d(BTN_H / GpTheme.GS) + 0.0 + BTN_H * 0.0 + _btn_h() + GpTheme.d(0)

func _btn_h() -> float:
	return BTN_H

## Lays the controls out inside a viewport `w` wide; (0,0) is the top-left of the button row.
func layout(w: float) -> void:
	_w = w
	var margin := 24.0; var gap := 17.0
	var bw := floorf((w - margin * 2.0 - gap * 5.0) / 6.0)
	size = Vector2(w, BTN_H + GAP_BANNER + BANNER_H)
	var k := bw / 159.0
	for i in IDS.size():
		var id: String = IDS[i]
		var b: GpPanel = _buttons[id]
		b.size = Vector2(bw, BTN_H); b.position = Vector2(margin + i * (bw + gap), 0)
		b.pivot_offset = b.size / 2.0
		var ic: TextureRect = b.get_node("icon")
		ic.size = ic.texture.get_size() * k * 1.22
		ic.position = Vector2((bw - ic.size.x) / 2.0, GpTheme.d(53) - ic.size.y / 2.0 + GpTheme.d(10))
		var l: Label = b.get_node("label")
		l.position = Vector2(0, GpTheme.d(103)); l.size = Vector2(bw, GpTheme.d(34))
		_badges[id].position = Vector2(bw - GpTheme.d(24), GpTheme.d(-4))
		_refresh_badge(id)
	var bwid := GpTheme.d(547)
	_banner.size = Vector2(bwid, BANNER_H); _banner.position = Vector2((w - bwid) / 2.0, BTN_H + GAP_BANNER)
	var dot: TextureRect = _banner.get_node("dot")
	dot.position = Vector2(GpTheme.d(14), (BANNER_H - dot.size.y) / 2.0)
	_banner_label.position = Vector2(GpTheme.d(48), 0); _banner_label.size = Vector2(bwid - GpTheme.d(56), BANNER_H)

## count: remaining uses (-1 = unlimited, no badge); ad: show the rewarded-ad badge when count is 0.
func set_booster(id: String, count: int, ad: bool) -> void:
	_ids_state[id] = {"count": count, "ad": ad}
	_refresh_badge(id)

func button(id: String) -> Control:
	return _buttons[id]

func _refresh_badge(id: String) -> void:
	var badge: Control = _badges[id]
	for n in badge.get_children(): n.queue_free()
	var st: Dictionary = _ids_state[id]
	var r := GpTheme.d(24)
	if st.count > 0:
		var c := GpTheme.panel(r, GpTheme.d(2), Color("ffd84a"), Color("f0a010"))
		c.border_top = Color("fff0a0"); c.border_bottom = Color("c97f10")
		c.size = Vector2(r * 2.0, r * 2.0); badge.add_child(c)
		var t := GpTheme.label(str(st.count), GpTheme.fit_size("3", 20) , Color("4a2a08"), 0, HORIZONTAL_ALIGNMENT_CENTER, 900)
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); c.add_child(t)
	elif st.ad and st.count == 0:
		var t2 := GpTheme.image("icons/badge_ad")
		t2.size = Vector2(r * 2.0, r * 2.0); badge.add_child(t2)
	_buttons[id].get_node("icon").modulate = Color(0.55, 0.55, 0.55) if (st.count == 0 and not st.ad) else Color.WHITE

func _on_btn_input(e: InputEvent, id: String) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var b: Control = _buttons[id]
		if e.pressed:
			create_tween().tween_property(b, "scale", Vector2(0.94, 0.94), 0.06)
		else:
			create_tween().tween_property(b, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_BACK)
			if Rect2(Vector2.ZERO, b.size).has_point(e.position):
				booster_pressed.emit(id)
