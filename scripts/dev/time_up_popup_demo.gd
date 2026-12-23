extends SceneTree
## Dev helper: shows TimeUpPopup with sample data and saves a PNG, then quits.
## Run (NOT headless, a headless renderer draws nothing):
##   godot --path <project> --resolution 756x1344 --script res://scripts/dev/time_up_popup_demo.gd -- --goals=2
## Options after "--": --goals=N (0-4), --nocontinue. The first run may need the editor to import
## the project once so the TimeUpPopup class_name is registered.

func _initialize() -> void:
	RenderingServer.set_default_clear_color(Color("#14131F"))   # stands in for the dimmed game screen
	var goals_n := 2
	var can_continue := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--goals="):
			goals_n = int(a.get_slice("=", 1))
		elif a == "--nocontinue":
			can_continue = false
	var all_goals := [
		{"shape": "circle", "color": "coral", "count": 1},
		{"shape": "diamond", "color": "teal", "count": 2},
		{"shape": "square", "color": "indigo", "count": 1},
		{"shape": "triangle", "color": "amber", "count": 1},
	]
	var popup := TimeUpPopup.new()
	root.add_child(popup)
	popup.setup({
		"level_text": "LEVEL 28 • FAILED",
		"goals": all_goals.slice(0, clampi(goals_n, 0, 4)),
		"can_continue": can_continue,
	})
	await create_timer(1.6).timeout
	var img := root.get_texture().get_image()
	var path := "user://time_up_%dx%d_goals%d.png" % [img.get_width(), img.get_height(), goals_n]
	img.save_png(path)
	print("saved ", ProjectSettings.globalize_path(path))
	quit()
