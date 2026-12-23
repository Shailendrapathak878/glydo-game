class_name GameplayScreen
extends Control
## Redesigned GLYDO gameplay screen visual layer connected to real GLYDO systems:
## LevelManager (levels & star rule), SaveManager (best moves, boosters, no_ads),
## AdService (rewarded ads in mock/production mode), and AudioManager (SFX).
## Keeps BoardController / HudUI untouched while providing the full dynamic-board UI.

signal level_completed(stars: int, moves: int, seconds: int)
signal level_failed(reason: String)
signal pause_requested
signal info_requested
signal next_level_requested
signal replay_requested

const FREEZE_SECONDS := 15.0

var level: LevelData
var board: DynamicBoard
var hud: GameplayHud
var controls: GameplayControls
var ad: AdBannerPlaceholder
var ad_visible := true
var elapsed := 0.0
var time_remaining := 0.0
var frozen_left := 0.0
var won := false
var lost := false
var is_paused := false
var uses := {"undo": 3, "hint": 3, "freeze": 0, "hammer": 0, "swap": 0}
var _bg: TextureRect
var _decor: Array = []          # [TextureRect, anchor, native_x, native_y]
var _glows: Array[TextureRect] = []
var _toast: Label
var _toast_tw: Tween
var _last_sec := -1
var _board_region := Rect2()
var _banner_height_override := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	resized.connect(_layout)
	var sm := _get_autoload("SaveManager")
	if sm != null:
		ad_visible = not bool(sm.data.get("no_ads", false))
	load_level(1)


func _get_autoload(autoload_name: String) -> Node:
	var ml := Engine.get_main_loop() as SceneTree
	return ml.root.get_node_or_null(autoload_name) if ml != null else null


func _build() -> void:
	_bg = TextureRect.new()
	_bg.texture = GpTheme.tex("backgrounds/temple_wall")
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	for i in 2:
		var g := TextureRect.new()
		g.texture = GpTheme.tex("effects/warm_glow")
		g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		g.material = m
		g.modulate.a = 0.55
		add_child(g)
		_glows.append(g)
	# leaf / foliage layers: [file, anchor, native x, native y]
	for d in [
		["leaves_top_left", "tl", 0, 20],
		["leaves_top_right", "tr", 700, 20],
		["leaves_mid_left", "bl", 0, 1060],
		["leaves_mid_right", "br", 815, 1060],
		["foliage_bottom_left", "bl", 0, 1405],
		["foliage_bottom_right", "br", 690, 1405],
	]:
		var t := GpTheme.image("backgrounds/" + d[0])
		add_child(t)
		_decor.append([t, d[1], d[2], d[3]])
	var rocks := GpTheme.image("backgrounds/bottom_rocks")
	rocks.name = "Rocks"
	rocks.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(rocks)

	board = DynamicBoard.new()
	add_child(board)
	board.moved.connect(_on_moved)
	board.block_exited.connect(_on_block_exited)
	board.solved.connect(_on_solved)
	board.tool_used.connect(_on_tool_used)

	hud = GameplayHud.new()
	add_child(hud)
	hud.pause_pressed.connect(func() -> void: pause_requested.emit())
	hud.info_pressed.connect(func() -> void: info_requested.emit())

	controls = GameplayControls.new()
	add_child(controls)
	controls.booster_pressed.connect(_on_booster)

	ad = AdBannerPlaceholder.new()
	add_child(ad)
	ad.banner_clicked.connect(func() -> void: toast("Ad banner slot (AdMob not integrated yet)"))
	ad.banner_closed.connect(func() -> void: set_ad_visible(false))

	_toast = GpTheme.label("", GpTheme.fit_size("Use boosters to solve", 300), GpTheme.CREAM, 8, HORIZONTAL_ALIGNMENT_CENTER, 900)
	_toast.modulate.a = 0.0
	add_child(_toast)


