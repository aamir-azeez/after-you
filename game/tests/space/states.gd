extends RefCounted
## Every state two pips can bring a space stage into, worked out from the level alone, and what is wrong in any of them:
##   locks()  a state the goal can't be reached from any more. Undoing a turn is no way out, time never runs out.
##   alone()  one pip does the whole stage while its friend never moves.
##   skipped()  found on the way: a floor got to by a jump that is neither surely in reach nor surely out of it (Reach.across),
##            or off a friend's head where BOOSTS doesn't allow it; and what one pip gets up to with no help where CLIMBS doesn't.
##
## A state is where each pip is (any top, a pad, the goal), where each item is, and what is pulled, turned and stands where.
## What changes a state is one pip's own doing: getting somewhere, a pad, a lever, a reel, an item taken, put down or thrown,
## a jump off a friend's head. What the engine makes of that (which platform goes where, how fast) is asked of the engine
## (_turn), so every kind of platform counts, at every height it stops at or passes.
##
## Two answers to each "can it get there?", by Reach's margin: `sure` false finds what may happen, true what always works.
## A state is found by what may happen; its way out must always work. A jump off a friend in the air (LowGravity, "Off a friend in the
## air") takes skill, so it may happen and is never a way out.
const LowGravity = preload("res://core/physical/low_gravity.gd")
const Seven = preload("res://core/journey/seven_mechanisms.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const Reach = preload("res://tests/space/reach.gd")
const Adrift = preload("res://content/space/adrift.gd")
## Ticks between two looks at a moving platform, and the most looks at one move (they are bits of a whole number).
const LOOK := 6
const LOOKS := 60
## The ticks from a press to the earliest landing on something not lower.
const HOP := 24
## cm a tick: the fastest a pip goes (walking), and what it surely makes on its way (steering round things).
const FAST := 8.0
const SURE := 5.0
const MOST_STATES := 60000
## A BOOSTS reason that begins so allows a floor only off a friend in the air: a plain jump off a head onto it is still a skip.
const SKILL := "Skill: "
## An item's place in a state: a top's number, or one of these plus a spot's, a pip's.
const SPOT := 1000
const HELD := 2000
const AWAY := 3000
const SLOTS := ["p0", "p1"]

var sim: RefCounted
var low: Dictionary
var stage: Dictionary
var allowed: Dictionary
var _free: Dictionary
var fault := ""
var skips: Dictionary = {}
## The state the stage begins in, and the floors its pips could be on then.
var _begin: Array = []
var _begun: Dictionary = {}
## What one pip gets to with its friend doing nothing: {top: how} (alone()).
var _climbed: Dictionary = {}
var states := 0

## Every top: floors, crossings, tops of things, then one for each platform (its place comes from the world).
var names: Array[String] = []
var _rects: Array = []
var _round: Array = []
var _tops: Array = []
var _homes: Array = []
var _is_floor: Array = []
var _crossing: Dictionary = {}
var _still := 0
var _walls: Array = []
## Where a pip matters: {"top", "at", "pads", "goal", "name"}, the pads then the goal.
var _spots: Array = []
var _levers: Array = []
var _reels: Array = []
var _items: Array = []
var _item_spots: Array = []
## {item: {item spot: true}} that gates ask for, and that the goal does; {item: {top: true}} for a floor a gate asks about.
var _gate_spots: Dictionary = {}
var _gate_floors: Dictionary = {}
var _goal_spots: Dictionary = {}
## Items only the goal wants. They change nothing on the way, so each is searched alone with the rest already delivered.
var _loads: Array = []
var _asked: Array = []
var _delivered: Dictionary = {}
## How the stage begins: the engine is put elsewhere from then on.
var _items_at: Dictionary = {}
var _begun_at: Dictionary = {}
var _throws: Array = []
var _legs: Array = []

var _worlds: Dictionary = {}
var _settings: Array = []
var _setting_ids: Dictionary = {}
var _across: Array = [{}, {}]
var _edges: Array = [{}, {}, {}, {}]

func _init(on: RefCounted, boosts: Dictionary, climbs: Dictionary) -> void:
	sim = on
	low = sim._low
	stage = sim.stage
	allowed = boosts
	_free = climbs
	for floor: Dictionary in low.floors: _add(str(floor.id), floor.rect, 0, int(floor.top), true)
	for bridge: Dictionary in low.bridges:
		_crossing[names.size()] = str(bridge.id)
		_add(str(bridge.id), bridge.rect, 0, int(bridge.top), true)
	for box: Dictionary in low.boxes:
		if box.stands and not _carried_by(box.rect, int(box.top)): continue
		if box.stands: _add(LowGravity.ON + str(box.id), box.rect, 0, int(box.top), false)
		else: _walls.append([_rect(box.rect), LowGravity.SKY])
	for drum: Dictionary in low.drums:
		# The engine keeps other stages' things too: one with no floor under it here hangs over the void, unless it floats there (content/space/adrift.gd).
		if not drum.has("hidden") and (Adrift.is_adrift(str(drum.id)) or _carried_by([drum.x, drum.z, drum.x, drum.z], int(drum.top))): _add(LowGravity.ON + str(drum.id), [drum.x, drum.z, drum.x, drum.z], int(drum.radius), int(drum.top), false)
	_still = names.size()
	for floor: Dictionary in low.floors: _walls.append([_rect(floor.rect), int(floor.top)])
	for entry: Array in sim._platforms: _add(str(entry[0].id), entry[1][0].rect_cm, 0, int(entry[1][0].height_cm), true)
	for index in range(names.size()): _homes.append(index if _is_floor[index] else _floor_under(index))
	for pad: Dictionary in stage.get("pressure_pads", []): _add_spot(pad, str(pad.id))
	_add_spot(stage.goal, "the goal")
	for lever: Dictionary in stage.get("levers", []): _levers.append({"id": str(lever.id), "top": _top_of(str(lever.surface_id)), "at": _at(lever), "spot": lever})
	for control: Dictionary in stage.get("controls", []): _reels.append({"id": str(control.id), "top": _top_of(str(control.surface_id)), "at": _at(control), "spot": control})
	for found: Dictionary in sim.level.get("item_spots", []):
		var top := _top_of(str(found.get("surface_id", "")))
		if top >= 0: _item_spots.append({"id": str(found.id), "top": top, "at": _at(found), "spot": found})
	for thrown: Dictionary in stage.get("throws", []):
		var to := _spot_index(str(thrown.to))
		var top := _top_of(str(thrown.mark.surface_id))
		if to >= 0 and top >= 0: _throws.append({"id": str(thrown.id), "top": top, "at": _at(thrown.mark), "to": to, "ticks": LowGravity.slowed(sim.level, int(thrown.flight_ticks))})
	for leg: Dictionary in stage.get("current_legs", []):
		if _spot_index(str(leg.from)) >= 0 and _spot_index(str(leg.to)) >= 0: _legs.append({"from": _spot_index(str(leg.from)), "to": _spot_index(str(leg.to)), "when": leg.get("when", {})})
	_spots_asked(stage.get("gates", []), _gate_spots)
	for thing: Dictionary in _legs: _spots_asked(thing.when, _gate_spots)
	_spots_asked(stage.goal_policy.get("when", {}), _goal_spots)
	for id: String in sim._item_order:
		if CarriedItems.is_away(sim._mechanisms.items[id]): continue
		if _gate_spots.has(id): _asked.append(id)
		elif _goal_spots.has(id): _loads.append(id)
	_items_at = sim._mechanisms.items.duplicate(true)
	_begun_at = {"players": sim._players.duplicate(true), "setting": _setting(sim._mechanisms.levers.duplicate(), sim._mechanisms.controls.duplicate(), _stops_now())}
	_carry(_each_load()[0])

## Every {"item_id", "spot_id"} asked for anywhere in `when`, into `found`.
func _spots_asked(when: Variant, found: Dictionary) -> void:
	if when is Array:
		for part: Variant in when: _spots_asked(part, found)
	elif when is Dictionary:
		if when.has("item_id"): found.get_or_add(str(when.item_id), {})[_spot_index(str(when.get("spot_id", "")))] = true
		if when.has("item_id") and when.has("surface_id"): _gate_floors.get_or_add(str(when.item_id), {})[_top_of(str(when.surface_id))] = true
		for part: Variant in when.values(): _spots_asked(part, found)

func _add(id: String, rect: Array, radius: int, top: int, floor: bool) -> void:
	names.append(id)
	_rects.append(_rect(rect))
	_round.append(float(radius))
	_tops.append(top)
	_is_floor.append(floor)

static func _rect(rect: Array) -> Rect2: return Rect2(float(rect[0]), float(rect[1]), float(rect[2]) - float(rect[0]), float(rect[3]) - float(rect[1]))
static func _at(thing: Dictionary) -> Vector2: return Vector2(float(thing.position_cm[0]), float(thing.position_cm[1]))

## Whether a floor or a crossing of this stage is under something.
func _carried_by(rect: Array, top: int) -> bool:
	var middle := _rect(rect).get_center()
	return (low.floors + low.bridges).any(func(floor: Dictionary) -> bool: return int(floor.top) <= top and _rect(floor.rect).grow(1.0).has_point(middle))

## The floor something stands on: where a pip ends up once it steps off it.
func _floor_under(index: int) -> int:
	var middle: Vector2 = _rects[index].get_center()
	var best := index
	for floor in range(low.floors.size()):
		if _tops[floor] <= _tops[index] and _rects[floor].grow(1.0).has_point(middle) and (best == index or _tops[floor] > _tops[best]): best = floor
	return best

## The floor whose word BOOSTS takes for a top: the one under it, or beside what floats, which is no better a place than that floor
## (content/space/adrift.gd).
func _floor_of(index: int) -> int:
	if not Adrift.is_adrift(names[index].trim_prefix(LowGravity.ON)): return _homes[index]
	var best := index
	for floor in range(low.floors.size()):
		if _tops[floor] <= _tops[index] and (best == index or _gap(_rects[floor], 0, _rects[index], 0) < _gap(_rects[best], 0, _rects[index], 0)): best = floor
	return best

## The top a surface id names: a platform for any of its stops. -1 when this stage has none.
func _top_of(surface: String) -> int:
	if sim._stops.has(surface): return _still + int(sim._stops[surface])
	return names.find(surface)

func _spot_index(id: String) -> int:
	for index in range(_item_spots.size()):
		if _item_spots[index].id == id: return index
	return -1

func _add_spot(thing: Dictionary, title: String) -> void:
	var top := _top_of(str(thing.surface_id))
	if top < 0: return
	var there := {"x": int(thing.position_cm[0]), "z": int(thing.position_cm[1]), "height": int(thing.get("height_cm", _tops[top])), "surface_id": str(thing.surface_id)}
	var pads: Array = stage.get("pressure_pads", []).filter(func(pad: Dictionary) -> bool: return Seven.near(there, pad)).map(func(pad: Dictionary) -> String: return str(pad.id))
	var holds := 0
	for pad: String in pads: holds |= 1 << stage.pressure_pads.find_custom(func(found: Dictionary) -> bool: return str(found.id) == pad)
	_spots.append({"top": top, "at": _at(thing), "pads": pads, "holds": holds, "goal": thing == stage.goal, "name": title, "there": there})

# --- Reach between two tops ---

## How much further off its middle a friend's head is still landed on than a top off its edge.
const HEAD_CM := float(LowGravity.HEAD_CATCH_CM - LowGravity.TOP_GRIP_CM)

## The furthest across a jump goes to something `up` higher: surely, or perhaps.
func _far(up: int, sure: bool) -> float:
	var known: Dictionary = _across[int(sure)]
	if not known.has(up): known[up] = float(Reach.across(low, up, sure))
	return known[up]

static func _gap(a: Rect2, a_round: float, b: Rect2, b_round: float) -> float:
	var x := maxf(0.0, maxf(b.position.x - a.end.x, a.position.x - b.end.x))
	var z := maxf(0.0, maxf(b.position.y - a.end.y, a.position.y - b.end.y))
	return maxf(0.0, sqrt(x * x + z * z) - a_round - b_round)

## Whether empty hands jump from one top to another: each {rect, round, top}.
func _jumps(a: Rect2, a_round: float, a_top: int, b: Rect2, b_round: float, b_top: int, sure: bool) -> bool:
	var far := _far(b_top - a_top, sure)
	return far >= 0.0 and _gap(a, a_round, b, b_round) <= far and _clear(a, b, a_top + int(low.rise), far)

## Whether a pip with full hands gets from one to the other: straight on where they are level, or floating off the edge.
func _carries(a: Rect2, a_round: float, a_top: int, b: Rect2, b_round: float, b_top: int, floors: bool, sure: bool) -> bool:
	var down := a_top - b_top
	var gap := _gap(a, a_round, b, b_round)
	if absi(down) <= LowGravity.STEP: return gap <= (1.0 if floors else float(LowGravity.TOP_GRIP_CM))
	if not floors and absi(down) <= LowGravity.TOP_STEP_CM: return gap <= float(LowGravity.TOP_GRIP_CM)
	if down <= 0: return false
	return gap <= (float(LowGravity.BODY) if sure else _drift(down)) and _clear(a, b, a_top, maxf(gap, 1.0) + 30.0)

## How far across a pip floats while it comes `down` cm down.
func _drift(down: int) -> float:
	return float(LowGravity._fall_ticks(low, down) * LowGravity.SPEED) / 10.0 + LowGravity.TOP_GRIP_CM + Reach.MARGIN_CM

## Whether a pip with full hands may glide from floor `here` down to `there`, each [Rect2, top]: an edge lets go only where one of
## `under` ([[Rect2, top], ...]) lies just past it, and the pip goes straight out for a moment before it can steer
## (LowGravity._leans_out).
func _glides(here: Array, there: Array, round: float, under: Array) -> bool:
	var ticks := LowGravity._fall_ticks(low, int(here[1]) - int(there[1])) + 1
	var fast := LowGravity.SPEED / 10.0
	var free := maxi(0, ticks - LowGravity.LOCK_TICKS)
	# How far back in it gets by steering hard the other way.
	var at := LowGravity.LOCK_TICKS * fast
	var back := at
	for tick in range(free):
		at += maxf(-fast, (LowGravity.SPEED - LowGravity.STEER * (tick + 1)) / 10.0)
		back = minf(back, at)
	var to: Rect2 = there[0].grow(round + LowGravity.TOP_GRIP_CM + Reach.MARGIN_CM)
	for axis in range(2):
		for out: float in [-1.0, 1.0]:
			var from: Rect2 = here[0].grow(-LowGravity.BODY)
			var edge: float = from.position[axis] if out < 0.0 else from.end[axis]
			var probe := edge + out * (LowGravity.BODY * 2 + 4)
			for top: Array in under:
				var rect: Rect2 = top[0]
				if int(top[1]) >= int(here[1]) - LowGravity.STEP or probe < rect.position[axis] or probe > rect.end[axis]: continue
				var least := maxf(from.position[1 - axis], rect.position[1 - axis])
				var most := minf(from.end[1 - axis], rect.end[1 - axis])
				if least > most or most + ticks * fast < to.position[1 - axis] or least - ticks * fast > to.end[1 - axis]: continue
				var one := edge + out * back
				var two := edge + out * ticks * fast
				if maxf(one, two) >= to.position[axis] and minf(one, two) <= to.end[axis]: return true
	return false

## _edge, with _glides for full hands.
func _goes(a: int, here: Array, b: int, there: Array, mode: int, under: Callable) -> bool:
	if not _edge(a, here[0], here[1], b, there[0], there[1], mode): return false
	return mode & 2 == 0 or not _is_floor[a] or int(here[1]) - int(there[1]) <= LowGravity.STEP or _glides(here, there, _round[b], under.call())

## Everything to come down on in `world`, its platforms at `decks`.
func _under(world: World, decks: Array) -> Array:
	var found: Array = []
	for top in range(_still):
		if not world.shut.has(top): found.append([_rects[top].grow(_round[top]), _tops[top]])
	return found + decks

## Whether some straight way of `far` or less from a to b runs into nothing taller than `feet`.
func _clear(a: Rect2, b: Rect2, feet: int, far: float) -> bool:
	var both := a.merge(b)
	var tall: Array = []
	for wall: Array in _walls:
		if int(wall[1]) > feet + LowGravity.STEP and wall[0].intersects(both, true): tall.append(wall[0].grow(LowGravity.BODY - 2.0))
	if tall.is_empty(): return true
	for from: Vector2 in _points(a):
		for to: Vector2 in [from.clamp(b.position, b.end)] + _points(b):
			if from.distance_to(to) > far + 24.0: continue
			if tall.all(func(wall: Rect2) -> bool: return not _crosses(from, to, wall)): return true
	return false

static func _points(rect: Rect2) -> Array:
	var inset := Vector2(minf(LowGravity.BODY, rect.size.x / 2.0), minf(LowGravity.BODY, rect.size.y / 2.0))
	var inner := Rect2(rect.position + inset, rect.size - inset * 2.0)
	var found: Array = []
	for x: float in [0.0, 0.5, 1.0]:
		for z: float in [0.0, 0.5, 1.0]: found.append(inner.position + inner.size * Vector2(x, z))
	return found

static func _crosses(from: Vector2, to: Vector2, wall: Rect2) -> bool:
	if wall.has_point(from) or wall.has_point(to): return true
	var way := to - from
	var enter := 0.0
	var leave := 1.0
	for axis in range(2):
		if absf(way[axis]) < 0.001:
			if from[axis] < wall.position[axis] or from[axis] > wall.end[axis]: return false
			continue
		var one := (wall.position[axis] - from[axis]) / way[axis]
		var two := (wall.end[axis] - from[axis]) / way[axis]
		enter = maxf(enter, minf(one, two))
		leave = minf(leave, maxf(one, two))
	return enter < leave

func _edge(a: int, a_rect: Rect2, a_top: int, b: int, b_rect: Rect2, b_top: int, mode: int) -> bool:
	if mode & 2: return _carries(a_rect, _round[a], a_top, b_rect, _round[b], b_top, _is_floor[a] and _is_floor[b], mode & 1)
	return _jumps(a_rect, _round[a], a_top, b_rect, _round[b], b_top, mode & 1)

## The tops one move away from `a`, both standing still in every world. `mode`: 1 sure, 2 full hands.
func _still_edges(mode: int, a: int) -> Array:
	if not _edges[mode].has(a):
		var found: Array = []
		for b in range(_still):
			if a != b and _edge(a, _rects[a], _tops[a], b, _rects[b], _tops[b], mode): found.append(b)
		_edges[mode][a] = found
	return _edges[mode][a]

# --- Worlds: what is held, pulled and turned, and what the engine makes of it ---

## One settled world: "stops" (each platform's), "decks" [Rect2, top], "shut" crossings, "holds" (what makes it).
class World:
	var id := 0
	var setting := 0
	var pads: Array = []
	var laid: Dictionary = {}
	var decks: Array = []
	var shut: Dictionary = {}
	var on: Variant = null
	var edges: Array = [{}, {}, {}, {}]
	var gets: Array = [{}, {}, {}, {}]
	var same: Array = [{}, {}]
	var goals: Dictionary = {}
	var turns: Dictionary = {}
	var boosts: Dictionary = {}
	var looked: Dictionary = {}
	var own: Dictionary = {}

## One change of world: where every platform is at each look. "to" the world it ends in.
class Turn:
	var to: World
	var looks: Array = []
	var moving: Array = []
	var up: Array = [{}, {}, {}, {}]
	var down: Array = [{}, {}, {}, {}]
	var still: Array = [{}, {}, {}, {}]
	var ends: Dictionary = {}
	var passed: Dictionary = {}

## What is pulled, turned and where the platforms stand, as one number.
func _setting(levers: Dictionary, reels: Dictionary, stops: Array) -> int:
	var key := "%s|%s|%s" % [levers, reels, stops]
	if not _setting_ids.has(key):
		_setting_ids[key] = _settings.size()
		_settings.append({"levers": levers, "reels": reels, "stops": stops})
	return _setting_ids[key]

## Puts the engine's own world there: pips on `pads`, items on `laid` {item: spot}, platforms at `setting`'s stops.
func _put(setting: int, pads: Array, laid: Dictionary) -> void:
	var held: Dictionary = _settings[setting]
	sim._mechanisms.levers = held.levers.duplicate()
	sim._mechanisms.controls = held.reels.duplicate()
	for id: String in _items: sim._mechanisms.items[id] = _resting(laid[id]) if laid.has(id) else CarriedItems.away()
	sim._decks = {}
	sim._closing = {}
	for index in range(sim._platforms.size()):
		for stop in range(sim._platforms[index][1].size()): sim._routes[str(sim._platforms[index][1][stop].id)] = stop == held.stops[index]
	var free := {"x": 0, "z": 0, "height": 0, "surface_id": ""}
	for slot in range(2): sim._players[SLOTS[slot]] = _spots[pads[slot]].there.duplicate() if slot < pads.size() else free.duplicate()

## An item lying at `place`: SPOT plus an item spot, or loose on that top.
func _resting(place: int) -> Dictionary:
	return CarriedItems.at_spot(_item_spots[place - SPOT].spot) if place >= SPOT else {"holder": "", "spot": "", "x": 0, "z": 0, "height": _tops[place], "surface_id": names[place]}

func _stops_now() -> Array:
	var found: Array = []
	for entry: Array in sim._platforms:
		var at := 0
		for stop in range(entry[1].size()):
			if bool(sim._routes.get(str(entry[1][stop].id), false)) and not sim._closing.has(str(entry[1][stop].id)): at = stop
		found.append(at)
	return found

## Where each platform is this tick: [Rect2, top].
func _decks_now(stops: Array) -> Array:
	var found: Array = []
	for index in range(sim._platforms.size()):
		var entry: Array = sim._platforms[index]
		var stop: Dictionary = entry[1][stops[index]]
		var at: Array = sim._deck_now(entry, stop)
		found.append([Rect2(float(at[0]), float(at[1]), float(stop.rect_cm[2]) - float(stop.rect_cm[0]), float(stop.rect_cm[3]) - float(stop.rect_cm[1])), int(at[2])])
	return found

## The world `setting` settles in with those pads held and items laid, as the engine stands after _turn or _put.
func _world(levers: Dictionary, reels: Dictionary, stops: Array, pads: Array, laid: Dictionary) -> World:
	var setting := _setting(levers, reels, stops)
	var key := _world_key(setting, pads, laid)
	if _worlds.has(key): return _worlds[key]
	var made := World.new()
	made.id = _worlds.size()
	made.setting = setting
	made.pads = pads
	made.laid = laid
	sim._decks = {}
	made.decks = _decks_now(stops)
	for index: int in _crossing:
		if not bool(sim._routes.get(_crossing[index], false)) or sim._closing.has(_crossing[index]): made.shut[index] = true
	_worlds[key] = made
	return made

## Which pads are held, where each item a gate asks for lies and `setting`, as one number.
func _world_key(setting: int, pads: Array, laid: Dictionary) -> int:
	var key := setting
	var held := 0
	for spot: int in pads: held |= _spots[spot].holds
	key = key << 16 | held
	for id: String in _items: key = key << 7 | (0 if not laid.has(id) else 64 + int(laid[id]) - SPOT if laid[id] >= SPOT else 1 + int(laid[id]))
	return key

## Whether the goal is lit in `world` with every item where `state` has it.
func _lit(state: Array, world: World) -> bool:
	var laid := _laid_of(state, true)
	var key := str(laid)
	if not world.goals.has(key):
		var items := _items_at.duplicate()
		for id: String in _items: items[id] = _resting(laid[id]) if laid.has(id) else CarriedItems.away()
		for id: String in _delivered: items[id] = CarriedItems.at_spot(_item_spots[_delivered[id]].spot)
		var goal: Dictionary = _spots.back().there
		var held: Dictionary = _settings[world.setting]
		world.goals[key] = Seven.predicate(stage.goal_policy.get("when", {}), stage, {"p0": goal, "p1": goal}, {"levers": held.levers, "controls": held.reels, "items": items}, {}, true)
	return world.goals[key]

## What the engine makes of `from` when its pads, items, levers or reels become these: a Turn. The same as they were: what
## goes on by itself (a wheel somebody winds), null when nothing does.
func _turn(from: World, pads: Array, laid: Dictionary, act: String = "") -> Turn:
	var key := _world_key(from.setting, pads, laid)
	if not from.turns.has(act): from.turns[act] = {}
	if from.turns[act].has(key): return from.turns[act][key]
	_put(from.setting, pads, laid)
	if not act.is_empty(): _work(act)
	var made := Turn.new()
	var stops: Array = _settings[from.setting].stops
	sim._refresh_routes()
	var now := _stops_now()
	for tick in range(LOOK * LOOKS):
		if tick % LOOK == 0: made.looks.append(_decks_now(now))
		if sim._decks.is_empty(): break
		sim._before_moves()
		if sim._decks.is_empty(): break
		sim._refresh_routes()
	made.to = _world(sim._mechanisms.levers.duplicate(), sim._mechanisms.controls.duplicate(), now, pads, laid)
	made.looks.append(made.to.decks)
	for index in range(now.size()):
		if now[index] != stops[index]: made.moving.append(index)
	var nothing: bool = act.is_empty() and made.moving.is_empty() and made.to == from
	from.turns[act][key] = null if nothing else made
	return from.turns[act][key]

## Pulls a lever or turns a reel, as a pip beside it does.
func _work(id: String) -> void:
	for thing: Dictionary in _levers + _reels:
		if thing.id != id: continue
		var was: Dictionary = sim._players.p0
		sim._players.p0 = {"x": int(thing.at.x), "z": int(thing.at.y), "height": int(thing.spot.get("height_cm", 0)), "surface_id": str(thing.spot.surface_id)}
		sim._interact("p0")
		sim._players.p0 = was

# --- Getting about in one world ---

func _where(world: World, top: int) -> Array:
	return world.decks[top - _still] if top >= _still else [_rects[top], _tops[top]]

func _next_to(world: World, mode: int, a: int) -> Array:
	var known: Dictionary = world.edges[mode]
	if known.has(a): return known[a]
	var found: Array = []
	var here := _where(world, a)
	var under := func() -> Array: return _under(world, world.decks)
	if a < _still:
		for b: int in _still_edges(mode, a):
			if not world.shut.has(b) and (mode & 2 == 0 or _goes(a, here, b, _where(world, b), mode, under)): found.append(b)
	for b in range(_still if a < _still else 0, names.size()):
		if b == a or world.shut.has(b): continue
		var there := _where(world, b)
		if _goes(a, here, b, there, mode, under): found.append(b)
	known[a] = found
	return found

## Every top a pip gets to by itself from `a` while nothing changes: {top: true}.
func _gets(world: World, mode: int, a: int) -> Dictionary:
	var known: Dictionary = world.gets[mode]
	if known.has(a): return known[a]
	var got: Dictionary = {a: true}
	var waiting: Array = [a]
	while not waiting.is_empty():
		for b: int in _next_to(world, mode, waiting.pop_back()):
			if got.has(b): continue
			got[b] = true
			waiting.append(b)
	known[a] = got
	return got

## One top standing for all those a pip surely goes back and forth between.
func _same(world: World, full: bool, a: int) -> int:
	var known: Dictionary = world.same[int(full)]
	if known.has(a): return known[a]
	var mode := 3 if full else 1
	var found: Array = []
	for b: int in _gets(world, mode, a):
		if _gets(world, mode, b).has(a): found.append(b)
	var least: int = found.min()
	for b: int in found: known[b] = least
	return least

# --- Getting about while the world changes ---

static func _since(look: int) -> int: return 0 if look >= LOOKS + 2 else ((1 << (LOOKS + 2)) - 1) & ~((1 << look) - 1)

static func _first(looks: int) -> int:
	for look in range(LOOKS + 2):
		if looks & (1 << look): return look
	return -1

## The looks at which a top still in this turn gets a pip onto each moving platform: {platform top: looks}.
func _boards(turn: Turn, mode: int, a: int) -> Dictionary:
	var known: Dictionary = turn.up[mode]
	if known.has(a): return known[a]
	var found: Dictionary = {}
	for index: int in turn.moving:
		var b := _still + index
		if a == b: continue
		var looks := 0
		for look in range(turn.looks.size()):
			var there: Array = turn.looks[look][index]
			# Between two platforms under way: off the one about a flight before.
			var here := _then(turn, a, maxi(0, look - HOP / LOOK))
			if _goes(a, here, b, there, mode, func() -> Array: return _under(turn.to, turn.looks[look])): looks |= 1 << look
		if looks: found[b] = looks
	known[a] = found
	return found

func _then(turn: Turn, a: int, look: int) -> Array:
	return turn.looks[mini(look, turn.looks.size() - 1)][a - _still] if a >= _still else [_rects[a], _tops[a]]

## The looks at which moving platform `a` lets a pip off onto each still top.
func _leaves(turn: Turn, mode: int, a: int) -> Dictionary:
	var known: Dictionary = turn.down[mode]
	if known.has(a): return known[a]
	var found: Dictionary = {}
	for b in range(names.size()):
		if turn.to.shut.has(b) or b - _still in turn.moving: continue
		var there := _where(turn.to, b)
		var looks := 0
		for look in range(turn.looks.size()):
			var here: Array = turn.looks[look][a - _still]
			var gets := _goes(a, here, b, there, mode, func() -> Array: return _under(turn.to, turn.looks[look]))
			# Off a platform that takes its jumper along (LowGravity._ride) a flight ends over where the platform is by then.
			if not gets and mode & 2 == 0:
				var by: Array = _then(turn, a, look + HOP / LOOK)
				gets = _edge(a, by[0], here[1], b, there[0], there[1], mode)
			if gets: looks |= 1 << look
		if looks: found[b] = looks
	known[a] = found
	return found

## Every top one gets to from `a` in this turn without what moves.
func _keeps_to(turn: Turn, mode: int, a: int) -> Dictionary:
	var known: Dictionary = turn.still[mode]
	if known.has(a): return known[a]
	var got: Dictionary = {a: true}
	var waiting: Array = [a]
	while not waiting.is_empty():
		for b: int in _next_to(turn.to, mode, waiting.pop_back()):
			if got.has(b) or b - _still in turn.moving: continue
			got[b] = true
			waiting.append(b)
	known[a] = got
	return got

## Where a pip can be once `turn` is over. `ready`: it was free to stand anywhere first ({top: true}); else it only sets
## off from `at` on `start` as the turn begins, `lead` ticks ahead of it; or it is on each of `aboard` ({platform top: look}) from then on.
func _rides(turn: Turn, mode: int, ready: Dictionary, start: int = -1, at := Vector2.ZERO, lead: int = 0, aboard: Dictionary = {}) -> Dictionary:
	var there: Dictionary = aboard.duplicate()
	var late := start >= 0
	if late:
		for top: int in _keeps_to(turn, mode, start): there[top] = 0
		if start - _still in turn.moving: there[start] = 0
	else:
		for top: int in ready:
			if not turn.to.shut.has(top): there[top] = 0
	if turn.moving.is_empty(): return there
	var pace := SURE if mode & 1 else FAST
	var more := true
	while more:
		more = false
		for a: int in there.keys():
			var boards := _boards(turn, mode, a)
			for b: int in boards:
				var looks: int = boards[b]
				var begun: int = there[a]
				if begun > 0: looks &= _since(begun + (0 if mode & 2 else HOP / LOOK))
				elif late:
					for look in range(turn.looks.size()):
						if not looks & (1 << look): continue
						var ticks: float = _gap(Rect2(at, Vector2.ZERO), 0.0, turn.looks[look][b - _still][0], 0.0) / pace + (0.0 if mode & 2 else float(HOP) / (1.0 if mode & 1 else 2.0) if int(turn.looks[look][b - _still][1]) < _tops[start] else float(HOP))
						if ticks > look * LOOK + lead and look < turn.looks.size() - 1: looks &= ~(1 << look)
				var first := _first(looks)
				if first < 0 or first >= int(there.get(b, 1 << 20)): continue
				there[b] = first
				more = true
			if not a - _still in turn.moving: continue
			var leaves := _leaves(turn, mode, a)
			for b: int in leaves:
				var first := _first(int(leaves[b]) & _since(there[a]))
				if first < 0: continue
				for c: int in _keeps_to(turn, mode, b):
					if first + 1 >= int(there.get(c, 1 << 20)): continue
					there[c] = first + 1
					more = true
	return there

# --- States ---

## [p0's place, p1's place, setting, [each item's place]]. A place is a top, or names.size() plus a spot.
func _start() -> Array:
	var places: Array = []
	for slot: String in SLOTS:
		var player: Dictionary = _begun_at.players[slot]
		var place := _top_of(str(player.surface_id))
		if place < 0: place = maxi(0, _homes[names.find(str(player.surface_id))])
		for index in range(_spots.size()):
			if Seven.near(player, _spots[index].there.merged({"position_cm": [_spots[index].there.x, _spots[index].there.z], "height_cm": _spots[index].there.height, "radius_cm": 30})): place = names.size() + index
		places.append(place)
	var items: Array = _items.map(func(id: String) -> int:
		var state: Dictionary = _items_at[id]
		if not str(state.get("holder", "")).is_empty(): return HELD + SLOTS.find(str(state.holder))
		var spot := _spot_index(str(state.get("spot", "")))
		return SPOT + spot if spot >= 0 else _top_of(str(state.get("surface_id", ""))))
	return [places[0], places[1], _begun_at.setting, items]

## `state` as one number.
static func _key(state: Array) -> int:
	var key: int = (int(state[2]) << 16 | int(state[0]) << 8 | int(state[1]))
	for place: int in state[3]: key = key << 8 | (place + 1 if place < SPOT else 128 + place - SPOT if place < HELD else 192 + place - HELD)
	return key

func _pads_of(state: Array) -> Array:
	var found: Array = []
	for slot in range(2):
		if state[slot] >= names.size(): found.append(state[slot] - names.size())
	return found

## {item: the place it lies at}: those a gate asks about, or `all` that lie on a spot.
func _laid_of(state: Array, all: bool = false) -> Dictionary:
	var found: Dictionary = {}
	for index in range(_items.size()):
		var place: int = state[3][index]
		if place >= HELD: continue
		var asked: bool = place >= SPOT and (all or _gate_spots.get(_items[index], {}).has(place - SPOT))
		if asked or _gate_floors.get(_items[index], {}).has(_item_spots[place - SPOT].top if place >= SPOT else place): found[_items[index]] = place
	return found

func _world_of(state: Array) -> World:
	var pads := _pads_of(state)
	var laid := _laid_of(state)
	var key := _world_key(state[2], pads, laid)
	if not _worlds.has(key):
		_put(state[2], pads, laid)
		sim._refresh_routes()
		var held: Dictionary = _settings[state[2]]
		_world(held.levers, held.reels, held.stops, pads, laid)
	return _worlds[key]

static func _full(state: Array, slot: int) -> int: return state[3].find(HELD + slot)

func _top_at(place: int) -> int: return place if place < names.size() else _spots[place - names.size()].top

## `state` with each pip that is free to roam on its stand-in top.
func _tidy(state: Array, world: World) -> Array:
	for slot in range(2):
		if state[slot] < names.size(): state[slot] = _same(world, _full(state, slot) >= 0, state[slot])
	return state

## Everything one step makes of `state`: [[state, what was done], ...].
func _steps(state: Array, sure: bool, slots: Array = [0, 1]) -> Array:
	var found: Array = []
	var world := _world_of(state)
	for slot: int in slots:
		for step: Array in _own_steps(state, world, slot, sure):
			var after := [state[0], state[1], state[2], step[1]]
			after[slot] = step[0]
			if step.size() == 3: found.append([after, step[2]])
			else:
				_both(found, after, world, step[3], slot, step[4], step[5], sure, step[2])
				if not sure and _idle < 0:
					for rider: int in slots: _passing(found, after, world, step[3], slot, step[4], step[5], step[2], rider)
		if slot != _idle: _caught(found, state, world, slot, sure)
	# What goes on by itself.
	var turn := _turn(world, _pads_of(state), _laid_of(state))
	if turn != null:
		_both(found, state, world, turn, -1, null, 0, sure, ["waits"])
		if not sure and _idle < 0:
			for rider: int in slots: _passing(found, state, world, turn, -1, null, 0, ["waits"], rider)
	if _idle < 0: _heads(found, state, world, sure)
	return found

## What `slot` can do that is no matter of where its friend is, but for the pad it may stand on: [its place, the items' places,
## what was done], and when that sets something moving also the Turn, where the pip runs from (null: it stays) and its lead.
func _own_steps(state: Array, world: World, slot: int, sure: bool) -> Array:
	var asked := [state[0], state[1], 0, state[3]]
	if state[1 - slot] < names.size(): asked[1 - slot] = 0
	var key := _key(asked) << 3 | int(slot == _idle) << 2 | slot << 1 | int(sure)
	if world.own.has(key): return world.own[key]
	var found: Array = []
	world.own[key] = found
	var full := _full(state, slot)
	var place: int = state[slot]
	# Off a pad (or the goal) first: that alone may change the world.
	if place >= names.size():
		var spot: Dictionary = _spots[place - names.size()]
		_change(found, state, world, slot, spot.top, state[3], spot.at, "", 0, ["leaves", slot, spot.name])
		return found
	var gets := _gets(world, int(sure) + (2 if full >= 0 else 0), place)
	var seen: Dictionary = {place: true}
	for top: int in gets:
		var like := _same(world, full >= 0, top)
		if seen.has(like): continue
		seen[like] = true
		found.append([like, state[3], ["goes", slot, top]])
	for index in range(_spots.size()):
		if slot == _idle and (not _spots[index].goal or state[1 - slot] != names.size() + index): continue
		if gets.has(_spots[index].top): _change(found, state, world, slot, names.size() + index, state[3], null, "", 0, ["stands", slot, _spots[index].name])
	if slot == _idle: return found
	for thing: Dictionary in _levers + _reels:
		if gets.has(thing.top): _change(found, state, world, slot, thing.top, state[3], thing.at, thing.id, 0, ["works", slot, thing.id])
	if full < 0: _take(found, state, world, slot, gets)
	else: _lay(found, state, world, slot, full, gets)
	return found

static func _moved(items: Array, item: int, place: int) -> Array:
	var made := items.duplicate()
	made[item] = place
	return made

## `slot` ends up on `place` having done `act` (a lever, a reel) or moved an item. `at` is where it can run from as the world
## changes, null when it stays.
func _change(found: Array, state: Array, world: World, slot: int, place: int, items: Array, at: Variant, act: String, lead: int, how: Array) -> void:
	var after := [state[0], state[1], state[2], items]
	after[slot] = place
	var turn := _turn(world, _pads_of(after), _laid_of(after), act)
	if turn == null: found.append([place if place >= names.size() else _same(world, _full(after, slot) >= 0, place), items, how])
	else: found.append([place, items, how, turn, at, lead])

## Where both pips can be once `turn` is over: the one that began it runs, its friend was wherever it liked. What going there
## before or after makes just as well is left to those steps. `rider` got onto each of `aboard` on its way ({platform top: look}).
func _both(found: Array, after: Array, before: World, turn: Turn, slot: int, at: Variant, lead: int, sure: bool, how: Array, aboard: Dictionary = {}, rider: int = -1) -> void:
	var ends: Array = [[], []]
	for each in range(2):
		if each == rider:
			var kept: Dictionary = {}
			for top: int in _rides(turn, int(sure), {}, -1, Vector2.ZERO, 0, aboard): kept[_same(turn.to, false, top)] = true
			ends[each] = kept.keys()
			continue
		if after[each] >= names.size():
			ends[each] = [after[each]]
			continue
		var mine := each == slot
		var full := _full(after, each) >= 0
		var key := "%d %s %s %s" % [after[each], full, sure, [at, lead] if mine else null]
		if not turn.ends.has(key): turn.ends[key] = _ends(turn, before, after[each], full, sure, mine, at, lead)
		ends[each] = turn.ends[key]
	for one: int in ends[0]:
		for two: int in ends[1]:
			found.append([[one, two, turn.to.setting, after[3]], how + [one if slot != 1 else two, two if slot != 1 else one]])

func _ends(turn: Turn, before: World, stay: int, full: bool, sure: bool, mine: bool, at: Variant, lead: int) -> Array:
	var mode := int(sure) + (2 if full else 0)
	var first := _gets(before, mode, stay)
	var there: Dictionary = {stay: 0}
	if not mine: there = _rides(turn, mode, first)
	elif at != null: there = _rides(turn, mode, {}, stay, at, lead)
	var later: Dictionary = {}
	if not turn.to.shut.has(stay) and not stay - _still in turn.moving: later = _gets(turn.to, mode, stay)
	var kept: Dictionary = {}
	for top: int in there:
		if top != stay:
			if later.has(top): continue
			if not mine and not top - _still in turn.moving and first.has(top) and _same(before, full, top) != _same(before, full, stay): continue
		kept[_same(turn.to, full, top)] = true
	return kept.keys()

func _take(found: Array, state: Array, world: World, slot: int, gets: Dictionary) -> void:
	for item in range(_items.size()):
		var place: int = state[3][item]
		if place >= HELD: continue
		var top: int = _item_spots[place - SPOT].top if place >= SPOT else place
		if not gets.has(top): continue
		var at: Vector2 = _item_spots[place - SPOT].at if place >= SPOT else _where(world, top)[0].get_center()
		_change(found, state, world, slot, top, _moved(state[3], item, HELD + slot), at, "", 0, ["takes", slot, _items[item]])

func _lay(found: Array, state: Array, world: World, slot: int, item: int, gets: Dictionary) -> void:
	for top: int in gets:
		if not _is_floor[top]: continue
		var how := ["lays", slot, _items[item], names[top]]
		if _gate_floors.get(_items[item], {}).has(top): _change(found, state, world, slot, top, _moved(state[3], item, top), _rects[top].get_center(), "", 0, how)
		else: found.append([_same(world, false, top), _moved(state[3], item, top), how])
	for index in range(_item_spots.size()):
		var spot: Dictionary = _item_spots[index]
		if gets.has(spot.top) and not SPOT + index in state[3]:
			_change(found, state, world, slot, spot.top, _moved(state[3], item, SPOT + _drifts(state, item, index)), spot.at, "", 0, ["lays", slot, _items[item], spot.id])
	for thrown: Dictionary in _throws:
		if gets.has(thrown.top) and not SPOT + thrown.to in state[3]:
			_change(found, state, world, slot, thrown.top, _moved(state[3], item, SPOT + _drifts(state, item, thrown.to)), thrown.at, "", thrown.ticks, ["throws", slot, _items[item], _item_spots[thrown.to].id])

## A throw caught by a friend who is there, or by whoever threw it when it gets there first.
func _caught(found: Array, state: Array, world: World, slot: int, sure: bool) -> void:
	var item := _full(state, slot)
	if item < 0 or state[slot] >= names.size(): return
	var other := 1 - slot
	for thrown: Dictionary in _throws:
		if not _gets(world, 2 + int(sure), state[slot]).has(thrown.top) or SPOT + thrown.to in state[3]: continue
		var there: int = _item_spots[thrown.to].top
		if other != _idle and state[other] < names.size() and _full(state, other) < 0 and _gets(world, int(sure), state[other]).has(there):
			found.append([_tidy(_with(_with(state, slot, thrown.top, item, HELD + other), other, there), world), ["caught", slot, _items[item], other]])
		if not sure and _gets(world, 0, thrown.top).has(there) and thrown.at.distance_to(_item_spots[thrown.to].at) / FAST + (HOP / 2.0 if there != thrown.top else 0.0) <= thrown.ticks:
			found.append([_tidy(_with(state, slot, there, item, HELD + slot), world), ["caught", slot, _items[item], slot]])

func _with(state: Array, slot: int, place: int, item: int = -1, item_place: int = 0) -> Array:
	var made := [state[0], state[1], state[2], state[3].duplicate()]
	if slot >= 0: made[slot] = place
	if item >= 0: made[3][item] = item_place
	return made

## The spot an item put on spot `index` ends up on: a spring or a current may take it on.
func _drifts(state: Array, item: int, index: int) -> int:
	for leg: Dictionary in _legs:
		if leg.from != index: continue
		var there := {"items": {_items[item]: CarriedItems.at_spot(_item_spots[index].spot)}, "levers": _settings[state[2]].levers, "controls": _settings[state[2]].reels}
		if Seven.predicate(leg.when, stage, {}, there, {}, true): return leg.to
	return index

# --- Off a friend's head ---

## Jumps off a friend's head as steps, whether it stands or is in the air. Only empty hands stand on a head.
func _heads(found: Array, state: Array, world: World, sure: bool) -> void:
	for slot in range(2):
		var other := 1 - slot
		if state[slot] >= names.size() or _full(state, slot) >= 0: continue
		for way: Array in _ways_off(state, world, slot, sure):
			var after := _with(state, slot, way[1])
			var how := ["boosted", slot, way[0], way[1], way[2]]
			if state[other] < names.size(): after[other] = _homes[way[0]]
			elif way[2]:
				# It jumped off its pad for that, which may set something moving.
				after[other] = way[0]
				var turn := _turn(world, _pads_of(after), _laid_of(after))
				if turn != null:
					_both(found, after, world, turn, -1, null, 0, sure, how)
					continue
			found.append([_tidy(after, world), how])

## Platforms on their way in `turn`, which `slot` (-1: nobody) sets going, that `rider` gets onto off a friend in the air.
func _passing(found: Array, after: Array, world: World, turn: Turn, slot: int, at: Variant, lead: int, how: Array, rider: int) -> void:
	var other := 1 - rider
	if turn.moving.is_empty() or after[rider] >= names.size() or after[other] >= names.size() or _full(after, rider) >= 0 or _full(after, other) >= 0: return
	var key := "%d %d" % [after[rider], after[other]]
	if not turn.passed.has(key):
		var aboard: Dictionary = {}
		var mine := _gets(world, 0, after[rider])
		var alone := _rides(turn, 0, mine)
		for top: int in _gets(turn.to, 0, after[other]):
			if top - _still in turn.moving: continue
			var head: int = int(_where(turn.to, top)[1]) + LowGravity.HEAD_CM
			var wanted: Array = turn.moving.filter(func(index: int) -> bool: return not alone.has(_still + index))
			if wanted.is_empty(): break
			for zone: Rect2 in _tops_of_flights(turn.to, top, _where(turn.to, top)[0]):
				if not _boards_flier(world, mine, top, _where(turn.to, top)[0], zone): continue
				for index: int in wanted:
					for look in range(turn.looks.size()):
						if look >= int(aboard.get(_still + index, 1 << 20)): break
						var there: Array = turn.looks[look][index]
						if _jumps(zone, 0.0, head + int(low.rise), there[0], 0.0, there[1], false): aboard[_still + index] = look
		turn.passed[key] = aboard
	if turn.passed[key].is_empty(): return
	_both(found, after, world, turn, slot, at, lead, false, ["passing", rider, how], turn.passed[key], rider)

func _ways_off(state: Array, world: World, slot: int, sure: bool) -> Array:
	var key := "%d %d %d %s %s" % [slot, state[slot], state[1 - slot], _full(state, 1 - slot) >= 0, sure]
	if not world.boosts.has(key): world.boosts[key] = _off_heads(state, world, slot, sure)
	return world.boosts[key]

## What `slot` gets to off its friend's head and not by itself: [[the top the friend is on, the top it gets to, off a friend in the air]].
func _off_heads(state: Array, world: World, slot: int, sure: bool) -> Array:
	var other := 1 - slot
	var mine := _gets(world, int(sure), state[slot])
	var might := _gets(world, 0, state[slot])
	var steps: Array = []
	if state[other] >= names.size(): steps.append([_spots[state[other] - names.size()].top, Rect2(_spots[state[other] - names.size()].at, Vector2.ZERO)])
	else:
		for top: int in _gets(world, int(sure) + (2 if _full(state, other) >= 0 else 0), state[other]): steps.append([top, _where(world, top)[0]])
	var found: Array = []
	var known: Dictionary = {}
	for step: Array in steps:
		var head: int = int(_where(world, step[0])[1]) + LowGravity.HEAD_CM
		if not mine.keys().any(func(top: int) -> bool: return _jumps(_where(world, top)[0], _round[top], _where(world, top)[1], step[1], _round[step[0]] + (0.0 if sure else HEAD_CM), head, sure)): continue
		for top in range(names.size()):
			if mine.has(top) or might.has(top) or known.has(top) or world.shut.has(top): continue
			var there := _where(world, top)
			if not _jumps(step[1], _round[step[0]], head, there[0], _round[top], there[1], sure): continue
			known[top] = true
			found.append([step[0], top, false])
	if sure or _full(state, other) >= 0: return found
	for step: Array in steps:
		var head: int = int(_where(world, step[0])[1]) + LowGravity.HEAD_CM
		var beyond := range(names.size()).filter(func(top: int) -> bool: return not (mine.has(top) or might.has(top) or known.has(top) or world.shut.has(top)) and int(_where(world, top)[1]) <= head + int(low.rise) * 2 + Reach.MARGIN_UP_CM)
		if beyond.is_empty(): continue
		for zone: Rect2 in _tops_of_flights(world, step[0], step[1]):
			if not _boards_flier(world, mine, step[0], step[1], zone): continue
			for top: int in beyond:
				if known.has(top) or not _jumps(zone, 0.0, head + int(low.rise), _where(world, top)[0], _round[top], _where(world, top)[1], false): continue
				known[top] = true
				found.append([step[0], top, true])
	return found

## Whether a pip gets from one of `mine` onto the head of a friend who jumps from `at` on `top` and is somewhere in `zone` at the top of
## that: before the friend is past it, and from below soon after it set off, for the head only gets higher on the way.
func _boards_flier(world: World, mine: Dictionary, top: int, at: Rect2, zone: Rect2) -> bool:
	var head: int = int(_where(world, top)[1]) + LowGravity.HEAD_CM
	for from: int in mine:
		var here := _where(world, from)
		var most: int = int(low.up) + LowGravity.TOP_TICKS
		var last := most
		while last > 0 and LowGravity.rise(low, mini(last, int(low.up))) > int(here[1]) + int(low.rise) + Reach.MARGIN_UP_CM - head: last -= 1
		var met := at.grow(_round[top] + last * LowGravity.SPEED / 10.0).intersection(zone.grow((most - last) * LowGravity.SPEED / 10.0))
		if _jumps(here[0], _round[from], here[1], met, HEAD_CM, head, false): return true
	return false

## Where a pip that jumps from `at` on `top` can be while the jump is one its friend jumps off, for each top it can come down on: as
## far as it gets by then, and no farther from where it lands than it still flies.
func _tops_of_flights(world: World, top: int, at: Rect2) -> Array:
	var half: int = low.up
	var pace := LowGravity.SPEED / 10.0
	var late := LowGravity.TOP_TICKS + 1
	var out := at.grow(_round[top] + (half + late) * pace + Reach.MARGIN_CM)
	# There and back, turning on the way.
	var found: Array = [at.grow(_round[top] + (half - LowGravity.SPEED / LowGravity.STEER) * pace + LowGravity.SPEED / LowGravity.STEER * pace / 2.0 + Reach.MARGIN_CM)]
	for to: int in _next_to(world, 0, top):
		var there := _where(world, to)
		var left := LowGravity._fall_ticks(low, int(low.rise) + int(_where(world, top)[1]) - int(there[1])) + late
		var zone: Rect2 = out.intersection(there[0].grow(_round[to] + left * pace + Reach.MARGIN_CM))
		if zone.has_area() and not found.any(func(known: Rect2) -> bool: return known.encloses(zone)): found.append(zone)
	return found

# --- The search ---

## Every state from the start, by what may happen: {"states", "from" [parent, how], "sure" (its sure steps), "done"}.
func _search(sure_too: bool) -> Dictionary:
	var first := _tidy(_with(_begin, -1, 0), _world_of(_begin))
	var all: Array = [first]
	var from: Array = [[-1, []]]
	if _idle >= 0 and first[_idle] >= names.size():
		all = []
		from = []
		for step: Array in _steps(first, false, [_idle]):
			all.append(step[0])
			from.append([-1, step[1]])
	var ids: Dictionary = {}
	for index in range(all.size()): ids[_key(all[index])] = index
	var sure: Array = []
	var done: Dictionary = {}
	var at := 0
	while at < all.size():
		var state: Array = all[at]
		var world := _world_of(state)
		if [0, 1].all(func(slot: int) -> bool: return state[slot] >= names.size() and _spots[state[slot] - names.size()].goal) and _lit(state, world):
			done[at] = true
			sure.append([])
			at += 1
			continue
		if _idle < 0: _look(state, world, at)
		for step: Array in _steps(state, false):
			var key := _key(step[0])
			if ids.has(key): continue
			ids[key] = all.size()
			all.append(step[0])
			from.append([at, step[1]])
		if sure_too:
			var on: Dictionary = {}
			for step: Array in _steps(state, true):
				var key := _key(step[0])
				if not ids.has(key):
					ids[key] = all.size()
					all.append(step[0])
					from.append([at, step[1]])
				on[ids[key]] = true
			sure.append(on.keys())
		at += 1
		if all.size() > MOST_STATES:
			fault = "over %d states" % MOST_STATES
			break
	return {"states": all, "from": from, "sure": sure, "done": done}

## The states both pips can get into and never out of again, as messages with the steps there, the shortest of each kind.
func locks() -> Array[String]:
	var found: Array[String] = []
	for load: String in _each_load():
		_carry(load)
		for lock: String in _locks_now():
			if not lock in found: found.append(lock)
	return found

func _each_load() -> Array: return [""] if _loads.is_empty() else _loads

## Searches with `load` (one of _loads, "" for none) still to bring and the others delivered.
func _carry(load: String) -> void:
	_items = _asked.duplicate()
	_delivered = {}
	for id: String in _loads:
		if id == load: _items.append(id)
		else: _delivered[id] = _goal_spots[id].keys()[0]
	_begin = _start()

func _locks_now() -> Array[String]:
	var search := _search(true)
	for note: String in skips:
		if not skips[note].has("after"): skips[note].after = _path(search, skips[note].index)
	var many: int = search.states.size()
	states += many
	var before: Array = []
	before.resize(many)
	for index in range(many): before[index] = []
	for index in range(search.sure.size()):
		for to: int in search.sure[index]: before[to].append(index)
	var easily: Dictionary = {0: true}
	var waiting: Array = [0]
	while not waiting.is_empty():
		var at: int = waiting.pop_back()
		for to: int in (search.sure[at] if at < search.sure.size() else []):
			if not easily.has(to):
				easily[to] = true
				waiting.append(to)
	var out: Dictionary = search.done.duplicate()
	waiting = out.keys()
	while not waiting.is_empty():
		for index: int in before[waiting.pop_back()]:
			if out.has(index): continue
			out[index] = true
			waiting.append(index)
	var found: Array[String] = []
	if search.done.is_empty():
		found.append("no way to the goal was found")
		return found
	if not out.has(0): found.append("the goal is never surely reached from the start: a jump it needs is too close to call")
	var kinds: Dictionary = {}
	for index in range(many):
		if out.has(index) or not out.has(0): continue
		var state: Array = search.states[index]
		var last: int = search.from[index][0]
		if not out.has(last): continue
		var floors: Array = [_homes[_top_at(state[0])], _homes[_top_at(state[1])]]
		floors.sort()
		var kind := "%s %s %s" % [_settings[state[2]].levers, _settings[state[2]].reels, floors]
		if kinds.has(kind): continue
		kinds[kind] = index
	for kind: String in kinds: found.append("locked for good%s, %s, after: %s" % ["" if easily.has(kinds[kind]) else " (if a jump too close to call lands)", _say(search.states[kinds[kind]]), _path(search, kinds[kind])])
	locked += many - out.size()
	return found

var locked := 0
## The pip that does nothing but get about, -1 for none.
var _idle := -1

## How one pip does it all while its friend only walks, jumps and rides along, "" when it can't. What the friend stood on as
## the stage began counts as its doing, so it steps off first.
func alone() -> String:
	for slot in range(2):
		var told := ""
		for load: String in _each_load():
			_carry(load)
			_idle = 1 - slot
			var search := _search(false)
			_idle = -1
			_note_climbs(search, slot)
			if search.done.is_empty():
				told = ""
				break
			told = "%s does it all alone: %s" % [SLOTS[slot], _path(search, search.done.keys()[0])]
		if not told.is_empty(): return told
	return ""

func _note_climbs(search: Dictionary, slot: int) -> void:
	for index in range(search.states.size()):
		var state: Array = search.states[index]
		if state[slot] >= names.size(): continue
		for top: int in _gets(_world_of(state), 2 if _full(state, slot) >= 0 else 0, state[slot]):
			if top < _still and _is_floor[top] and not _begun.has(top) and not _climbed.has(top): _climbed[top] = "%s gets to %s with no help: %s" % [SLOTS[slot], names[top], _path(search, index)]

## Notes what a pip gets to in `state` that is no sure jump, or off a head where BOOSTS doesn't say so. Floors either pip
## could be on as the stage began are no skip: that is only the way back.
func _look(state: Array, world: World, index: int) -> void:
	if index == 0:
		for slot in range(2):
			for top: int in _gets(world, 0, _top_at(state[slot])): _begun[top] = true
	for slot in range(2):
		if state[slot] >= names.size() or _full(state, slot) >= 0: continue
		if not world.looked.has(state[slot]):
			world.looked[state[slot]] = true
			_look_close(state, world, index, slot)
		var key := "%d %d %d %s" % [slot, state[slot], state[1 - slot], _full(state, 1 - slot) >= 0]
		if world.looked.has(key): continue
		world.looked[key] = true
		for way: Array in _ways_off(state, world, slot, false):
			# On from a floor BOOSTS names is the level's own way.
			if _allows(_floor_of(way[1]), way[2]): continue
			var onto: Array = _gets(world, 0, way[1]).keys().filter(func(top: int) -> bool: return _is_floor[top] and not _gets(world, 0, state[slot]).has(top) and not (_begun.has(top) or _allows(top, way[2])))
			_note("%s %s" % ["air" if way[2] else "head", _family(_homes[way[1]])], {"kind": "air" if way[2] else "head", "index": index, "world": world, "step": way[0], "b": way[1], "slot": slot}, onto)

func _look_close(state: Array, world: World, index: int, slot: int) -> void:
	var surely := _gets(world, 1, state[slot])
	if surely.size() == _gets(world, 0, state[slot]).size(): return
	for a: int in surely:
		for b: int in _next_to(world, 0, a):
			if surely.has(b): continue
			var here := _where(world, a)
			var there := _where(world, b)
			var up: int = there[1] - here[1]
			var gap := int(_gap(here[0], _round[a], there[0], _round[b]))
			var onto: Array = _gets(world, 0, b).keys().filter(func(top: int) -> bool: return _is_floor[top] and not surely.has(top) and not _begun.has(top))
			_note("close %d %d %d %d" % [a, b, up, gap], {"kind": "close", "index": index, "world": world, "a": a, "b": b, "slot": slot, "up": up, "gap": gap}, onto)

## Keeps one note for each way, with every floor it leads to.
func _allows(top: int, in_air: bool) -> bool: return allowed.has(_family(top)) and (in_air or not str(allowed[_family(top)]).begins_with(SKILL))

## A floor's or a platform's own name; the cabins of one wheel ("one-0" to "one-3") share theirs.
func _family(top: int) -> String:
	return names[top].rstrip("0123456789").trim_suffix("-") if top >= _still and sim._platforms[top - _still][0].has("rim") else names[top]

func _note(key: String, note: Dictionary, onto: Array) -> void:
	if onto.is_empty(): return
	if not skips.has(key): skips[key] = note.merged({"onto": {}})
	for top: int in onto: skips[key].onto[top] = true

## Lifts, rafts and shut crossings empty hands get past without: from the lower floor each joins up to the higher, as the
## stage begins.
func _passed() -> Array[String]:
	var found: Array[String] = []
	var world := _world_of(_begin)
	var ways: Dictionary = {}
	for index in range(sim._platforms.size()): ways[_still + index] = sim._platforms[index][1]
	for index: int in world.shut:
		if stage.get("gates", []).any(func(gate: Dictionary) -> bool: return str(gate.route_id) == names[index]): ways[index] = sim.level.bridges.filter(func(bridge: Dictionary) -> bool: return str(bridge.id) == names[index])
	for way: int in ways:
		for stop: Dictionary in ways[way]:
			var ends := [names.find(str(stop.from_surface)), names.find(str(stop.to_surface))]
			if ends[0] == ends[1] or -1 in ends: continue
			if _tops[ends[0]] > _tops[ends[1]]: ends.reverse()
			var got: Dictionary = {ends[0]: true}
			var waiting: Array = [ends[0]]
			while not waiting.is_empty():
				for b: int in _next_to(world, 0, waiting.pop_back()):
					if got.has(b) or b == way: continue
					got[b] = true
					waiting.append(b)
			var note := "one pip gets from %s up to %s alone, past %s, as the stage begins" % [names[ends[0]], names[ends[1]], names[way]]
			if got.has(ends[1]) and not _free.has(names[ends[1]]) and not note in found: found.append(note)
	return found

## The skips as messages, each with the steps there. Call after locks() and alone().
func skipped() -> Array[String]:
	var found := _passed()
	for top: int in _climbed:
		if not _free.has(names[top]): found.append(_climbed[top] + ", which CLIMBS doesn't allow")
	for key: String in skips:
		var skip: Dictionary = skips[key]
		var onto := ", ".join(skip.onto.keys().filter(func(top: int) -> bool: return top != skip.b).map(func(top: int) -> String: return names[top]))
		var there: String = skip.after
		if skip.kind == "close": found.append("a jump too close to call from %s (%d up, %d across) gets onto %s%s. Real tries: %s. After: %s" % [_name(skip.world, skip.a), skip.up, skip.gap, _name(skip.world, skip.b), "" if onto.is_empty() else " and so to " + onto, _tries(skip.world, skip.a, skip.b), there])
		else: found.append("%s off its friend%s on %s gets onto %s%s, which BOOSTS doesn't allow%s. After: %s" % [SLOTS[skip.slot], " in the air, from a jump" if skip.kind == "air" else "'s head", _name(skip.world, skip.step), _name(skip.world, skip.b), "" if onto.is_empty() else " and so to " + onto, " but by skill. Real tries: %s" % _boosted(skip.world, skip.step, skip.b) if skip.kind == "air" else "", there])
	return found

func _tries(world: World, a: int, b: int) -> String:
	_settle(world)
	return "%d of %d" % Reach.tries(sim, _as_top(world, a), _as_top(world, b), _surface(world, a), [_surface(world, b)])

func _boosted(world: World, a: int, b: int) -> String:
	_settle(world)
	return "%d of %d" % Reach.boosted(sim, _as_top(world, a), _as_top(world, b), _surface(world, a), [_surface(world, b)], _next_to(world, 0, a).map(func(top: int) -> Array: return _as_top(world, top)))

func _settle(world: World) -> void:
	_put(world.setting, world.pads, world.laid)
	sim._refresh_routes()
	sim._decks = {}

func _as_top(world: World, top: int) -> Array:
	var here := _where(world, top)
	return [here[0], _round[top], here[1]]

## The surface id a pip on `top` has: a platform's is its stop's.
func _surface(world: World, top: int) -> String:
	return names[top] if top < _still else str(sim._platforms[top - _still][1][_settings[world.setting].stops[top - _still]].id)

func _name(world: World, top: int) -> String:
	return names[top].trim_prefix(LowGravity.ON).replace("scenery-", "") + (" (at %d)" % _where(world, top)[1] if top >= _still else "")

func _say(state: Array) -> String:
	var world := _world_of(state)
	var parts: Array = []
	for slot in range(2): parts.append("%s on %s" % [SLOTS[slot], _name(world, state[slot]) if state[slot] < names.size() else _spots[state[slot] - names.size()].name])
	for index in range(_items.size()):
		var place: int = state[3][index]
		parts.append("%s %s" % [_items[index], "held by " + SLOTS[place - HELD] if place >= HELD and place < AWAY else "on " + (_item_spots[place - SPOT].id if place >= SPOT else names[place])])
	var held: Dictionary = _settings[state[2]]
	for id: String in held.levers:
		if held.levers[id]: parts.append(id + " pulled")
	for id: String in held.reels: parts.append("%s at %s" % [id, held.reels[id]])
	return ", ".join(parts)

func _path(search: Dictionary, index: int) -> String:
	var said: Array = []
	while index >= 0:
		var step: Array = search.from[index]
		if step[1].is_empty(): break
		said.push_front(_tell(step[1], search.states[index]))
		index = step[0]
	return "the start" if said.is_empty() else "; ".join(said)

func _tell(how: Array, state: Array) -> String:
	var world := _world_of(state)
	var who: String = SLOTS[how[1]] if how.size() > 1 and how[0] != "waits" else ""
	var ends := ""
	if how[0] in ["leaves", "stands", "works", "takes", "lays", "throws", "waits"] and how.size() >= 5 or how[0] == "waits":
		ends = " (now %s, %s)" % [_place(world, state[0], "p0"), _place(world, state[1], "p1")]
	match str(how[0]):
		"goes": return "%s goes to %s" % [who, _name(world, how[2])]
		"leaves": return "%s leaves %s%s" % [who, how[2], ends]
		"stands": return "%s stands on %s%s" % [who, how[2], ends]
		"works": return "%s works %s%s" % [who, how[2], ends]
		"takes": return "%s takes %s%s" % [who, how[2], ends]
		"lays": return "%s puts %s on %s%s" % [who, how[2], how[3], ends]
		"throws": return "%s throws %s to %s%s" % [who, how[2], how[3], ends]
		"caught": return "%s throws %s, %s catches it" % [who, how[2], SLOTS[how[3]]]
		"boosted": return "%s jumps off its friend%s on %s onto %s" % [who, " in the air, from a jump" if how[4] else "'s head", _name(world, how[2]), _name(world, how[3])]
		"passing": return "%s, and %s jumps off its friend in the air onto what moves" % [_tell(how[2] + [state[0], state[1]], state), who]
	return "both wait%s" % ends

func _place(world: World, place: int, who: String) -> String:
	return "%s on %s" % [who, _name(world, place) if place < names.size() else _spots[place - names.size()].name]
