class_name SettingsRepository
extends RefCounted
## Persists the settings. Demo storage: user://glydo_settings_demo.cfg.
## TO INTEGRATE: point get_value()/set_value() at GLYDO's SaveManager (keys below), nothing else changes.

const KEYS := ["sfx", "music", "haptic", "colorblind"]
const LANGUAGES := ["English", "Español", "Français", "Português", "Deutsch"]
static var path := "user://glydo_settings_demo.cfg"

const KEY_MAP := {
	"sfx": "sound_enabled",
	"music": "music_enabled",
	"haptic": "haptics_enabled",
	"colorblind": "colorblind_symbols",
	"language": "language",
}

static func _save_mgr() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("SaveManager")
	return null

static func _mapped_key(key: String) -> String:
	return str(KEY_MAP.get(key, key))

static func get_value(key: String, default: Variant) -> Variant:
	var sm := _save_mgr()
	if sm != null:
		var mk := _mapped_key(key)
		return sm.data.get(mk, default)
	var c := ConfigFile.new()
	c.load(path)
	return c.get_value("settings", key, default)

static func set_value(key: String, value: Variant) -> void:
	var sm := _save_mgr()
	if sm != null:
		var mk := _mapped_key(key)
		sm.data[mk] = value
		sm.save_game()
		return
	var c := ConfigFile.new()
	c.load(path)
	c.set_value("settings", key, value)
	c.save(path)

static func get_bool(key: String) -> bool:
	return bool(get_value(key, true))

static func language() -> String:
	return str(get_value("language", "English"))

static func reset() -> void:
	DirAccess.remove_absolute(path)

## Mutes audio buses named "SFX" and "Music" when they exist (otherwise the game reacts to the signals).
static func apply_audio() -> void:
	for pair in [["SFX", "sfx"], ["Music", "music"]]:
		var idx := AudioServer.get_bus_index(pair[0])
		if idx >= 0:
			AudioServer.set_bus_mute(idx, not get_bool(pair[1]))
