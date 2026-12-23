extends SceneTree
## Renders the styled live gameplay screen (BoardController + BlockView + BoardSkinHud)
## across all 8 required resolutions for Level 1 (4x4) and a 6x6 level, and prints
## element % bounds at 901x1600 vs reference_board_901x1600.jpg.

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
	var main_sc := load("res://scenes/main.tscn") as PackedScene
	var gm := root.get_node("GameManager")

	var level_6x6 := {
		"id": 28,
		"width": 6,
		"height": 6,
		"time_limit": 85,
		"par_moves": 12,
		"pillars": [[2, 2], [4, 3]],
		"gates": [
			{"side": "top", "start": 1, "length": 3, "color": "coral"},
			{"side": "left", "start": 2, "length": 2, "color": "amber"},
			{"side": "right", "start": 2, "length": 2, "color": "teal"},
			{"side": "bottom", "start": 1, "length": 3, "color": "indigo"},
		],
		"blocks": [
			{"id": "b1", "color": "coral", "origin": [1, 0], "cells": [[0, 0], [1, 0], [2, 0]]},
			{"id": "b2", "color": "teal", "origin": [4, 0], "cells": [[0, 0], [0, 1], [0, 2]]},
			{"id": "b3", "color": "amber", "origin": [0, 2], "cells": [[0, 0], [1, 0], [0, 1], [1, 1]]},
			{"id": "b4", "color": "plum", "origin": [3, 4], "cells": [[0, 0], [1, 0], [2, 0], [1, 1]]},
			{"id": "b5", "color": "indigo", "origin": [1, 5], "cells": [[0, 0], [1, 0], [2, 0]]},
		],
	}

	var sizes := [
		["901x1600", Vector2i(901, 1600)],
		["720x1600", Vector2i(720, 1600)],
		["720x1280", Vector2i(720, 1280)],
		["1080x1920", Vector2i(1080, 1920)],
		["1080x2160", Vector2i(1080, 2160)],
		["1080x2340", Vector2i(1080, 2340)],
		["1080x2400", Vector2i(1080, 2400)],
		["1200x1600", Vector2i(1200, 1600)],
	]

	for entry in sizes:
		var tag: String = entry[0]
		var sz: Vector2i = entry[1]

		# Level 1 (4x4)
		var sv1 := _make_vp(sz)
		var m1 := main_sc.instantiate()
		sv1.add_child(m1)
		await process_frame
		gm.start_campaign_level(1)
		await process_frame
		await process_frame
		sv1.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "board_skin_L1_%s.png" % tag))
		sv1.queue_free()
		await process_frame

		# 6x6 Level 28 mockup
		var sv2 := _make_vp(sz)
		var m2 := main_sc.instantiate()
		sv2.add_child(m2)
		await process_frame
		gm.current_mode = "campaign"
		gm.active_level_id = 28
		gm.active_level_data = level_6x6
		m2._on_screen_changed("game")
		await process_frame
		await process_frame
		if tag == "901x1600":
			var bc: BoardController = m2._board
			var skin: BoardSkinHud = m2._hud._skin_hud
			var s := 1.0
			var grid_px := Vector2(bc.grid_width * bc.cell_size, bc.grid_height * bc.cell_size)
			var frame_pad := 46.0 * s
			var frame := Rect2(bc.board_origin_px - Vector2(frame_pad, frame_pad), grid_px + Vector2(frame_pad * 2.0, frame_pad * 2.0))
			print("=== ELEMENT BOUNDS AT 901x1600 (% of screen) ===")
			print("  frame: x=%.2f..%.2f%%  y=%.2f..%.2f%%  (width=%.2f%%)" % [
				frame.position.x / 901.0 * 100.0, frame.end.x / 901.0 * 100.0,
				frame.position.y / 1600.0 * 100.0, frame.end.y / 1600.0 * 100.0,
				frame.size.x / 901.0 * 100.0,
			])
			print("  grid:  x=%.2f..%.2f%%  y=%.2f..%.2f%%  (width=%.2f%%)" % [
				bc.board_origin_px.x / 901.0 * 100.0, (bc.board_origin_px.x + grid_px.x) / 901.0 * 100.0,
				bc.board_origin_px.y / 1600.0 * 100.0, (bc.board_origin_px.y + grid_px.y) / 1600.0 * 100.0,
				grid_px.x / 901.0 * 100.0,
			])
			var rects := skin.get_element_rects_px()
			for k in rects:
				var r: Rect2 = rects[k]
				print("  %s: x=%.2f..%.2f%%  y=%.2f..%.2f%%" % [
					k, r.position.x / 901.0 * 100.0, r.end.x / 901.0 * 100.0,
					r.position.y / 1600.0 * 100.0, r.end.y / 1600.0 * 100.0,
				])
			_assert(absf(frame.size.x / 901.0 * 100.0 - 83.0) <= 1.5, "Frame width matches ~83%")
			_assert(absf(grid_px.x / 901.0 * 100.0 - 73.0) <= 1.5, "Grid width matches ~73%")
			_assert(skin.level_title == "Level 28", "Level plaque is title case 'Level 28'")
		sv2.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "board_skin_L28_%s.png" % tag))
		sv2.queue_free()
		await process_frame

	print("=== VERIFY BOARD SKIN COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
