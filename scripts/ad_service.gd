extends Node
## Ad service abstraction with mock rewarded ad callbacks for development.
## Ready to be swapped for a Google AdMob Godot Android plugin in production.

signal rewarded_ad_completed(reward_type: String, success: bool)

var is_mock_mode: bool = true


func show_rewarded_ad(reward_type: String, callback: Callable) -> void:
	if is_mock_mode:
		# Simulate brief rewarded ad completion without blocking tests
		if get_tree() != null:
			var timer := get_tree().create_timer(0.15)
			timer.timeout.connect(func() -> void:
				rewarded_ad_completed.emit(reward_type, true)
				if callback.is_valid():
					callback.call(true)
			)
		else:
			rewarded_ad_completed.emit(reward_type, true)
			if callback.is_valid():
				callback.call(true)
