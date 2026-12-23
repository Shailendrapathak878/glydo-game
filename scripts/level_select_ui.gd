extends Control
## GLYDO Level Select (night-garden serpentine map, 1..1000 chunked/virtualized).
## Layers:
##   1-4 (Scrolling): Edge-to-edge tiled grass, serpentine cobblestone path + tufts,
##       seeded chunk decor (flower clusters, bushes, cracked rocks), virtualized
##       3D stone level discs, and top glowing arch gate (only above Level 1000).
##   5 (Fixed Frame): Stone header reaching y=0, left stone pillar + flickering
##       lantern, corner vines, bottom stone wall, night vignette, and gold scrollbar.

const UI := "res://assets/ui/level_select/"
const HOME_UI := "res://assets/ui/home/"
const FONT_PATH := "res://assets/fonts/Poppins-ExtraBold.ttf"
const MAX_LEVELS := 1000
const CHUNK_SIZE := 12
const DRAG_DEADZONE := 14.0

signal level_selected(level: int)
signal back_pressed

var total_levels := MAX_LEVELS
var playable_count := 12
var unlocked_level := 1
var current_level_id := 1
var level_stars: Dictionary = {}

var _font: Font
var _tex_cache: Dictionary = {}

# Named fixed nodes (kept for layout + automated scroll stability assertions)
var _fixed_header: Control
var _fixed_pillar: Control
var _fixed_lantern: TextureRect
var _fixed_bottom_wall: TextureRect
var _fixed_scrollbar_track: Panel
var _thumb: Panel
var _back_btn: TextureButton
var _toast: Label

# Scrolling hierarchy
var _scroll_window: Control
var _scroll_world: Control
var _grass_layer: TextureRect
var _path_shadow: Line2D
var _path_line: Line2D
var _gate_top_node: TextureRect
var _active_chunks: Dictionary = {}  # chunk_idx -> Control
var _node_controls: Dictionary = {}  # level_id -> Control

# Precomputed serpentine path & equal-arc-length node centers (world-local y from top)
var _node_centers: PackedVector2Array = PackedVector2Array()
var _path_pts: PackedVector2Array = PackedVector2Array()
var _path_y_min: PackedFloat32Array = PackedFloat32Array()
var _path_y_max: PackedFloat32Array = PackedFloat32Array()

# Layout & scroll state
var _vp := Vector2(1080.0, 2400.0)
var _u := 1.0  # W / 900.0
var _win_top := 0.0
var _win_h := 1600.0
var _world_h := 20000.0
var _pad_bottom := 190.0
var _pad_top := 360.0
var _scroll := 0.0
var _max_scroll := 0.0
var _vel := 0.0
var _dragging := false
var _moved := 0.0
var _last_pos := Vector2.ZERO
var _press_level := -1
var _trk_top := 0.0
var _trk_bot := 0.0
var _built_vp := Vector2.ZERO
var _flicker_timer := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = _make_font()
	_sync_from_managers()
	get_viewport().size_changed.connect(_on_resized)
	_rebuild_layout()
	scroll_to_level(current_level_id, false)


func _on_resized() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport_rect().size
	if vp.distance_to(_built_vp) > 1.0:
		_rebuild_layout()
		scroll_to_level(current_level_id, false)


func _input(e: InputEvent) -> void:
	if not visible or not _dragging:
		return
	var mb := e as InputEventMouseButton
	if mb != null and not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = false
		if _moved < DRAG_DEADZONE and _press_level > 0:
			_handle_level_tap(_press_level)
		_press_level = -1


func _process(delta: float) -> void:
	if not visible:
		_dragging = false
		_vel = 0.0
		return

	# Subtle lantern flicker (0.85..1.0 every ~0.15s)
	if _fixed_lantern != null:
		_flicker_timer += delta
		if _flicker_timer >= 0.15:
			_flicker_timer = 0.0
			_fixed_lantern.modulate.a = randf_range(0.85, 1.0)

	if _dragging or absf(_vel) < 4.0:
		return
	_set_scroll(_scroll + _vel * delta)
	_vel *= pow(0.05, delta)


# ------------------------------------------------------------------ public API
func refresh() -> void:
	_sync_from_managers()
	_rebuild_layout()
	scroll_to_level(current_level_id, false)


func set_progress(p_unlocked: int, p_stars: Dictionary, p_playable: int = -1, p_current: int = -1) -> void:
	if p_playable >= 0:
		playable_count = p_playable
	elif is_instance_valid(LevelManager):
		playable_count = LevelManager.get_level_count()
	total_levels = MAX_LEVELS
	unlocked_level = clampi(p_unlocked, 1, maxi(1, playable_count))
	level_stars = p_stars.duplicate()
	if p_current > 0:
		current_level_id = clampi(p_current, 1, total_levels)
	else:
		current_level_id = _find_current_level()
	_rebuild_layout()
	scroll_to_level(current_level_id, false)


