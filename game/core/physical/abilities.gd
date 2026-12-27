extends RefCounted
## The rules of the pip abilities (services/ability_catalog.gd), shared by the
## runtime and its facades. Open turns only (runtime.gd _open_turns): a pip
## wears one ability, and every use is a recorded input, so live play, the
## friend's replay, memories, checks and duels all play it the same.
##
## Inputs (runtime.gd _tick), beside move_x, move_z and interact:
##   "worn":    {"id", "level"}: the live pip's ability, at its turn's tick 0
##              only (any other tick ignores it)
##   "ability": a use of the worn ability: [] for sleep and swap, and
##              [power, dir] for throw (power 0 to 100, dir whole degrees 0 to
##              359, 0 along +x and 90 along +z, the pip's facing plus the aim),
##              and [] for a throw's aim backed out of: nothing flies, the item
##              stays held, and the full rest starts as for a throw (a record's
##              use with no numbers, just its tick); squirter aims and cancels
##              just the same, and the fishing rod casts with []
## A use the rules refuse (resting, nothing held, not worn this turn) does
## nothing and is not recorded. A live pip that wears nothing at its tick 0
## takes its ability off, rest and all.
##
## The record keeps them in one optional header key, RECORD_KEY, present only
## when the live pip wore an ability: {"code": the catalog code, "level",
## "uses": the uses it made as one string (header())}. expand_frames puts them
## back on the frames, so every replay path gets them with no change.
##
## The world state (runtime.gd _abilities, saved with the world and hashed only
## when someone wears one) is per slot: STATE_KEYS. "cool": ticks left before a
## seconds ability is ready, counted in world ticks. "ready": the first own
## turn a turns ability may be used again (a pip's own turns are every other
## turn number, so N turns on is 2N numbers on). "armed": a swap waits for the
## hand-over. "safe": where a lifesaver pops the pip back to.
## Some abilities add a key of their own, so every other ability's hash stays:
## squirter "shot" (the water in the air), the fishing rod "cast" (the line out),
## the yo-yo "item" (the last item it held and where it stood) and "hold" (the way
## its pip was walking when it was pulled back).
## A stage starts with nothing worn: its checkpoint carries no abilities.
const Catalog = preload("res://services/ability_catalog.gd")

const RECORD_KEY := "ability"
## Throw by build: a record from 0.9.0 names Throw by the catalog's own code (3) and its
## throws fly that build's flight (simulation.gd _published_flight); from 0.9.1 on a record
## names it THROW_ARC_CODE (the catalog reads both as Throw) and its throws fly throw_arc.
## expand_frames marks a 0.9.0 record's worn ({FLIGHT: PUBLISHED_FLIGHT}) and each of its
## throws (a third arg, PUBLISHED_FLIGHT), so its turn replays, hands off mid-turn and proves
## exactly as it was played, and played again it records the same header (header()).
## A live pip never sends either mark: it always throws the current flight.
const THROW_ARC_CODE := 5
const FLIGHT := "flight"
const PUBLISHED_FLIGHT := 1
const WORN := "worn"
const USE := "ability"
const STATE_KEYS := ["id", "level", "cool", "ready", "armed", "safe"]
const TICK_RATE := 30
## How long a Sleep doze lasts, in seconds (presentation/memory_wait.gd), unless a tap wakes it first.
const SLEEP_SECONDS := 10.0
## Throw: how far (cm) the item flies at power 0 and at power 100, and the
## half width (degrees) of the aim cone either side of the pip's facing.
const THROW_MIN_CM := 80
const THROW_MAX_CM := 480
const THROW_CONE_DEG := 35
## Throw: ticks in the air, from its length; never fewer than THROW_MIN_TICKS.
const THROW_CM_A_TICK := 16
const THROW_MIN_TICKS := 12
## Throw: how much further (cm) than its ring an item spot catches a throw.
const THROW_SPOT_SLACK_CM := 20
## Squirter: how near (cm) the other pip stands to where the water lands to get soaked, and how far off in height.
const SPLASH_CM := 60
const SPLASH_RISE_CM := 60
## Fishing rod: how far (cm) past the pip the line goes in and how long (ticks) it reels.
const CAST_CM := 110
const REEL_TICKS := 60
## The one list of what it brings up, by number: each {id, said (the toast's words), pollen}. The server prices a catch
## from the same file (backend/src/pollen/fishing.ts).
const CATCHES_PATH := "res://content/fishing_catches.json"
static var _catches: Array = []
## Why a tap on the worn ability is turned down (runtime.gd ability_refusal), each with its own words.
const RESTING := &"resting"
const ARMED := &"armed"
const AUTOMATIC := &"automatic"
const HANDS_EMPTY := &"hands_empty"
const HANDS_FULL := &"hands_full"
const NO_EDGE := &"no_edge"
## Throw: the wind-up the screens show before a recorded throw (ticks of charge,
## then of aim). Only the use is recorded, so the sweep is read back from it.
const WIND_CHARGE_TICKS := 24
const WIND_AIM_TICKS := 15
## sin of 0 to 90 whole degrees in thousandths: integers, so every device lands
## a throw on the same cm.
const SIN_MILLI := [0, 17, 35, 52, 70, 87, 105, 122, 139, 156, 174, 191, 208, 225, 242, 259, 276, 292, 309, 326, 342, 358, 375, 391, 407, 423, 438, 454, 469, 485, 500, 515, 530, 545, 559, 574, 588, 602, 616, 629, 643, 656, 669, 682, 695, 707, 719, 731, 743, 755, 766, 777, 788, 799, 809, 819, 829, 839, 848, 857, 866, 875, 883, 891, 899, 906, 914, 921, 927, 934, 940, 946, 951, 956, 961, 966, 970, 974, 978, 982, 985, 988, 990, 993, 995, 996, 998, 999, 999, 1000, 1000]

