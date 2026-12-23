class_name AchievementCard
extends Control
## One achievement row. Native size 530 x 78. States: in progress / claimable / claimed.
## The card never changes data itself: it emits `claim_requested` and the screen decides.

signal claim_requested(achievement_id: String)

const W := 530.0
const H := 78.0
const REWARD_W := 111.0

var data: ProgressData.Achievement
var _claim: TextureButton
var _claim_label: Label

func bind(a: ProgressData.Achievement) -> void:
	data = a
	custom_minimum_size = PTheme.dv(W, H)
	for c in get_children():
		c.queue_free()
	mouse_filter = Control.MOUSE_FILTER_PASS

	var bg := GPanel.new()
	bg.radius = PTheme.d(14); bg.border = PTheme.d(1.5)
	bg.top_color = Color("504474"); bg.bottom_color = Color("3a345d")
	bg.border_top = Color("6f65a3"); bg.border_bottom = Color("4c4375")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	row.add_child(_gap(17))
	var icon_slot := Control.new()
	icon_slot.custom_minimum_size = PTheme.dv(58, H)
	icon_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon_slot)
	var ic := PTheme.image("achievements/" + a.icon)
	icon_slot.add_child(ic)
	ic.position = (icon_slot.custom_minimum_size - ic.custom_minimum_size) / 2
	row.add_child(_gap(8))

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", int(PTheme.d(3)))
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	col.add_child(PTheme.spacer(8))
	var title := PTheme.label(a.title, PTheme.fit_size("Speed Escaper", 152), PTheme.WHITE, 0)
	title.custom_minimum_size.y = PTheme.d(30)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	title.add_theme_constant_override("shadow_offset_y", 2)
	col.add_child(title)
	var bar := GPanel.new()
	bar.radius = PTheme.d(12.5); bar.border = PTheme.d(2)
	bar.top_color = Color("2f294f"); bar.bottom_color = Color("2f294f")
	bar.border_top = Color("c5934f"); bar.border_bottom = Color("b88a4c")
	bar.fill = float(a.progress) / maxf(a.goal, 1)
	bar.set_fill_colors(Color("55b4bc"), Color("278ea9"), Color("1c6a82"))
	bar.custom_minimum_size = PTheme.dv(100, 25)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(bar)
	var txt := PTheme.label("%d/%d" % [mini(a.progress, a.goal), a.goal], PTheme.fit_size("38/50", 46), PTheme.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER)
	bar.add_child(txt)
	txt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_child(_gap(22))

	var right := Control.new()
	right.custom_minimum_size = PTheme.dv(REWARD_W, H)
	right.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(right)
	_build_reward(right)
	row.add_child(_gap(12))

func _gap(native: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.x = PTheme.d(native)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func _build_reward(right: Control) -> void:
	if data.claimed:
		var done := PTheme.label("CLAIMED", PTheme.fit_size("CLAIM", 65) , Color("8fe39a"), 4, HORIZONTAL_ALIGNMENT_CENTER)
		right.add_child(done)
		done.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return
	if data.is_complete():
		_claim = TextureButton.new()
		_claim.texture_normal = PTheme.tex("buttons/claim")
		_claim.focus_mode = Control.FOCUS_NONE
		_claim.ignore_texture_size = true
		_claim.stretch_mode = TextureButton.STRETCH_SCALE
		_claim.size = _claim.texture_normal.get_size()
		_claim.position = (right.custom_minimum_size - _claim.size) / 2
		_claim.pivot_offset = _claim.size / 2
		_claim.button_down.connect(func(): _claim.scale = Vector2(0.94, 0.94))
		_claim.button_up.connect(func(): _claim.scale = Vector2.ONE)
		_claim.pressed.connect(_on_claim)
		right.add_child(_claim)
		_claim_label = PTheme.label("CLAIM", PTheme.fit_size("CLAIM", 65), PTheme.WHITE, 6, HORIZONTAL_ALIGNMENT_CENTER)
		_claim.add_child(_claim_label)
		_claim_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return
	var box := GPanel.new()
	box.radius = PTheme.d(12)
	box.top_color = Color("2f284d"); box.bottom_color = Color("2d274b")
	right.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_top = PTheme.d(11); box.offset_bottom = -PTheme.d(10)
	if data.reward_type == "coins":
		var coin := PTheme.image("icons/coin_reward")
		right.add_child(coin)
		coin.position = (right.custom_minimum_size - coin.custom_minimum_size) / 2
	else:
		var lk := PTheme.image("icons/lock_small")
		var pl := PTheme.label("+", PTheme.fit_size("+", 14), Color("a9a6c3"), 0, HORIZONTAL_ALIGNMENT_CENTER)
		var gf := PTheme.image("icons/gift")
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", int(PTheme.d(4)))
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for im in [lk, gf]:
			im.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(lk); h.add_child(pl); h.add_child(gf)
		right.add_child(h)
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _on_claim() -> void:
	if _claim.disabled: # a second tap during the animation must not claim again
		return
	_claim.disabled = true
	claim_requested.emit(data.id)
