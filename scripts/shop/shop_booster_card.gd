class_name ShopBoosterCard
extends Button

signal chosen(booster_id: String)

const PressFx := preload("res://scripts/shop/press_fx.gd")

@export var booster_id := ""

@onready var _badge: Panel = $Count
@onready var _badge_text: Label = $Count/Text
@onready var _icon: TextureRect = $Icon


func _ready() -> void:
	PressFx.attach(self)
	pressed.connect(func(): chosen.emit(booster_id))


func set_count(count: int) -> void:
	_badge.visible = count > 0
	_badge_text.text = "x%d" % count


func play_bought() -> void:
	_icon.pivot_offset = _icon.size * 0.5
	var t := create_tween()
	t.tween_property(_icon, "scale", Vector2.ONE * 1.3, 0.12).set_trans(Tween.TRANS_BACK)
	t.tween_property(_icon, "scale", Vector2.ONE, 0.25)
