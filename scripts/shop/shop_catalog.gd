class_name ShopCatalog
extends RefCounted
## Every price and reward shown in the shop. Change values here only.

const THEMES := {
	"jaipur_terracotta": {"name": "Jaipur Terracotta", "currency": "coins", "price": 800},
	"ceramic_rangoli": {"name": "Ceramic Rangoli", "currency": "coins", "price": 1200},
	"slate_minimal": {"name": "Slate Minimal", "currency": "diamonds", "price": 15},
}
const BOOSTERS := {
	"hammer": {"name": "Hammer", "price": 200},
	"freeze_timer": {"name": "Freeze Timer", "price": 150},
	"smart_hint": {"name": "Smart Hint", "price": 100},
	"swap": {"name": "Swap", "price": 120},
}
## The price string is a fallback; production should show the Play Console price.
const NO_ADS := {
	"product_id": "glydo_no_ads_bundle",
	"fallback_price": "₹249",
	"coins": 500,
	"boosters": {"hammer": 1, "smart_hint": 1},
}
const DAILY_GIFT_COINS := 100
