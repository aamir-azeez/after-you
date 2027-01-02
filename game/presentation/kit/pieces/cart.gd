extends "res://presentation/kit/pieces/piece.gd"
## World kit: a deck on a cart (rules 20's rolling deck, core/blocks/stage_blocks.gd rolling_deck), in its "cart" style
## (content/dressing/prop_styles.gd): assets/models/deck_cart.glb.
##
## The deck (`root`) hangs on an arm between the two heights it has and always stays level, so whoever rides it is only
## carried along (kit/new_pieces.gd ride). A plate on the near front axle turns half round on a roll that tips it, and its peg
## works the arm through the red rod. Afloat nothing turns and the arm keeps still.
##
## Half of each wheel is painted light, and how the halves stand goes with how the deck stands. Over a dip (kit/cart_track.gd)
## the cart goes down with the boards and up again, or floats low in the water when it holds any.
##
## A small sleeper sits on the deck and moves to the back while somebody rides there. `followers` keep behind the cart, in
## file along the near boards: where they are is read from where it is and from the water in the dips (wade), so any moment
## shows the same. Two ropes run from it to the two ends of the track, lying along it.
##
## A film (services/ending_scene.gd) works it by its parts, each a "placed" node: "DeckFront" and "CartHatch" turn, and "CartLift" goes up
## as far as the lowered deck is to rise, where it stands, arm and all. It puts "CartSleeper" and "FrontLine" away by name
## (journey_world.gd ending_hides()).
##
## Everything is read from the platform: where its deck and its cart stand at each stop. A level's stages each have their
## own platform, yet there is one cart: as a stage opens it rolls in from where the last one left it (roll_in).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Models = preload("res://presentation/kit/models.gd")
const Track = preload("res://presentation/kit/cart_track.gd")
const Gull = preload("res://presentation/kit/gull.gd")
const Fade = preload("res://presentation/kit/fade.gd")
const Meshes = preload("res://presentation/kit/cart_meshes.gd")
const LabelBubble = preload("res://presentation/kit/label_bubble.gd")
const FilmHandle = preload("res://presentation/kit/film_handle.gd")
const MODEL := "res://assets/models/deck_cart.glb"
const COLORS := {"white": Color("ece3cd"), "white_low": Color("dacdb0"), "low": Color("3d6688"), "blue": Color("3d6688"), "floor": Color("cdb78b"), "inside": Color("b39c74"),
	"side_bar": Color("d79a36"), "front": Color("e2702a"), "front_dark": Color("c05f22"), "dot": Color("26282c"), "light": Color("f1e7cd"), "dark": Color("3f2b22"), "metal": Color("6d7680"),
	"rope": Color("b8935a"), "wood": Color("9b7653"), "red": Color("cc4f3a"), "cloth": Color("b9482f"), "cloth_light": Color("e6d8ba")}
const SLEEPER_COLORS := {"feather": Color("f2ede0"), "wing": Color("9aa6ab"), "eye": Color("26282c"), "beak": Color("dd9a3c")}
const WHEEL := 0.7
## How high the cart's wheels stand under the low floors (the track's bed).
const BED := Track.BED
## The arm's bolt in the cart's space, its length to the deck's pin, and the pin under the middle of the deck's top.
const PIVOT := Vector3(0.92, 0.154, 0)
const ARM_LONG := 1.973
const PIN := Vector3(-0.17, -0.34, 0)
## The arm's lean with the deck up and down.
const LEAN_UP := deg_to_rad(75.0)
const LEAN_DOWN := deg_to_rad(-14.5)
## How much higher the deck is when it is up.
const RISE := 2.4
## The linkage: the axles along x and across, how high they are, the peg's place on its plate with the deck up, the rod's length, and
## the crank on the arm's axle with its angle from the arm.
const AXLES := [-1.05, 0.65]
const AXLE_Y := -0.3
const AXLE_Z := 0.63
const PEG := Vector2(0.2816, deg_to_rad(271.8))
const ROD := 0.445
const CRANK := Vector2(0.40, deg_to_rad(151.5))
## Where the deck's front part, the hatch at the back and the cloth's loose end hang.
const DECK_FRONT := Vector3(0.56, -0.56, 0)
const HATCH := Vector3(-2.47, 0.07, 0)
const CLOTH_END := Vector3(0.62, 0.02, 0.42)
## Where a line hangs from the deck's front.
const FRONT := Vector3(1.16, -0.30, 0)
const LINE_LONG := 0.42
## How low it floats: its wheels this far under the track's boards.
const AFLOAT := -0.47
## The sleeper's size, and where it sits: on the deck's far corner, and at the back while somebody rides.
const SLEEPER_SIZE := 2.7
const PERCH_DECK := Vector3(-0.36, -0.10, -0.34)
const PERCH_BACK := Vector3(-1.46, 0.46, -0.30)
const HOP_SECONDS := 0.7
## The first follower's place behind the cart, and the room between two.
const FOLLOW_BACK := 3.75
const FOLLOW_GAP := 0.78
const FOLLOWER_SIZE := 1.35
## How far under the water a follower's feet are as it swims, and the most it tips to walk a slope (radians).
const DRAUGHT := 0.11
const TIP := 0.45
## How high the two ropes lie over the track's bed, and where they are made fast on the cart (its space, back then front).
const ROPE_UP := 0.07
const TIES := [Vector3(-1.9, -0.42, 0), Vector3(0.95, -0.42, 0)]
const REACHES := [-3.0, 1.75]
## The raised deck goes this faint, in this many seconds, while it hides somebody: its middle under the deck's top (m), and how near that
## line of sight they are (m across it, and along the screen's height).
const SEEN_THROUGH := 0.22
const CLEAR_SECONDS := 0.25
const HIDES_AT := Vector3(0.15, -0.35, 0)
const HIDES := Vector2(1.15, 0.85)
## How fast it rolls in as a stage opens (m a second).
const ROLL_IN := 3.0
## How long a pull at a held cart shakes it, and how far (m).
const KNOCK_SECONDS := 0.45
const KNOCK := 0.07

