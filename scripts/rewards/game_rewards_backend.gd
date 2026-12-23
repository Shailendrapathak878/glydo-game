class_name GameRewardsBackend
extends RewardsBackend
## Adapter connecting the new RewardsScreen + DoubleRewardPopup directly to
## GLYDO's existing SaveManager and AdService (same save keys, same streak logic,
## same reward amounts, Day 7 unlocks obsidian_gold theme once).

const BOOSTER_MAP := {
	"freeze_timer": "freeze",
	"hammer": "hammer",
	"swap": "time_up",
	"smart_hint": "hint",
}
const SPECIAL_THEME_ID := "obsidian_gold"

# Debug test hook (ignored in release builds)
var debug_today_override: String = ""
var _debug_simulate_ad_fail := false
var _claiming := false


func _save_mgr() -> Node:
	return get_node_or_null("/root/SaveManager")


func _ad_svc() -> Node:
	return get_node_or_null("/root/AdService")


func _today_iso() -> String:
	if OS.is_debug_build() and not debug_today_override.is_empty():
		return debug_today_override
	var dt := Time.get_date_dict_from_system(false)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


func _yesterday_iso(today_iso: String) -> String:
	var parts := today_iso.split("-")
	if parts.size() != 3:
		return ""
	var unix := Time.get_unix_time_from_datetime_dict({
		"year": int(parts[0]), "month": int(parts[1]), "day": int(parts[2]),
		"hour": 12, "minute": 0, "second": 0,
	})
	var y_dt := Time.get_date_dict_from_unix_time(unix - 86400)
	return "%04d-%02d-%02d" % [int(y_dt["year"]), int(y_dt["month"]), int(y_dt["day"])]


func get_coins() -> int:
	var sm := _save_mgr()
	return sm.get_coins() if sm != null else 0


func get_gems() -> int:
	var sm := _save_mgr()
	return sm.get_gems() if sm != null else 0


func get_current_day() -> int:
	var sm := _save_mgr()
	if sm == null:
		return 1
	var today := _today_iso()
	var last := str(sm.data.get("daily_last_claim_date", ""))
	var prev_day := clampi(int(sm.data.get("daily_streak_day", 0)), 0, 7)
	if last == today:
		return maxi(1, prev_day)
	if last == _yesterday_iso(today) and prev_day >= 1 and prev_day < 7:
		return prev_day + 1
	return 1


func is_claimable() -> bool:
	var sm := _save_mgr()
	if sm == null:
		return false
	return str(sm.data.get("daily_last_claim_date", "")) != _today_iso()


func seconds_until_next() -> int:
	if is_claimable():
		return 0
	var dt := Time.get_datetime_dict_from_system(false)
	var elapsed := int(dt["hour"]) * 3600 + int(dt["minute"]) * 60 + int(dt["second"])
	return maxi(0, 86400 - elapsed)


func _grant_atomic(multiplier: int) -> Dictionary:
	if _claiming or not is_claimable():
		return {"ok": false, "message": "Already claimed today"}
	var sm := _save_mgr()
	if sm == null:
		return {"ok": false, "message": "Save unavailable"}
	_claiming = true
	var day := get_current_day()
	var reward := RewardsCatalog.scaled(day, clampi(multiplier, 1, 2))
	if int(reward["coins"]) > 0:
		sm.data["coins"] = sm.get_coins() + int(reward["coins"])
	if int(reward["gems"]) > 0:
		sm.data["gems"] = sm.get_gems() + int(reward["gems"])
	var boosters: Dictionary = sm.data.get("boosters", {})
	for bid in reward["boosters"].keys():
		var mapped := str(BOOSTER_MAP.get(str(bid), str(bid)))
		boosters[mapped] = int(boosters.get(mapped, 0)) + int(reward["boosters"][bid])
	sm.data["boosters"] = boosters
	if str(reward.get("theme", "")) != "":
		var unlocked: Array = sm.data.get("unlocked_themes", ["classic_wood"])
		if not unlocked.has(SPECIAL_THEME_ID):
			unlocked.append(SPECIAL_THEME_ID)
		sm.data["unlocked_themes"] = unlocked

	var claimed_days: Array = sm.data.get("daily_claimed_days", [])
	if day == 1 and str(sm.data.get("daily_last_claim_date", "")) != _today_iso():
		claimed_days = []
	if not claimed_days.has(day):
		claimed_days.append(day)

	sm.data["daily_streak_day"] = day
	sm.data["daily_streak"] = day
	sm.data["daily_last_claim_date"] = _today_iso()
	sm.data["last_daily_reward_date"] = _today_iso()
	sm.data["daily_claimed_days"] = claimed_days
	sm.save_game()
	_claiming = false
	state_changed.emit()
	return {"ok": true, "message": RewardsCatalog.describe(day, multiplier)}


func claim() -> Dictionary:
	return _grant_atomic(1)


func request_double_claim() -> void:
	if not is_claimable():
		double_claim_finished.emit(false, "Already claimed today")
		return
	if _debug_simulate_ad_fail:
		double_claim_finished.emit(false, "Ad not available, try again")
		return
	var ads := _ad_svc()
	if ads == null:
		double_claim_finished.emit(false, "Ads unavailable")
		return
	ads.show_rewarded_ad("daily_reward_2x", func(ok: bool) -> void:
		if not ok:
			double_claim_finished.emit(false, "Watch full ad for 2X reward")
			return
		var res := _grant_atomic(2)
		double_claim_finished.emit(bool(res["ok"]), str(res["message"]))
	)