func scroll_to_level(level_id: int, animate := true) -> void:
	if _scroll_world == null or _node_centers.is_empty():
		return
	var idx := clampi(level_id - 1, 0, _node_centers.size() - 1)
	var ny := _node_centers[idx].y
	# World position.y = _win_h - _world_h + _scroll -> node screen y = (_world_h - _scroll) -> wait:
	# screen_y = ny + (_win_h - _world_h + _scroll) => want screen_y ~= _win_h * 0.50
	var target := _win_h * 0.50 - ny - (_win_h - _world_h)
	target = clampf(target, 0.0, _max_scroll)
	if not animate:
		_set_scroll(target)
		return
	var tw := create_tween()
	tw.tween_method(_set_scroll, _scroll, target, 0.50).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func set_scroll_fraction(frac: float) -> void:
	_set_scroll(clampf(frac, 0.0, 1.0) * _max_scroll)


func get_scroll_fraction() -> float:
	if _max_scroll <= 0.001:
		return 0.0
	return clampf(_scroll / _max_scroll, 0.0, 1.0)


func get_node_control(level_id: int) -> Control:
	if _node_controls.has(level_id):
		return _node_controls[level_id] as Control
	var chunk_idx := int((level_id - 1) / CHUNK_SIZE)
	_ensure_chunk(chunk_idx)
	return _node_controls.get(level_id, null) as Control


func get_fixed_positions() -> Dictionary:
	var d := {}
	if _fixed_header != null:
		d["header"] = _fixed_header.global_position
	if _fixed_pillar != null:
		d["pillar"] = _fixed_pillar.global_position
	if _fixed_lantern != null:
		d["lantern"] = _fixed_lantern.global_position
	if _fixed_bottom_wall != null:
		d["bottom_wall"] = _fixed_bottom_wall.global_position
	if _fixed_scrollbar_track != null:
		d["scrollbar_track"] = _fixed_scrollbar_track.global_position
	return d


# ------------------------------------------------------------------ internals
func _sync_from_managers() -> void:
	if not is_instance_valid(SaveManager) or not is_instance_valid(LevelManager):
		return
	playable_count = LevelManager.get_level_count()
	total_levels = MAX_LEVELS
	unlocked_level = clampi(int(SaveManager.data.get("current_level", 1)), 1, maxi(1, playable_count))
	level_stars.clear()
	var comp: Dictionary = SaveManager.data.get("completed_levels", {})
	for k in comp.keys():
		level_stars[int(k)] = int((comp[k] as Dictionary).get("stars", 0))
	current_level_id = _find_current_level()


func _find_current_level() -> int:
	for i in range(1, unlocked_level + 1):
		if int(level_stars.get(i, 0)) <= 0:
			return i
	return unlocked_level


func _make_font() -> Font:
	if ResourceLoader.exists(FONT_PATH):
		var f := load(FONT_PATH) as Font
		if f != null:
			return f
	return ThemeDB.fallback_font


func _tex(fname: String) -> Texture2D:
	var path := fname if fname.begins_with("res://") else UI + fname
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[path] = t
	return t


func _top_inset() -> float:
	var win := Vector2(DisplayServer.window_get_size())
	if win.y <= 0.0:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	return clampf(float(safe.position.y) * get_viewport_rect().size.y / win.y, 0.0, 110.0)


# ------------------------------------------------------------------ serpentine math (rows + U-turns + equal arc length)
func _build_serpentine_geometry() -> void:
	var W := _vp.x
	var u := _u
	var row_pitch := 230.0 * u
	var arc_step := 215.0 * u
	var xL := 0.27 * W
	var xR := 0.80 * W

	# Estimate needed rows (~2.5..3 nodes per row)
	var est_rows := int(ceilf(float(total_levels) / 2.4)) + 4
	var ctrl := PackedVector2Array()
	# Lead-in from below bottom wall (y=0 will be world_top, so build upward in bottom-relative coords first)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711

	for r in range(est_rows):
		var y_base := float(r) * row_pitch + rng.randf_range(-10.0, 10.0) * u
		var lx := clampf(xL + rng.randf_range(-16.0, 16.0) * u, 0.22 * W, 0.34 * W)
		var rx := clampf(xR + rng.randf_range(-16.0, 16.0) * u, 0.74 * W, 0.85 * W)
		var mid_x := (lx + rx) * 0.5
		if r % 2 == 0:
			# Left -> Right sweep, then rounded semicircle U-turn on right
			ctrl.append(Vector2(lx, y_base))
			ctrl.append(Vector2(mid_x, y_base + rng.randf_range(-8.0, 8.0) * u))
			ctrl.append(Vector2(rx, y_base))
			var turn_cx := rx + 18.0 * u
			var turn_cy := y_base + row_pitch * 0.5
			ctrl.append(Vector2(minf(0.86 * W, turn_cx + row_pitch * 0.24), turn_cy))
		else:
			# Right -> Left sweep, then rounded semicircle U-turn on left
			ctrl.append(Vector2(rx, y_base))
			ctrl.append(Vector2(mid_x, y_base + rng.randf_range(-8.0, 8.0) * u))
			ctrl.append(Vector2(lx, y_base))
			var turn_cx_l := lx - 18.0 * u
			var turn_cy_l := y_base + row_pitch * 0.5
			ctrl.append(Vector2(maxf(0.20 * W, turn_cx_l - row_pitch * 0.24), turn_cy_l))

	# Smooth Catmull-Rom centerline
	var smooth := PackedVector2Array()
	var segs := 12
	for i in range(1, ctrl.size() - 2):
		var p0 := ctrl[i - 1]
		var p1 := ctrl[i]
		var p2 := ctrl[i + 1]
		var p3 := ctrl[i + 2]
		for s in range(segs):
			var t := float(s) / float(segs)
			var t2 := t * t
			var t3 := t2 * t
			smooth.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	smooth.append(ctrl[ctrl.size() - 2])

	# Equal arc-length sampling for levels 1..total_levels
	var centers_up := PackedVector2Array()
	centers_up.append(smooth[0])
	var accum := 0.0
	var prev := smooth[0]
	for i in range(1, smooth.size()):
		var cur := smooth[i]
		var d := prev.distance_to(cur)
		while accum + d >= arc_step and centers_up.size() < total_levels:
			var remain := arc_step - accum
			var pt := prev.lerp(cur, remain / maxf(d, 0.001))
			pt.x = clampf(pt.x, 0.21 * W, 0.87 * W)
			centers_up.append(pt)
			prev = pt
			d = prev.distance_to(cur)
			accum = 0.0
		accum += d
		prev = cur
		if centers_up.size() >= total_levels:
			break

	# Trim path shortly after final node + lead-in below Level 1
	var max_y_up := centers_up[centers_up.size() - 1].y
	_pad_bottom = 175.0 * u
	_pad_top = 420.0 * u
	_world_h = _pad_bottom + max_y_up + _pad_top

	# Convert bottom-relative y_up -> Godot world y (0 at top of world, _world_h at bottom)
	_node_centers.resize(centers_up.size())
	for i in range(centers_up.size()):
		var c := centers_up[i]
		_node_centers[i] = Vector2(c.x, _world_h - (_pad_bottom + c.y))

	_path_pts.clear()
	_path_pts.append(Vector2(smooth[0].x, _world_h + 140.0 * u))
	for p in smooth:
		if p.y > max_y_up + 30.0 * u:
			break
		_path_pts.append(Vector2(clampf(p.x, 0.19 * W, 0.88 * W), _world_h - (_pad_bottom + p.y)))
	var last_node := _node_centers[_node_centers.size() - 1]
	_path_pts.append(Vector2(lerpf(last_node.x, 0.68 * W, 0.55), last_node.y - 75.0 * u))


