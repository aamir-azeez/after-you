extends RefCounted
## The ability the player's own pip wears into a level: {"id", "level"} or {}.
## The live turn (presentation/relay_preview.gd) and the HUD ask only here, so
## the shop plugs in at this one place. The answer is the shop's store,
## services/ability_state.gd, through its `shared().equipped()`, cleaned
## against services/ability_catalog.gd; {} while it wears nothing or the
## server does not sell abilities (ABILITIES_ENABLED off). Tests install their own answer with use_source.
const Catalog = preload("res://services/ability_catalog.gd")
const AbilityState = preload("res://services/ability_state.gd")

static var _source := Callable()

## What the player's own pip wears now: {"id", "level"} or {}.
static func equipped() -> Dictionary:
	return clean(_source.call() if _source.is_valid() else AbilityState.shared().equipped())

## What the player's pip wears for the whole of level `key` (a chapter and its room, or its solo run): the
## ability worn when the level started, kept through every stage and turn, {"id", "level"} or {}. Wear and Take
## off change the next level's, never one in play (services/ability_state.gd level_worn).
static func in_level(key: String) -> Dictionary:
	return clean(AbilityState.shared().level_worn(key, equipped()))

## True once each time what is worn differs from what level `key` keeps (and the level has kept one): the moment to say
## "Your new ability will be equipped when you start a new game" (services/ability_state.gd take_change_note).
static func change_note_due(key: String) -> bool:
	in_level(key)
	return AbilityState.shared().take_change_note(key, str(equipped().get("id", "")))

## Level `key` is not begun, finished or started over: its next in_level() takes what is worn then.
static func release_level(key: String) -> void:
	AbilityState.shared().release_level(key)

## Installs `source` (returns a worn value) in place of the shop's store (tests),
## or clears it with Callable().
static func use_source(source: Callable) -> void:
	_source = source

## `value` as {"id": a catalog id, "level": 1 to MAX_LEVEL}, or {}.
static func clean(value: Variant) -> Dictionary:
	if not value is Dictionary or not value.get("id") is String or not Catalog.has(str(value.id)): return {}
	var level: Variant = value.get("level", 1)
	if not typeof(level) in [TYPE_INT, TYPE_FLOAT] or not Catalog.valid_level(int(level)) or float(level) != floor(float(level)): return {}
	return {"id": str(value.id), "level": int(level)}
