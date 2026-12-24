extends RefCounted
## What a pip wears: one item id per slot (content/cosmetics/index.gd SLOTS),
## as a Dictionary {slot: id} holding only the slots that are filled. {} is
## the default look. Pure rules, so a wardrobe, a room's look or a test can
## build one from anything and get the same answer.
##
## from() is the only way in: it keeps one item per known slot, and drops a
## slot it does not know, an id that is unknown, worn in another slot or held
## back, and anything not a String. An item this build has the model for is
## drawn whether or not it is released here (Catalog.drawable): released only
## decides what the shop sells and what can be equipped. SpiritVisual.wear() cleans every
## outfit this way, so no pip ever shows an item held back or unknown, whatever source
## its outfit came from.
## digest() is a short stable key for caches (kit/pip_snapshots.gd).
const Catalog = preload("res://services/cosmetic_catalog.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")

const EMPTY := {}

## The key of the ability back item an outfit may carry besides its slots:
## "<ability id>:<level>" (back_of), the item a pip wears on its back for its
## ability (presentation/pip_wear/ability_back.gd). It is not a cosmetic slot:
## nothing sells, owns or releases it here, so from() keeps any valid one.
const BACK := "back"

## Development and tests only (tests/capture_pip_wear.gd, the pip suites):
## true lets unreleased items be worn everywhere. Never set by the game.
static var show_unreleased := false

## A clean outfit from any value. With `unreleased` (or show_unreleased),
## items not offered yet are kept.
static func from(value: Variant, unreleased: bool = false) -> Dictionary:
	var result: Dictionary = {}
	if not value is Dictionary: return result
	for slot: String in Catalog.slots():
		var id: Variant = value.get(slot)
		if not id is String and not id is StringName: continue
		var key := str(id)
		if Catalog.slot(key) != slot: continue
		if not unreleased and not show_unreleased and not Catalog.drawable(key): continue
		result[slot] = key
	var back: Variant = value.get(BACK)
	if (back is String or back is StringName) and not back_ability(str(back)).is_empty(): result[BACK] = str(back)
	return result

## The BACK value for `ability` at `level` ("" for an unknown ability or level).
static func back_of(ability: String, level: int) -> String:
	if not AbilityCatalog.has(ability) or not AbilityCatalog.valid_level(level): return ""
	return "%s:%d" % [ability, level]

## The ability id a BACK value names, or "" when it is not a valid one.
static func back_ability(back: String) -> String:
	var bits := back.split(":")
	if bits.size() != 2 or not bits[1].is_valid_int(): return ""
	return bits[0] if back_of(bits[0], int(bits[1])) == back else ""

## The level a BACK value names, or 0 when it is not a valid one.
static func back_level(back: String) -> int:
	return int(back.split(":")[1]) if not back_ability(back).is_empty() else 0

## Whether `value` wears an ability back item and nothing else: an item card's pip for an ability pack
## (presentation/kit/pip_avatar.gd turns such a pip to show its back).
static func back_only(value: Variant) -> bool:
	var clean := from(value, true)
	return clean.size() == 1 and clean.has(BACK)

## One item, alone in its slot ({} when it can't be worn).
static func of(id: String, unreleased: bool = false) -> Dictionary:
	return from({Catalog.slot(id): id}, unreleased)

static func is_empty(outfit: Dictionary) -> bool:
	return outfit.is_empty()

## The worn ids in slot order.
static func items(outfit: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for slot: String in Catalog.slots():
		if outfit.has(slot): result.append(str(outfit[slot]))
	return result

## A stable key covering every slot: "hat=daisy;body=;leaf=". Equal outfits
## give equal keys, whatever order their entries were made in.
static func digest(outfit: Dictionary) -> String:
	var parts: PackedStringArray = []
	for slot: String in Catalog.slots():
		parts.append("%s=%s" % [slot, str(outfit.get(slot, ""))])
	# Only a pip with an ability back item adds to the key, so every other key is as it was.
	if outfit.has(BACK): parts.append("%s=%s" % [BACK, str(outfit[BACK])])
	return ";".join(parts)

## Whether any worn item's look moves on its own.
static func moving(outfit: Dictionary) -> bool:
	for id: String in items(outfit):
		if Catalog.moving(id): return true
	return false

## Whether any worn item lies round the feet where the pip is drawn
## (`place`, presentation/pip_outfit.gd PLACES): the pip views pull back to it.
static func low(outfit: Dictionary, place: StringName = &"studio") -> bool:
	for id: String in items(outfit):
		if Catalog.low(id) and Catalog.shows_in(id, place): return true
	return false

## Whether any worn item hangs out past the head's far side in the pip views.
static func wide(outfit: Dictionary) -> bool:
	for id: String in items(outfit):
		if Catalog.wide(id): return true
	return false

## Whether any worn item shows only in some places (a still picture of it
## depends on where it is drawn).
static func place_bound(outfit: Dictionary) -> bool:
	for id: String in items(outfit):
		if not Catalog.places(id).is_empty(): return true
	return false

## The fixed cue of the worn Bell sound item (services/sound_cues.gd), or ""
## for none: what the player's result screen plays once.
static func bell_sound(outfit: Dictionary) -> String:
	return Catalog.sound(str(outfit.get("bell_sound", "")))