## Whether `value` is a worn input: {"id": a catalog id, "level": 1 to 3}.
static func valid_worn(value: Variant) -> bool:
	if not value is Dictionary or not value.get("id") is String: return false
	if value.size() != 2 and not (value.size() == 3 and str(value.id) == Catalog.THROW and value.get(FLIGHT) is int and int(value.get(FLIGHT)) == PUBLISHED_FLIGHT): return false
	return Catalog.has(str(value.id)) and _whole(value.get("level"), 1, Catalog.MAX_LEVEL)

## Whether `value` is a use input: [] or [power, dir].
static func valid_use(value: Variant) -> bool:
	if not value is Array: return false
	if value.is_empty(): return true
	return (value.size() == 2 or value.size() == 3 and _whole(value[2], PUBLISHED_FLIGHT, PUBLISHED_FLIGHT)) and _whole(value[0], 0, 100) and _whole(value[1], 0, 359)

## A use input as whole numbers.
static func use_args(value: Array) -> Array:
	return value.map(func(each: Variant) -> int: return int(each))

## A slot's state on putting on `id` at `level`, standing at `player`.
static func fresh(id: String, level: int, player: Dictionary) -> Dictionary:
	var state := {"id": id, "level": level, "cool": 0, "ready": 0, "armed": false, "safe": _footing(player)}
	if id == Catalog.YOYO: state.merge({"item": {}, "hold": []})
	return state

## `state` after its pip puts on `id` at `level` at its turn's start: the same
## ability keeps its rest (a new level changes only the next rest); another
## starts ready.
static func wear(state: Dictionary, id: String, level: int, player: Dictionary) -> Dictionary:
	if state.is_empty() or str(state.id) != id: return fresh(id, level, player)
	var kept := state.duplicate(true)
	kept.level = level
	return kept

## Whether `state`'s ability may be used now, in its pip's own turn `own_turn`.
static func ready(state: Dictionary, own_turn: int) -> bool:
	if state.is_empty() or bool(state.armed): return false
	if Catalog.cooldown_unit(str(state.id)) == Catalog.UNIT_TURNS: return own_turn >= int(state.ready)
	return int(state.cool) <= 0

## `state` after a use in own turn `own_turn`: rests by its level.
static func spend(state: Dictionary, own_turn: int) -> void:
	var rest := Catalog.cooldown(str(state.id), int(state.level))
	if Catalog.cooldown_unit(str(state.id)) == Catalog.UNIT_TURNS: state.ready = own_turn + 2 * rest
	else: state.cool = rest * TICK_RATE

## What the HUD shows for `state` in own turn `own_turn`: 0 when ready, up to 1
## just used (seconds: the rest left; turns: 1 until its turn comes).
static func resting(state: Dictionary, own_turn: int) -> float:
	if state.is_empty(): return 0.0
	if bool(state.armed): return 1.0
	if Catalog.cooldown_unit(str(state.id)) == Catalog.UNIT_TURNS: return 0.0 if own_turn >= int(state.ready) else 1.0
	var whole := Catalog.cooldown(str(state.id), int(state.level)) * TICK_RATE
	return clampf(float(state.cool) / float(maxi(1, whole)), 0.0, 1.0)

