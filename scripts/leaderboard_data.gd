class_name LeaderboardData
extends RefCounted
## Offline preview data source for GLYDO's Leaderboard popup.
## Replace get_board() with a live GET /api/v1/leaderboard response when backend is connected.

const POINTS_PER_STAR := 50
# Single reset mode choice: "local" (device midnight; no backend yet) or "utc" (00:00 UTC).
const DAILY_RESET_MODE := "local"
# Fixed 7-day season epoch (UTC unix seconds for 2026-01-05 00:00:00)
const SEASON_EPOCH_UNIX := 1767571200
const SEASON_LENGTH_SEC := 7 * 86400

const GLOBAL_NAMES: Array[String] = [
	"Maya", "Leo", "Sofia", "Kai", "Emma", "Liam", "Aria", "Noah", "Zara", "Ethan",
	"Nora", "Vihaan", "Chloe", "Kabir", "Mila", "Rohan", "Luna", "Ananya", "Lucas", "Eva",
	"Arjun", "Elena", "Mateo", "Priya", "Owen", "Diya", "Henry", "Iris", "Samar", "Ruby",
	"Kian", "Sara", "Dev", "Lila", "Axel", "Neha", "Ezra", "Meera", "Finn", "Tara",
	"Kairo", "Riya", "Nico", "Asha", "Jude", "Kira", "Theo", "Pia", "Zayn", "Vera",
]

const DAILY_NAMES: Array[String] = [
	"Kai", "Sofia", "Aarav", "Emma", "Leo", "Maya", "Zara", "Rohan", "Chloe", "Liam",
	"Luna", "Kabir", "Nora", "Vihaan", "Aria", "Arjun", "Mila", "Noah", "Priya", "Lucas",
	"Eva", "Dev", "Iris", "Kian", "Ruby", "Samar", "Sara", "Owen", "Neha", "Henry",
	"Tara", "Axel", "Riya", "Ezra", "Meera", "Finn", "Asha", "Kairo", "Kira", "Nico",
]

const AVATAR_IDS: Array[String] = [
	"aarav", "maya", "leo", "sofia", "kai", "emma",
	"var_1", "var_2", "var_3", "var_4", "var_5", "var_6",
]


static func get_board(tab: String, override_stars: int = -1, override_name: String = "") -> Dictionary:
	var is_daily := (tab == "daily")
	var raw: Array[Dictionary] = []

	if not is_daily:
		# Exact reference top 6 for GLOBAL
		raw.append({"name": "Aarav", "points": 2450, "avatar_id": "aarav", "is_player": false})
		raw.append({"name": "Maya", "points": 2180, "avatar_id": "maya", "is_player": false})
		raw.append({"name": "Leo", "points": 1960, "avatar_id": "leo", "is_player": false})
		raw.append({"name": "Sofia", "points": 1850, "avatar_id": "sofia", "is_player": false})
		raw.append({"name": "Kai", "points": 1740, "avatar_id": "kai", "is_player": false})
		raw.append({"name": "Emma", "points": 1680, "avatar_id": "emma", "is_player": false})
		var pts := 1620
		for i in range(5, GLOBAL_NAMES.size()):
			raw.append({
				"name": GLOBAL_NAMES[i],
				"points": maxi(120, pts),
				"avatar_id": AVATAR_IDS[(i + 1) % AVATAR_IDS.size()],
				"is_player": false,
			})
			pts -= 24 + (i % 5) * 4
	else:
		# TODO: replace with backend (GET leaderboard?scope=daily&date=today)
		var today_key := get_today_key()
		var rng := RandomNumberGenerator.new()
		rng.seed = today_key.hash()
		var daily_top := [
			{"name": "Aarav", "base": 640, "avatar_id": "aarav"},
			{"name": "Maya", "base": 580, "avatar_id": "maya"},
			{"name": "Leo", "base": 520, "avatar_id": "leo"},
			{"name": "Sofia", "base": 470, "avatar_id": "sofia"},
			{"name": "Kai", "base": 430, "avatar_id": "kai"},
			{"name": "Emma", "base": 385, "avatar_id": "emma"},
		]
		for row in daily_top:
			raw.append({
				"name": row["name"],
				"points": maxi(50, int(row["base"]) + rng.randi_range(-20, 20)),
				"avatar_id": row["avatar_id"],
				"is_player": false,
			})
		var dpts := 355
		for i in range(6, DAILY_NAMES.size()):
			raw.append({
				"name": DAILY_NAMES[i],
				"points": maxi(40, dpts + rng.randi_range(-8, 8)),
				"avatar_id": AVATAR_IDS[(i + 2) % AVATAR_IDS.size()],
				"is_player": false,
			})
			dpts -= 8 + (i % 3) * 2
		raw.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["points"]) > int(b["points"]))

	# Real player info (SaveManager, with optional debug override)
	var p_name := override_name
	var p_stars := override_stars
	var ml := Engine.get_main_loop() as SceneTree
	var sm: Node = ml.root.get_node_or_null("SaveManager") if ml != null else null
	if p_name.is_empty():
		p_name = str(sm.data.get("player_name", "Player")) if sm != null else "Player"
	if p_stars < 0:
		p_stars = int(sm.get_total_stars()) if (sm != null and sm.has_method("get_total_stars")) else 0

	var p_points := p_stars * POINTS_PER_STAR
	if is_daily and override_stars < 0:
		if sm != null and sm.has_method("get_daily_points"):
			p_points = int(sm.get_daily_points(get_today_key()))
		else:
			p_points = 0

	var player_entry := {
		"name": p_name,
		"points": p_points,
		"avatar_id": "player",
		"is_player": true,
	}

	# Insert player into sorted standings so rank is real & deterministic
	var inserted := false
	var combined: Array[Dictionary] = []
	for e in raw:
		if not inserted and p_points > int(e["points"]):
			combined.append(player_entry)
			inserted = true
		combined.append(e)
	if not inserted:
		combined.append(player_entry)

	var entries: Array[Dictionary] = []
	var player_result := player_entry.duplicate()
	for i in range(combined.size()):
		var item: Dictionary = combined[i].duplicate()
		item["rank"] = i + 1
		entries.append(item)
		if bool(item.get("is_player", false)):
			player_result = item.duplicate()

	return {
		"entries": entries,
		"player": player_result,
		"timer_text": _compute_timer_text(is_daily),
	}


static func get_today_key() -> String:
	var use_utc := (DAILY_RESET_MODE == "utc")
	var dt := Time.get_date_dict_from_system(use_utc)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


static func get_seconds_until_daily_reset() -> int:
	var use_utc := (DAILY_RESET_MODE == "utc")
	var dt := Time.get_datetime_dict_from_system(use_utc)
	var sec_today := int(dt["hour"]) * 3600 + int(dt["minute"]) * 60 + int(dt["second"])
	return maxi(0, 86400 - sec_today)


static func _compute_timer_text(is_daily: bool) -> String:
	var now_unix := int(Time.get_unix_time_from_system())
	if is_daily:
		var left := get_seconds_until_daily_reset()
		var h := int(left / 3600)
		var m := int((left % 3600) / 60)
		return "Resets in: %dh %dm" % [h, m]
	var elapsed := posmod(now_unix - SEASON_EPOCH_UNIX, SEASON_LENGTH_SEC)
	var rem := SEASON_LENGTH_SEC - elapsed
	var d := int(rem / 86400)
	var hrs := int((rem % 86400) / 3600)
	return "Season Ends: %dd %dh" % [d, hrs]


static func format_points(n: int) -> String:
	var s := str(n)
	var out := ""
	for i in range(s.length()):
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out
