class_name ShopScreen
extends Control
## The shop popup. Call bind(backend) once, then open() / close().
## Layout is authored in the 756 x 1344 space of the reference and scaled to the device.

signal closed

const PressFx := preload("res://scripts/shop/press_fx.gd")
const SPARKLE := preload("res://assets/ui/shop/decorations/sparkle.png")
const COIN := preload("res://assets/ui/shop/icons/coin.png")

const DESIGN := Vector2(756, 1344)
const FIT_TOP := 20.0       # first design row that must stay on screen
const FIT_BOTTOM := 1180.0  # last design row that must stay on screen
const PANEL_H := 867.0
const SCROLL_H := 805.0

## The coin/diamond bar. Turn off if the host screen already shows balances above the popup.
@export var show_currency_bar := true
## Extra top/bottom insets in viewport pixels, added to the device safe area (for testing).
@export var extra_insets := Vector2.ZERO

@onready var _dim: ColorRect = $Dim
@onready var _stage: Control = $Stage
@onready var _popup: Control = $Stage/Popup
@onready var _panel: NinePatchRect = $Stage/Popup/Panel
@onready var _scroll: ScrollContainer = $Stage/Popup/Scroll
@onready var _bar: Control = $Stage/CurrencyBar
@onready var _coins: Label = $Stage/CurrencyBar/Coins
@onready var _diamonds: Label = $Stage/CurrencyBar/Diamonds
@onready var _toast: Label = $Stage/Toast
@onready var _fx: Control = $Stage/Fx
@onready var _themes: HBoxContainer = %Themes
@onready var _boosters: HBoxContainer = %Boosters
@onready var _no_ads: Button = %NoAdsButton
@onready var _no_ads_text: Label = %NoAdsPrice
@onready var _gift: Button = %GiftButton
@onready var _gift_text: Label = %GiftText
@onready var _gift_icon: TextureRect = %GiftIcon
@onready var _tick: Timer = $Tick

var backend: ShopBackend
var _shown_coins := 0.0
var _shown_diamonds := 0.0
var _tween: Tween
var _toast_tween: Tween
var _is_open := false


func _ready() -> void:
	$Stage/Popup/Close.pressed.connect(close)
	PressFx.attach($Stage/Popup/Close)
	_no_ads.pressed.connect(_on_no_ads)
	PressFx.attach(_no_ads)
	_gift.pressed.connect(_on_gift)
	PressFx.attach(_gift)
	for card: ShopThemeCard in _themes.get_children():
		card.chosen.connect(_on_theme)
	for card: ShopBoosterCard in _boosters.get_children():
		card.chosen.connect(_on_booster)
	_tick.timeout.connect(_refresh_gift)
	resized.connect(_relayout)
	_bar.visible = show_currency_bar
	_relayout()
	hide()


func bind(new_backend: ShopBackend) -> void:
	backend = new_backend
	backend.state_changed.connect(refresh)
	backend.purchase_finished.connect(_on_purchase_finished)
	backend.gift_finished.connect(_on_gift_finished)
	_shown_coins = backend.get_coins()
	_shown_diamonds = backend.get_diamonds()
	refresh()


func is_open() -> bool:
	return _is_open