## Where `player` counts as safe ground for a lifesaver: an island, standing, not mid hop or about to jump; else {}.
static func safe_spot(level: Dictionary, player: Dictionary) -> Dictionary:
	if player.has("hop") or player.has("air"): return {}
	var surface := str(player.get("surface_id", ""))
	return _footing(player) if level.get("islands", []).any(func(island: Dictionary) -> bool: return str(island.id) == surface) else {}

static func _footing(player: Dictionary) -> Dictionary:
	var spot := player.duplicate(true)
	spot.erase("hop")
	return spot

## Yo-yo: `frame` as its pip walks it. Pulled back, it stays put while the stick still points the way it was going
## (within 60 degrees of "hold"), so a held stick never walks it straight back onto the crossing.
static func held_back(state: Dictionary, frame: Dictionary) -> Dictionary:
	var hold: Array = state.get("hold", [])
	if hold.is_empty(): return frame
	var x := int(frame.x)
	var z := int(frame.z)
	var along := x * int(hold[0]) + z * int(hold[1])
	if along <= 0 or 4 * along * along <= (x * x + z * z) * (int(hold[0]) * int(hold[0]) + int(hold[1]) * int(hold[1])):
		state.hold = []
		return frame
	return frame.merged({"x": 0, "z": 0}, true)

## Squirter: whether water landing at `touch` ({x, z, height}) soaks `player`.
static func splashes(touch: Dictionary, player: Dictionary) -> bool:
	return absi(int(player.height) - int(touch.height)) <= SPLASH_RISE_CM and Vector2i(int(player.x), int(player.z)).distance_squared_to(Vector2i(int(touch.x), int(touch.z))) <= SPLASH_CM * SPLASH_CM

static func catches() -> Array:
	if _catches.is_empty(): _catches = JSON.parse_string(FileAccess.get_file_as_string(CATCHES_PATH)).catches
	return _catches

## Fishing rod: what a cast on `turn_tick` of `slot`'s own turn brings up, a number in catches(). From the record alone, so
## the friend's replay shows the same and the server (backend/src/pollen/fishing.ts catchOf) pays for the same.
static func catch_of(checkpoint_hash: String, slot: String, turn_tick: int) -> int:
	return (checkpoint_hash.substr(0, 6).hex_to_int() + turn_tick * 7 + (5 if slot == "p1" else 0)) % catches().size()

## Throw: where an item thrown from (x, z) at `power` toward `dir` comes down.
static func throw_target(x: int, z: int, power: int, dir: int) -> Vector2i:
	var reach := throw_reach(power)
	return Vector2i(x + reach * cos_milli(dir) / 1000, z + reach * sin_milli(dir) / 1000)

static func throw_reach(power: int) -> int:
	return THROW_MIN_CM + (THROW_MAX_CM - THROW_MIN_CM) * clampi(power, 0, 100) / 100

static func throw_ticks(power: int) -> int:
	return maxi(THROW_MIN_TICKS, throw_reach(power) / THROW_CM_A_TICK)

## The Throw's wind-up a pip shows when `next_tick` is the next frame of `frames`
## to play: {} when no recorded throw is due within the wind-up, else {"phase":
## "charge" (the ring fills, "fill" 0 to 1, up to the recorded power) or "aim" (the
## arrow points at the recorded "dir"), "power", "dir", "fill"}. It ends on the
## tick the throw is made. Presentation only: reads the recorded frames, never changes them.
static func wind_at(frames: Array, next_tick: int) -> Dictionary:
	var total := WIND_CHARGE_TICKS + WIND_AIM_TICKS
	for ahead in range(total):
		var index := next_tick + ahead
		if index < 0: continue
		if index >= frames.size(): break
		var use: Variant = frames[index].get(USE)
		if not (use is Array and use.size() >= 2): continue
		var power := int(use[0])
		var dir := int(use[1])
		if ahead < WIND_AIM_TICKS: return {"phase": "aim", "power": power, "dir": dir, "fill": 1.0}
		var charged := float(total - 1 - ahead) / float(WIND_CHARGE_TICKS - 1)
		return {"phase": "charge", "power": power, "dir": dir, "fill": charged * float(power) / 100.0}
	return {}

