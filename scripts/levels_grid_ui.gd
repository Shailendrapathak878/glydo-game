extends Control
## Paginated SELECT LEVEL grid (1..1000, 4x5 = 20 levels/page, 50 pages).
## Opened by Home screen's "LEVELS 1 - 1000" button; keeps Home's PLAY button
## routed to the scrollable night-garden S-curve map (level_select.tscn).

signal open_modal(modal_name: String)

const TOTAL_LEVELS := 1000
const PER_PAGE := 20
const REF_W := 1080.0
const REF_H := 1920.0
const K := 1080.0 / 941.0
const DOT_ON := preload("res://assets/ui/levels_grid/dot_on.png")
const DOT_OFF := preload("res://assets/ui/levels_grid/dot_off.png")
const COL_X := [69, 277, 485, 693]
const ROW_Y := [360, 549, 739, 931, 1125]
const MARGIN := 14
const DOT_CX := [411, 451, 490, 530]
const DOT_CY := 1469

@export var level_button_scene: PackedScene

@onready var content: Control = $Content
@onready var grid: Control = $Content/Grid
@onready var page_label: Label = $Content/PagePill/PageLabel
@onready var prev_btn: BaseButton = $Content/PrevButton
@onready var next_btn: BaseButton = $Content/NextButton
@onready var dots: Control = $Content/Dots
@onready var toast: Label = $Content/Toast
@onready var coin_label: Label = $Content/CoinLabel
@onready var gem_label: Label = $Content/GemLabel
@onready var back_btn: BaseButton = $Content/BackButton
@onready var coin_plus: BaseButton = $Content/CoinPlus
@onready var gem_plus: BaseButton = $Content/GemPlus

var page: int = 0
var page_count: int = int(ceil(float(TOTAL_LEVELS) / float(PER_PAGE)))
var buttons: Array[LevelButton] = []
var playable_count: int = 12
var unlocked_level: int = 1
var current_level_id: int = 1
var stars_map: Dictionary = {}

var _swipe_start := Vector2.ZERO
var _swiping := false
var _busy := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for i in range(PER_PAGE):
		var b := level_button_scene.instantiate() as LevelButton
		grid.add_child(b)
		var bx := float(COL_X[i % 4] - MARGIN) * K
		var by := float(ROW_Y[int(i / 4)] - MARGIN) * K
		b.position = Vector2(bx, by)
		b.set_base_x(bx)
		b.level_pressed.connect(_on_level_pressed.bind(b))
		buttons.append(b)

	for i in range(4):
		var d := TextureRect.new()
		d.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		d.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.size = Vector2(28.0, 28.0) * K
		d.position = Vector2(float(DOT_CX[i] - 14), float(DOT_CY - 14)) * K
		dots.add_child(d)

	back_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		GameManager.go_home()
	)
	coin_plus.pressed.connect(func() -> void:
		AudioManager.play_click()
		open_modal.emit("shop")
	)
	gem_plus.pressed.connect(func() -> void:
		AudioManager.play_click()
		open_modal.emit("shop")
	)
	prev_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		go_page(page - 1, -1)
	)
	next_btn.pressed.connect(func() -> void:
		AudioManager.play_click()
		go_page(page + 1, 1)
	)

	get_viewport().size_changed.connect(_fit_content)
	_fit_content()
	refresh()


func _fit_content() -> void:
	if content == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var s := minf(vp.x / REF_W, vp.y / REF_H)
	content.scale = Vector2(s, s)
	content.position = Vector2((vp.x - REF_W * s) * 0.5, (vp.y - REF_H * s) * 0.5)


func refresh() -> void:
	_fit_content()
	playable_count = LevelManager.get_level_count() if is_instance_valid(LevelManager) else 12
	var s_map := {}
	if is_instance_valid(SaveManager):
		coin_label.text = _fmt(SaveManager.get_coins())
		gem_label.text = _fmt(SaveManager.get_gems())
		var highest := 1
		for i in range(1, playable_count + 1):
			if SaveManager.is_level_unlocked(i):
				highest = i
			var st := SaveManager.get_level_stars(i)
			if st > 0:
				s_map[i] = st
		unlocked_level = highest
	else:
		unlocked_level = 1
	stars_map = s_map
	current_level_id = _find_current_level()
	page = clampi(int((current_level_id - 1) / PER_PAGE), 0, page_count - 1)
	_fill_page()