func open(animate := true) -> void:
	assert(backend != null, "ShopScreen.bind() must be called before open()")
	_is_open = true
	_shown_coins = backend.get_coins()
	_shown_diamonds = backend.get_diamonds()
	refresh()
	_scroll.scroll_vertical = 0
	show()
	_tick.start()
	if _tween:
		_tween.kill()
	if not animate:
		_popup.scale = Vector2.ONE
		_popup.modulate.a = 1.0
		_dim.modulate.a = 1.0
		return
	_popup.scale = Vector2.ONE * 0.82
	_popup.modulate.a = 0.0
	_dim.modulate.a = 0.0
	_tween = create_tween().set_parallel()
	_tween.tween_property(_popup, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_popup, "modulate:a", 1.0, 0.18)
	_tween.tween_property(_dim, "modulate:a", 1.0, 0.25)


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	_tick.stop()
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(_popup, "scale", Vector2.ONE * 0.85, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_property(_popup, "modulate:a", 0.0, 0.18)
	_tween.tween_property(_dim, "modulate:a", 0.0, 0.2)
	_tween.chain().tween_callback(func():
		hide()
		closed.emit())


func _unhandled_input(event: InputEvent) -> void:
	if _is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _notification(what: int) -> void:
	# Android back button (needs application/config/quit_on_go_back = false in the host).
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _is_open:
		close()


# ---------------------------------------------------------------- layout

func _safe_insets() -> Vector2:
	var insets := extra_insets
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var window := Vector2(DisplayServer.window_get_size())
		var factor := get_viewport_rect().size.y / window.y
		insets.x += maxf(0.0, safe.position.y) * factor
		insets.y += maxf(0.0, window.y - safe.end.y) * factor
	return insets


func _relayout() -> void:
	if not is_node_ready() or size.x <= 0.0:
		return
	var insets := _safe_insets()
	var avail := size.y - insets.x - insets.y
	var k := minf(size.x / DESIGN.x, avail / 900.0)
	var rows := avail / k
	var deficit := maxf(0.0, (FIT_BOTTOM - FIT_TOP) - rows)
	var y := insets.x + (avail - DESIGN.y * k) * 0.5
	if rows < DESIGN.y:
		var span := FIT_BOTTOM - deficit - FIT_TOP
		y = insets.x + (avail - span * k) * 0.5 - FIT_TOP * k
	_stage.scale = Vector2.ONE * k
	_stage.position = Vector2((size.x - DESIGN.x * k) * 0.5, y).round()
	_bar.position.y = (insets.x - y) / k  # the balance bar stays pinned to the top
	_panel.size.y = (PANEL_H - deficit) * 2.0  # nine-patch is drawn at half scale
	_scroll.size.y = SCROLL_H - deficit
	_popup.pivot_offset = Vector2(378, 730 - deficit * 0.5)
	_toast.position.y = 1178.0 - deficit


# ---------------------------------------------------------------- state

func refresh() -> void:
	if backend == null:
		return
	for card: ShopThemeCard in _themes.get_children():
		if backend.get_selected_theme() == card.theme_id:
			card.set_state("selected")
		else:
			card.set_state("owned" if backend.owns_theme(card.theme_id) else "locked")
	for card: ShopBoosterCard in _boosters.get_children():
		card.set_count(backend.get_booster_count(card.booster_id))
	_no_ads.disabled = backend.has_no_ads()
	_no_ads_text.text = "OWNED" if backend.has_no_ads() else ShopCatalog.NO_ADS.fallback_price
	_refresh_gift()
	_animate_balances()


func _animate_balances() -> void:
	# shrink long balances so they stay inside the pill
	for pair in [[_coins, backend.get_coins()], [_diamonds, backend.get_diamonds()]]:
		var length := _grouped(pair[1]).length()
		pair[0].add_theme_font_size_override("font_size", 28 if length <= 4 else (23 if length <= 6 else 19))
	var t := create_tween().set_parallel()
	t.tween_method(func(v: float):
		_shown_coins = v
		_coins.text = _grouped(roundi(v)), _shown_coins, float(backend.get_coins()), 0.45)
	t.tween_method(func(v: float):
		_shown_diamonds = v
		_diamonds.text = _grouped(roundi(v)), _shown_diamonds, float(backend.get_diamonds()), 0.45)


static func _grouped(value: int) -> String:
	var s := str(value)
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return s


func _refresh_gift() -> void:
	if backend == null:
		return
	var ready_now := backend.is_daily_gift_available()
	_gift.disabled = not ready_now
	_gift.modulate = Color.WHITE if ready_now else Color(0.62, 0.62, 0.66)
	_gift_icon.visible = ready_now
	_gift_text.position.x = 56.0 if ready_now else 0.0
	_gift_text.size.x = 132.0 if ready_now else _gift.size.x
	if ready_now:
		_gift_text.text = "+%d COINS" % ShopCatalog.DAILY_GIFT_COINS
	else:
		var s := backend.seconds_until_next_gift()
		_gift_text.text = "NEXT IN %02d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	_gift_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if ready_now else HORIZONTAL_ALIGNMENT_CENTER


# ---------------------------------------------------------------- actions

func _on_theme(id: String) -> void:
	if backend.owns_theme(id):
		if backend.get_selected_theme() != id and backend.select_theme(id):
			show_message("%s selected" % ShopCatalog.THEMES[id].name)
		return
	var result := backend.purchase_theme(id)
	show_message(result.message, result.ok)
	if result.ok:
		var card: ShopThemeCard = _themes.get_node(id)
		card.play_unlock()
		_burst(card)


func _on_booster(id: String) -> void:
	var result := backend.purchase_booster(id)
	show_message(result.message, result.ok)
	if result.ok:
		(_boosters.get_node(id) as ShopBoosterCard).play_bought()


func _on_no_ads() -> void:
	backend.request_no_ads_purchase()


func _on_purchase_finished(status: ShopBackend.Status, message: String) -> void:
	show_message(message, status == ShopBackend.Status.SUCCESS)


func _on_gift() -> void:
	backend.request_daily_gift()


func _on_gift_finished(status: ShopBackend.Status, message: String) -> void:
	show_message(message, status == ShopBackend.Status.SUCCESS)
	if status == ShopBackend.Status.SUCCESS:
		_fly_coins(_gift)


# ---------------------------------------------------------------- feedback

func show_message(text: String, good := true) -> void:
	_toast.text = text
	_toast.self_modulate = Color.WHITE if good else Color(1.0, 0.62, 0.55)
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.35)


func _to_stage(node: Control) -> Vector2:
	return _stage.get_global_transform().affine_inverse() * (node.get_global_transform() * (node.size * 0.5))


func _sprite(texture: Texture2D, side: float, at: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = texture
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2.ONE * side
	r.position = at - r.size * 0.5
	r.pivot_offset = r.size * 0.5
	_fx.add_child(r)
	return r


func _burst(source: Control) -> void:
	var from := _to_stage(source)
	for i in 12:
		var s := _sprite(SPARKLE, 26.0, from)
		var to := s.position + Vector2.from_angle(TAU * i / 12.0) * 110.0
		var t := s.create_tween().set_parallel()
		t.tween_property(s, "position", to, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		t.tween_property(s, "modulate:a", 0.0, 0.55)
		t.chain().tween_callback(s.queue_free)


func _fly_coins(source: Control) -> void:
	var from := _to_stage(source)
	var target := Vector2(328, 51 + _bar.position.y) - Vector2.ONE * 14.0
	for i in 8:
		var c := _sprite(COIN, 28.0, from + Vector2(randf_range(-40, 40), randf_range(-14, 14)))
		var t := c.create_tween()
		t.tween_interval(i * 0.05)
		t.tween_property(c, "position", target, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.tween_callback(c.queue_free)
