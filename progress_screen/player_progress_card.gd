class_name PlayerProgressCard
extends Control
## Profile card: avatar, name/rank, XP bar and three statistic tiles. Native sizes: 534 x 217.

const W := 534.0
const H := 217.0

func _ready() -> void:
	custom_minimum_size = PTheme.dv(W, H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func bind(p: ProgressData.Player) -> void:
	for c in get_children():
		c.queue_free()
	var bg := GPanel.new()
	bg.radius = PTheme.d(16); bg.border = PTheme.d(3)
	bg.top_color = Color("523f74"); bg.bottom_color = Color("322b4d")
	bg.border_top = Color("dcae62"); bg.border_bottom = Color("a77a45")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var av := PTheme.image("icons/avatar")
	av.position = PTheme.dv(20, 18) - PTheme.dv(0, 0)  # asset starts at native (131,392); card at (111,374)
	add_child(av)

	var name_l := PTheme.label("", PTheme.fit_size("PLAYER · RANK 3", 242), PTheme.WHITE, 0)
	name_l.text = p.name.to_upper()
	name_l.position = PTheme.dv(146, 34)
	name_l.size = PTheme.dv(300, 36)
	add_child(name_l)
	var rank_l := PTheme.label("RANK %d" % p.rank, name_l.get_theme_font_size("font_size"), PTheme.GOLD)
	add_child(rank_l)
	var dot := ColorRect.new() # small gold square between name and rank
	dot.color = Color("e9b866")
	dot.size = PTheme.dv(6, 6)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dot)
	var fsz := name_l.get_theme_font_size("font_size")
	var lead: float = name_l.get_theme_font("font").get_string_size(name_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
	rank_l.position = Vector2(name_l.position.x + lead + PTheme.d(29), name_l.position.y)
	dot.position = Vector2(name_l.position.x + lead + PTheme.d(13), name_l.position.y + PTheme.d(15))
	rank_l.size = Vector2(PTheme.d(160), name_l.size.y)
	PTheme.gold_gradient(rank_l, Color("f3c680"), Color("dca15a"))

	var xp := GPanel.new()
	xp.radius = PTheme.d(17); xp.border = PTheme.d(2.5)
	xp.top_color = Color("2c264a"); xp.bottom_color = Color("2c264a")
	xp.border_top = Color("c99a58"); xp.border_bottom = Color("b88a4e")
	xp.fill = float(p.xp) / maxf(p.xp_needed, 1)
	xp.set_fill_colors(Color("56b8c4"), Color("2a93ad"), Color("1a6684"))
	xp.position = PTheme.dv(146, 76)
	xp.size = PTheme.dv(363, 34)
	add_child(xp)
	var xp_l := PTheme.label("%d / %d XP" % [p.xp, p.xp_needed], PTheme.fit_size("750 / 1000 XP", 120), PTheme.WHITE, 5, HORIZONTAL_ALIGNMENT_CENTER)
	xp_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	xp.add_child(xp_l)

	var row := HBoxContainer.new()
	row.position = PTheme.dv(24, 138)
	row.size = PTheme.dv(W - 49, 56)
	row.add_theme_constant_override("separation", int(PTheme.d(14)))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_tile(row, "levels", "Levels:", "%d/%d" % [p.levels_done, p.levels_total], 144, 66)
	_tile(row, "streak", "Streak:", "%d Days" % p.streak_days, 143, 49)
	_tile(row, "perfect_clears", "Perfect Clears:", "%d" % p.perfect_clears, 170, 102)

func _tile(row: HBoxContainer, icon: String, label: String, value: String, w: float, label_w: float) -> void:
	var t := Control.new()
	t.custom_minimum_size = PTheme.dv(w, 56)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_stretch_ratio = w
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(t)
	var bg := GPanel.new()
	bg.radius = PTheme.d(12); bg.border = PTheme.d(1.5)
	bg.top_color = Color("271f42"); bg.bottom_color = Color("221b3b")
	bg.border_top = Color("3b3262"); bg.border_bottom = Color("2f2753")
	t.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ic := PTheme.image("icons/" + icon)
	var r: Rect2 = AssetLayout.NATIVE["icons/" + icon]
	ic.position = PTheme.dv(r.position.x - 135 if icon == "levels" else (r.position.x - 293 if icon == "streak" else r.position.x - 450), r.position.y - 514)
	t.add_child(ic)
	var small := PTheme.fit_size("Perfect Clears:", 102.5)
	var l1 := PTheme.label(label, small, PTheme.GOLD_LABEL, 0)
	l1.position = PTheme.dv(56, 5)
	l1.size = PTheme.dv(w - 56, 22)
	t.add_child(l1)
	var l2 := PTheme.label(value, PTheme.fit_size("28/100", 67.5), PTheme.WHITE, 0)
	l2.position = PTheme.dv(56, 25)
	l2.size = PTheme.dv(w - 56, 26)
	t.add_child(l2)
