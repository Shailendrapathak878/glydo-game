extends SceneTree

var failures := 0
var _orig_data: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: ", msg)
	else:
		failures += 1
		printerr("FAIL: ", msg)


func _wait_frames(n: int = 3) -> void:
	for i in range(n):
		await process_frame


func _capture(path: String) -> void:
	await _wait_frames(4)
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("Saved ", path.get_file())


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://screenshots")
	var sm := root.get_node("SaveManager")
	var gm := root.get_node("GameManager")
	_orig_data = sm.data.duplicate(true)

	# Seed clean test save
	sm.data["coins"] = 790
	sm.data["gems"] = 10
	sm.data["unlocked_themes"] = ["classic_wood"]
	sm.data["active_theme"] = "classic_wood"
	sm.data["shop_daily_gift_date"] = ""
	sm.data["boosters"] = {"time_up": 1, "hammer": 1, "freeze": 1, "hint": 1}

	var main_scn := load("res://scenes/main.tscn") as PackedScene
	var main := main_scn.instantiate() as Control
	root.add_child(main)
	await _wait_frames(4)

	# Open Shop from bottom nav hook
	main._open_modal("shop")
	await create_timer(0.38).timeout
	var shop := main.get("_shop_popup") as ShopScreen
	var backend := main.get("_shop_backend") as GameShopBackend
	_assert(shop != null and shop.is_open(), "ShopScreen opens from bottom nav 'shop'")

	# Capture 1080x1920 & 1080x2400
	root.size = Vector2i(540, 960)
	root.content_scale_size = Vector2i(1080, 1920)
	await _capture("res://screenshots/shop_1080x1920.png")

	root.content_scale_size = Vector2i(1080, 2400)
	await _capture("res://screenshots/shop_1080x2400.png")

	# Insufficient balance checks
	var res_t_fail := backend.purchase_theme("jaipur_terracotta")
	_assert(not bool(res_t_fail["ok"]), "Jaipur Terracotta refused with 790 < 800 coins")
	var res_s_fail := backend.purchase_theme("slate_minimal")
	_assert(not bool(res_s_fail["ok"]), "Slate Minimal refused with 10 < 15 diamonds")

	# Booster purchase (hammer: 200 coins)
	var h_before := backend.get_booster_count("hammer")
	var b_res := backend.purchase_booster("hammer")
	_assert(bool(b_res["ok"]), "Hammer purchase succeeds")
	_assert(backend.get_booster_count("hammer") == h_before + 1, "Hammer count incremented in SaveManager")
	_assert(sm.get_coins() == 590, "Coins deducted 790 -> 590")

	# Theme purchase with sufficient coins & diamonds
	sm.data["coins"] = 1000
	var t_res := backend.purchase_theme("jaipur_terracotta")
	_assert(bool(t_res["ok"]) and backend.owns_theme("jaipur_terracotta"), "Jaipur Terracotta unlocked")
	_assert(backend.get_selected_theme() == "jaipur_terracotta", "Selected theme persisted")
	_assert(not bool(backend.purchase_theme("jaipur_terracotta")["ok"]), "Re-purchasing owned theme refused")

	# Daily gift rewarded ad flow (once per day)
	var gift_statuses: Array = []
	backend.gift_finished.connect(func(st: int, _m: String) -> void: gift_statuses.append(st))
	var c_before_gift: int = int(sm.get_coins())
	backend.request_daily_gift()
	await create_timer(0.30).timeout
	_assert(sm.get_coins() == c_before_gift + ShopCatalog.DAILY_GIFT_COINS, "Daily gift granted +100 coins after ad")
	_assert(not backend.is_daily_gift_available(), "Daily gift unavailable after claim")
	backend.request_daily_gift()
	await _wait_frames(2)
	_assert(sm.get_coins() == c_before_gift + ShopCatalog.DAILY_GIFT_COINS, "Daily gift cannot be claimed twice")

	# Honest billing check (no plugin configured)
	var bill_st := [-1]
	backend.purchase_finished.connect(func(st: int, _m: String) -> void: bill_st[0] = st)
	backend.request_no_ads_purchase()
	_assert(bill_st[0] == ShopBackend.Status.UNAVAILABLE, "No Ads billing honestly reports UNAVAILABLE")

	# Android Back closes Shop first
	gm._handle_back_button()
	await create_timer(0.28).timeout
	_assert(not shop.is_open(), "Android Back closes ShopScreen")

	sm.data = _orig_data
	sm.save_game()
	print("=== VERIFY SHOP COMPLETE: failures=%d ===" % failures)
	quit(failures)