## Whether a pip that plays `frames` dozes from its Sleep when `played` frames of
## them are done (the tick a screen shows): its worn ability (frame 0) is Sleep, a
## use was taken on an earlier frame no more than SLEEP_SECONDS ago, and no input
## has woken it since (a woken pip plays on, so its next recorded input is not
## still). The same doze the live pip showed, read from the recording, so a
## replay, a watched turn and the friend's pip beside a live turn show it alike.
## Presentation only: reads the recorded frames, never changes them.
static func dozing_at(frames: Array, played: int) -> bool:
	if frames.is_empty() or played < 1 or played > frames.size(): return false
	var worn: Variant = frames[0].get(WORN)
	if not worn is Dictionary or str(worn.get("id", "")) != Catalog.SLEEP: return false
	var last := played - 1
	for index in range(last, maxi(last - int(SLEEP_SECONDS * TICK_RATE), -1), -1):
		var frame: Dictionary = frames[index]
		if frame.get(USE) is Array: return true
		if not is_still(frame): return false
	return false

## Whether a recorded input asks nothing of the pip (no stick, no interact, no use).
static func is_still(frame: Dictionary) -> bool:
	return is_zero_approx(float(frame.get("move_x", 0.0))) and is_zero_approx(float(frame.get("move_z", 0.0))) and not bool(frame.get("interact", false)) and not frame.get(USE) is Array

## sin of whole degrees, in thousandths.
static func sin_milli(degrees: int) -> int:
	var d := posmod(degrees, 360)
	if d <= 90: return SIN_MILLI[d]
	if d <= 180: return SIN_MILLI[180 - d]
	if d <= 270: return -SIN_MILLI[d - 180]
	return -SIN_MILLI[360 - d]

static func cos_milli(degrees: int) -> int:
	return sin_milli(degrees + 90)

# --- The record ---

## The header for the live pip's ability (`worn`: {"id", "level"}) and its
## uses ([tick, args...], ticks rising). The uses are one string, so a long
## turn of them stays one value of the record (the server bounds a packed
## record's values): each use its tick, then ":" and each arg, the uses joined
## by ",", every number plain decimal ("" for none). "40,900:80:135".
static func header(worn: Dictionary, uses: Array) -> Dictionary:
	var parts: PackedStringArray = []
	for use: Array in uses: parts.append(":".join(use.slice(0, 3).map(func(each: Variant) -> String: return str(int(each)))))
	var code := Catalog.code(str(worn.id))
	if str(worn.id) == Catalog.THROW and not worn.has(FLIGHT): code = THROW_ARC_CODE
	return {"code": code, "level": int(worn.level), "uses": ",".join(parts)}

## The uses of a header's "uses" string as [tick, args...], or [] when it is
## not in its one exact form (header()).
static func parse_uses(text: Variant) -> Array:
	if not text is String or text.is_empty(): return []
	var uses: Array = []
	for part: String in text.split(","):
		var use: Array = []
		for number: String in part.split(":"):
			if not number.is_valid_int() or str(number.to_int()) != number: return []
			use.append(number.to_int())
		uses.append(use)
	return uses

## `frames` (one input a tick) with `record`'s ability put back on: the worn on
## frame 0 and each use on its tick.
static func expand_frames(record: Dictionary, frames: Array) -> Array:
	var value: Variant = record.get(RECORD_KEY)
	if not value is Dictionary or frames.is_empty(): return frames
	var code := int(value.get("code", 0))
	var id := Catalog.of_code(code)
	if id.is_empty(): return frames
	var published := id == Catalog.THROW and code != THROW_ARC_CODE
	frames[0][WORN] = {"id": id, "level": int(value.get("level", 1))}
	if published: frames[0][WORN][FLIGHT] = PUBLISHED_FLIGHT
	for use: Array in parse_uses(value.get("uses", "")):
		var at := int(use[0])
		if at >= 0 and at < frames.size(): frames[at][USE] = use.slice(1) + ([PUBLISHED_FLIGHT] if published and use.size() == 3 else [])
	return frames

## Why `value` (a record's RECORD_KEY) is malformed for a turn `duration` ticks long, or "".
static func header_error(value: Variant, duration: int) -> String:
	if not value is Dictionary or value.size() != 3 or not value.has("code") or not value.has("level") or not value.get("uses") is String: return "Invalid ability."
	if Catalog.of_code(int(value.code) if _whole(value.code, 1, Catalog.CODE_MAX) else 0).is_empty() or not _whole(value.level, 1, Catalog.MAX_LEVEL): return "Invalid ability."
	var uses := parse_uses(value.uses)
	if uses.is_empty() != str(value.uses).is_empty() or uses.size() > duration: return "Invalid ability."
	var last := -1
	for use: Array in uses:
		if not _whole(use[0], last + 1, duration - 1) or not valid_use(use.slice(1)): return "Invalid ability."
		last = int(use[0])
	return ""

static func _whole(value: Variant, low: int, high: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) == floor(float(value)) and float(value) >= low and float(value) <= high