func set_ad_visible(v: bool) -> void:
	ad_visible = v
	if ad != null:
		ad.visible = v
	_layout()


func set_adaptive_banner_height(px: float) -> void:
	_banner_height_override = maxf(0.0, px)
	_layout()


func set_paused(p: bool) -> void:
	is_paused = p
	if board != null:
		board.input_enabled = (not is_paused and not won and not lost)


func load_level(n: int) -> void:
	var lm := _get_autoload("LevelManager")
	var sm := _get_autoload("SaveManager")
	var d: Dictionary = {}
	if lm != null and lm.has_method("get_level"):
		d = lm.get_level(n)
	if d.is_empty():
		# Minimal safe fallback if LevelManager isn't present in a standalone check
		d = {
			"id": n,
			"width": 4,
			"height": 4,
			"par_moves": 4,
			"time_limit": 0,
			"pillars": [],
			"gates": [{"side": "right", "start": 1, "length": 1, "color": "coral"}],
			"blocks": [{"id": "b1", "color": "coral", "origin": [0, 1], "cells": [[0, 0]]}],
		}
	var best_moves := 0
	if sm != null:
		var best_map: Dictionary = sm.data.get("best_moves", {})
		best_moves = int(best_map.get(str(n), 0))
	load_level_dict(d, best_moves)


func load_level_dict(level_dict: Dictionary, best_moves: int = 0) -> void:
	load_level_data(GlydoLevelAdapter.from_dict(level_dict, best_moves))


func load_level_data(lv: LevelData) -> void:
	won = false
	lost = false
	is_paused = false
	elapsed = 0.0
	frozen_left = 0.0
	_last_sec = -1
	level = lv
	time_remaining = float(lv.time_limit)

	var sm := _get_autoload("SaveManager")
	var inv: Dictionary = sm.data.get("boosters", {}) if sm != null else {}
	uses = {
		"undo": 3,
		"hint": 3,
		"freeze": int(inv.get("freeze", 0)),
		"hammer": int(inv.get("hammer", 0)),
		"swap": int(inv.get("swap", 0)),
	}
	board.input_enabled = true
	board.load_level(level, Vector2(900, 900))
	hud.set_level(level.number)
	hud.set_best(level.best_moves)
	_sync_booster_badges()
	_refresh_hud()
	_layout()
	board.play_intro()


func _sync_booster_badges() -> void:
	for id in GameplayControls.IDS:
		var cnt: int = int(uses.get(id, -1))
		var ad_gated: bool = (id == "hammer" or id == "freeze" or id == "swap") and cnt <= 0
		controls.set_booster(id, cnt, ad_gated)


func _refresh_hud() -> void:
	hud.set_moves(board.model.moves, level.par_moves)
	hud.set_stars(stars_now())
	var goal := []
	var left := 0
	for c in board.model.goal_need:
		goal.append({"color": c, "done": board.model.goal_done.get(c, 0), "need": board.model.goal_need[c]})
	for id in board.model.blocks:
		if not board.model.exited.has(id):
			left += 1
	hud.set_goal(goal, left)
	var shown_sec: int = int(ceilf(time_remaining)) if level.time_limit > 0 else int(elapsed)
	hud.set_time(shown_sec)
	hud.set_frozen(frozen_left > 0.0)


func stars_now() -> int:
	var lm := _get_autoload("LevelManager")
	if lm != null and lm.has_method("calculate_stars"):
		return int(lm.calculate_stars(board.model.moves, level.par_moves))
	var m := board.model.moves
	var par := level.par_moves
	if m <= par:
		return 3
	if m <= par + 3:
		return 2
	return 1


# ------------------------------------------------------------------ layout
func safe_insets() -> Vector2:
	if not OS.has_feature("mobile"):
		return Vector2.ZERO
	var sa := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.screen_get_size())
	if win.x <= 0 or win.y <= 0:
		return Vector2.ZERO
	return Vector2(sa.position.y / win.y * size.y, (win.y - sa.end.y) / win.y * size.y)


