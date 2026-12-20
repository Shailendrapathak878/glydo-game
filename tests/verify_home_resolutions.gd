extends SceneTree
## Renders Home at 1024x1536, 1080x1920, 1080x2400, and 1440x3120 via SubViewport
## and saves screenshots to scratch for visual inspection.

const OUT_DIR := "C:/Users/rp353/.gemini/antigravity/brain/3186151f-71ba-4882-b6e9-0717eec86648/scratch/"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var sizes := [
		["1024x1536", Vector2i(1024, 1536)],
		["1080x1920", Vector2i(1080, 1920)],
		["1080x2400", Vector2i(1080, 2400)],
		["1440x3120", Vector2i(1440, 3120)],
	]
	var home_scene := load("res://scenes/home.tscn") as PackedScene
	for entry in sizes:
		var label: String = entry[0]
		var sz: Vector2i = entry[1]
		var sv := SubViewport.new()
		sv.size = sz
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(sv)

		var home := home_scene.instantiate()
		home.size = Vector2(sz)
		sv.add_child(home)
		home.modulate.a = 1.0
		await process_frame
		await process_frame
		await process_frame

		var img := sv.get_texture().get_image()
		var out_path := OUT_DIR + "verify_%s.png" % label
		img.save_png(out_path)
		print("Saved ", out_path, " ", img.get_size())
		sv.queue_free()
		await process_frame

	quit(0)
