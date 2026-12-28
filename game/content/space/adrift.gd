extends RefCounted
## What floats beside a space stage's floors: small rocks, laid out from the floors alone, and the level's own lost things (its
## dressing's "space" {"drift"}). One rule for every level: whatever a pip might get to holds still and is stood on where it is
## drawn, and all else is far out of reach and drifts.
##
## lay() is worked out once with the level (levels.gd) and kept in its stage as "adrift", which presentation/space_world.gd draws,
## so what is drawn and what is stood on are one thing: {"rocks": [[x, top, z, size, held], ...], "things": [[x, y, z, held], ...]},
## cm, size in hundredths, held 1 or adrift 0 (2: adrift and left as its level gives it), the things in lost()'s order. What drifts must not pass for a step: rocks are small,
## well off the floors and drawn bare, and a broad thing (broad()) is well off them too and drawn SMALL. The solid shapes join the stage's scenery (shapes()).
##
## What is held beside a floor is that floor's own: surely jumped to and back, and no better a place to jump from, or to, than the
## floor itself is, whatever a friend adds (_adds). Full hands can't jump, so nothing they float down from is in reach of it either
## (_drops_onto). So none is a way past a puzzle, and nobody and nothing is left on one. A lost thing keeps the place its level
## gives it where that is so there, else it is laid beside a floor like a rock.
const LowGravity = preload("res://core/physical/low_gravity.gd")
const Solid = preload("res://core/solid_footprint.gd")
const Kit = preload("res://content/space/kit.gd")
const Sets = preload("res://content/space/sets.gd")
const PREFIX := "adrift_"
## A rock at size 1 (the crag of home_remodel.glb): its cap's half width, how far over its middle the cap is stood on, and how deep it goes, cm.
const ROCK_WIDE := 15
const ROCK_TOP := 2
const ROCK_DEEP := 30
const NEAR_SIZE := [190, 260]
const FAR_SIZE := [90, 150]
## A near rock's rim is this far off its floor (cm), and its top this much over it: behind the floor, beside it and before it, where
## a pip on it stays in view.
const OUT := [60, 140]
const OVER := {"back": [5, 70], "left": [0, 60], "right": [0, 60], "front": [0, 20]}
const SIDES := ["back", "left", "back", "right", "back", "front"]
const TRIES := 18
const A_FLOOR := 3
const NEAR_MOST := 10
const APART := 240
## Kept free round each of them (cm).
const ROOM := 45
## And between two of them, so none is drawn into another.
const CROWD := 90
## Those adrift: behind and beside, and deep.
const FAR_OUT := [800, 1300]
const FAR_OVER := {"back": [-600, -200], "left": [-600, -200], "right": [-600, -200]}
const FAR_SIDES := ["back", "left", "back", "right"]
const FAR_MOST := 10
const FAR_TRIES := 90
## A drifter must not pass for a step: rocks are this far (cm as the camera sees it) from every floor and everything stood on,
## and so is a lost thing at least BROAD (cm, its half width as drawn), which is also drawn SMALL.
const ROCK_CLEAR := 150
const THING_CLEAR := 250
const BROAD := 15
const SMALL := 0.5
## A lost thing with a floor or car this little (cm) over its top carries it: it is no drifter, and stays as its level gives it.
const CARRIES := 30
## And one whose top its level gives this far (cm) under every floor is far off already, and stays as given too.
const DEEP := 600
## Across and up the screen, of the camera that never turns (content/space/kit.gd DRESSING "from").
const SCREEN_RIGHT := Vector3(0.958, 0.0, -0.287)
const SCREEN_UP := Vector3(-0.143, 0.867, -0.477)
## What is added to the furthest jump there is: for things to be out of reach for certain.
const SPARE := 30
## What a friend adds to a jump's height: nothing, its head, its head at the top of its own jump.
const FRIEND := [0, LowGravity.HEAD_CM, LowGravity.HEAD_CM + 100]
## A jump with this much to spare is made whenever it is tried, and with EASY the first time, onto a top as small as these.
const SURE := 45
const EASY := 110
## How far apart (cm) the heights of a car on its way are looked at.
const LOOK := 60
## How much past the numbers (cm up) a jump might yet land.
const HAIR := 5
## The way to the camera, which never turns: what is this much further along x and z, a cm higher, is drawn over the same spot, thousandths.
const TO_CAMERA := Vector2i(500, 1667)
## How thick a floor is drawn, and a pip, cm.
const SLAB := 40
const PIP := 84
## The furthest a jump off a moving car is carried, cm a tick.
const CARRIED := 7