var rate := 2.0
## Where the deck and the cart stand at each stop, and whether the deck is up there.
var _stops: Array[Vector3] = []
var _carts: Array[Vector3] = []
var _up: Array[bool] = []
var _from := 0
var _to := 0
var _went := 1.0
var _body: Node3D
var _arm: Node3D
var _rod: Node3D
var _plate: Node3D
var _end: Node3D
var _line_end: Node3D
var _wheels: Array[Node3D] = []
## The wheels' turn at the stop last left, and how far this roll turns them.
var _turn := 0.0
var _turning := 0.0
## The plate's turn on this roll's way: 1 or -1.
var _way := -1.0
## Where the track goes down, [x from, x to] (m), and the track's two ends.
var _dips: Array = []
var _ends := Vector2.ZERO
## Both ropes, one run of lengths, and where the cart stood when they were last laid.
var _haul: MultiMeshInstance3D
var _hauled: Variant = null
## The joints of the boards the followers walk (cart_track.gd joints()), and the water of the dips (kit/pieces/dip.gd).
var _walk := PackedVector2Array()
var _waters: Array[RefCounted] = []
## What a film lifts the deck by.
var _lift: FilmHandle
var _tie: Node3D
## Where the line on the deck's front is made fast at the furthest place (terrain m), null for nowhere.
var _tied: Variant = null
var _sleeper: Node3D
## Where the sleeper sits: 0 the deck, 1 the back, and where it is going.
var _perch := 0.0
var _off := false
var _followers: Array[Node3D] = []
## The deck's fade, how whole it is, and whether it hides somebody.
var _fade: Fade
var _whole := 1.0
var _hiding := false
var _seconds := 0.0
## Rolling in (roll_in): "" not, "waits" for play to run, "rolls".
var _coming := ""
## Seconds left of a knock, and which way it was pulled.
var _knock := 0.0
var _knock_way := 1.0

## A cart under `parent` at stop 0: `stops` its deck's middle at each stop, `carts` its own ([x, z] cm). `track` is the level's
## (kit/cart_track.gd plan()), `followers` how many follow it.
static func build(stops: Array[Vector3], carts: Array, track: Dictionary, followers: int, parent: Node3D) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/cart.gd").new()
	piece._dips = track.get("sinks", [])
	piece._ends = Vector2(track.get("from", 0.0), track.get("to", 0.0))
	piece._walk = track.get("walk", PackedVector2Array())
	piece._make(stops, carts, followers, parent)
	return piece

## The line on the deck's front is made fast at `at` (terrain m) once the cart stands at its furthest place with the deck down.
func tie(at: Vector3) -> void:
	_tied = at
	_pose()

## A dip the followers may have to swim: they rise and fall with its water.
func wade(water: RefCounted) -> void:
	_waters.append(water)
	water.posed.connect(_pose_followers)
	_pose_followers()

