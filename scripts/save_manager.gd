extends Node
## Safe local persistence manager using user:// JSON storage.

const SAVE_PATH := "user://glydo_save.json"

var data: Dictionary = {}


func _ready() -> void:
	load_save()


func _default_data() -> Dictionary:
	return {
		"player_name": "Player",
		"avatar_id": 0,
		"player_level": 1,
		"current_level": 1,
		"completed_levels": {},
		"coins": 150,
		"gems": 10,
		"unlocked_themes": ["classic_wood"],
		"active_theme": "classic_wood",
		"achievements": [],
		"daily_history": {},
		"daily_streak": 0,
		"daily_points": 0,
		"daily_date": "",
		"last_daily_date": "",
		"last_daily_reward_date": "",
		"challenge_records": {},
		"boosters": {
			"time_up": 1,
			"hammer": 1,
			"freeze": 1,
		},
		"sound_enabled": true,
		"haptics_enabled": true,
	}


func load_save() -> void:
	var defaults := _default_data()
	if not FileAccess.file_exists(SAVE_PATH):
		data = defaults
		save_game()
		return

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		data = defaults
		return

	var text := file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SaveManager: Invalid save JSON, restoring defaults.")
		data = defaults
		save_game()
		return

	# Merge defaults so missing keys from older versions are safely populated
	data = defaults.duplicate(true)
	var parsed_dict: Dictionary = parsed
	for key in parsed_dict.keys():
		if key == "boosters" and typeof(parsed_dict[key]) == TYPE_DICTIONARY:
			for b_key in parsed_dict[key].keys():
				data["boosters"][b_key] = int(parsed_dict[key][b_key])
		else:
			data[key] = parsed_dict[key]


func save_game() -> bool:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: Failed to open save file for writing.")
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


func add_coins(amount: int) -> void:
	data["coins"] = max(0, int(data.get("coins", 0)) + amount)
	save_game()


func add_gems(amount: int) -> void:
	data["gems"] = max(0, int(data.get("gems", 0)) + amount)
	save_game()


func get_coins() -> int:
	return int(data.get("coins", 0))


func get_gems() -> int:
	return int(data.get("gems", 0))


func get_total_stars() -> int:
	var total := 0
	var completed: Dictionary = data.get("completed_levels", {})
	for lvl_key in completed.keys():
		var entry: Dictionary = completed[lvl_key]
		total += int(entry.get("stars", 0))
	return total


func record_level_win(level_id: int, stars: int, moves: int, time_remaining: int) -> void:
	var key := str(level_id)
	var completed: Dictionary = data.get("completed_levels", {})
	var prev: Dictionary = completed.get(key, {})
	var best_stars: int = max(stars, int(prev.get("stars", 0)))
	var star_gain: int = maxi(0, best_stars - int(prev.get("stars", 0)))
	var prev_moves: int = int(prev.get("best_moves", 9999))
	var best_moves: int = min(moves, prev_moves) if prev_moves > 0 else moves
	var best_time: int = max(time_remaining, int(prev.get("best_time", 0)))

	completed[key] = {
		"stars": best_stars,
		"best_moves": best_moves,
		"best_time": best_time,
	}
	data["completed_levels"] = completed

	# Track daily leaderboard points (same 50 pts/star earned in Global)
	var today := _today_date_str()
	if str(data.get("daily_date", "")) != today:
		data["daily_date"] = today
		data["daily_points"] = 0
	if star_gain > 0:
		data["daily_points"] = int(data.get("daily_points", 0)) + star_gain * 50

	if level_id >= int(data.get("current_level", 1)):
		data["current_level"] = level_id + 1

	data["player_level"] = 1 + int(completed.size() / 3)
	_check_achievements()
	save_game()


func _today_date_str(use_utc: bool = false) -> String:
	var dt := Time.get_date_dict_from_system(use_utc)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


func get_daily_points(date_override: String = "") -> int:
	var today := date_override if not date_override.is_empty() else _today_date_str(false)
	if str(data.get("daily_date", "")) != today:
		return 0
	return int(data.get("daily_points", 0))


func get_level_stars(level_id: int) -> int:
	var completed: Dictionary = data.get("completed_levels", {})
	var entry: Dictionary = completed.get(str(level_id), {})
	return int(entry.get("stars", 0))


func is_level_unlocked(level_id: int) -> bool:
	return level_id <= int(data.get("current_level", 1))


func get_booster_count(booster_id: String) -> int:
	var boosters: Dictionary = data.get("boosters", {})
	return int(boosters.get(booster_id, 0))


func add_booster(booster_id: String, amount: int) -> void:
	var boosters: Dictionary = data.get("boosters", {})
	boosters[booster_id] = max(0, int(boosters.get(booster_id, 0)) + amount)
	data["boosters"] = boosters
	save_game()


func consume_booster(booster_id: String) -> bool:
	if get_booster_count(booster_id) <= 0:
		return false
	add_booster(booster_id, -1)
	return true


func unlock_theme(theme_id: String) -> void:
	var unlocked: Array = data.get("unlocked_themes", ["classic_wood"])
	if not unlocked.has(theme_id):
		unlocked.append(theme_id)
		data["unlocked_themes"] = unlocked
		save_game()


func set_active_theme(theme_id: String) -> void:
	var unlocked: Array = data.get("unlocked_themes", ["classic_wood"])
	if unlocked.has(theme_id):
		data["active_theme"] = theme_id
		save_game()


func grant_achievement(ach_id: String, coin_reward: int = 0) -> bool:
	var achs: Array = data.get("achievements", [])
	if achs.has(ach_id):
		return false
	achs.append(ach_id)
	data["achievements"] = achs
	if coin_reward > 0:
		data["coins"] = int(data.get("coins", 0)) + coin_reward
	save_game()
	return true


func _check_achievements() -> void:
	var completed: Dictionary = data.get("completed_levels", {})
	if completed.size() >= 1:
		grant_achievement("first_escape", 25)
	if completed.size() >= 5:
		grant_achievement("tutorial_master", 50)
	if get_total_stars() >= 15:
		grant_achievement("star_collector", 75)
	if int(data.get("daily_streak", 0)) >= 3:
		grant_achievement("daily_streak_3", 100)