static func lay(level: Dictionary, stage: Dictionary, data: Dictionary) -> Dictionary:
	var here: Array = level.islands.map(func(island: Dictionary) -> String: return str(island.id))
	var standing: Array = Solid.tops(level.get("item_spots", []) + stage.get("levers", []) + stage.get("controls", []) + stage.get("scenery", [])).filter(func(thing: Dictionary) -> bool: return str(thing.get("surface_id", "")) in here)
	var low := LowGravity.plan(level, stage, standing)
	if low.is_empty(): return {}
	var floors: Array = low.floors.map(func(floor: Dictionary) -> Dictionary: return {"box": _rect(floor.rect), "top": int(floor.top)})
	var tops: Array = low.landings.map(func(top: Dictionary) -> Dictionary: return {"box": _rect(top.rect), "low": int(top.top), "high": int(top.get("high", top.top)), "carried": CARRIED if top.has("high") else 0, "prop": top.has("mid")})
	var pick := RandomNumberGenerator.new()
	pick.seed = hash("%s %s" % [level.id, stage.id])
	# What drifts out of reach: nothing laid later may bring a pip to it.
	var free: Array = []
	var things: Array = lost(data, level.islands).map(func(thing: Dictionary) -> Array: return _lay_thing(pick, low, floors, tops, free, thing))
	var rocks: Array = []
	if not data.get("space", {}).get("rocks", true):
		_aside(level, stage, low, floors, tops, lost(data, level.islands), things)
		return {"rocks": rocks, "things": things}
	var beside: Dictionary = {}
	for turn in range(TRIES):
		for floor in range(floors.size()):
			if rocks.size() >= NEAR_MOST: break
			if int(beside.get(floor, 0)) >= A_FLOOR: continue
			var size := pick.randi_range(NEAR_SIZE[0], NEAR_SIZE[1])
			var at := _beside(pick, floors[floor], SIDES[(turn + floor) % SIDES.size()], size * ROCK_WIDE / 100, OUT, OVER)
			var rock := [at.x, at.y, at.z, size]
			if not _fits(low, [_spot(rock)], floors[floor], tops, free): continue
			tops.append(_spot(rock))
			rocks.append(rock + [1])
			beside[floor] = int(beside.get(floor, 0)) + 1
	var far := 0
	for turn in range(FAR_TRIES):
		if far >= FAR_MOST: break
		var size := pick.randi_range(FAR_SIZE[0], FAR_SIZE[1])
		var at := _beside(pick, floors[pick.randi_range(0, floors.size() - 1)], FAR_SIDES[turn % FAR_SIDES.size()], size * ROCK_WIDE / 100, FAR_OUT, FAR_OVER)
		var rock := [at.x, at.y, at.z, size]
		if not _far(low, [_spot(rock)], tops) or not _clear(_spot(rock).box, at.y - size * ROCK_DEEP / 100, at.y, tops, ROCK_CLEAR): continue
		if rocks.any(func(other: Array) -> bool: return Vector2i(other[0] - rock[0], other[2] - rock[2]).length_squared() < APART * APART): continue
		rocks.append(rock + [0])
		far += 1
	_aside(level, stage, low, floors, tops, lost(data, level.islands), things)
	return {"rocks": rocks, "things": things}

