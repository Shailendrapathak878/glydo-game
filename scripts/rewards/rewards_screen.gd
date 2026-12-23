class_name RewardsScreen
extends Control
## Daily Rewards popup. bind(backend) once, then open() / close().
## Authored in the 756 x 1344 space of the reference and scaled to the device.

signal closed

const PressFx := preload("res://scripts/rewards/press_fx.gd")
const ART := "res://assets/ui/rewards/"
const DESIGN := Vector2(756, 1344)

## The profile / currency bar. Turn off when the host screen already shows one.
@export var show_top_bar := true

var backend: RewardsBackend
var _is_open := false
var _claim_day := 0  # day being claimed through the confirmation popup
var _tween: Tween
var _shown := Vector2.ZERO  # displayed coins, gems

@onready var _stage: Control = $Stage
@onready var _popup: Control = $Stage/Popup
@onready var _bar: Control = $Stage/TopBar
@onready var _claim: Button = %Claim
@onready var _claim_text: Label = %ClaimText
@onready var _next: Label = %Next
@onready var _cards: Control = %Cards
@onready var _confirm: DoubleRewardPopup = $Stage/Confirm


func _ready() -> void:
	$Stage/Popup/Close.pressed.connect(close)
	PressFx.attach($Stage/Popup/Close)
	PressFx.attach(_claim)
	_claim.pressed.connect(_on_claim)
	_confirm.single_chosen.connect(_on_single)
	_confirm.double_chosen.connect(_on_double)
	_confirm.dismissed.connect(_confirm.hide)
	$Tick.timeout.connect(_tick)
	resized.connect(_relayout)
	_bar.visible = show_top_bar
	_relayout()
	hide()


func bind(new_backend: RewardsBackend) -> void:
	backend = new_backend
	backend.state_changed.connect(refresh)
	backend.double_claim_finished.connect(_on_double_finished)
	_shown = Vector2(backend.get_coins(), backend.get_gems())
	refresh()


func is_open() -> bool:
	return _is_open


