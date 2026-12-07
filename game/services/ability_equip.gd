extends RefCounted
## The ability the player's own pip wears into a level: {"id", "level"} or {}.
## The live turn (presentation/relay_preview.gd) and the HUD ask only here, so
## the shop plugs in at this one place. The answer is the shop's store,
## services/ability_state.gd, through its `shared().equipped()`, cleaned
## against services/ability_catalog.gd; {} while the store is not there yet or
## wears nothing. Tests install their own answer with use_source.
const Catalog = preload("res://services/ability_catalog.gd")
const STATE_PATH := "res://services/ability_state.gd"

static var _source := Callable()

## What the player's own pip wears now: {"id", "level"} or {}.
static func equipped() -> Dictionary:
	return clean(_source.call() if _source.is_valid() else _from_state())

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

static func _from_state() -> Variant:
	if not ResourceLoader.exists(STATE_PATH): return {}
	var state: Variant = load(STATE_PATH)
	if not state is GDScript or not state.has_method("shared"): return {}
	var store: Variant = state.shared()
	return store.equipped() if store is Object and store.has_method("equipped") else {}
