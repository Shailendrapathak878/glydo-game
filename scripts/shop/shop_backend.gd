class_name ShopBackend
extends Node
## Contract between the shop UI and the game. The UI never stores balances itself.
## Extend this once in the main project and forward each call to the existing systems.
## The base class is deliberately inert: it owns nothing and grants nothing.

enum Status { SUCCESS, PENDING, CANCELLED, FAILED, UNAVAILABLE }

## Emit after any balance, inventory, theme or entitlement change.
signal state_changed
## Emit when a real-money purchase or restore resolves.
signal purchase_finished(status: Status, message: String)
## Emit when the rewarded-ad flow resolves.
signal gift_finished(status: Status, message: String)


func get_coins() -> int:
	return 0

func get_diamonds() -> int:
	return 0

func get_booster_count(_id: String) -> int:
	return 0

func owns_theme(_id: String) -> bool:
	return false

func get_selected_theme() -> String:
	return ""

func has_no_ads() -> bool:
	return false

func is_daily_gift_available() -> bool:
	return false

func seconds_until_next_gift() -> int:
	return 0

## Returns {"ok": bool, "message": String}
func purchase_theme(_id: String) -> Dictionary:
	return {"ok": false, "message": "Shop is not connected"}

func select_theme(_id: String) -> bool:
	return false

## Returns {"ok": bool, "message": String}
func purchase_booster(_id: String) -> Dictionary:
	return {"ok": false, "message": "Shop is not connected"}

func request_no_ads_purchase() -> void:
	purchase_finished.emit(Status.UNAVAILABLE, "Billing is not configured")

func restore_purchases() -> void:
	purchase_finished.emit(Status.UNAVAILABLE, "Billing is not configured")

func request_daily_gift() -> void:
	gift_finished.emit(Status.UNAVAILABLE, "Rewarded ads are not configured")
