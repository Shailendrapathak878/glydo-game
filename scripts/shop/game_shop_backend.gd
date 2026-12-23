class_name GameShopBackend
extends ShopBackend
## Adapter connecting GLYDO's ShopScreen directly to existing SaveManager & AdService.
## Does not create a second wallet, inventory, or theme store.

const BOOSTER_MAP := {
	"hammer": "hammer",
	"freeze_timer": "freeze",
	"smart_hint": "hint",
	"swap": "time_up",
}

const GIFT_DATE_KEY := "shop_daily_gift_date"
const NO_ADS_KEY := "no_ads_owned"

var _debug_simulate_ad_fail := false


func _save_mgr() -> Node:
	return get_node_or_null("/root/SaveManager")


func _ad_svc() -> Node:
	return get_node_or_null("/root/AdService")


func _today_iso() -> String:
	var dt := Time.get_date_dict_from_system(false)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


func get_coins() -> int:
	var sm := _save_mgr()
	return sm.get_coins() if sm != null else 0


func get_diamonds() -> int:
	var sm := _save_mgr()
	return sm.get_gems() if sm != null else 0


func get_booster_count(id: String) -> int:
	var sm := _save_mgr()
	if sm == null:
		return 0
	var mapped := str(BOOSTER_MAP.get(id, id))
	return sm.get_booster_count(mapped)


func owns_theme(id: String) -> bool:
	var sm := _save_mgr()
	if sm == null:
		return false
	var unlocked: Array = sm.data.get("unlocked_themes", ["classic_wood"])
	return unlocked.has(id)


func get_selected_theme() -> String:
	var sm := _save_mgr()
	return str(sm.data.get("active_theme", "classic_wood")) if sm != null else "classic_wood"


func has_no_ads() -> bool:
	var sm := _save_mgr()
	return bool(sm.data.get(NO_ADS_KEY, false)) if sm != null else false


func is_daily_gift_available() -> bool:
	var sm := _save_mgr()
	if sm == null:
		return false
	return str(sm.data.get(GIFT_DATE_KEY, "")) != _today_iso()


func seconds_until_next_gift() -> int:
	if is_daily_gift_available():
		return 0
	var dt := Time.get_datetime_dict_from_system(false)
	var elapsed := int(dt["hour"]) * 3600 + int(dt["minute"]) * 60 + int(dt["second"])
	return maxi(0, 86400 - elapsed)


func purchase_theme(id: String) -> Dictionary:
	var sm := _save_mgr()
	if sm == null or not ShopCatalog.THEMES.has(id):
		return {"ok": false, "message": "Theme unavailable"}
	if owns_theme(id):
		return {"ok": false, "message": "Already owned"}
	var info: Dictionary = ShopCatalog.THEMES[id]
	var price := int(info.get("price", 0))
	var curr := str(info.get("currency", "coins"))
	if curr == "diamonds":
		if sm.get_gems() < price:
			return {"ok": false, "message": "Not enough diamonds"}
		sm.data["gems"] = maxi(0, sm.get_gems() - price)
	else:
		if sm.get_coins() < price:
			return {"ok": false, "message": "Not enough coins"}
		sm.data["coins"] = maxi(0, sm.get_coins() - price)
	var unlocked: Array = sm.data.get("unlocked_themes", ["classic_wood"])
	if not unlocked.has(id):
		unlocked.append(id)
	sm.data["unlocked_themes"] = unlocked
	sm.data["active_theme"] = id
	sm.save_game()
	state_changed.emit()
	return {"ok": true, "message": "%s unlocked!" % str(info.get("name", id))}


func select_theme(id: String) -> bool:
	var sm := _save_mgr()
	if sm == null or not owns_theme(id):
		return false
	sm.set_active_theme(id)
	state_changed.emit()
	return true


func purchase_booster(id: String) -> Dictionary:
	var sm := _save_mgr()
	if sm == null or not ShopCatalog.BOOSTERS.has(id):
		return {"ok": false, "message": "Booster unavailable"}
	var info: Dictionary = ShopCatalog.BOOSTERS[id]
	var price := int(info.get("price", 0))
	if sm.get_coins() < price:
		return {"ok": false, "message": "Not enough coins"}
	var mapped := str(BOOSTER_MAP.get(id, id))
	var boosters: Dictionary = sm.data.get("boosters", {})
	sm.data["coins"] = maxi(0, sm.get_coins() - price)
	boosters[mapped] = int(boosters.get(mapped, 0)) + 1
	sm.data["boosters"] = boosters
	sm.save_game()
	state_changed.emit()
	return {"ok": true, "message": "+1 %s!" % str(info.get("name", id))}


func request_no_ads_purchase() -> void:
	# Real Google Play Billing plugin is not installed in this project yet.
	# Never fake a real-money purchase grant.
	purchase_finished.emit(Status.UNAVAILABLE, "Google Play Billing is not configured yet")


func restore_purchases() -> void:
	purchase_finished.emit(Status.UNAVAILABLE, "Google Play Billing is not configured yet")


func request_daily_gift() -> void:
	if not is_daily_gift_available():
		gift_finished.emit(Status.UNAVAILABLE, "Already claimed today")
		return
	if _debug_simulate_ad_fail:
		gift_finished.emit(Status.FAILED, "Ad not available, try again")
		return
	var ads := _ad_svc()
	if ads == null:
		gift_finished.emit(Status.UNAVAILABLE, "Rewarded ads unavailable")
		return
	ads.show_rewarded_ad("shop_daily_gift", func(ok: bool) -> void:
		if not ok:
			gift_finished.emit(Status.CANCELLED, "Watch full ad to claim gift")
			return
		var sm := _save_mgr()
		if sm == null:
			gift_finished.emit(Status.FAILED, "Could not save reward")
			return
		if not is_daily_gift_available():
			gift_finished.emit(Status.UNAVAILABLE, "Already claimed today")
			return
		sm.data[GIFT_DATE_KEY] = _today_iso()
		sm.data["coins"] = sm.get_coins() + ShopCatalog.DAILY_GIFT_COINS
		sm.save_game()
		state_changed.emit()
		gift_finished.emit(Status.SUCCESS, "+%d Coins!" % ShopCatalog.DAILY_GIFT_COINS)
	)
