class_name RewardsCatalog
extends RefCounted
## The seven-day reward table. Change text and amounts here only.

const DAYS := [
	{"text": "100 Coins", "coins": 100},
	{"text": "1 Freeze", "boosters": {"freeze_timer": 1}},
	{"text": "250 Coins\n+ 5 Gems", "coins": 250, "gems": 5},
	{"text": "1 Hammer", "boosters": {"hammer": 1}},
	{"text": "1 Swap +\n150 Coins", "coins": 150, "boosters": {"swap": 1}},
	{"text": "1 Hint +\n10 Gems", "gems": 10, "boosters": {"smart_hint": 1}},
	{"text": "500 Coins + Special Theme", "coins": 500, "theme": "special_theme"},
]

const BOOSTER_NAMES := {"freeze_timer": "Freeze", "hammer": "Hammer", "swap": "Swap", "smart_hint": "Hint"}


## What the player receives for a day at a multiplier. A theme is never doubled.
static func scaled(day: int, multiplier: int) -> Dictionary:
	var source: Dictionary = DAYS[day - 1]
	var out := {"coins": source.get("coins", 0) * multiplier, "gems": source.get("gems", 0) * multiplier, "boosters": {}, "theme": source.get("theme", "")}
	for id in source.get("boosters", {}):
		out.boosters[id] = source.boosters[id] * multiplier
	return out


static func describe(day: int, multiplier: int) -> String:
	var reward := scaled(day, multiplier)
	var parts: PackedStringArray = []
	for id in reward.boosters:
		parts.append("%d %s" % [reward.boosters[id], BOOSTER_NAMES[id]])
	if reward.coins > 0:
		parts.append("%d Coins" % reward.coins)
	if reward.gems > 0:
		parts.append("%d Gems" % reward.gems)
	if reward.theme != "":
		parts.append("Special Theme")
	return " + ".join(parts) + "!"
