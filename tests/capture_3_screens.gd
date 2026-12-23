extends SceneTree
## Renders all 3 overhauled GLYDO screens (REF_LEVEL, REF_GAME, REF_COMPLETE)
## into res://previews/ at 1080x2400 and 1080x1920 using preview-only data
## (never overwrites actual player save data).

const OUT_DIR := "res://previews/"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var save_mgr := root.get_node("SaveManager")
	var orig_save: Dictionary = save_mgr.data.duplicate(true)

	# Showcase Level 28 layout (matches REF_GAME geometry for visual comparison only)
	var showcase_lvl := {
		"id": 28,
		"width": 6,
		"height": 6,
		"time_limit": 85,
		"par_moves": 12,
		"show_tutorial": false,
		"pillars": [[2, 2], [4, 3]],
		"gates": [
			{"side": "top", "start": 1, "length": 3, "color": "coral"},
			{"side": "left", "start": 2, "length": 2, "color": "amber"},
			{"side": "right", "start": 2, "length": 2, "color": "teal"},
			{"side": "bottom", "start": 1, "length": 3, "color": "indigo"},
		],
		"blocks": [
			{"id": "b_red", "color": "coral", "origin": [1, 0], "cells": [[0, 0], [1, 0], [2, 0]]},
			{"id": "b_teal", "color": "teal", "origin": [4, 0], "cells": [[0, 0], [0, 1], [0, 2]]},
			{"id": "b_amber", "color": "amber", "origin": [0, 2], "cells": [[0, 0], [1, 0], [0, 1], [1, 1]]},
			{"id": "b_plum", "color": "plum", "origin": [3, 4], "cells": [[0, 0], [1, 0], [2, 0], [1, 1]]},
			{"id": "b_indigo", "color": "indigo", "origin": [1, 5], "cells": [[0, 0], [1, 0], [2, 0]]},
		],
	}

	var sizes := [
		["1080x2400", Vector2i(1080, 2400)],
		["1080x1920", Vector2i(1080, 1920)],
	]

	for entry in sizes:
		var tag: String = entry[0]
		var sz: Vector2i = entry[1]

		# 1) REF_LEVEL
		var sv1 := _make_vp(sz)
		var ls := (load("res://scenes/level_select.tscn") as PackedScene).instantiate()
		sv1.add_child(ls)
		await process_frame
		ls.set_progress(9, {1: 3, 2: 3, 3: 3, 4: 3, 5: 3, 6: 3, 7: 3, 8: 3}, 12, 9)
		await process_frame
		await process_frame
		sv1.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "level_select_%s.png" % tag))
		print("Saved previews/level_select_%s.png" % tag)
		sv1.queue_free()
		await process_frame

		# 2) REF_GAME (uses real Main -> _game_container -> _board + _hud)
		var sv2 := _make_vp(sz)
		var main_node := (load("res://scenes/main.tscn") as PackedScene).instantiate()
		sv2.add_child(main_node)
		await process_frame
		var gm := root.get_node("GameManager")
		save_mgr.data["completed_levels"]["28"] = {"stars": 3, "best_moves": 10, "best_time": 12}
		save_mgr.data["coins"] = 3450
		gm.current_mode = "campaign"
		gm.active_level_id = 28
		gm.active_level_data = showcase_lvl
		main_node._on_screen_changed("game")
		await process_frame
		await process_frame
		main_node._board.cleared_color_counts = {}
		main_node._hud._refresh_goal_panel()
		await process_frame
		await process_frame
		sv2.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "game_board_%s.png" % tag))
		print("Saved previews/game_board_%s.png" % tag)
		sv2.queue_free()
		await process_frame

		# 3) REF_COMPLETE
		var sv3 := _make_vp(sz)
		var wp := (load("res://scenes/win_popup.tscn") as PackedScene).instantiate()
		sv3.add_child(wp)
		await process_frame
		wp.setup({
			"title_text": "Level 28",
			"stars": 3,
			"coins_earned": 20,
			"coins_total": 3450,
			"gems_total": 120,
			"can_double": true,
			"can_next": true,
			"instant": true,
		})
		await process_frame
		await process_frame
		sv3.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "level_complete_%s.png" % tag))
		print("Saved previews/level_complete_%s.png" % tag)
		sv3.queue_free()
		await process_frame

	# Restore original player save untouched
	save_mgr.data = orig_save
	print("=== CAPTURE 3 SCREENS COMPLETE ===")
	quit(0)


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