## Whether somebody stands on the deck: the sleeper makes room.
func set_ridden(ridden: bool, immediate: bool) -> void:
	_off = ridden
	if immediate: _perch = 1.0 if ridden else 0.0
	_pose_sleeper()

## Goes faint while it is up with nobody on it and one of `people` (terrain m, their middles) stands behind it.
func see_past(people: Array[Vector3], immediate: bool) -> void:
	_hiding = arrived() and _up[_to] and not _off and people.any(hides)
	if immediate:
		_whole = SEEN_THROUGH if _hiding else 1.0
		_fade.set_alpha(_whole)

## Whether the deck stands between the camera and `point` (terrain m).
func hides(point: Vector3) -> bool:
	var toward := LabelBubble.world_view(root).normalized()
	var right := Vector3.UP.cross(toward).normalized()
	var off := point - (root.position + HIDES_AT)
	return off.dot(toward) < 0.0 and absf(off.dot(right)) < HIDES.x and absf(off.dot(toward.cross(right))) < HIDES.y

## The world's clock: what lives on it breathes (never called with Reduce motion).
func drift(seconds: float) -> void:
	_seconds = seconds
	_pose_sleeper()
	_pose_followers()

func set_value(index: int, immediate: bool = false) -> void:
	if index < 0 or index >= _stops.size(): return
	if not _coming.is_empty():
		if index == _to: return
		end_roll_in()
	if index != _to:
		_turn += _turning * _went
		_from = _to
		_to = index
		_went = 0.0
		_turning = 0.0 if _up[_to] == _up[_from] else _turns(1)
		_way = -1.0 if _carts[_to].x > _carts[_from].x else 1.0
	if immediate:
		_went = 1.0
		_turn = 0.0 if _up[_to] else PI
		_turning = 0.0
	_pose()

## How far the wheels turn on the roll from `_from` to `_to`: about as far as it is long, in whole half turns, an odd
## number of them (`odd` 1) or an even one (0).
func _turns(odd: int) -> float:
	var along := _carts[_to].x - _carts[_from].x
	return -signf(along) * PI * (2.0 * roundf((absf(along) / (PI * WHEEL) - odd) * 0.5) + odd)

func moving() -> bool:
	return rolling() or _knock > 0.0 or _coming == "rolls" or _perch != (1.0 if _off else 0.0) or _whole != (SEEN_THROUGH if _hiding else 1.0)

## Whether it is on its way from one stop to the next.
func rolling() -> bool:
	return _went < 1.0 and _coming.is_empty()

## Whether it stands at a place of its own stage, come in and all.
func arrived() -> bool:
	return _went >= 1.0 and _coming.is_empty()

## Whether this roll goes over `x` (terrain metres), and whether it floats across (the deck stays as it is).
func crosses(x: float) -> bool:
	return rolling() and x > minf(_carts[_from].x, _carts[_to].x) and x < maxf(_carts[_from].x, _carts[_to].x)

func floats() -> bool:
	return _up[_from] == _up[_to]

func advance(delta: float) -> void:
	if not moving(): return
	_knock = maxf(0.0, _knock - maxf(delta, 0.0))
	_perch = move_toward(_perch, 1.0 if _off else 0.0, maxf(delta, 0.0) / HOP_SECONDS)
	_whole = move_toward(_whole, SEEN_THROUGH if _hiding else 1.0, maxf(delta, 0.0) / CLEAR_SECONDS)
	_fade.set_alpha(_whole)
	if _went < 1.0: _went = minf(1.0, _went + maxf(delta, 0.0) * (rate if _coming.is_empty() else ROLL_IN) / maxf(_stops[_from].distance_to(_stops[_to]), 0.01))
	if _went >= 1.0 and not _coming.is_empty(): end_roll_in()
	_pose()

## Where it stands now, for the next stage's cart to roll in from: {"deck", "cart" (terrain points), "up"}.
func left_at() -> Dictionary:
	return {"deck": _stops[_to], "cart": _carts[_to], "up": _up[_to]}

## Stands at `from` (left_at) and waits there until play runs (let_roll), then rolls to the first stop.
func roll_in(from: Dictionary) -> void:
	_stops.append(from.deck)
	_carts.append(from.cart)
	_up.append(bool(from.up))
	_from = _stops.size() - 1
	_to = 0
	_went = 0.0
	_turn = 0.0 if _up[_from] else PI
	_turning = _turns(0 if _up[_from] == _up[_to] else 1)
	_way = -1.0 if _carts[_to].x > _carts[_from].x else 1.0
	_coming = "waits"
	_pose()

