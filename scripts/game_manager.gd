extends Node
## Central game flow, mode state, and Android lifecycle/back-button handler.

signal screen_changed(screen_name: String)

var current_screen: String = "home"
var current_mode: String = "campaign" # "campaign", "daily", "challenge"
var active_level_id: int = 1
var active_challenge_id: String = ""
var active_level_data: Dictionary = {}

var main_node: Node = null


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_button()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		if current_screen == "game" and main_node != null and main_node.has_method("pause_active_game"):
			main_node.pause_active_game()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		SaveManager.save_game()
		get_tree().quit()


func _handle_back_button() -> void:
	if main_node != null and main_node.has_method("close_settings_if_open") and main_node.close_settings_if_open():
		return
	if main_node != null and main_node.has_method("close_profile_if_open") and main_node.close_profile_if_open():
		return
	if main_node != null and main_node.has_method("close_shop_if_open") and main_node.close_shop_if_open():
		return
	if main_node != null and main_node.has_method("close_progress_if_open") and main_node.close_progress_if_open():
		return
	if main_node != null and main_node.has_method("close_daily_rewards_if_open") and main_node.close_daily_rewards_if_open():
		return
	if main_node != null and main_node.has_method("close_leaderboard_if_open") and main_node.close_leaderboard_if_open():
		return
	if current_screen == "game":
		if main_node != null and main_node.has_method("toggle_pause"):
			main_node.toggle_pause()
	elif current_screen != "home":
		go_home()
	else:
		SaveManager.save_game()
		get_tree().quit()


func register_main(node: Node) -> void:
	main_node = node


func go_home() -> void:
	current_screen = "home"
	screen_changed.emit("home")


func go_level_select() -> void:
	current_screen = "level_select"
	screen_changed.emit("level_select")


func go_levels_grid() -> void:
	current_screen = "levels_grid"
	screen_changed.emit("levels_grid")


func start_campaign_level(level_id: int) -> void:
	current_mode = "campaign"
	active_level_id = level_id
	active_challenge_id = ""
	active_level_data = LevelManager.get_level(level_id)
	current_screen = "game"
	screen_changed.emit("game")


func start_daily_challenge() -> void:
	current_mode = "daily"
	active_level_id = 9000
	active_challenge_id = ""
	active_level_data = DailyChallenge.get_daily_puzzle()
	current_screen = "game"
	screen_changed.emit("game")


func start_challenge_mode(challenge_id: String) -> void:
	current_mode = "challenge"
	active_challenge_id = challenge_id
	active_level_data = ChallengeManager.build_challenge_level(challenge_id)
	active_level_id = int(active_level_data.get("id", 1))
	current_screen = "game"
	screen_changed.emit("game")
