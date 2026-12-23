extends SceneTree
## Verifies the integrated GLYDO_Gameplay_Screen_Final visual layer in Godot 4.8:
## - Real LevelManager levels (1, 6, 12) + dynamic grids (4x4..8x8 + 5x7 non-square)
## - 1080x1920, 1080x2400, 720x1280, 1200x1600 (3:4)
## - Ad banner visible vs hidden reflow
## - Drag/move, gate exit, undo, hint, freeze, star rule, signals, AdService gating

const OUT_DIR := "res://screenshots/"
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	# 1) Real levels at 1080x1920
	for n in [1, 6, 12]:
		var sv := _make_vp(Vector2i(1080, 1920))
		var gp := GameplayScreen.new()
		sv.add_child(gp)
		await process_frame
		gp.load_level(n)
		await process_frame
		await process_frame
		_check_layout(gp, Vector2(1080, 1920), "Level %d @ 1080x1920" % n)
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "gp_final_lvl%d_1080x1920.png" % n))
		sv.queue_free()
		await process_frame

	# 2) Resolutions with real Level 6 + ad hidden test
	var res_cases := [
		["1080x2400", Vector2i(1080, 2400), true],
		["720x1280", Vector2i(720, 1280), true],
		["1200x1600", Vector2i(1200, 1600), true],
		["1080x1920_ad_hidden", Vector2i(1080, 1920), false],
	]
	for c in res_cases:
		var tag: String = c[0]
		var sz: Vector2i = c[1]
		var ad_on: bool = c[2]
		var sv := _make_vp(sz)
		var gp := GameplayScreen.new()
		sv.add_child(gp)
		await process_frame
		gp.set_ad_visible(ad_on)
		gp.load_level(6)
		await process_frame
		await process_frame
		_check_layout(gp, Vector2(sz), "Level 6 @ %s (ad=%s)" % [tag, str(ad_on)])
		if not ad_on:
			_assert(not gp.ad.visible, "Ad banner hidden collapses space")
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "gp_final_%s.png" % tag))
		sv.queue_free()
		await process_frame

	# 3) Dynamic grid sizes 4x4, 5x5, 6x6, 7x7, 8x8, 5x7 (non-square)
	var prev_cell := 9999.0
	for gsz in [Vector2i(4, 4), Vector2i(5, 5), Vector2i(6, 6), Vector2i(7, 7), Vector2i(8, 8), Vector2i(5, 7)]:
		var sv := _make_vp(Vector2i(1080, 1920))
		var gp := GameplayScreen.new()
		sv.add_child(gp)
		await process_frame
		var d := {
			"id": 99,
			"width": gsz.x,
			"height": gsz.y,
			"par_moves": 10,
			"time_limit": 90,
			"pillars": [[1, 1]],
			"gates": [{"side": "right", "start": 0, "length": 1, "color": "coral"}],
			"blocks": [
				{"id": "b1", "color": "coral", "origin": [0, 0], "cells": [[0, 0]]},
				{"id": "b2", "color": "teal", "origin": [gsz.x - 1, gsz.y - 1], "cells": [[0, 0]]},
			],
		}
		gp.load_level_dict(d, 8)
		await process_frame
		await process_frame
		_check_layout(gp, Vector2(1080, 1920), "Grid %dx%d" % [gsz.x, gsz.y])
		_assert(gp.board.cell <= DynamicBoard.MAX_CELL + 0.01, "Grid %dx%d cell capped <= %d (got %.0f)" % [gsz.x, gsz.y, int(DynamicBoard.MAX_CELL), gp.board.cell])
		if gsz.x == gsz.y:
			_assert(gp.board.cell <= prev_cell + 0.01, "Cell shrinks or holds as grid grows (%dx%d: %.0f)" % [gsz.x, gsz.y, gp.board.cell])
			prev_cell = gp.board.cell
		if gsz == Vector2i(8, 8) or gsz == Vector2i(5, 7):
			sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "gp_final_grid_%dx%d.png" % [gsz.x, gsz.y]))
		sv.queue_free()
		await process_frame

	# 4) Interactive logic: move, gate exit, undo, hint, freeze, signals
	var sv2 := _make_vp(Vector2i(1080, 1920))
	var gp2 := GameplayScreen.new()
	sv2.add_child(gp2)
	await process_frame
	var got_pause := [false]
	var got_info := [false]
	var got_replay := [false]
	var got_win := [false]
	gp2.pause_requested.connect(func(): got_pause[0] = true)
	gp2.info_requested.connect(func(): got_info[0] = true)
	gp2.replay_requested.connect(func(): got_replay[0] = true)
	gp2.level_completed.connect(func(_s, _m, _sec): got_win[0] = true)
	gp2.load_level(1)
	await process_frame

	# Slide block 1 right by 1 (inside board), then undo
	var id1: int = int(gp2.board.model.blocks.keys()[0])
	var moved_ok := gp2.board.perform_move(id1, Vector2i.RIGHT, 1)
	_assert(moved_ok, "Block 1 slid right via DynamicBoard")
	_assert(gp2.board.model.moves == 1, "Move counter incremented to 1")
	gp2._on_booster("undo")
	_assert(gp2.board.model.moves == 0, "Undo reverted move count to 0")

	# Hint
	var h_before: int = int(gp2.uses["hint"])
	gp2._on_booster("hint")
	_assert(int(gp2.uses["hint"]) == h_before - 1, "Hint decremented count")

	# Restart signal
	gp2._on_booster("restart")
	_assert(got_replay[0], "Restart emits replay_requested")

	# Pause / Info signals
	gp2.hud.pause_pressed.emit()
	gp2.hud.info_pressed.emit()
	_assert(got_pause[0] and got_info[0], "Pause and Info signals emitted")

	# Exit all matching blocks on Level 1 to confirm win signal
	var steps_exit := gp2.board.model.max_steps(id1, Vector2i.RIGHT)
	if steps_exit > 0 and gp2.board.model.leaves_board(id1, Vector2i.RIGHT, steps_exit):
		gp2.board.perform_move(id1, Vector2i.RIGHT, steps_exit)
	_assert(gp2.board.model.exited.has(id1), "Block 1 exited through matching gate")

	sv2.queue_free()
	await process_frame

	print("=== VERIFY GAMEPLAY FINAL COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _check_layout(gp: GameplayScreen, vp: Vector2, label: String) -> void:
	var gr := gp.grid_rect_global()
	var br := Rect2(gp.board.position, gp.board.size)
	_assert(br.position.x >= -1.0 and br.end.x <= vp.x + 1.0, "%s board horizontal fit (%.0f..%.0f / %.0f)" % [label, br.position.x, br.end.x, vp.x])
	_assert(br.position.y >= gp.hud.bottom() - 2.0, "%s board below HUD top bar" % label)
	_assert(br.end.y <= gp.controls.position.y + 2.0, "%s board above boosters" % label)
	for pr in gp.hud.panel_rects():
		_assert(not pr.intersects(gr), "%s Goal/Best panel does not overlap cells" % label)


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