func let_roll() -> void:
	if _coming == "waits": _coming = "rolls"

## It is at the first stop, come in or not.
func end_roll_in() -> void:
	if _coming.is_empty(): return
	_coming = ""
	for list: Array in [_stops, _carts, _up]: list.pop_back()
	_from = 0
	_to = 0
	_went = 1.0
	_turn = 0.0 if _up[0] else PI
	_turning = 0.0
	_pose()

## A pull `way` along the track it can't follow (something holds it): it jolts against what holds it and stays.
func knock(way: int) -> void:
	_knock = KNOCK_SECONDS
	_knock_way = float(way)

func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = [root, _body, _tie.get_parent(), _haul]
	parts.append_array(_followers)
	return parts

## Its "CartSleeper" and "FrontLine" among `names`.
func named_parts(names: Array) -> Array[Node3D]:
	return ([_sleeper, _tie.get_parent()] as Array[Node3D]).filter(func(part: Node3D) -> bool: return str(part.name) in names)

## How high the track's boards are under `x`, and what a wheel stands on there: afloat never lower than it floats.
func _under(x: float, afloat: bool) -> float:
	var at := Track.sunk(x, _dips)
	return maxf(at, AFLOAT) if afloat else at

func _pose() -> void:
	var cart := _carts[_from].lerp(_carts[_to], _went)
	var tips := _up[_from] != _up[_to]
	var afloat := not tips and _coming.is_empty()
	var jolt := _knock_way * KNOCK * absf(sin(TAU * _knock / KNOCK_SECONDS)) * _knock / KNOCK_SECONDS
	cart.x += jolt
	var back := _under(cart.x + AXLES[0], afloat)
	var front := _under(cart.x + AXLES[1], afloat)
	var leans := atan2(front - back, AXLES[1] - AXLES[0])
	cart.y += lerpf(back, front, -AXLES[0] / (AXLES[1] - AXLES[0]))
	_body.position = cart
	_body.rotation.z = leans
	# The plate's turn: none with the deck up, half round with it down. Once there it is the same turn whichever way it came, so a
	# film's lift always takes the same path.
	var turned := (0.0 if _up[_from] else PI) + _way * PI * _went if tips and _went < 1.0 else 0.0 if _up[_to] else PI
	var lifted := _lift.position.y / RISE
	turned *= 1.0 - lifted
	var lean := lean_at(turned)
	if _went >= 1.0 and lifted == 0.0: root.position = _stops[_to] + Vector3(jolt, 0, 0)
	else: root.position = cart + PIVOT.rotated(Vector3.BACK, leans) + Vector3(ARM_LONG, 0, 0).rotated(Vector3.BACK, leans + lean) - PIN
	_arm.rotation.z = lean
	_plate.rotation.z = turned
	var peg := _peg(turned)
	var hand := Vector2(PIVOT.x, PIVOT.y) + Vector2(CRANK.x, 0).rotated(lean + CRANK.y)
	_rod.position = Vector3(peg.x, peg.y, _rod.position.z)
	_rod.rotation.z = (hand - peg).angle()
	# The cloth's end hangs straight down whatever the arm does, and lags behind as the cart goes.
	_end.position = PIVOT + Vector3(CLOTH_END.x, CLOTH_END.y, 0).rotated(Vector3.BACK, lean) + Vector3(0, 0, CLOTH_END.z)
	_end.rotation = Vector3(-0.12, 0, 0.1 - leans + 0.5 * signf(_carts[_to].x - _carts[_from].x) * -sin(PI * _went))
	for wheel: Node3D in _wheels: wheel.rotation.z = _turn + _turning * _went
	var stands := Vector3(cart.x, cart.y, leans)
	if _hauled != stands:
		_hauled = stands
		_lay_haul()
	var fast: bool = _tied != null and arrived() and not _up[_to] and _carts.all(func(place: Vector3) -> bool: return place.x <= _carts[_to].x)
	_line_end.visible = not fast
	_tie.visible = fast
	if fast: lay(_tie, root.position + FRONT, _tied)
	_pose_sleeper()
	_pose_followers()

## The arm's lean when the plate has `turned`: where the rod holds the crank (two circles cross there, and it only ever has the one
## on the far side). The two ends are exactly LEAN_UP and LEAN_DOWN.
static func lean_at(turned: float) -> float:
	return _free_lean(turned) + lerpf(LEAN_UP - _free_lean(0.0), LEAN_DOWN - _free_lean(PI), (1.0 - cos(turned)) * 0.5)