func _layout() -> void:
	if board == null:
		return
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	var inset := safe_insets()
	_bg.position = Vector2.ZERO
	_bg.size = size
	var ad_h := 0.0
	ad.layout(w, inset.x)
	ad.visible = ad_visible
	if ad_visible:
		ad_h = (_banner_height_override if _banner_height_override > 0.0 else ad.height) + 4.0
	var hud_top := inset.x + ad_h + (GpTheme.d(28) if ad_visible else GpTheme.d(14))
	hud.layout(w)
	hud.position = Vector2(0, hud_top)
	var ctl_h := GameplayControls.BTN_H + GameplayControls.GAP_BANNER + GameplayControls.BANNER_H
	controls.layout(w)
	controls.position = Vector2(0, h - inset.y - GpTheme.d(70) - ctl_h)
	var top := hud.bottom() + GpTheme.d(46)
	var bottom := controls.position.y - GpTheme.d(22)
	_board_region = Rect2(Vector2(0, top), Vector2(w, maxf(bottom - top, 200.0)))
	var avail := Vector2(w - 2.0 * GpTheme.d(48), _board_region.size.y - 24.0)
	var shift := 0.0
	for _pass_i in 3:
		board.relayout(Vector2(avail.x, avail.y - shift))
		board.position = Vector2((w - board.size.x) / 2.0, top + 12.0 + shift + maxf(0.0, avail.y - shift - board.size.y) * 0.3)
		var need := 0.0
		var gr := grid_rect_global()
		for r in hud.panel_rects():
			if r.intersects(gr):
				need = maxf(need, r.end.y + GpTheme.d(8) - gr.position.y)
		if need <= 0.5:
			break
		shift += need
	for d in _decor:
		var t: TextureRect = d[0]
		var nx: float = d[2]
		var ny: float = d[3]
		var x := GpTheme.d(nx)
		var y := GpTheme.d(ny)
		if d[1] == "tr" or d[1] == "br":
			x = w - (GpTheme.d(899) - x)
		if d[1] == "bl" or d[1] == "br":
			y = h - (GpTheme.d(1599) - y)
		t.position = Vector2(x, y)
	var rocks: TextureRect = get_node("Rocks")
	rocks.size = Vector2(maxf(w, GpTheme.d(899)), rocks.texture.get_size().y)
	rocks.position = Vector2((w - rocks.size.x) / 2.0, h - rocks.size.y)
	for i in 2:
		_glows[i].size = Vector2(520, 520)
		_glows[i].position = Vector2(-300 if i == 0 else w - 220, h * (0.40 if i == 0 else 0.34))
	_toast.size = Vector2(w, GpTheme.d(60))
	_toast.position = Vector2(0, controls.position.y - GpTheme.d(70))


func board_region() -> Rect2:
	return _board_region


func grid_rect_global() -> Rect2:
	var r := board.grid_rect()
	return Rect2(board.position + r.position, r.size)


# ------------------------------------------------------------------ game flow
func _process(delta: float) -> void:
	if level == null or won or lost or is_paused:
		return
	if frozen_left > 0.0:
		frozen_left = maxf(0.0, frozen_left - delta)
		if frozen_left <= 0.0:
			hud.set_frozen(false)
		return
	if level.time_limit > 0:
		time_remaining = maxf(0.0, time_remaining - delta)
		var sec := int(ceilf(time_remaining))
		if sec != _last_sec:
			_last_sec = sec
			hud.set_time(sec)
		if time_remaining <= 0.0:
			lost = true
			board.input_enabled = false
			level_failed.emit("TIME_UP")
	else:
		elapsed += delta
		var sec := int(elapsed)
		if sec != _last_sec:
			_last_sec = sec
			hud.set_time(sec)


func _on_moved(_m: int) -> void:
	_play_sfx("play_slide")
	_refresh_hud()