## Once all that holds still is laid: a broad drifter drawn near any of it moves well off, or down out of sight. Left as given
## are one that carries a floor or car (_carries), like the rails under a train, and one DEEP under them all.
static func _aside(level: Dictionary, stage: Dictionary, low: Dictionary, floors: Array, tops: Array, given: Array, things: Array) -> void:
	var pick := RandomNumberGenerator.new()
	pick.seed = hash("%s %s aside" % [level.id, stage.id])
	for index in range(things.size()):
		var place: Array = things[index]
		var thing: Dictionary = given[index]
		if place[3] == 1: continue
		var own := Vector3i((Vector3(thing.at[0], thing.at[1], thing.at[2]) * 100.0).round())
		var deep := floors.all(func(floor: Dictionary) -> bool: return int(floor.top) - own.y - _drawn(thing).y >= DEEP)
		if deep or _carries(thing, own, tops):
			things[index] = [own.x, own.y, own.z, 2]
			continue
		if not broad(thing) or _thing_clear(thing, Vector3i(place[0], place[1], place[2]), tops): continue
		things[index] = [own.x, own.y - LowGravity.SKY, own.z, 0]
		for turn in range(FAR_TRIES):
			var at := _beside(pick, floors[pick.randi_range(0, floors.size() - 1)], FAR_SIDES[turn % FAR_SIDES.size()], _drawn(thing).x, FAR_OUT, FAR_OVER)
			if not _thing_clear(thing, at, tops) or not _far(low, _circles(thing, at), tops): continue
			things[index] = [at.x, at.y, at.z, 0]
			break

## A lost thing's half width and height as drawn, cm: its set's "half" (content/space/sets.gd), else its solid circles.
static func _drawn(thing: Dictionary) -> Vector2i:
	var found := Vector2i.ZERO
	for spec: Dictionary in thing.props:
		var on: Array = spec.get("at", [0, 0])
		var off := maxi(absi(int(on[0])), absi(int(on[1])))
		var up := roundi(float(spec.get("up", 0.0)) * 100.0)
		var row := Sets.row(str(spec.kind))
		if row.has("half"):
			var half: Vector3 = row.half * float(spec.get("size", 1.0)) * 100.0
			found = found.max(Vector2i(off + roundi(maxf(half.x, half.y)), up + roundi(half.z)))
		for circle: Array in Kit.solid(spec):
			if circle.size() > 3: found = found.max(Vector2i(off + maxi(absi(int(circle[0])), absi(int(circle[1]))) + int(circle[2]), up + int(circle[3])))
	return found

## Whether a floor or car of the stage rests on the thing at `at`: it lies still, under it, its top at most CARRIES below.
static func _carries(thing: Dictionary, at: Vector3i, tops: Array) -> bool:
	# What holds something up lies dead still.
	if float(thing.get("bob", 0.12)) != 0.0 or float(thing.get("turn", 0.06)) != 0.0 or thing.has("slide"): return false
	return thing.props.any(func(spec: Dictionary) -> bool:
		var row := Sets.row(str(spec.kind))
		if not row.has("half"): return false
		var half: Vector3 = row.half * float(spec.get("size", 1.0)) * 100.0
		var on: Array = spec.get("at", [0, 0])
		var foot := Rect2i(at.x + int(on[0]) - int(half.x), at.z + int(on[1]) - int(half.y), int(half.x) * 2, int(half.y) * 2)
		var top := at.y + roundi(float(spec.get("up", 0.0)) * 100.0 + half.z)
		return tops.any(func(other: Dictionary) -> bool: return not other.prop and foot.intersects(other.box) and int(other.low) - top >= -SLAB / 2 and int(other.low) - top <= CARRIES))

## Whether a lost thing is broad enough to be taken for a step.
static func broad(thing: Dictionary) -> bool: return _drawn(thing).x >= BROAD

static func _thing_clear(thing: Dictionary, at: Vector3i, tops: Array) -> bool:
	var size := Vector2i(Vector2(_drawn(thing)) * SMALL)
	return _clear(Rect2i(at.x - size.x, at.z - size.x, size.x * 2, size.x * 2), at.y, at.y + size.y, tops, THING_CLEAR)