static func _peg(turned: float) -> Vector2:
	return Vector2(AXLES[1], AXLE_Y) + Vector2(PEG.x, 0).rotated(PEG.y + turned)

static func _free_lean(turned: float) -> float:
	var off := _peg(turned) - Vector2(PIVOT.x, PIVOT.y)
	var bend := acos(clampf((CRANK.x * CRANK.x + off.length_squared() - ROD * ROD) / (2.0 * CRANK.x * off.length()), -1.0, 1.0))
	return wrapf(off.angle() - bend - CRANK.y, -PI, PI)

## The points of rope `side` (0 back, 1 front) from its end of the track to where it is made fast on the cart.
func haul_points(side: int) -> Array[Vector3]:
	var reach: float = _body.position.x + REACHES[side]
	var xs: Array[float] = Track.bends(minf(_ends[side], reach), maxf(_ends[side], reach), _dips)
	if side == 1: xs.reverse()
	xs.push_front(_ends[side])
	xs.append(reach)
	var points: Array[Vector3] = []
	for x: float in xs: points.append(Vector3(x, BED + ROPE_UP + Track.sunk(x, _dips), 0))
	points.append(_body.transform * (TIES[side] as Vector3))
	return points

func _lay_haul() -> void:
	var count := 0
	for side: int in 2:
		var points := haul_points(side)
		for index: int in points.size() - 1:
			_haul.multimesh.set_instance_transform(count, span(points[index], points[index + 1]))
			count += 1
	_haul.multimesh.visible_instance_count = count

## Lays a metre of rope (rope()) from `from` to `to`.
static func lay(rope: Node3D, from: Vector3, to: Vector3) -> void:
	rope.transform = span(from, to)

## What takes a metre of rope along x to lie from `from` to `to`.
static func span(from: Vector3, to: Vector3) -> Transform3D:
	var along := to - from
	var long := maxf(along.length(), 0.01)
	var x := along / long
	var z := x.cross(Vector3.UP).normalized() if absf(x.y) < 0.99 else Vector3.BACK
	return Transform3D(Basis(x * long, z.cross(x), z), from)

func _pose_sleeper() -> void:
	if _sleeper == null: return
	var way := smoothstep(0.0, 1.0, _perch)
	var front: Vector3 = root.position + PERCH_DECK
	var rear: Vector3 = _body.transform * PERCH_BACK
	_sleeper.position = front.lerp(rear, way) + Vector3(0, 0.9 * sin(PI * way), 0) - root.position
	_sleeper.rotation.y = 2.35 + PI * sin(PI * way) * 0.4
	_sleeper.doing = "fly" if way > 0.0 and way < 1.0 else "sleep"
	_sleeper.pose_at(_seconds if way == 0.0 or way == 1.0 else _perch * HOP_SECONDS)

## They keep their distance behind the cart, each a little later than the one before it, and turn round when it backs up. Each
## walks the near boards, down into a dry dip and up out of it, and swims wherever the water stands higher than that.
func _pose_followers() -> void:
	for index: int in _followers.size():
		var late := clampf(_went * (1.0 + 0.06 * (index + 1)) - 0.06 * (index + 1) * (1.0 - _went), 0.0, 1.0) if _went < 1.0 else 1.0
		var goes := _carts[_to].x - _carts[_from].x
		var x := lerpf(_carts[_from].x, _carts[_to].x, late) - FOLLOW_BACK - FOLLOW_GAP * index
		var walks := late > 0.0 and late < 1.0
		var step := x * 9.0 + index * 1.7
		var at := Vector3(x, Track.top(x, _walk), Track.RAIL_Z + 0.02 - 0.04 * (index % 2))
		var afloat := -INF
		for water: RefCounted in _waters: afloat = maxf(afloat, water.surface(at) - DRAUGHT)
		var swims := afloat > at.y
		var turn := 0.10 - 0.20 * (index % 2)
		var pitch := 0.0
		if walks:
			if goes < 0.0: turn += PI * minf(1.0, minf(late, 1.0 - late) * 8.0)
		elif _seconds > 0.0:
			turn += 0.5 * smoothstep(0.55, 0.9, sin(_seconds * 0.7 + index * 2.1)) - 0.4 * smoothstep(0.6, 0.95, sin(_seconds * 0.53 + index * 1.3))
		if swims: at.y = afloat
		else:
			pitch = clampf(atan2(Track.top(x + 0.15, _walk) - Track.top(x - 0.15, _walk), 0.3), -TIP, TIP) * cos(turn)
			if walks:
				at.y += 0.05 * absf(sin(step))
				pitch += 0.13 * sin(step)
		if not walks and _seconds > 0.0: at.y += 0.05 * maxf(0.0, sin(_seconds * 5.0)) * (1.0 if sin(_seconds * 0.41 + index * 2.6) > 0.86 else 0.0)
		_followers[index].position = at
		_followers[index].rotation = Vector3(0, turn, pitch)

