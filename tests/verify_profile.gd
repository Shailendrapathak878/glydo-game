extends SceneTree
## Verifies GlydoProfileScreen over the real Home screen across resolutions and edge states.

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

	# 1) Demo profile over Home at 756x1344, 1080x1920, 1080x2400
	for entry in [["756x1344", Vector2i(756, 1344)], ["1080x1920", Vector2i(1080, 1920)], ["1080x2400", Vector2i(1080, 2400)]]:
		var tag: String = entry[0]
		var sz: Vector2i = entry[1]
		var sv := _make_vp(sz)
		var m := main_sc.instantiate()
		sv.add_child(m)
		await process_frame
		m._open_profile(GlydoProfileScreen.demo_profile())
		m._profile_popup.play_open_animation = false
		await process_frame
		await process_frame
		sv.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "profile_demo_%s.png" % tag))
		print("Saved profile_demo_%s.png" % tag)
		if tag == "756x1344":
			_assert(is_instance_valid(m._profile_popup), "Profile popup opened")
			m._open_profile_rename_dialog()
			await process_frame
			_assert(m.close_profile_if_open(), "Back closes rename dialog first")
			_assert(m.close_profile_if_open(), "Second back closes profile popup")
		sv.queue_free()
		await process_frame

	# 2) Edge states: 0 XP + locked theme, 10,000/10,000 XP + long name
	var s1 := GlydoProfileScreen.demo_profile()
	s1["xp"] = 0
	s1["badges"][2]["earned"] = false
	s1["badges"][3]["earned"] = false
	s1["themes"][2]["unlocked"] = false
	var sv1 := _make_vp(Vector2i(756, 1344))
	var m1 := main_sc.instantiate()
	sv1.add_child(m1)
	await process_frame
	m1._open_profile(s1)
	m1._profile_popup.play_open_animation = false
	await process_frame
	await process_frame
	sv1.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "profile_state_0xp_locked.png"))
	sv1.queue_free()
	await process_frame

	var s2 := GlydoProfileScreen.demo_profile()
	s2["name"] = "ShailendraXX"
	s2["xp"] = 10000
	var sv2 := _make_vp(Vector2i(756, 1344))
	var m2 := main_sc.instantiate()
	sv2.add_child(m2)
	await process_frame
	m2._open_profile(s2)
	m2._profile_popup.play_open_animation = false
	await process_frame
	await process_frame
	sv2.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT_DIR + "profile_state_maxxp_longname.png"))
	sv2.queue_free()
	await process_frame

	print("=== VERIFY PROFILE COMPLETE: failures=%d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _make_vp(sz: Vector2i) -> SubViewport:
	var sv := SubViewport.new()
	sv.size = sz
	sv.size_2d_override = sz
	sv.size_2d_override_stretch = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	return sv