# ------------------------------------------------------------------ layout build
func _rebuild_layout() -> void:
	for ch in get_children():
		ch.queue_free()
	_active_chunks.clear()
	_node_controls.clear()

	_vp = get_viewport_rect().size
	if _vp.x <= 1.0 or _vp.y <= 1.0:
		_vp = Vector2(1080.0, 2400.0)
	_built_vp = _vp
	_u = _vp.x / 900.0

	var top_inset := _top_inset()
	var hdr_h := _vp.x * (206.0 / 941.0)
	var hdr_bottom := top_inset + hdr_h
	var bot_h := _vp.x * (110.0 / 941.0)
	var bot_top := _vp.y - bot_h
	_win_top = hdr_bottom - 26.0 * _u
	var win_bot := bot_top + 44.0 * _u
	_win_h = maxf(240.0, win_bot - _win_top)

	_build_serpentine_geometry()
	_max_scroll = maxf(0.0, _world_h - _win_h)

	# 1) SCROLL WINDOW + SCROLLING WORLD (Layers 1..4)
	_scroll_window = Control.new()
	_scroll_window.name = "ScrollWindow"
	_scroll_window.position = Vector2(0.0, _win_top)
	_scroll_window.size = Vector2(_vp.x, _win_h)
	_scroll_window.clip_contents = true
	_scroll_window.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll_window.gui_input.connect(_on_window_input)
	add_child(_scroll_window)

	_scroll_world = Control.new()
	_scroll_world.name = "ScrollWorld"
	_scroll_world.size = Vector2(_vp.x, _world_h)
	_scroll_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll_window.add_child(_scroll_world)

	# Layer 1: Seamless tiled grass across full edge-to-edge width
	_grass_layer = TextureRect.new()
	_grass_layer.name = "GrassTileBg"
	_grass_layer.texture = _tex("grass_tile.png")
	_grass_layer.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_grass_layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_grass_layer.stretch_mode = TextureRect.STRETCH_TILE
	_grass_layer.position = Vector2.ZERO
	_grass_layer.size = Vector2(_vp.x, _world_h)
	_grass_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll_world.add_child(_grass_layer)

	# Layer 2: Continuous serpentine cobblestone path (visible slice updated on scroll)
	var pw := 105.0 * _u
	_path_shadow = Line2D.new()
	_path_shadow.width = pw + 14.0 * _u
	_path_shadow.default_color = Color(0.06, 0.14, 0.04, 0.34)
	_path_shadow.joint_mode = Line2D.LINE_JOINT_ROUND
	_path_shadow.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_path_shadow.end_cap_mode = Line2D.LINE_CAP_ROUND
	_path_shadow.antialiased = true
	_scroll_world.add_child(_path_shadow)

	_path_line = Line2D.new()
	_path_line.width = pw
	_path_line.default_color = Color(1.0, 0.96, 0.86, 0.98)
	_path_line.texture = _tex("path_strip_soft.png")
	_path_line.texture_mode = Line2D.LINE_TEXTURE_TILE
	_path_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_path_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_path_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_path_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_path_line.antialiased = true
	_scroll_world.add_child(_path_line)

	# Top Gate ONLY above Level 1000 (end of world)
	_gate_top_node = TextureRect.new()
	_gate_top_node.texture = _tex("gate_top.png")
	_gate_top_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_gate_top_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var gate_h := _vp.x * 0.44
	_gate_top_node.position = Vector2(0.0, 0.0)
	_gate_top_node.size = Vector2(_vp.x, gate_h)
	_gate_top_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll_world.add_child(_gate_top_node)

	# Soft 60u top & bottom edge fades inside scroll window
	_build_edge_fades()

	# 2) LAYER 5: FIXED OVERLAY FRAME (never scrolls)
	# Moody center brightness + side night vignette (#0B1B2B alpha 0.55)
	_build_garden_lighting_overlay()

	# Left fixed stone pillar + hanging glowing lantern
	_fixed_pillar = Control.new()
	_fixed_pillar.name = "FixedLeftPillar"
	_fixed_pillar.position = Vector2(0.0, hdr_bottom - 14.0 * _u)
	_fixed_pillar.size = Vector2(_vp.x * 0.235, bot_top - hdr_bottom + 24.0 * _u)
	_fixed_pillar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fixed_pillar)

	var pil_img := TextureRect.new()
	pil_img.texture = _tex("pillar_left.png")
	pil_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pil_img.stretch_mode = TextureRect.STRETCH_SCALE
	pil_img.set_anchors_preset(Control.PRESET_FULL_RECT)
	pil_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fixed_pillar.add_child(pil_img)

	_fixed_lantern = _make_glow(Color(1.0, 0.78, 0.24, 0.45), Color(1.0, 0.50, 0.08, 0.14), true)
	_fixed_lantern.name = "FixedLantern"
	var lsz := 260.0 * _u
	_fixed_lantern.size = Vector2(lsz, lsz)
	_fixed_lantern.position = Vector2(_vp.x * 0.12 - lsz * 0.5, _fixed_pillar.position.y + _fixed_pillar.size.y * 0.16 - lsz * 0.5)
	add_child(_fixed_lantern)

	# Corner fixed vines overlapping top corners
	_build_corner_vines(hdr_bottom)

	# Fixed stone header reaching y=0 (status bar zone filled with same dark stone color)
	_build_header(top_inset, hdr_h)

	# Fixed bottom curved stone wall
	_fixed_bottom_wall = TextureRect.new()
	_fixed_bottom_wall.name = "FixedBottomWall"
	_fixed_bottom_wall.texture = _tex("bottom_wall.png")
	_fixed_bottom_wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fixed_bottom_wall.stretch_mode = TextureRect.STRETCH_SCALE
	_fixed_bottom_wall.size = Vector2(_vp.x, bot_h)
	_fixed_bottom_wall.position = Vector2(0.0, bot_top)
	_fixed_bottom_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fixed_bottom_wall)

	# Fixed right scrollbar rail & glowing gold thumb
	_build_scrollbar(hdr_bottom, bot_top)

	# Toast label
	_toast = Label.new()
	_toast.name = "ToastLabel"
	_toast.add_theme_font_override("font", _font)
	_toast.add_theme_font_size_override("font_size", int(26.0 * _u))
	_toast.add_theme_color_override("font_color", Color.WHITE)
	_toast.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.14, 0.94))
	_toast.add_theme_constant_override("outline_size", maxi(4, int(6.0 * _u)))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.size = Vector2(_vp.x * 0.80, 60.0 * _u)
	_toast.position = Vector2(_vp.x * 0.10, bot_top - 90.0 * _u)
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)

	_scroll = clampf(_scroll, 0.0, _max_scroll)
	_apply_scroll()