func _make(stops: Array[Vector3], carts: Array, followers: int, parent: Node3D) -> void:
	style = "cart"
	_stops = stops
	for at: Array in carts: _carts.append(Vector3(float(at[0]) / 100.0, 0, float(at[1]) / 100.0))
	var high: float = stops.map(func(stop: Vector3) -> float: return stop.y).max()
	for stop: Vector3 in stops: _up.append(stop.y == high)
	_turn = 0.0 if _up[0] else PI
	_root("CartDeck", stops[0], parent, false)
	anchor = root
	Models.moving(MODEL, "deck", COLORS, root)
	var front := Models.moving(MODEL, "deck_front", COLORS, root, false)
	front.name = "DeckFront"
	front.position = DECK_FRONT
	_line_end = Models.moving(MODEL, "line", COLORS, root, false)
	_line_end.position = FRONT
	_line_end.scale.y = LINE_LONG
	_body = Node3D.new()
	_body.name = "Cart"
	parent.add_child(_body)
	roots.append(_body)
	Models.moving(MODEL, "frame", COLORS, _body)
	var hatch := Models.moving(MODEL, "hatch", COLORS, _body, false)
	hatch.name = "CartHatch"
	hatch.position = HATCH
	_lift = FilmHandle.new()
	_lift.name = "CartLift"
	_body.add_child(_lift)
	_lift.moved.connect(_pose)
	_arm = Models.moving(MODEL, "arm", COLORS, _body, false)
	_arm.position = PIVOT
	_end = Models.moving(MODEL, "cloth_end", COLORS, _body, false)
	_plate = Models.moving(MODEL, "plate", COLORS, _body, false)
	_plate.position = Vector3(AXLES[1], AXLE_Y, AXLE_Z + 0.11)
	_rod = Models.moving(MODEL, "rod", COLORS, _body, false)
	_rod.position.z = AXLE_Z + 0.17
	for x: float in AXLES:
		for side: float in [-1.0, 1.0]:
			var wheel := Models.moving(MODEL, "wheel", COLORS, _body, false)
			wheel.position = Vector3(x, AXLE_Y, side * AXLE_Z)
			_wheels.append(wheel)
	Meshes.shade(_body, Vector3(-0.3, BED + 0.03, 0), Vector2(2.1, 0.95))
	# A film puts the whole line away, whichever end of it shows.
	var line := Node3D.new()
	line.name = "FrontLine"
	parent.add_child(line)
	roots.append(line)
	_tie = rope(line)
	_haul = MultiMeshInstance3D.new()
	_haul.name = "HaulRopes"
	_haul.multimesh = MultiMesh.new()
	_haul.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_haul.multimesh.mesh = Meshes.line()
	# A length to each bend between the ends, and on each side the end's and the one up to the cart.
	_haul.multimesh.instance_count = Track.bends(_ends.x, _ends.y, _dips).size() + 6
	_haul.material_override = Primitives.shared_material(COLORS.rope)
	parent.add_child(_haul)
	roots.append(_haul)
	_sleeper = Gull.new()
	_sleeper.build(SLEEPER_COLORS, 5)
	_sleeper.name = "CartSleeper"
	_sleeper.scale = Vector3.ONE * SLEEPER_SIZE
	root.add_child(_sleeper)
	_fade = Fade.new(root)
	for index: int in followers:
		var one := Models.moving(Track.YARD, "follower", Track.Yard.COLORS, parent, false)
		one.name = "Follower"
		one.scale = Vector3.ONE * FOLLOWER_SIZE * (1.0 - 0.04 * (index % 3))
		_followers.append(one)
	_pose()

## A metre of rope along x, for lay(). One that is never moved folds with the scenery.
static func rope(parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(Meshes.line(), Primitives.shared_material(COLORS.rope), Vector3.ZERO, parent)
