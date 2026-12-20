extends Node
## Manages the 5 special Challenge Modes with distinct rules, objectives, and rewards.

const CHALLENGES := [
	{
		"id": "limited_moves",
		"title": "Limited Moves",
		"description": "Clear the board within strict par + 2 moves.",
		"level_id": 6,
		"max_moves_bonus": 2,
		"time_limit": 0,
		"no_boosters": false,
		"require_par": false,
		"coin_reward": 60,
		"gem_reward": 1,
	},
	{
		"id": "time_attack",
		"title": "Time Attack",
		"description": "Beat the clock in a 35-second speed run!",
		"level_id": 7,
		"max_moves_bonus": -1,
		"time_limit": 35,
		"no_boosters": false,
		"require_par": false,
		"coin_reward": 75,
		"gem_reward": 2,
	},
	{
		"id": "expert_puzzle",
		"title": "Expert Puzzle",
		"description": "Solve a 6x6 board with pillars and layered blocks.",
		"level_id": 12,
		"max_moves_bonus": -1,
		"time_limit": 75,
		"no_boosters": false,
		"require_par": false,
		"coin_reward": 100,
		"gem_reward": 3,
	},
	{
		"id": "perfect_clear",
		"title": "Perfect Clear",
		"description": "Finish at or below par moves for 3-star mastery.",
		"level_id": 5,
		"max_moves_bonus": 0,
		"time_limit": 0,
		"no_boosters": false,
		"require_par": true,
		"coin_reward": 90,
		"gem_reward": 2,
	},
	{
		"id": "no_hint",
		"title": "No Hint Challenge",
		"description": "All boosters disabled. Pure skill under 60s.",
		"level_id": 10,
		"max_moves_bonus": -1,
		"time_limit": 60,
		"no_boosters": true,
		"require_par": false,
		"coin_reward": 85,
		"gem_reward": 2,
	},
]


func get_all_challenges() -> Array:
	return CHALLENGES


func get_challenge(challenge_id: String) -> Dictionary:
	for c in CHALLENGES:
		if c["id"] == challenge_id:
			return c
	return {}


func build_challenge_level(challenge_id: String) -> Dictionary:
	var cfg := get_challenge(challenge_id)
	if cfg.is_empty():
		return {}
	var lvl := LevelManager.get_level(int(cfg["level_id"]))
	if int(cfg["time_limit"]) > 0:
		lvl["time_limit"] = int(cfg["time_limit"])
	elif int(cfg["time_limit"]) == 0 and challenge_id in ["limited_moves", "perfect_clear"]:
		lvl["time_limit"] = 0
	return lvl


func check_completion(challenge_id: String, moves: int, par_moves: int) -> bool:
	var cfg := get_challenge(challenge_id)
	if cfg.is_empty():
		return false
	var bonus := int(cfg.get("max_moves_bonus", -1))
	if bonus >= 0 and moves > par_moves + bonus:
		return false
	if bool(cfg.get("require_par", false)) and moves > par_moves:
		return false
	return true


func record_challenge_win(challenge_id: String, moves: int, time_remaining: int) -> Dictionary:
	var cfg := get_challenge(challenge_id)
	if cfg.is_empty():
		return {}
	var records: Dictionary = SaveManager.data.get("challenge_records", {})
	var first_clear := not records.has(challenge_id)
	var prev: Dictionary = records.get(challenge_id, {})
	var prev_best: int = int(prev.get("best_moves", 9999))
	records[challenge_id] = {
		"completed": true,
		"best_moves": min(moves, prev_best),
		"best_time": max(time_remaining, int(prev.get("best_time", 0))),
	}
	SaveManager.data["challenge_records"] = records

	var coins := int(cfg["coin_reward"]) if first_clear else int(cfg["coin_reward"] / 3)
	var gems := int(cfg["gem_reward"]) if first_clear else 0
	SaveManager.add_coins(coins)
	if gems > 0:
		SaveManager.add_gems(gems)
	SaveManager.save_game()
	return {"coins": coins, "gems": gems, "first_clear": first_clear}