func _build_garden_lighting_overlay() -> void:
	# Center sunlit-meadow glow + dark blue-green edge vignette (#0B1B2B alpha 0.55)
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	gr.colors = PackedColorArray([Color(0.85, 1.0, 0.45, 0.14), Color(0.04, 0.10, 0.18, 0.08), Color(0.043, 0.106, 0.169, 0.58)])
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.52, 0.48)
	gt.fill_to = Vector2(1.0, 0.95)
	gt.width = 128
	gt.height = 128
	var v := TextureRect.new()
	v.texture = gt
	v.position = Vector2(0.0, _win_top)
	v.size = Vector2(_vp.x, _win_h)
	v.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	v.stretch_mode = TextureRect.STRETCH_SCALE
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)


func _build_corner_vines(hdr_bottom: float) -> void:
	var vtl := _tex(HOME_UI + "home_vines_tl.png")
	if vtl != null:
		var t1 := TextureRect.new()
		t1.texture = vtl
		t1.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t1.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t1.position = Vector2(-10.0 * _u, hdr_bottom - 36.0 * _u)
		t1.size = Vector2(190.0 * _u, 220.0 * _u)
		t1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t1)
	var vtr := _tex(HOME_UI + "home_vines_tr.png")
	if vtr != null:
		var t2 := TextureRect.new()
		t2.texture = vtr
		t2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t2.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t2.position = Vector2(_vp.x - 180.0 * _u, hdr_bottom - 36.0 * _u)
		t2.size = Vector2(190.0 * _u, 220.0 * _u)
		t2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t2)