func open(animate := true) -> void:
	assert(backend != null, "RewardsScreen.bind() must be called before open()")
	_is_open = true
	_shown = Vector2(backend.get_coins(), backend.get_gems())
	refresh()
	show()
	$Tick.start()
	if _tween:
		_tween.kill()
	_popup.scale = Vector2.ONE * (0.82 if animate else 1.0)
	_popup.modulate.a = 0.0 if animate else 1.0
	$Dim.modulate.a = _popup.modulate.a
	if animate:
		_tween = create_tween().set_parallel()
		_tween.tween_property(_popup, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_property(_popup, "modulate:a", 1.0, 0.18)
		_tween.tween_property($Dim, "modulate:a", 1.0, 0.25)


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	_confirm.hide()
	$Tick.stop()
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(_popup, "scale", Vector2.ONE * 0.85, 0.18)
	_tween.tween_property(_popup, "modulate:a", 0.0, 0.18)
	_tween.tween_property($Dim, "modulate:a", 0.0, 0.2)
	_tween.chain().tween_callback(func():
		hide()
		closed.emit())


func _unhandled_input(event: InputEvent) -> void:
	if _is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _is_open:
		_back()


func _back() -> void:
	if _confirm.visible:
		_confirm.hide()
	else:
		close()


func _relayout() -> void:
	if not is_node_ready() or size.x <= 0.0:
		return
	var top := 0.0
	var bottom := 0.0
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var window := Vector2(DisplayServer.window_get_size())
		var factor := get_viewport_rect().size.y / window.y
		top = maxf(0.0, safe.position.y) * factor
		bottom = maxf(0.0, window.y - safe.end.y) * factor
	var avail := size.y - top - bottom
	var k := minf(size.x / DESIGN.x, avail / 1120.0)
	var y := top + (avail - DESIGN.y * k) * 0.5
	if avail / k < DESIGN.y:
		# short screen: keep design rows 20..1140 centred
		y = top + (avail - 1120.0 * k) * 0.5 - 20.0 * k
	_stage.scale = Vector2.ONE * k
	_stage.position = Vector2((size.x - DESIGN.x * k) * 0.5, y).round()
	_bar.position.y = (top - y) / k
	_popup.pivot_offset = Vector2(378, 668)


func refresh() -> void:
	if backend == null:
		return
	var day := clampi(backend.get_current_day(), 1, 7)
	var claimable := backend.is_claimable()
	var done := day - 1 if claimable else day

	for card: RewardDayCard in _cards.get_children():
		if card.day <= done:
			card.set_state("claimed")
		elif card.day == day and claimable:
			card.set_state("today")
		else:
			card.set_state("locked")

	%DayOf.text = "Day %d of 7" % day
	for i in 7:
		var flame: TextureRect = %Flames.get_node("Flame%d" % (i + 1))
		var kind := "locked"
		if i + 1 == day:
			kind = "today"
		elif i + 1 < day:
			kind = "done"
		flame.texture = load(ART + "icons/flame_%s.png" % kind)
		var text: Label = %Flames.get_node("Label%d" % (i + 1))
		text.add_theme_color_override("font_color", Color.WHITE if i + 1 == day else Color("a7a4d0"))
	%Progress.size.x = (day - 1) * 73.8

	%GrandTitle.text = "DAY 7 GRAND REWARD"
	_claim.disabled = not claimable
	_claim.modulate = Color.WHITE if claimable else Color(0.62, 0.6, 0.68)
	_claim_text.text = "CLAIM" if claimable else "CLAIMED"
	_tick()
	_animate_balances()


func _tick() -> void:
	if backend == null:
		return
	_next.visible = not backend.is_claimable()
	var s := backend.seconds_until_next()
	_next.text = "Next reward in %02d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]


func _animate_balances() -> void:
	var target := Vector2(backend.get_coins(), backend.get_gems())
	for pair in [[%Coins, target.x], [%Gems, target.y]]:
		var digits := _grouped(int(pair[1])).length()
		pair[0].add_theme_font_size_override("font_size", 27 if digits <= 5 else 21)
	create_tween().tween_method(func(v: Vector2):
		_shown = v
		%Coins.text = _grouped(roundi(v.x))
		%Gems.text = _grouped(roundi(v.y)), _shown, target, 0.5)


static func _grouped(value: int) -> String:
	var s := str(value)
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return s


func _on_claim() -> void:
	if not backend.is_claimable():
		return
	_claim_day = backend.get_current_day()
	_confirm.open(_claim_day)


func _on_single() -> void:
	var result := backend.claim()
	if result.ok:
		_celebrate()
	else:
		_confirm.show_message(result.message)


func _on_double() -> void:
	_confirm.set_busy(true)
	_confirm.show_message("Loading ad...")
	backend.request_double_claim()


func _on_double_finished(ok: bool, message: String) -> void:
	if ok:
		_celebrate()
		return
	# keep the popup open so the player can retry or take 1X
	_confirm.set_busy(false)
	_confirm.show_message(message)


func _celebrate() -> void:
	_confirm.hide()
	if _claim_day < 1:
		return
	if _claim_day <= 6:
		(_cards.get_child(_claim_day - 1) as RewardDayCard).pop()
	var reward: Dictionary = RewardsCatalog.DAYS[_claim_day - 1]
	if reward.has("coins"):
		_fly("icons/coin.png", Vector2(346, 69))
	if reward.has("gems"):
		_fly("icons/diamond.png", Vector2(524, 69))
	_claim_day = 0


func _fly(icon: String, target: Vector2) -> void:
	target.y += _bar.position.y
	for i in 8:
		var s := TextureRect.new()
		s.texture = load(ART + icon)
		s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.size = Vector2(34, 34)
		s.position = Vector2(378 + randf_range(-70, 70), 1080 + randf_range(-20, 20))
		$Stage/Fx.add_child(s)
		var t := s.create_tween()
		t.tween_interval(i * 0.05)
		t.tween_property(s, "position", target - s.size * 0.5, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.tween_callback(s.queue_free)
