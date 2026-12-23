class_name ProgressData
extends RefCounted
## Plain data holders used by the Progress screen. Fill them from the game's real systems
## inside ProgressRepository (the only file that knows where the data lives).

class Player:
	var name := "Player"
	var rank := 3
	var xp := 750
	var xp_needed := 1000
	var levels_done := 28
	var levels_total := 100
	var streak_days := 5
	var perfect_clears := 14

class Achievement:
	var id := ""
	var title := ""
	var icon := ""          # file name under assets/ui/progress/achievements/
	var progress := 0
	var goal := 1
	var reward_type := "coins"   # "coins" or "gift"
	var reward_amount := 0
	var claimed := false
	func is_complete() -> bool: return progress >= goal
	func is_claimable() -> bool: return is_complete() and not claimed

class Chapter:
	enum State { COMPLETED, CURRENT, LOCKED }
	var id := ""
	var title := ""
	var art := ""
	var state := State.LOCKED