func _build_header(top_inset: float, hdr_h: float) -> void:
	_fixed_header = Control.new()
	_fixed_header.name = "FixedHeader"
	_fixed_header.position = Vector2.ZERO
	_fixed_header.size = Vector2(_vp.x, top_inset + hdr_h)
	_fixed_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fixed_header)

	if top_inset > 0.5:
		# Fill status-bar strip using stretched top stone edge of header_bar (no flat navy band)
		var st_strip := TextureRect.new()
		st_strip.texture = _tex("header_bar.png")
		st_strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		st_strip.stretch_mode = TextureRect.STRETCH_SCALE
		st_strip.position = Vector2.ZERO
		st_strip.size = Vector2(_vp.x, top_inset + 20.0)
		st_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fixed_header.add_child(st_strip)

	var bar := TextureRect.new()
	bar.texture = _tex("header_bar.png")
	bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bar.stretch_mode = TextureRect.STRETCH_SCALE
	bar.position = Vector2(0.0, top_inset)
	bar.size = Vector2(_vp.x, hdr_h)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fixed_header.add_child(bar)

	_back_btn = TextureButton.new()
	_back_btn.name = "BackButton"
	_back_btn.texture_normal = _tex("btn_back.png")
	_back_btn.ignore_texture_size = true
	_back_btn.stretch_mode = TextureButton.STRETCH_SCALE
	var bs := Vector2(132.0 / 941.0 * _vp.x, 128.0 / 206.0 * hdr_h)
	_back_btn.size = bs
	_back_btn.pivot_offset = bs * 0.5
	_back_btn.position = Vector2(26.0 / 941.0 * _vp.x, top_inset + 24.0 / 206.0 * hdr_h)
	_back_btn.button_down.connect(func() -> void: _scale_to(_back_btn, 0.92, 0.06))
	_back_btn.button_up.connect(func() -> void: _scale_to(_back_btn, 1.0, 0.12))
	_back_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		back_pressed.emit()
		GameManager.go_home()
	)
	_fixed_header.add_child(_back_btn)


func _build_edge_fades() -> void:
	var fh := 64.0 * _u
	var top_gr := Gradient.new()
	top_gr.set_color(0, Color(0.04, 0.07, 0.12, 0.72))
	top_gr.set_color(1, Color(0.04, 0.07, 0.12, 0.0))
	var top_gt := GradientTexture2D.new()
	top_gt.gradient = top_gr
	top_gt.fill_from = Vector2(0.5, 0.0)
	top_gt.fill_to = Vector2(0.5, 1.0)
	var ft := TextureRect.new()
	ft.texture = top_gt
	ft.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ft.stretch_mode = TextureRect.STRETCH_SCALE
	ft.position = Vector2.ZERO
	ft.size = Vector2(_vp.x, fh)
	ft.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll_window.add_child(ft)

	var bot_gr := Gradient.new()
	bot_gr.set_color(0, Color(0.04, 0.07, 0.12, 0.74))
	bot_gr.set_color(1, Color(0.04, 0.07, 0.12, 0.0))
	var bot_gt := GradientTexture2D.new()
	bot_gt.gradient = bot_gr
	bot_gt.fill_from = Vector2(0.5, 1.0)
	bot_gt.fill_to = Vector2(0.5, 0.0)
	var fb := TextureRect.new()
	fb.texture = bot_gt
	fb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fb.stretch_mode = TextureRect.STRETCH_SCALE
	fb.position = Vector2(0.0, _win_h - fh)
	fb.size = Vector2(_vp.x, fh)
	fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll_window.add_child(fb)


func _build_scrollbar(hdr_bottom: float, bot_top: float) -> void:
	_trk_top = hdr_bottom + 28.0 * _u
	_trk_bot = bot_top - 28.0 * _u
	var trk_h := maxf(100.0, _trk_bot - _trk_top)
	var trk_w := 0.028 * _vp.x
	var trk_x := _vp.x - 0.045 * _vp.x

	_fixed_scrollbar_track = Panel.new()
	_fixed_scrollbar_track.name = "FixedScrollbarTrack"
	_fixed_scrollbar_track.position = Vector2(trk_x, _trk_top)
	_fixed_scrollbar_track.size = Vector2(trk_w, trk_h)
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color("#1E1B26")
	tsb.border_color = Color(0.36, 0.36, 0.44, 0.90)
	tsb.set_border_width_all(2)
	tsb.set_corner_radius_all(int(trk_w * 0.5))
	_fixed_scrollbar_track.add_theme_stylebox_override("panel", tsb)
	_fixed_scrollbar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fixed_scrollbar_track)

	var hit_area := Control.new()
	hit_area.position = Vector2(trk_x - 24.0 * _u, _trk_top - 12.0 * _u)
	hit_area.size = Vector2(trk_w + 48.0 * _u, trk_h + 24.0 * _u)
	hit_area.mouse_filter = Control.MOUSE_FILTER_STOP
	hit_area.gui_input.connect(_on_track_input)
	add_child(hit_area)

	_thumb = Panel.new()
	_thumb.name = "ScrollbarThumb"
	var thumb_w := trk_w * 0.68
	var vis_ratio := clampf(_win_h / maxf(_world_h, _win_h), 0.04, 0.80)
	var thumb_h := clampf(trk_h * vis_ratio * 2.2, 70.0 * _u, trk_h * 0.38)
	_thumb.size = Vector2(thumb_w, thumb_h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#FFD24A")
	sb.border_color = Color("#FFF2B8")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(thumb_w * 0.5))
	sb.shadow_color = Color(1.0, 0.72, 0.12, 0.48)
	sb.shadow_size = 6
	_thumb.add_theme_stylebox_override("panel", sb)
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_thumb)


