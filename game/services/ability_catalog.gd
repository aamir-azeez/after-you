extends RefCounted
## Every pip ability, in one place: what each is, how rare, how long it rests
## after use at each level, and the back item a pip wears for it. Pure data
## plus readers: no saves, no server, no nodes. What a player owns and wears
## is the shop's store (services/ability_state.gd, read through
## services/ability_equip.gd); what the sim
## does with an ability is core/physical/abilities.gd.
##
## Fields of a row:
##   "id":       lower case, never changes once released (wardrobes, rooms
##               and recordings store it)
##   "code":     permanent whole number, 1 to CODE_MAX, one per ability; the
##               turn recording stores it, so it is never reused
##   "rarity":   a row of RARITIES
##   "cooldown": "unit" (a row of UNITS) and "levels", one rest per level,
##               level 1 first. "seconds": the sim time before it can be used
##               again. "turns": usable once every N of the player's turns
##               (3 = every 3rd turn, 1 = every turn)
##   "models":   the back item's model path per level, level 1 first; the
##               looks helper makes the files (a missing file draws nothing)
##   "stand_in": instead of "models" until its own are made: the ability whose
##               back item it wears (look_of)

const MAX_LEVEL := 3
const CODE_MAX := 255
const RARITIES: Array[String] = ["common", "epic", "special"]
const UNIT_SECONDS := "seconds"
const UNIT_TURNS := "turns"
const UNITS: Array[String] = [UNIT_SECONDS, UNIT_TURNS]

const SLEEP := "sleep"
const SWAP := "swap"
const THROW := "throw"
const LIFESAVER := "lifesaver"
const SQUIRTER := "squirter"
const FISHING_ROD := "fishingrod"
const YOYO := "yoyo"

## The second set of abilities (Squirter, Fishing rod, Yo-yo): their rules are in, their models are not. While this is
## false no shop shows them (for_sale) and this app never tells a server it reads them (reads_set), so no turn can use
## one. Turn it on with the models: from then on their rules are published and may not change under the same code.
const BACK_ITEMS_READY := false
const BACK_ITEMS: Array[String] = [SQUIRTER, FISHING_ROD, YOYO]
## The set of abilities an app reads: 1 is the four of 0.9.0, 2 adds BACK_ITEMS. A room plays with the lower set of its
## two phones (services/rooms_api.gd ABILITY_SET_HEADER), so an older app never meets a code it cannot read.
const FIRST_SET := 1
const BACK_ITEMS_SET := 2

const ROWS: Array[Dictionary] = [
	{"id": SLEEP, "code": 1, "rarity": "common",
		"cooldown": {"unit": UNIT_SECONDS, "levels": [30, 20, 12]},
		"models": ["res://assets/models/ability_sleep_1.glb", "res://assets/models/ability_sleep_2.glb", "res://assets/models/ability_sleep_3.glb"]},
	{"id": SWAP, "code": 2, "rarity": "epic",
		"cooldown": {"unit": UNIT_TURNS, "levels": [3, 2, 1]},
		"models": ["res://assets/models/ability_swap_1.glb", "res://assets/models/ability_swap_2.glb", "res://assets/models/ability_swap_3.glb"]},
	{"id": THROW, "code": 3, "rarity": "special",
		"cooldown": {"unit": UNIT_SECONDS, "levels": [150, 110, 75]},
		"models": ["res://assets/models/ability_throw_1.glb", "res://assets/models/ability_throw_2.glb", "res://assets/models/ability_throw_3.glb"]},
	{"id": LIFESAVER, "code": 4, "rarity": "epic",
		"cooldown": {"unit": UNIT_TURNS, "levels": [3, 2, 1]},
		"models": ["res://assets/models/ability_lifesaver_1.glb", "res://assets/models/ability_lifesaver_2.glb", "res://assets/models/ability_lifesaver_3.glb"]},
	{"id": SQUIRTER, "code": 6, "rarity": "common",
		"cooldown": {"unit": UNIT_SECONDS, "levels": [60, 45, 30]},
		"stand_in": THROW},
	{"id": FISHING_ROD, "code": 7, "rarity": "common",
		"cooldown": {"unit": UNIT_SECONDS, "levels": [60, 45, 30]},
		"stand_in": SWAP},
	{"id": YOYO, "code": 8, "rarity": "epic",
		"cooldown": {"unit": UNIT_TURNS, "levels": [3, 2, 1]},
		"stand_in": LIFESAVER},
]

