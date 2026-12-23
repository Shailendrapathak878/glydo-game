class_name ProgressRepository
extends RefCounted
## Single access point for Progress Screen data, wired directly to GLYDO's
## real SaveManager state (no demo .cfg, no hardcoded demo wallet).

const PROGRESS_ACH_DEFS := [
	{"id": "slide_master",  "title": "Slide Master",  "icon": "slide_master",  "goal": 50, "reward_type": "coins", "reward_amount": 100},
	{"id": "speed_escaper", "title": "Speed Escaper", "icon": "speed_escaper", "goal": 5,  "reward_type": "coins", "reward_amount": 50},
	{"id": "daily_thinker", "title": "Daily Thinker", "icon": "daily_thinker", "goal": 7,  "reward_type": "gift",  "reward_amount": 200},
]

const CHAPTER_DEFS := [
	{"id": "mossy_courtyard",   "title": "Mossy Courtyard",   "unlock_at": 0,  "complete_at": 5},
	{"id": "jaipur_terracotta", "title": "Jaipur Terracotta", "unlock_at": 5,  "complete_at": 25},
	{"id": "ceramic_rangoli",   "title": "Ceramic Rangoli",   "unlock_at": 25, "complete_at": 100},
]


static func _save_mgr() -> Node:
	var ml := Engine.get_main_loop() as SceneTree
	if ml == null or ml.root == null:
		return null
	return ml.root.get_node_or_null("SaveManager")


static func coins() -> int:
	var sm := _save_mgr()
	return sm.get_coins() if sm != null else 0


static func add_coins(amount: int) -> int:
	var sm := _save_mgr()
	if sm == null:
		return 0
	sm.add_coins(amount)
	return sm.get_coins()


static func player() -> ProgressData.Player:
	var p := ProgressData.Player.new()
	var sm := _save_mgr()
	if sm == null:
		p.name = "Player"
		p.rank = 1
		p.xp = 0
		p.xp_needed = 1000
		p.levels_done = 0
		p.levels_total = 100
		p.streak_days = 0
		p.perfect_clears = 0
		return p

	var completed: Dictionary = sm.data.get("completed_levels", {})
	var done_count := completed.size()
	var perfect := 0
	for k in completed.keys():
		var entry: Dictionary = completed[k]
		if int(entry.get("stars", 0)) >= 3:
			perfect += 1

	p.name = str(sm.data.get("player_name", "Player"))
	p.rank = int(sm.data.get("player_level", 1))
	p.levels_done = done_count
	p.levels_total = 100
	p.xp_needed = 1000
	# Matches SaveManager's `player_level = 1 + int(completed.size() / 3)`
	p.xp = int((done_count % 3) * (p.xp_needed / 3.0))
	p.streak_days = maxi(int(sm.data.get("daily_streak", 0)), int(sm.data.get("daily_streak_day", 0)))
	p.perfect_clears = perfect
	return p


static func chapters() -> Array[ProgressData.Chapter]:
	var out: Array[ProgressData.Chapter] = []
	var done := player().levels_done
	for d in CHAPTER_DEFS:
		var ch := ProgressData.Chapter.new()
		ch.id = str(d["id"])
		ch.art = str(d["id"])
		ch.title = str(d["title"])
		var unlock_at := int(d["unlock_at"])
		var complete_at := int(d["complete_at"])
		if done >= complete_at:
			ch.state = ProgressData.Chapter.State.COMPLETED
		elif done >= unlock_at:
			ch.state = ProgressData.Chapter.State.CURRENT
		else:
			ch.state = ProgressData.Chapter.State.LOCKED
		out.append(ch)
	return out


static func achievements() -> Array[ProgressData.Achievement]:
	var out: Array[ProgressData.Achievement] = []
	var sm := _save_mgr()
	var p := player()
	var claimed_list: Array = sm.data.get("achievements", []) if sm != null else []

	for d in PROGRESS_ACH_DEFS:
		var a := ProgressData.Achievement.new()
		a.id = str(d["id"])
		a.title = str(d["title"])
		a.icon = str(d["icon"])
		a.goal = int(d["goal"])
		a.reward_type = str(d["reward_type"])
		a.reward_amount = int(d["reward_amount"])
		match a.id:
			"slide_master":
				a.progress = mini(p.levels_done, a.goal)
			"speed_escaper":
				a.progress = mini(p.perfect_clears, a.goal)
			"daily_thinker":
				a.progress = mini(p.streak_days, a.goal)
			_:
				a.progress = 0
		a.claimed = claimed_list.has(a.id)
		out.append(a)
	return out


## Atomically marks the achievement claimed and grants its coin reward in one SaveManager save.
## Returns the coins granted, or 0 when unknown, incomplete, or already claimed.
static func claim(id: String) -> int:
	var sm := _save_mgr()
	if sm == null:
		return 0
	for a in achievements():
		if a.id == id and a.is_claimable():
			var achs: Array = sm.data.get("achievements", [])
			if achs.has(id):
				return 0
			achs.append(id)
			sm.data["achievements"] = achs
			sm.data["coins"] = maxi(0, int(sm.data.get("coins", 0)) + a.reward_amount)
			sm.save_game()
			return a.reward_amount
	return 0