func _make_glow(inner: Color, mid: Color, additive: bool) -> TextureRect:
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	gr.colors = PackedColorArray([inner, mid, Color(inner.r, inner.g, inner.b, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if additive:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		r.material = mat
	return r


# ------------------------------------------------------------------ chunk virtualization (only visible +/- 1 buffer!)
func _update_visible_chunks() -> void:
	if _scroll_world == null or _node_centers.is_empty():
		return
	var vis_top := -_scroll_world.position.y - 320.0 * _u
	var vis_bot := vis_top + _win_h + 640.0 * _u

	# Update Line2D points to cover only visible y-band (+ generous margin) so 1000-level Line2D stays super light
	var sub_pts := PackedVector2Array()
	for p in _path_pts:
		if p.y >= vis_top - 450.0 * _u and p.y <= vis_bot + 450.0 * _u:
			sub_pts.append(p)
	_path_shadow.points = sub_pts
	_path_line.points = sub_pts

	# Determine which chunks overlap [vis_top, vis_bot]
	var total_chunks := int(ceilf(float(total_levels) / float(CHUNK_SIZE)))
	var wanted := {}
	for c_idx in range(total_chunks):
		var first_id := c_idx * CHUNK_SIZE + 1
		var last_id := mini(total_levels, first_id + CHUNK_SIZE - 1)
		var cy_bot := _node_centers[first_id - 1].y
		var cy_top := _node_centers[last_id - 1].y
		if cy_bot >= vis_top and cy_top <= vis_bot:
			wanted[c_idx] = true
			if c_idx > 0:
				wanted[c_idx - 1] = true
			if c_idx + 1 < total_chunks:
				wanted[c_idx + 1] = true

	# Free chunks outside window
	for existing_k in _active_chunks.keys():
		if not wanted.has(existing_k):
			var first_id := int(existing_k) * CHUNK_SIZE + 1
			var last_id := mini(total_levels, first_id + CHUNK_SIZE - 1)
			for lid in range(first_id, last_id + 1):
				_node_controls.erase(lid)
			var ch_node: Control = _active_chunks[existing_k]
			ch_node.queue_free()
			_active_chunks.erase(existing_k)

	# Instantiate newly visible chunks
	for c_idx in wanted.keys():
		if not _active_chunks.has(c_idx):
			_ensure_chunk(int(c_idx))


func _ensure_chunk(c_idx: int) -> void:
	if _active_chunks.has(c_idx) or _scroll_world == null:
		return
	var first_id := c_idx * CHUNK_SIZE + 1
	var last_id := mini(total_levels, first_id + CHUNK_SIZE - 1)
	if first_id > total_levels:
		return

	var holder := Control.new()
	holder.name = "Chunk_%d" % c_idx
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll_world.add_child(holder)
	_active_chunks[c_idx] = holder

	var cy_bot := _node_centers[first_id - 1].y
	var cy_top := _node_centers[last_id - 1].y
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001 + c_idx * 131

	# 1) Seeded grass tufts along path edges in this chunk (never overlapping any node!)
	var tuft_tex := _tex("grass_tuft.png")
	if tuft_tex != null:
		for p in _path_pts:
			if p.y >= cy_top - 80.0 * _u and p.y <= cy_bot + 80.0 * _u:
				if rng.randf() < 0.22:
					var side := -1.0 if rng.randf() < 0.5 else 1.0
					var t_center := Vector2(p.x + side * (52.0 * _u), p.y)
					if _too_close_to_nodes(t_center, first_id, last_id, 92.0 * _u):
						continue
					var tf := TextureRect.new()
					tf.texture = tuft_tex
					tf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					tf.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					var tw := 46.0 * _u
					tf.size = Vector2(tw, tw * 0.5)
					tf.position = Vector2(t_center.x - tw * 0.5, t_center.y - tw * 0.35)
					tf.mouse_filter = Control.MOUSE_FILTER_IGNORE
					holder.add_child(tf)

	# 2) Seeded garden decor (70u+ from path, 95u+ from nodes): flower clusters, bushes, cracked rocks
	var dec_count := 7
	for _d in range(dec_count):
		var dx := rng.randf_range(0.14 * _vp.x, 0.90 * _vp.x)
		var dy := rng.randf_range(cy_top - 60.0 * _u, cy_bot + 60.0 * _u)
		var roll := rng.randf()
		if roll >= 0.72 and dx >= 0.30 * _vp.x and dx <= 0.74 * _vp.x:
			dx = 0.16 * _vp.x if rng.randf() < 0.5 else 0.86 * _vp.x
		var candidate := Vector2(dx, dy)
		if _too_close_to_path_or_nodes(candidate, first_id, last_id):
			continue
		if roll < 0.40:
			_spawn_flower_cluster(holder, candidate, rng)
		elif roll < 0.72:
			_spawn_sprite(holder, "deco_bush.png", candidate, Vector2(96.0 * _u, 70.0 * _u))
		else:
			_spawn_sprite(holder, "deco_rock.png", candidate, Vector2(82.0 * _u, 76.0 * _u))

	# 3) Level discs in this chunk (always drawn AFTER tufts & decor so numbers stay 100% clear)
	for level_id in range(first_id, last_id + 1):
		var node := _create_level_node(level_id)
		_node_controls[level_id] = node
		holder.add_child(node)


func _too_close_to_nodes(pt: Vector2, first_id: int, last_id: int, min_d: float) -> bool:
	var min_d2 := min_d * min_d
	var lo := maxi(1, first_id - 3)
	var hi := mini(total_levels, last_id + 3)
	for lid in range(lo, hi + 1):
		if pt.distance_squared_to(_node_centers[lid - 1]) < min_d2:
			return true
	return false


func _too_close_to_path_or_nodes(pt: Vector2, first_id: int, last_id: int) -> bool:
	if _too_close_to_nodes(pt, first_id, last_id, 95.0 * _u):
		return true
	var min_path_d2 := (72.0 * _u) * (72.0 * _u)
	for p in _path_pts:
		if absf(p.y - pt.y) < 120.0 * _u and pt.distance_squared_to(p) < min_path_d2:
			return true
	return false


func _spawn_flower_cluster(parent: Control, pos: Vector2, rng: RandomNumberGenerator) -> void:
	_spawn_sprite(parent, "deco_bush.png", pos + Vector2(0, 6.0 * _u), Vector2(74.0 * _u, 52.0 * _u))
	var f_names: Array[String] = ["deco_flower_pink.png", "deco_flower_white.png"]
	for _i in range(3):
		var off := Vector2(rng.randf_range(-24.0, 24.0) * _u, rng.randf_range(-16.0, 14.0) * _u)
		var fn: String = f_names[rng.randi_range(0, 1)]
		var sz := rng.randf_range(28.0, 38.0) * _u
		_spawn_sprite(parent, fn, pos + off, Vector2(sz, sz))


func _spawn_sprite(parent: Control, fname: String, center: Vector2, sz: Vector2) -> void:
	var tx := _tex(fname)
	if tx == null:
		return
	var r := TextureRect.new()
	r.texture = tx
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size = sz
	r.position = center - sz * 0.5
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


# ------------------------------------------------------------------ thick 3D stone disc nodes (ratios in u = W / 900)
func _create_level_node(level_id: int) -> Control:
	var is_coming_soon := level_id > playable_count
	var is_locked := is_coming_soon or level_id > unlocked_level
	var is_current := (not is_locked) and (level_id == current_level_id)
	var earned_stars := int(level_stars.get(level_id, 0))

	var base_scale := 1.08 if is_current else 1.0
	var node_w := 150.0 * _u * base_scale  # ~16.7% W
	var node_h := 118.0 * _u * base_scale
	var face := Vector2(node_w * 0.5, node_h * 0.42)
	var center := _node_centers[level_id - 1]

	var holder := Control.new()
	holder.name = "LevelNode_%d" % level_id
	holder.size = Vector2(node_w, node_h)
	holder.pivot_offset = face
	holder.position = center - face
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Soft elliptical drop shadow under every disc
	var sh := _make_glow(Color(0.02, 0.04, 0.02, 0.42), Color(0.02, 0.04, 0.02, 0.16), false)
	sh.size = Vector2(node_w * 1.08, node_h * 0.52)
	sh.position = Vector2(-node_w * 0.04, node_h * 0.56)
	holder.add_child(sh)

	if is_current:
		var glow := TextureRect.new()
		glow.texture = _tex("node_glow.png")
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.stretch_mode = TextureRect.STRETCH_SCALE
		var gw := 200.0 * _u * 1.15
		var gh := 180.0 * _u * 1.15
		glow.size = Vector2(gw, gh)
		glow.position = face - Vector2(gw * 0.5, gh * 0.48)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(glow)
		var gtw := glow.create_tween().set_loops()
		gtw.tween_property(glow, "scale", Vector2(1.15, 1.15), 0.7).set_trans(Tween.TRANS_SINE)
		gtw.tween_property(glow, "scale", Vector2(1.0, 1.0), 0.7).set_trans(Tween.TRANS_SINE)

	var disc := TextureRect.new()
	var tex_name := "disc_locked.png" if is_locked else ("disc_current.png" if is_current else "disc_done.png")
	disc.texture = _tex(tex_name)
	disc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	disc.stretch_mode = TextureRect.STRETCH_SCALE
	disc.size = Vector2(node_w, node_h)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(disc)

	var lbl := Label.new()
	lbl.text = str(level_id)
	lbl.add_theme_font_override("font", _font)
	var fsz := (48 if level_id < 100 else (38 if level_id < 1000 else 32)) if is_locked else (54 if level_id < 100 else (42 if level_id < 1000 else 34))
	lbl.add_theme_font_size_override("font_size", int(float(fsz) * _u * base_scale))
	if is_locked:
		lbl.add_theme_color_override("font_color", Color("#EDEDF0"))
		lbl.add_theme_color_override("font_shadow_color", Color(0.08, 0.08, 0.12, 0.85))
		lbl.add_theme_constant_override("shadow_offset_y", 3)
	elif is_current:
		lbl.add_theme_color_override("font_color", Color("#FFF8E0"))
		lbl.add_theme_color_override("font_outline_color", Color("#5C2D08"))
		lbl.add_theme_constant_override("outline_size", maxi(4, int(6.0 * _u)))
	else:
		lbl.add_theme_color_override("font_color", Color("#3A230F"))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size = Vector2(node_w * 0.92, node_h * 0.56)
	lbl.position = Vector2(node_w * 0.04, node_h * (0.04 if is_locked else 0.08))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(lbl)

	if is_locked:
		# Silver-white padlock with dark outline (REF match)
		var lk := TextureRect.new()
		lk.texture = _tex("silver_lock.png")
		lk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var lsz := 46.0 * _u
		lk.size = Vector2(lsz, lsz * 1.12)
		lk.position = Vector2(face.x - lsz * 0.5, node_h * 0.56)
		lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(lk)
	else:
		var shown_stars := 0 if is_current else earned_stars
		for s in range(3):
			var st := TextureRect.new()
			st.texture = _tex("star_on.png" if s < shown_stars else "star_off.png")
			st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var ss := 38.0 * _u * base_scale
			st.size = Vector2(ss, ss)
			st.pivot_offset = st.size * 0.5
			var sx := face.x - ss * 0.5 + float(s - 1) * (34.0 * _u * base_scale)
			var sy := node_h * 0.64 + ((4.0 if s == 1 else 0.0) * _u)
			st.position = Vector2(sx, sy)
			st.rotation = float(s - 1) * 0.14
			st.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(st)

	return holder


# ------------------------------------------------------------------ scrolling & input
func _set_scroll(val: float) -> void:
	_scroll = clampf(val, 0.0, _max_scroll)
	_apply_scroll()


func _apply_scroll() -> void:
	if _scroll_world == null:
		return
	_scroll_world.position.y = _win_h - _world_h + _scroll
	_update_thumb()
	_update_visible_chunks()


func _update_thumb() -> void:
	if _thumb == null or _fixed_scrollbar_track == null:
		return
	var trk_h := _fixed_scrollbar_track.size.y
	var th := _thumb.size.y
	var frac := get_scroll_fraction()
	var x := _fixed_scrollbar_track.position.x + (_fixed_scrollbar_track.size.x - _thumb.size.x) * 0.5
	var y := _trk_bot - th - frac * maxf(0.0, trk_h - th)
	_thumb.position = Vector2(x, y)


func _on_track_input(e: InputEvent) -> void:
	if not visible:
		return
	var local_y := -1.0
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (e as InputEventMouseButton).pressed:
		local_y = (e as InputEventMouseButton).position.y
	elif e is InputEventMouseMotion and ((e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		local_y = (e as InputEventMouseMotion).position.y
	if local_y < 0.0:
		return
	var trk_h := maxf(1.0, _trk_bot - _trk_top)
	var th := _thumb.size.y
	var frac := 1.0 - clampf((local_y - 12.0 * _u - th * 0.5) / maxf(1.0, trk_h - th), 0.0, 1.0)
	_vel = 0.0
	set_scroll_fraction(frac)


func _on_window_input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_moved = 0.0
				_vel = 0.0
				_last_pos = mb.position
				_press_level = _hit_test_level(mb.position)
			else:
				_dragging = false
				if _moved < DRAG_DEADZONE and _press_level > 0:
					_vel = 0.0
					_handle_level_tap(_press_level)
				_press_level = -1
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_vel = 0.0
			_set_scroll(_scroll + 210.0 * _u)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_vel = 0.0
			_set_scroll(_scroll - 210.0 * _u)
	elif e is InputEventMouseMotion and _dragging:
		var mm := e as InputEventMouseMotion
		var dy := mm.position.y - _last_pos.y
		_last_pos = mm.position
		_moved += absf(dy)
		if _moved >= DRAG_DEADZONE:
			_set_scroll(_scroll + dy)
			_vel = lerpf(_vel, dy / maxf(get_process_delta_time(), 0.001), 0.35)


func _hit_test_level(local_pos: Vector2) -> int:
	for level_id in _node_controls.keys():
		var ctrl := _node_controls[level_id] as Control
		var r := Rect2(ctrl.position + _scroll_world.position, ctrl.size)
		if r.grow(10.0 * _u).has_point(local_pos):
			return int(level_id)
	return -1


func _handle_level_tap(level_id: int) -> void:
	var ctrl := get_node_control(level_id)
	if level_id > playable_count:
		if ctrl != null:
			_shake_node(ctrl)
		AudioManager.play_collide()
		_show_toast("Level %d — Coming Soon!" % level_id)
		return
	if level_id > unlocked_level:
		if ctrl != null:
			_shake_node(ctrl)
		AudioManager.play_collide()
		_show_toast("Complete Level %d first" % unlocked_level)
		return
	AudioManager.play_click()
	if ctrl != null:
		var tw := ctrl.create_tween()
		tw.tween_property(ctrl, "scale", Vector2(0.90, 0.90), 0.07)
		tw.tween_property(ctrl, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func() -> void:
			level_selected.emit(level_id)
			GameManager.start_campaign_level(level_id)
		)
	else:
		level_selected.emit(level_id)
		GameManager.start_campaign_level(level_id)


func _shake_node(ctrl: Control) -> void:
	var x0 := ctrl.position.x
	var tw := ctrl.create_tween()
	for off in [-9.0, 9.0, -5.0, 5.0, 0.0]:
		tw.tween_property(ctrl, "position:x", x0 + off * _u, 0.045)


func _show_toast(msg: String) -> void:
	if _toast == null:
		return
	_toast.text = msg
	_toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.1)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.35)


func _scale_to(target: Control, v: float, d: float) -> void:
	var tw := target.create_tween()
	tw.tween_property(target, "scale", Vector2(v, v), d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