## Every ability id, in catalog order.
static func ids() -> Array[String]:
	var out: Array[String] = []
	for row in ROWS:
		out.append(String(row["id"]))
	return out

## The abilities the shops may show, in catalog order: every one, less BACK_ITEMS until they are ready.
static func for_sale() -> Array[String]:
	return ids().filter(func(id: String) -> bool: return BACK_ITEMS_READY or id not in BACK_ITEMS)

## The set this app says it reads (FIRST_SET, BACK_ITEMS_SET).
static func reads_set() -> int:
	return BACK_ITEMS_SET if BACK_ITEMS_READY else FIRST_SET

## The set `id` belongs to: a room that reads a lower one plays without it.
static func set_of(id: String) -> int:
	return BACK_ITEMS_SET if id in BACK_ITEMS else FIRST_SET

static func has(id: String) -> bool:
	return not row(id).is_empty()

## The ability's row, or {}. Read-only.
static func row(id: String) -> Dictionary:
	for each in ROWS:
		if each["id"] == id:
			return each
	return {}

static func rarity(id: String) -> String:
	return String(row(id).get("rarity", ""))

## The permanent code the recording stores, or 0 for an unknown id.
static func code(id: String) -> int:
	return int(row(id).get("code", 0))

## Codes a record may name an ability by besides its own: Throw from 0.9.1 on
## (core/physical/abilities.gd THROW_ARC_CODE), so no ability may take 5.
const RECORD_ALIASES := {5: THROW}

## The id with this code (or a record alias of it), or "".
static func of_code(value: int) -> String:
	if RECORD_ALIASES.has(value): return String(RECORD_ALIASES[value])
	for each in ROWS:
		if int(each["code"]) == value:
			return String(each["id"])
	return ""

## Whether a level is a whole number from 1 to MAX_LEVEL.
static func valid_level(level: int) -> bool:
	return level >= 1 and level <= MAX_LEVEL

## Whether a use of `id` takes the item in the pip's hands (a press with empty hands is turned down on screen).
static func needs_item(id: String) -> bool:
	return id == THROW

## Whether a use of `id` is aimed (a power and a way, core/physical/abilities.gd): a cancelled aim costs the full rest.
static func aims(id: String) -> bool:
	return id == THROW or id == SQUIRTER

## Whether `id` works by itself and is never tapped.
static func automatic(id: String) -> bool:
	return id == LIFESAVER or id == YOYO

## Whether a use of `id` can change what the pips stand on, hold or press; the rest only show something.
static func changes_world(id: String) -> bool:
	return id == SWAP or id == THROW

## UNIT_SECONDS or UNIT_TURNS, or "" for an unknown id.
static func cooldown_unit(id: String) -> String:
	return String(row(id).get("cooldown", {}).get("unit", ""))

## The rest after a use at this level: seconds or turns (cooldown_unit), or 0
## for an unknown id or level.
static func cooldown(id: String, level: int) -> int:
	if not valid_level(level):
		return 0
	var levels: Array = row(id).get("cooldown", {}).get("levels", [])
	return int(levels[level - 1]) if levels.size() >= level else 0

## The ability whose back item `id` wears: its own, or its stand-in's until its models are made.
static func look_of(id: String) -> String:
	return String(row(id).get("stand_in", id))

## The back item's model path at this level, or "".
static func model_path(id: String, level: int) -> String:
	if not valid_level(level):
		return ""
	var models: Array = row(look_of(id)).get("models", [])
	return String(models[level - 1]) if models.size() >= level else ""
