extends RefCounted
## The player's own pip: its colour and what it wears. Every view of the
## player's own pip (kit/pip_avatar.gd with `own`) and the player's own slot in
## a room (presentation/slot_looks.gd) asks here, so the wardrobe plugs in at
## this one place. The look is the signed-in player's wardrobe
## (services/wardrobe.gd), cleaned like any outfit; the default look while the
## shop is off or nothing is worn.
const Look = preload("res://presentation/spirit_look.gd")
const Outfit = preload("res://services/outfit.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")

## The colour the player's own pip is drawn in outside a room.
static func color() -> Color:
	return Look.PEACH

## The player's wardrobe look alone, cleaned (services/outfit.gd): what is stored
## and sent (turn looks, equip, leaderboard and duel looks). The ability back item
## is not a wardrobe slot, so it never goes in here; it travels in each recording's
## ability header (presentation/slot_looks.gd puts it back on when a pip is drawn).
## Only released items: one the server no longer offers comes off the player's own pip,
## though another player's may still be drawn with it (Catalog.drawable).
static func wardrobe() -> Dictionary:
	return released(Outfit.from(Wardrobe.shared().active_look()))

## A cleaned look of the player's own with only the released items left on.
static func released(worn: Dictionary) -> Dictionary:
	var look := worn.duplicate()
	for slot: String in look.keys():
		if not Outfit.show_unreleased and not Catalog.released(str(look[slot])): look.erase(slot)
	return look

## What the player's own pip wears on this phone (services/outfit.gd): wardrobe()
## and, with the abilities on, the back item of the ability they wear
## (services/ability_equip.gd), so every pip view and room slot shows it from this
## one place. `kept` is the ability a level in play keeps (AbilityEquip.in_level), so its pips wear what its button
## and rules use; null reads what is worn now. Never stored or sent: use wardrobe() for that.
static func outfit(kept: Variant = null) -> Dictionary:
	return with_pack(wardrobe(), kept)

## `look` (an item alone on a tile, a buy sheet's outfit, the Wardrobe's big pip) with the back item
## of the ability the player wears, so every dressed view of the player's own pip carries the pack.
## A BACK already in `look` (a previewed ability) is kept. `kept` is as in outfit().
static func with_pack(look: Dictionary, kept: Variant = null) -> Dictionary:
	var result := look.duplicate()
	var worn: Dictionary = AbilityEquip.equipped() if kept == null else AbilityEquip.clean(kept)
	if not worn.is_empty() and not result.has(Outfit.BACK): result[Outfit.BACK] = Outfit.back_of(str(worn.id), int(worn.level))
	return result