## Whether `box`, from `bottom` to `top` cm, is drawn at least `clear` off every one of `tops`.
static func _clear(box: Rect2i, bottom: int, top: int, tops: Array, clear: int) -> bool:
	var mine := _seen(box, bottom, top)
	return tops.all(func(other: Dictionary) -> bool:
		var theirs := _seen(other.box, int(other.under) + LowGravity.HEAD_CM if other.has("under") else int(other.low) - SLAB, int(other.high))
		return Vector2(maxf(0.0, maxf(theirs.position.x - mine.end.x, mine.position.x - theirs.end.x)), maxf(0.0, maxf(theirs.position.y - mine.end.y, mine.position.y - theirs.end.y))).length() >= clear)

## The screen's box round a box of the world, cm.
static func _seen(box: Rect2i, bottom: int, top: int) -> Rect2:
	var found := Rect2()
	var first := true
	for x: int in [box.position.x, box.end.x]:
		for y: int in [bottom, top]:
			for z: int in [box.position.y, box.end.y]:
				var at := Vector3(x, y, z)
				var on := Vector2(at.dot(SCREEN_RIGHT), at.dot(SCREEN_UP))
				found = Rect2(on, Vector2.ZERO) if first else found.expand(on)
				first = false
	return found

## Where a lost thing goes, [x, y, z, held]; its tops join `tops`, or `free` when it drifts.
static func _lay_thing(pick: RandomNumberGenerator, low: Dictionary, floors: Array, tops: Array, free: Array, thing: Dictionary) -> Array:
	var own := Vector3i((Vector3(thing.at[0], thing.at[1], thing.at[2]) * 100.0).round())
	var spots := _circles(thing, own)
	# Nothing to stand on: a pip goes through it, wherever it is.
	if spots.is_empty(): return [own.x, own.y, own.z, 0]
	if _far(low, spots, tops):
		free.append_array(spots)
		return [own.x, own.y, own.z, 0]
	if floors.any(func(floor: Dictionary) -> bool: return _fits(low, spots, floor, tops, free)):
		tops.append_array(spots)
		return [own.x, own.y, own.z, 1]
	# Its middle, how far it reaches from there and how high its lowest top is.
	var all: Rect2i = spots[0].box
	var lowest := int(spots[0].low)
	for spot: Dictionary in spots:
		all = all.merge(spot.box)
		lowest = mini(lowest, int(spot.low))
	var off := own - Vector3i(all.get_center().x, lowest, all.get_center().y)
	for turn in range(TRIES * 4):
		var held := turn < TRIES * 2
		var floor: Dictionary = floors[turn % floors.size() if held else pick.randi_range(0, floors.size() - 1)]
		var at := off + _beside(pick, floor, (SIDES if held else FAR_SIDES)[turn % FAR_SIDES.size()], maxi(all.size.x, all.size.y) / 2, OUT if held else FAR_OUT, OVER if held else FAR_OVER)
		spots = _circles(thing, at)
		if not (_fits(low, spots, floor, tops, free) if held else _far(low, spots, tops)): continue
		(tops if held else free).append_array(spots)
		return [at.x, at.y, at.z, int(held)]
	# No room anywhere: down out of sight.
	return [own.x, own.y - LowGravity.SKY, own.z, 0]

## Whether something with these tops may hang beside `floor` to be stood on.
static func _fits(low: Dictionary, spots: Array, floor: Dictionary, tops: Array, free: Array) -> bool:
	return spots.all(func(spot: Dictionary) -> bool:
		var over := int(spot.low) - int(floor.top)
		if over < 0 or _room(low, over + 5, 0, _gap(spot.box, floor.box)) < EASY: return false
		if free.any(func(thing: Dictionary) -> bool: return _might(low, spot, thing)): return false
		return tops.all(func(top: Dictionary) -> bool: return not spot.box.grow(CROWD if top.has("under") else ROOM).intersects(top.box) and not _drops_onto(low, top, spot) and not _hides(spot, top) and (top.box == floor.box or not _adds(low, spot, floor, top))))

## Whether a rock or lost thing at `spot` is drawn over the floor or car `top`, or that over a pip on it.
static func _hides(spot: Dictionary, top: Dictionary) -> bool:
	if top.prop: return false
	return _covers(spot.box, spot.under + LowGravity.HEAD_CM, spot.high, top.box, top.low, top.high) or _covers(top.box, top.low - SLAB, top.high, spot.box, spot.high, spot.high + PIP)

