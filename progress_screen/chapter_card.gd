class_name ChapterCard
extends Control
## One chapter in the journey row: artwork, state marker and name. Native size 190 x 160.
## Emits `pressed` only for completed/current chapters; locked ones ignore taps.

signal pressed(chapter_id: String)

const W := 190.0
const H := 160.0
## Artwork top-left relative to the card's top-left (native px), measured on the design.
const ART_POS := {"mossy_courtyard": Vector2(29, 3), "jaipur_terracotta": Vector2(19, -1), "ceramic_rangoli": Vector2(29, 9)}
const LABEL_NATIVE_W := {"mossy_courtyard": 144.0, "jaipur_terracotta": 140.0, "ceramic_rangoli": 137.5}

var chapter: ProgressData.Chapter
var _art: TextureRect
var _tween: Tween

func bind(ch: ProgressData.Chapter) -> void:
	chapter = ch
	custom_minimum_size = PTheme.dv(W, H)
	size = custom_minimum_size
	for c in get_children():
		c.queue_free()
	var locked := ch.state == ProgressData.Chapter.State.LOCKED
	var current := ch.state == ProgressData.Chapter.State.CURRENT

	if current: # soft golden glow behind the artwork
		var g := TextureRect.new()
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 256; gt.height = 256
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(1.0, 0.62, 0.2, 0.55), Color(1.0, 0.55, 0.15, 0.0)])
		gt.gradient = grad
		g.texture = gt
		g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		g.position = PTheme.dv(10, -22); g.size = PTheme.dv(170, 150)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(g)

	var art_name := ch.art + ("_locked" if locked and ch.art == "ceramic_rangoli" else "")
	_art = PTheme.image("chapters/" + art_name)
	_art.position = PTheme.dv(ART_POS[ch.art].x, ART_POS[ch.art].y)
	_art.pivot_offset = _art.size / 2
	if locked and ch.art != "ceramic_rangoli":
		_art.modulate = Color(0.6, 0.6, 0.7)
	add_child(_art)

	if ch.state == ProgressData.Chapter.State.COMPLETED:
		var ck := PTheme.image("icons/check_badge")
		ck.position = PTheme.dv(205 - 92, 744 - 660)  # card left = art centre(187) - 95 = 92 native
		add_child(ck)
	if current:
		var b := PTheme.image("chapters/badge_current")
		b.position = PTheme.dv(321 - 283, 761 - 660)  # card left = 283 native
		add_child(b)
		var t := PTheme.label("CURRENT", PTheme.fit_size("CURRENT", 76), Color("4a2a0c"), 0, HORIZONTAL_ALIGNMENT_CENTER)
		t.position = b.position
		t.size = b.custom_minimum_size
		add_child(t)

	var name_l := PTheme.label(ch.title, PTheme.fit_size(ch.title, LABEL_NATIVE_W[ch.art]), Color("9a9db6") if locked else PTheme.WHITE, 0, HORIZONTAL_ALIGNMENT_CENTER)
	name_l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	name_l.add_theme_constant_override("shadow_offset_y", 3)
	name_l.position = PTheme.dv(0, 135.4)
	name_l.size = PTheme.dv(W, 22)
	add_child(name_l)

	mouse_filter = Control.MOUSE_FILTER_STOP
	if not gui_input.is_connected(_on_gui_input):
		gui_input.connect(_on_gui_input)

func _on_gui_input(e: InputEvent) -> void:
	var tap: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
	if not tap or chapter == null:
		return
	if chapter.state == ProgressData.Chapter.State.LOCKED:
		_shake()
		return
	pressed.emit(chapter.id)

func _shake() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	for dx in [-8.0, 8.0, -5.0, 5.0, 0.0]:
		_tween.tween_property(_art, "position:x", PTheme.d(ART_POS[chapter.art].x) + dx, 0.05)
