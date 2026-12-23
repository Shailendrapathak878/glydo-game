extends SceneTree

const OUT_DIR := "D:/GLYDO/tests/settings_screenshots"
var _failures := 0

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("FAIL: " + msg)
	else:
		print("PASS: " + msg)

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	call_deferred("_run")

func _run() -> void:
	var save_mgr := root.get_node_or_null("SaveManager")
	var orig_save: Dictionary = save_mgr.data.duplicate(true) if save_mgr != null else {}

	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	# Open settings via main's modal router (same path as gear button)
	main._open_modal("settings")
	await process_frame
	var sp: SettingsScreen = main._settings_popup
	_check(sp != null, "SettingsScreen instantiated")
	if sp == null:
		quit(1)
		return
	sp.instant = true
	sp.close()
	sp.open()
	await process_frame
	await process_frame

	_check(sp.is_open(), "SettingsScreen is open")
	_check(sp.visible, "SettingsScreen is visible")
	_check(sp.support_email == "glydogame.support@gmail.com", "support_email matches configured contact email")
	_check(sp.privacy_url == "", "privacy_url left empty (no invented url)")

	# Capture screenshots at 4 target resolutions
	var viewports := [
		["settings_1080x2400.png", Vector2i(1080, 2400)],
		["settings_1080x1920.png", Vector2i(1080, 1920)],
		["settings_720x1280.png", Vector2i(720, 1280)],
		["settings_1440x1920.png", Vector2i(1440, 1920)],
	]
	for entry in viewports:
		var fname: String = entry[0]
		var sz: Vector2i = entry[1]
		root.size = sz
		await process_frame
		await process_frame
		await process_frame
		var img := root.get_texture().get_image()
		if img != null:
			var out_path := OUT_DIR + "/" + fname
			var err := img.save_png(out_path)
			_check(err == OK, "Saved screenshot " + fname + " (" + str(img.get_size()) + ")")
		else:
			_check(false, "Viewport image null for " + fname)

	# Restore comfortable window size for functional checks
	root.size = Vector2i(720, 1280)
	await process_frame

	# Test toggle persistence -> SaveManager
	var key_map := {
		"sfx": "sound_enabled",
		"music": "music_enabled",
		"haptic": "haptics_enabled",
		"colorblind": "colorblind_symbols",
	}
	for k in key_map.keys():
		var mk: String = key_map[k]
		sp._on_toggled(k, false)
		_check(save_mgr.data.get(mk, true) == false, "Toggle " + k + "=false -> SaveManager." + mk)
		sp._on_toggled(k, true)
		_check(save_mgr.data.get(mk, false) == true, "Toggle " + k + "=true -> SaveManager." + mk)

	# Test language persistence -> SaveManager
	sp.select_language("Español")
	_check(str(save_mgr.data.get("language", "")) == "Español", "Language persisted to SaveManager")
	_check(sp._lang_label.text == "Español", "Language label updated")
	sp.select_language("English")
	_check(str(save_mgr.data.get("language", "")) == "English", "Language restored to English")

	# Test Privacy Policy opens real in-app dialog (never a dead button!)
	sp._on_privacy()
	await process_frame
	await process_frame
	var pp_dlg := main.get_node_or_null("PrivacyPolicyDialog")
	_check(pp_dlg != null and pp_dlg.visible, "Privacy Policy button opens in-app PrivacyPolicyDialog")
	if pp_dlg != null:
		var pp_img := root.get_texture().get_image()
		if pp_img != null:
			pp_img.save_png(OUT_DIR + "/privacy_dialog_720x1280.png")
		pp_dlg.queue_free()
		await process_frame
	# Test Contact Support email config
	_check(sp.support_email == "glydogame.support@gmail.com", "Contact support configured with real email")

	# Test close_settings_if_open() (Android back path)
	var closed_ok: bool = main.close_settings_if_open()
	_check(closed_ok, "close_settings_if_open() returned true")
	_check(not sp.is_open(), "SettingsScreen closed after close_settings_if_open()")
	_check(not main.close_settings_if_open(), "close_settings_if_open() returns false when already closed")

	# Test outside tap closes popup
	sp.open()
	await process_frame
	_check(sp.is_open(), "SettingsScreen reopened")
	var dim_ev := InputEventMouseButton.new()
	dim_ev.button_index = MOUSE_BUTTON_LEFT
	dim_ev.pressed = true
	dim_ev.position = Vector2(10, 10)
	sp._dim.gui_input.emit(dim_ev)
	await process_frame
	_check(not sp.is_open(), "Outside tap on dim overlay closes SettingsScreen")

	# Restore original SaveManager state
	if save_mgr != null and not orig_save.is_empty():
		save_mgr.data = orig_save
		save_mgr.save_game()

	print("VERIFY_SETTINGS_DONE failures=%d" % _failures)
	quit(0 if _failures == 0 else 1)
