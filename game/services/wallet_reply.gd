extends RefCounted
const Items = preload("res://services/items.gd")
## One answered wallet read (GET /v1/pollen) recorded in every store it feeds,
## the same way whichever client made it (services/pollen_client.gd,
## services/wardrobe_client.gd): the wallet (services/pollen_wallet.gd), the
## wardrobe while it is on (services/wardrobe.gd), the monthly grant
## (services/pollen_grant.gd), the Fruits (services/fruit_wallet.gd) and the
## duel energy meter (services/duel_energy.gd) and the abilities
## (services/ability_state.gd, `abilities` part and "ability" receipts) and the player level
## (services/player_level.gd, the `abilities.player_level` part) and the items (services/items.gd). Each
## store checks its own part, so a part that cannot be kept never stops the
## others: the server may have paid a monthly instalment inside this very read,
## and its card must still show.
## A null store is skipped. Returns {wallet, wardrobe, fruits}: whether each kept its part.
static func note(server: String, owner: String, data: Variant, wallet: RefCounted, wardrobe: RefCounted, grant: RefCounted, fruits: RefCounted, energy: RefCounted, abilities: RefCounted = null, levels: RefCounted = null) -> Dictionary:
	var kept_wallet: bool = wallet != null and wallet.note_wallet(server, owner, data)
	var kept_wardrobe: bool = wardrobe != null and wardrobe.note_view(server, owner, data)
	if grant != null: grant.note_view(server, owner, data)
	var kept_fruits: bool = fruits != null and fruits.note_view(server, owner, data)
	if energy != null: energy.note_view(server, owner, data)
	if abilities != null: abilities.note_view(server, owner, data)
	if levels != null: levels.note_view(server, owner, data)
	Items.shared().note_view(server, owner, data)
	return {"wallet": kept_wallet, "wardrobe": kept_wardrobe, "fruits": kept_fruits}

## One confirmed spend (POST /v1/pollen/spend) recorded the same way in every
## store it feeds: the pieces bought (wardrobe), the Pollen balance (`balance`,
## always Pollen, a convert's Pollen included) and, for a Fruit spend, the Fruit
## balance, the Sunshine turns left and a refill's energy meter. A null store is skipped.
static func note_spend(server: String, owner: String, receipt: Variant, wallet: RefCounted, wardrobe: RefCounted, fruits: RefCounted, energy: RefCounted, abilities: RefCounted = null) -> void:
	if not receipt is Dictionary: return
	Items.shared().note_spend(server, owner, receipt)
	if abilities != null: abilities.note_spend(server, owner, receipt)
	if wardrobe != null: wardrobe.note_spend(server, owner, receipt)
	if wallet != null: wallet.note_balance(server, owner, receipt.get("balance"))
	if fruits != null: fruits.note_spend(server, owner, receipt)
	if energy != null: energy.note_spend(server, owner, receipt)

## `receipt` without the numbers that were true only when it was made (the balances and the
## Sunshine turns left), for a receipt the server may be replaying: what it bought still counts.
static func without_balances(receipt: Dictionary) -> Dictionary:
	var kept := receipt.duplicate()
	for key: String in ["balance", "fruit_balance", "sunshine_left", "items"]: kept.erase(key)
	return kept

## A duel start or join reply (services/duels_client.gd, the friend and public
## routes alike): the requesting player's energy meter after the spend.
static func note_duel(server: String, owner: String, data: Variant, energy: RefCounted) -> void:
	if energy != null: energy.note_duel(server, owner, data)
