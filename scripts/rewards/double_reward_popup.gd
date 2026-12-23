class_name DoubleRewardPopup
extends Control
## "Double Reward?" confirmation shown after CLAIM. It only reports the choice.

signal single_chosen
signal double_chosen
signal dismissed

const PressFx := preload("res://scripts/rewards/press_fx.gd")
const ART := "res://assets/ui/rewards/icons/"

var _tween: Tween


func _ready() -> void:
	for button: Button in [%Double, %Single, %CloseConfirm]:
		PressFx.attach(button)
	%Double.pressed.connect(func(): double_chosen.emit())
	%Single.pressed.connect(func(): single_chosen.emit())
	%CloseConfirm.pressed.connect(func(): dismissed.emit())
	hide()


func open(day: int) -> void:
	var path := ART + "reward_day%d.png" % day
	if day == 3:
		path = ART + "double_day3.png"
	elif day == 7:
		path = ART + "chest.png"
	%DoubleArt.texture = load(path)
	var text := RewardsCatalog.describe(day, 2)
	%DoubleText.text = text
	%DoubleText.add_theme_font_size_override("font_size", 22 if text.length() <= 28 else 18)
	set_busy(false)
	%Message.text = ""
	show()
	if _tween:
		_tween.kill()
	var card: Control = $Card
	card.scale = Vector2.ONE * 0.8
	modulate.a = 0.0
	_tween = create_tween().set_parallel()
	_tween.tween_property(card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate:a", 1.0, 0.15)


## While the ad is running neither claim button can be pressed.
func set_busy(busy: bool) -> void:
	%Double.disabled = busy
	%Single.disabled = busy


func show_message(text: String) -> void:
	%Message.text = text
