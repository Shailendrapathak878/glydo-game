extends SceneTree
## PART D self-check script for Level Select (1080x2400):
## Captures mid (level 9), bottom (level 1), far (level 500), and top (level 1000),
## prints exact pixel/ratio measurements, and verifies fixed-layer stability.

const OUT_DIR := "res://previews/"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var ls := (load("res://scenes/level_select.tscn") as PackedScene).instantiate()
	var sv := SubViewport.new()
	sv.size = Vector2i(1080, 2400)
	sv.size_2d_override = Vector2i(1080, 2400)
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	sv.add_child(ls)
	await process_frame

	var mid_stars := {1: 3, 2: 3, 3: 3, 4: 3, 5: 3, 6: 3, 7: 3, 8: 3}
	ls.set_progress(9, mid_stars, 12, 9)
	await process_frame
	await process_frame
	sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "level_mid9.png"))

	# Measure PART D metrics
	var W := 1080.0
	var n8: Control = ls.get_node_control(8)
	var n9: Control = ls.get_node_control(9)
	var node_w_ratio: float = n8.size.x / W
	var path_w_ratio: float = ls._path_line.width / W
	var c2c_ratio: float = ls._node_centers[7].distance_to(ls._node_centers[8]) / W
	var min_x := 9999.0
	var max_x := -1.0
	for i in range(1, 20):
		var cx: float = ls._node_centers[i - 1].x / W
		min_x = minf(min_x, cx)
		max_x = maxf(max_x, cx)

	print("MEASURE node_w/W=%.4f (target 0.155..0.175)" % node_w_ratio)
	print("MEASURE path_w/W=%.4f (target 0.100..0.125)" % path_w_ratio)
	print("MEASURE c2c/W=%.4f (target 0.22..0.27)" % c2c_ratio)
	print("MEASURE node_x/W range=%.4f..%.4f (target 0.20..0.88)" % [min_x, max_x])
	print("MEASURE active_nodes_count=%d / total_levels=%d" % [ls._node_controls.size(), ls.total_levels])
	print("MEASURE header_top_y=%.2f (target 0.00)" % ls._fixed_header.global_position.y)

	var fix0: Dictionary = ls.get_fixed_positions()
	ls.scroll_to_level(1, false)
	await process_frame
	await process_frame
	sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "level_bot1.png"))

	ls.scroll_to_level(500, false)
	await process_frame
	await process_frame
	sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "level_far500.png"))
	var fix1: Dictionary = ls.get_fixed_positions()
	var max_fix_delta := 0.0
	for k in fix0.keys():
		max_fix_delta = maxf(max_fix_delta, (fix0[k] as Vector2).distance_to(fix1[k] as Vector2))
	print("MEASURE fixed_layer_max_delta=%.4f (target 0.0000)" % max_fix_delta)
	print("MEASURE far500 active_nodes_count=%d" % ls._node_controls.size())

	ls.scroll_to_level(1000, false)
	await process_frame
	await process_frame
	sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "level_top1000.png"))

	sv.queue_free()
	print("=== PART D CAPTURE COMPLETE ===")
	quit(0)
