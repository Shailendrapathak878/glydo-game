class_name ShopThemeCard
extends Button

signal chosen(theme_id: String)

const PressFx := preload("res://scripts/shop/press_fx.gd")
const GREEN := preload("res://assets/ui/shop/buttons/green_small.png")

@export var theme_id := ""

@onready var _price_bg: TextureRect = $Price
@onready var _icon: TextureRect = $Price/Icon
@onready var _text: Label = $Price/Text
@onready var _selected: TextureRect = $Selected

var state := "locked"
var _locked_texture: Texture2D
var _locked_text_x := 0.0


func _ready() -> void:
	_locked_texture = _price_bg.texture
	_locked_text_x = _text.position.x
	PressFx.attach(self)
	pressed.connect(func(): chosen.emit(theme_id))


func set_state(new_state: String) -> void:
	state = new_state
	var locked := state == "locked"
	_selected.visible = state == "selected"
	_icon.visible = locked
	_price_bg.texture = _locked_texture if locked else GREEN
	_text.position.x = _locked_text_x if locked else 0.0
	_text.size.x = 72.0 if locked else _price_bg.size.x
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if locked else HORIZONTAL_ALIGNMENT_CENTER
	match state:
		"locked": _text.text = str(ShopCatalog.THEMES[theme_id].price)
		"owned": _text.text = "SELECT"
		"selected": _text.text = "✓ IN USE"


func play_unlock() -> void:
	var flash := create_tween()
	modulate = Color(2.2, 2.0, 1.4)
	flash.tween_property(self, "modulate", Color.WHITE, 0.6)