## Whether box `a`, from `a_low` to `a_high` cm, is drawn over any of box `b`, from `b_low` to `b_high`.
static func _covers(a: Rect2i, a_low: int, a_high: int, b: Rect2i, b_low: int, b_high: int) -> bool:
	for up in range(maxi(0, a_low - b_high), a_high - b_low + 1, 10):
		if Rect2i(b.position + TO_CAMERA * up / 1000, b.size).intersects(a): return true
	return false

## Whether nothing gets to any of these tops.
static func _far(low: Dictionary, spots: Array, tops: Array) -> bool:
	return spots.all(func(spot: Dictionary) -> bool: return tops.all(func(top: Dictionary) -> bool: return not spot.box.grow(ROOM).intersects(top.box) and not _might(low, top, spot)))

## The solid shapes of what `laid` (lay()) says holds still, as scenery props (Solid.scenery) that stand on no floor.
static func shapes(laid: Dictionary, data: Dictionary, islands: Array) -> Array:
	var found: Array = []
	for rock: Array in laid.get("rocks", []):
		if rock[4] == 1: found.append(_shape("rock", [_spot(rock)]))
	var things := lost(data, islands)
	for index in range(laid.get("things", []).size()):
		var at: Array = laid.things[index]
		if at[3] == 1: found.append(_shape(str(things[index].props[0].kind), _circles(things[index], Vector3i(at[0], at[1], at[2]))))
	return found

static func _shape(kind: String, spots: Array) -> Dictionary:
	var at: Vector2i = spots[0].at
	return {"kind": PREFIX + kind, "surface": "", "at": [at.x, at.y], "solid": spots.map(func(spot: Dictionary) -> Array: return [spot.at.x - at.x, spot.at.y - at.y, spot.round, spot.low, 1, spot.under])}

static func is_adrift(id: String) -> bool: return id.begins_with("scenery-" + PREFIX)

## The dressing's lost things, else a rowing boat with its lantern and a crate, far behind the `islands`.
static func lost(data: Dictionary, islands: Array) -> Array:
	var space: Dictionary = data.get("space", {})
	if space.has("drift"): return space.drift
	var all := _rect(islands[0].rect_cm)
	for island: Dictionary in islands: all = all.merge(_rect(island.rect_cm))
	var west := all.position.x / 100.0
	var wide := all.size.x / 100.0
	# The higher its floors, the further a pip that jumps off them comes down.
	var back := all.position.y / 100.0 - 19.0
	for island: Dictionary in islands: back = minf(back, all.position.y / 100.0 - 19.0 - float(island.height_cm) / 200.0)
	return [{"props": [{"kind": "boat", "at": [0, 0]}, {"kind": "lantern", "at": [38, 0], "size": 0.55, "up": 0.14}], "at": [west + wide * 0.4, -10.4, back], "bob": 0.14, "turn": 0.05, "slide": [0.1, 0.0]},
		{"props": [{"kind": "crate", "at": [0, 0], "size": 0.9}], "at": [west + wide * 0.72, -11.0, back - 1.0], "turn": 0.22}]

## A place beside `floor` for something that reaches `half` from its middle, its top at y.
static func _beside(pick: RandomNumberGenerator, floor: Dictionary, side: String, half: int, out: Array, over: Dictionary) -> Vector3i:
	var from: Vector2i = floor.box.position
	var to: Vector2i = floor.box.end
	var off := pick.randi_range(out[0], out[1]) + half
	var share := pick.randi_range(-5, 105)
	var x := from.x + (to.x - from.x) * share / 100
	var z := from.y + (to.y - from.y) * share / 100
	match side:
		"back": z = from.y - off
		"front": z = to.y + off
		"left": x = from.x - off
		_: x = to.x + off
	return Vector3i(x, int(floor.top) + pick.randi_range(over[side][0], over[side][1]), z)

static func _spot(rock: Array) -> Dictionary:
	return _place(Vector2i(rock[0], rock[2]), int(rock[3]) * ROCK_WIDE / 100, rock[1], int(rock[1]) - int(rock[3]) * ROCK_DEEP / 100)