## Visual QA / preview helper (does not modify SaveManager).
func set_preview_state(p_coins: int, p_gems: int, p_unlocked: int, p_current: int, p_stars: Dictionary, p_playable: int = 12) -> void:
	playable_count = p_playable
	unlocked_level = p_unlocked
	current_level_id = p_current
	stars_map = p_stars.duplicate()
	coin_label.text = _fmt(p_coins)
	gem_label.text = _fmt(p_gems)
	page = clampi(int((current_level_id - 1) / PER_PAGE), 0, page_count - 1)
	_fill_page()


func _find_current_level() -> int:
	for i in range(1, unlocked_level + 1):
		if i > playable_count:
			break
		if int(stars_map.get(i, 0)) <= 0:
			return i
	return clampi(unlocked_level, 1, maxi(1, playable_count))


func _tile_state(lvl: int) -> String:
	if lvl > unlocked_level or lvl > playable_count:
		return "locked"
	if lvl == current_level_id:
		return "current"
	if int(stars_map.get(lvl, 0)) > 0:
		return "done"
	return "next"


func _fill_page() -> void:
	for i in range(PER_PAGE):
		var lvl := page * PER_PAGE + i + 1
		buttons[i].visible = lvl <= TOTAL_LEVELS
		if buttons[i].visible:
			buttons[i].setup(lvl, _tile_state(lvl), int(stars_map.get(lvl, 0)))
	var first := page * PER_PAGE + 1
	var last := mini(first + PER_PAGE - 1, TOTAL_LEVELS)
	page_label.text = "%d - %d" % [first, last]
	prev_btn.modulate.a = 0.55 if page == 0 else 1.0
	next_btn.modulate.a = 0.55 if page == page_count - 1 else 1.0
	for i in range(dots.get_child_count()):
		(dots.get_child(i) as TextureRect).texture = DOT_ON if i == page % 4 else DOT_OFF


func go_page(new_page: int, dir: int) -> void:
	if _busy or new_page < 0 or new_page >= page_count:
		return
	_busy = true
	var t := create_tween().set_parallel(true)
	t.tween_property(grid, "position:x", -120.0 * float(dir), 0.12)
	t.tween_property(grid, "modulate:a", 0.0, 0.12)
	await t.finished
	page = new_page
	_fill_page()
	grid.position.x = 120.0 * float(dir)
	var t2 := create_tween().set_parallel(true)
	t2.tween_property(grid, "position:x", 0.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t2.tween_property(grid, "modulate:a", 1.0, 0.16)
	await t2.finished
	_busy = false


func _on_level_pressed(level: int, btn: LevelButton) -> void:
	if level > playable_count:
		btn.shake()
		AudioManager.play_collide()
		_show_toast("Level %d — Coming Soon!" % level)
		return
	if level > unlocked_level:
		btn.shake()
		AudioManager.play_collide()
		_show_toast("Level %d locked — complete Level %d first" % [level, unlocked_level])
		return
	AudioManager.play_click()
	GameManager.start_campaign_level(level)


func _show_toast(msg: String) -> void:
	toast.text = msg
	var t := create_tween()
	t.tween_property(toast, "modulate:a", 1.0, 0.10)
	t.tween_interval(1.2)
	t.tween_property(toast, "modulate:a", 0.0, 0.30)


func _input(e: InputEvent) -> void:
	if not visible:
		_swiping = false
		return
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := e as InputEventMouseButton
		if mb.pressed:
			_swipe_start = mb.position
			_swiping = true
		elif _swiping:
			_swiping = false
			var dx := mb.position.x - _swipe_start.x
			var dy := mb.position.y - _swipe_start.y
			if absf(dx) > 140.0 and absf(dy) < 120.0:
				var dir := -1 if dx > 0.0 else 1
				go_page(page + dir, dir)


func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	for i in range(s.length()):
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out