func _on_block_exited(_color: String) -> void:
	_play_sfx("play_gate_exit")
	toast("Block escaped!")
	_refresh_hud()


func _on_tool_used(tool_name: String) -> void:
	uses[tool_name] = maxi(int(uses.get(tool_name, 0)) - 1, 0)
	_persist_booster(tool_name, uses[tool_name])
	_sync_booster_badges()
	_refresh_hud()


func _on_solved() -> void:
	won = true
	board.input_enabled = false
	_play_sfx("play_win")
	var st := stars_now()
	for i in st:
		hud.pop_star(i)
	var secs: int = int(level.time_limit - ceilf(time_remaining)) if level.time_limit > 0 else int(elapsed)
	level_completed.emit(st, board.model.moves, maxi(0, secs))


func _persist_booster(id: String, count: int) -> void:
	if id == "undo" or id == "hint":
		return
	var sm := _get_autoload("SaveManager")
	if sm == null:
		return
	if not sm.data.has("boosters"):
		sm.data["boosters"] = {}
	sm.data["boosters"][id] = count
	if sm.has_method("save_game"):
		sm.save_game()


func _play_sfx(method_name: String) -> void:
	var am := _get_autoload("AudioManager")
	if am != null and am.has_method(method_name):
		am.call(method_name)


# ------------------------------------------------------------------ boosters (real GLYDO hooks)
func _on_booster(id: String) -> void:
	if won or lost or is_paused:
		return
	_play_sfx("play_click")
	var m := board.model
	match id:
		"undo":
			if int(uses.undo) <= 0:
				toast("No undos left")
				return
			if m.undo():
				uses.undo = int(uses.undo) - 1
				board.sync_from_model()
				_sync_booster_badges()
				_refresh_hud()
			else:
				toast("Nothing to undo")
		"restart":
			replay_requested.emit()
		"hint":
			if int(uses.hint) <= 0:
				toast("No hints left")
				return
			var h := m.hint()
			if h.is_empty():
				toast("No move available")
				return
			uses.hint = int(uses.hint) - 1
			_sync_booster_badges()
			board.hint_flash(h.id)
			toast("Try sliding the glowing block")
		"freeze":
			if int(uses.freeze) <= 0:
				_request_rewarded_booster("freeze")
				return
			uses.freeze = int(uses.freeze) - 1
			_persist_booster("freeze", uses.freeze)
			_sync_booster_badges()
			frozen_left = FREEZE_SECONDS
			hud.set_frozen(true)
			toast("Timer frozen for %d s" % int(FREEZE_SECONDS))
		"hammer", "swap":
			if int(uses[id]) <= 0:
				_request_rewarded_booster(id)
				return
			board.tool_mode = id
			toast("Tap a stone to smash it" if id == "hammer" else "Tap two blocks of the same shape")


func _request_rewarded_booster(id: String) -> void:
	var ad_svc := _get_autoload("AdService")
	if ad_svc == null or not ad_svc.has_method("show_rewarded_ad"):
		toast("Rewarded ad unavailable")
		return
	toast("Loading rewarded ad...")
	ad_svc.show_rewarded_ad(id, func(success: bool) -> void:
		if not success:
			toast("Ad cancelled")
			return
		uses[id] = int(uses.get(id, 0)) + 1
		_persist_booster(id, uses[id])
		_sync_booster_badges()
		if id == "freeze":
			frozen_left = FREEZE_SECONDS
			hud.set_frozen(true)
			toast("Timer frozen for %d s" % int(FREEZE_SECONDS))
		else:
			board.tool_mode = id
			toast("Tap a stone to smash it" if id == "hammer" else "Tap two blocks of the same shape")
	)


func toast(msg: String) -> void:
	_toast.text = msg
	_toast.modulate.a = 1.0
	if _toast_tw:
		_toast_tw.kill()
	_toast_tw = create_tween()
	_toast_tw.tween_interval(1.4)
	_toast_tw.tween_property(_toast, "modulate:a", 0.0, 0.3)