static func _place(at: Vector2i, wide: int, top: int, bottom: int) -> Dictionary:
	return {"at": at, "round": wide, "box": Rect2i(at.x - wide, at.y - wide, wide * 2, wide * 2), "low": top, "high": top, "under": bottom - LowGravity.HEAD_CM, "carried": 0, "prop": true}

## A lost thing's solid circles with it at `at`.
static func _circles(thing: Dictionary, at: Vector3i) -> Array:
	var found: Array = []
	for spec: Dictionary in thing.props:
		var on: Array = spec.get("at", [0, 0])
		var foot := at.y + roundi(float(spec.get("up", 0.0)) * 100.0)
		for circle: Array in Kit.solid(spec):
			if circle.size() > 3: found.append(_place(Vector2i(at.x + int(on[0]) + int(circle[0]), at.z + int(on[1]) + int(circle[1])), int(circle[2]), foot + int(circle[3]), at.y))
	return found

static func _rect(rect: Array) -> Rect2i: return Rect2i(int(rect[0]), int(rect[1]), int(rect[2]) - int(rect[0]), int(rect[3]) - int(rect[1]))

static func _gap(a: Rect2i, b: Rect2i) -> int:
	var apart := Vector2i(maxi(0, maxi(b.position.x - a.end.x, a.position.x - b.end.x)), maxi(0, maxi(b.position.y - a.end.y, a.position.y - b.end.y)))
	return int(Vector2(apart).length())

## Whether anything might ever get from top `a` to top `b`: a jump off a friend in the air, with SPARE to go.
static func _might(low: Dictionary, a: Dictionary, b: Dictionary) -> bool:
	return _room(low, int(b.low) - int(a.high) - HAIR, FRIEND[-1], _gap(a.box, b.box), int(a.carried)) >= -SPARE

## How much further (cm) than `gap` a jump goes to something `up` higher, with `friend` more height under it.
static func _room(low: Dictionary, up: int, friend: int, gap: int, carried: int = 0) -> int:
	var far := LowGravity.reach_cm(low, up - friend, carried)
	return far - gap if far >= 0 else -LowGravity.SKY

## Whether a pip with full hands might float off the floor or crossing `top` onto `spot`.
static func _drops_onto(low: Dictionary, top: Dictionary, spot: Dictionary) -> bool:
	var down := int(top.high) - int(spot.low)
	return not top.prop and down > 0 and _gap(top.box, spot.box) <= LowGravity._fall_ticks(low, down) * (LowGravity.SPEED / 10 + int(top.carried)) + LowGravity.TOP_GRIP_CM + SPARE

## Whether the rock `spot` beside `floor` is a better way than the floor to or from `top`, wherever a car is on its way.
static func _adds(low: Dictionary, spot: Dictionary, floor: Dictionary, top: Dictionary) -> bool:
	if not _might(low, spot, top) and not _might(low, top, spot): return false
	var rect: Rect2i = top.box
	var places: Array = [rect]
	if int(top.carried) > 0: places = [rect.position, rect.end, Vector2i(rect.end.x, rect.position.y), Vector2i(rect.position.x, rect.end.y)].map(func(corner: Vector2i) -> Rect2i: return Rect2i(corner, Vector2i.ZERO))
	for place: Rect2i in places:
		var from_rock := _gap(spot.box, place)
		if maxi(_room(low, int(top.low) - int(spot.low) - HAIR, FRIEND[-1], from_rock, int(top.carried)), _room(low, int(spot.low) - int(top.high) - HAIR, FRIEND[-1], from_rock, int(top.carried))) < -SPARE: continue
		var from_floor := _gap(floor.box, place)
		for height in range(int(top.low), int(top.high) + LOOK, LOOK):
			for way: int in [1, -1]:
				var up := (height - int(floor.top)) * way
				var over := (height - int(spot.low)) * way
				if _room(low, up, 0, from_floor) >= SURE: continue
				for friend: int in FRIEND:
					var room := _room(low, over - HAIR, friend, from_rock, int(top.carried))
					if room >= -SPARE and room > _room(low, up - HAIR, friend, from_floor, int(top.carried)): return true
	return false
