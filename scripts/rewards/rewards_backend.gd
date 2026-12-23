class_name RewardsBackend
extends Node
## Contract between the popup and the game. The popup stores no progress or balances.
## Override these in the main project and forward them to the existing reward and ad systems.

## Emit after any change to streak, balances or claim state.
signal state_changed
## Emit when the 2X ad flow ends. ok = true only if the reward was earned AND granted.
signal double_claim_finished(ok: bool, message: String)


func get_coins() -> int:
	return 0

func get_gems() -> int:
	return 0

## Today's position in the cycle, 1 to 7.
func get_current_day() -> int:
	return 1

## True while today's reward has not been claimed.
func is_claimable() -> bool:
	return false

func seconds_until_next() -> int:
	return 0

## Grants today's reward once, at 1X. Returns {"ok": bool, "message": String}
func claim() -> Dictionary:
	return {"ok": false, "message": "Rewards are not connected"}

## Show a rewarded ad. Grant today's reward at 2X only in the SDK's reward-earned callback,
## then emit double_claim_finished.
func request_double_claim() -> void:
	double_claim_finished.emit(false, "Ads are not configured")
