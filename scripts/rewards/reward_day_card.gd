class_name RewardDayCard
extends Control

@export_range(1, 6) var day := 1

var state := "locked"


func _ready() -> void:
	$Day.text = "DAY %d" % day
	$Reward.text = RewardsCatalog.DAYS[day - 1].text
	$Icon.texture = load("res://assets/ui/rewards/icons/reward_day%d.png" % day)
	_place_reward_text()


## "claimed", "today" or "locked"
func set_state(new_state: String) -> void:
	state = new_state
	var today := state == "today"
	$Frame.visible = not today
	$TodayFrame.visible = today
	$TodayRibbon.visible = today
	$ClaimedStrip.visible = state == "claimed"
	_place_reward_text()


func _place_reward_text() -> void:
	var two_lines: bool = "\n" in $Reward.text
	var centre := 135.0 if state == "locked" else 124.0
	if two_lines:
		centre = 131.0 if state != "locked" else 135.0
	if state == "claimed" and two_lines:
		centre = 119.5
	$Reward.position.y = centre - $Reward.size.y * 0.5


func pop() -> void:
	pivot_offset = size * 0.5
	var t := create_tween()
	t.tween_property(self, "scale", Vector2.ONE * 1.12, 0.14).set_trans(Tween.TRANS_QUAD)
	t.tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
