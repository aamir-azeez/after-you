extends RefCounted
## World kit: a few butterflies round the flowers near the pips, on Home and in the outdoor daylight and evening levels
## (show only: nothing here reaches a simulation, a recording or a replay's hash). A pip that stands still for STILL
## seconds, sitting, waiting or dozing too, gets one on its head, and it flies off as the pip moves. Run by kit/pip_life.gd.
##
## Nothing is set per level: COUNT goes by the world's look, and they fly at the flowers the stage already has (haunt());
## a stage with none, or with a look COUNT leaves out (night, dusk with its fireflies, fog, space), has no butterflies.
## They are the Pip School's butterfly (make()) and its flight (kit/lively.gd wander), 120 triangles and two meshes each.
const Models = preload("res://presentation/kit/models.gd")
const Lively = preload("res://presentation/kit/lively.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const BITS := "res://assets/models/school_bits.glb"
const SPOT := Color("f3e6c8")
const WINGS := [Color("f0a6c0"), Color("f7c96a"), Color("a9cbe8")]
## How many, by the world's look (kit/look.gd; Home's is "day").
const COUNT := {"day": 3, "meadow": 3, "golden": 2}
## The planting they fly at (kit/props.gd kinds), and how high over its foot (m).
const HAUNTS := {"flowers": 0.5, "bush": 0.85, "planter": 0.7, "hedge": 0.8}
## Each one is in this group (test_world_fingerprint.gd leaves them out: what they do is test_pip_life.gd's).
const GROUP := &"butterflies"
## Their size against the model's (its wings are 0.22 m across).
const SIZE := 1.7
## How long (s) a pip stands before one sets off for it, and how fast (m/s) it is moved while it still counts as standing.
const STILL := 6.0
const CREEP := 0.12
## How far (m) one comes for a pip, and how far the pips are from its flowers before it moves on to nearer ones.
const REACH := 12.0
const ROAM := 6.0
const ROAM_EVERY := 2.0
## How often (s) it is looked for a pip that has stood long enough.
const SEND_EVERY := 0.2
## Two never fly at the same flowers (m apart).
const APART := 1.3
const WANDER := 0.32
## A flight's speed (m/s), its shortest and longest time (s), and how high it arches (m): to a pip, and off it.
const COMING := {"speed": 1.7, "least": 1.1, "most": 3.6, "arch": 0.35}
const GOING := {"speed": 2.3, "least": 1.0, "most": 3.0, "arch": 0.7}
## Leaving the picture for a talk or a scene, and coming back (s).
const LEAVE := 0.7
const COME_BACK := 0.6
## Where on a head it may sit (head space): spots every CELL m, as far out as OUT; its wings need the ring RING cells round it.
const CELL := 0.06
const OUT := 3
const RING := 3

enum {WANDERS, COMES, SITS, GOES}

class Fly:
	var node: Node3D
	## Where it is in the world, before leaving the picture lifts it.
	var at := Vector3.ZERO
	var haunt := Vector3.ZERO
	var phase := 0.0
	var doing := WANDERS
	var from := Vector3.ZERO
	var age := 0.0
	var seconds := 1.0
	var role := ""
	var perch := Vector3.ZERO
	var yaw := 0.0

var _world: Node3D
var _haunts: Array[Vector3] = []
var _flies: Array[Fly] = []
var _shown := true
var _clock := 0.0
var _roam := 0.0
var _send_in := 0.0
## How much of them is in the picture: 0 while a talk or a scene has it.
var _here := 1.0
## Role -> how long it has stood still (s), and where it was.
var _stood: Dictionary = {}
var _was: Dictionary = {}

func _init(world: Node3D) -> void:
	_world = world

## A butterfly with wings of colour `wing`: a node whose children WingL and WingR beat (Lively.beat).
static func make(wing: Color) -> Node3D:
	var fly := Node3D.new()
	fly.name = "Butterfly"
	for side: String in ["WingR", "WingL"]:
		var hinge := Node3D.new()
		hinge.name = side
		if side == "WingL": hinge.rotation.y = PI
		fly.add_child(hinge)
		Models.moving(BITS, "butterfly_wing", {"wing": wing, "spot": SPOT}, hinge)
	return fly

## `planting` (a node in the world, `kind` in HAUNTS) is somewhere they fly.
func haunt(planting: Node3D, kind: String) -> void:
	if HAUNTS.has(kind) and planting.is_inside_tree(): _haunts.append(_world.to_local(planting.global_position) + Vector3.UP * float(HAUNTS[kind]))

## The stage goes: its flowers with it.
func forget() -> void:
	_haunts.clear()
	_stood.clear()
	_was.clear()
	_let_go()

func show(on: bool) -> void:
	_shown = on
	if not on: end()

## Out of the picture at once; the next advance() brings them back over their flowers.
func end() -> void:
	_here = 0.0
	_stood.clear()
	for fly: Fly in _flies:
		fly.doing = WANDERS
		fly.role = ""
		fly.node.visible = false

## Who sits on `role`'s head, or null.
func on(role: String) -> Node3D:
	for fly: Fly in _flies:
		if fly.role == role and fly.doing == SITS: return fly.node
	return null

func count() -> int:
	return mini(int(COUNT.get(_world.look_name(), 0)), _haunts.size()) if _shown else 0

## One frame. `quiet`: a talk or a scene has the picture, so they leave it.
func advance(delta: float, quiet: bool) -> void:
	if not _world.is_inside_tree(): return
	if count() == 0:
		_let_go()
		return
	if _flies.is_empty():
		if quiet: return
		_gather()
	_clock += delta
	_here = move_toward(_here, 0.0 if quiet else 1.0, delta / (LEAVE if quiet else COME_BACK))
	if _world.reduced_motion:
		_rest(quiet)
		return
	_watch(delta)
	if not quiet:
		_move_on(delta)
		_send_in -= delta
		if _send_in <= 0.0:
			_send_in = SEND_EVERY
			_send()
	for fly: Fly in _flies: _pose(fly, delta)

func _let_go() -> void:
	for fly: Fly in _flies: fly.node.queue_free()
	_flies.clear()

func _gather() -> void:
	for index in range(count()):
		var fly := Fly.new()
		fly.node = make(WINGS[index % WINGS.size()])
		fly.phase = float(index) * 3.7
		fly.node.add_to_group(GROUP)
		_world.add_child(fly.node)
		for mesh: Node in fly.node.find_children("*", "MeshInstance3D", true, false): (mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flies.append(fly)
		fly.haunt = _nearest(_middle(), fly)
		fly.at = fly.haunt

## Reduce motion: they sit on their flowers, wings open.
func _rest(quiet: bool) -> void:
	for fly: Fly in _flies:
		fly.doing = WANDERS
		fly.role = ""
		fly.node.visible = not quiet
		fly.node.transform = Transform3D(Basis(Vector3.UP, fly.phase).scaled(Vector3.ONE * SIZE), fly.haunt)
		Lively.wings(fly.node, 0.5)

## The middle of the pips in the picture.
func _middle() -> Vector3:
	var sum := Vector3.ZERO
	var pips := 0
	for actor: Node3D in _world.actors.values():
		if not actor.visible: continue
		sum += _world.to_local(actor.global_position)
		pips += 1
	return sum / pips if pips > 0 else sum

## The flowers nearest to `spot` that no other butterfly has.
func _nearest(spot: Vector3, mine: Fly) -> Vector3:
	var best := _haunts[0]
	var least := INF
	for at: Vector3 in _haunts:
		var far := at.distance_squared_to(spot)
		if far >= least or _flies.any(func(other: Fly) -> bool: return other != mine and other.haunt.distance_to(at) < APART): continue
		least = far
		best = at
	return best

## A level is long: whoever is left behind flies on to flowers near the pips.
func _move_on(delta: float) -> void:
	_roam -= delta
	if _roam > 0.0: return
	_roam = ROAM_EVERY
	var middle := _middle()
	for fly: Fly in _flies:
		if fly.doing != WANDERS or fly.haunt.distance_to(middle) <= ROAM: continue
		var next := _nearest(middle, fly)
		if next.distance_to(middle) > fly.haunt.distance_to(middle) - 1.0: continue
		fly.haunt = next
		_fly(fly, GOES, next, GOING)

## How long each pip has stood still.
func _watch(delta: float) -> void:
	for role: String in _stood.keys():
		if not _world.actors.has(role): _stood.erase(role)
	for role: String in _world.actors:
		var actor: Node3D = _world.actors[role]
		var at := _world.to_local(actor.global_position)
		var moved: float = at.distance_to(_was.get(role, Vector3.INF))
		_was[role] = at
		var still: bool = actor.visible and moved <= CREEP * maxf(delta, 0.001) and actor.calm()
		_stood[role] = float(_stood.get(role, 0.0)) + delta if still else 0.0
	for fly: Fly in _flies:
		if fly.role.is_empty() or float(_stood.get(fly.role, 0.0)) > 0.0 and _here > 0.0: continue
		fly.role = ""
		_fly(fly, GOES, fly.haunt, GOING)

## The nearest free one to each pip that has stood long enough, the longest standing first (then the first in the world).
func _send() -> void:
	var waiting := _stood.keys().filter(func(role: String) -> bool: return float(_stood[role]) >= STILL and not _flies.any(func(fly: Fly) -> bool: return fly.role == role))
	var roles: Array = _world.actors.keys()
	waiting.sort_custom(func(a: String, b: String) -> bool: return _stood[a] > _stood[b] if _stood[a] != _stood[b] else roles.find(a) < roles.find(b))
	for role: String in waiting:
		var at: Vector3 = _was[role]
		var free := _flies.filter(func(fly: Fly) -> bool: return fly.doing == WANDERS and fly.at.distance_to(at) <= REACH)
		if free.is_empty(): return
		free.sort_custom(func(a: Fly, b: Fly) -> bool: return a.at.distance_squared_to(at) < b.at.distance_squared_to(at))
		var fly: Fly = free[0]
		fly.role = role
		fly.perch = perch_on(_world.actors[role])
		_fly(fly, COMES, at, COMING)

func _fly(fly: Fly, doing: int, to: Vector3, how: Dictionary) -> void:
	fly.doing = doing
	fly.from = fly.at
	fly.age = 0.0
	fly.seconds = clampf(fly.from.distance_to(to) / float(how.speed), float(how.least), float(how.most))

func _pose(fly: Fly, delta: float) -> void:
	var clock := _clock + fly.phase
	fly.age += delta
	var air: Transform3D = Lively.wander(clock, WANDER, 0.0)
	var spot: Vector3 = fly.haunt + air.origin
	var turn := air.basis.get_euler().y
	var lean := Basis.IDENTITY
	var beat := 1.0
	var was := fly.at
	if fly.doing != WANDERS:
		var how := COMING if fly.doing == COMES else GOING
		var share := clampf(fly.age / fly.seconds, 0.0, 1.0)
		if fly.doing != GOES:
			var head: Transform3D = _world.global_transform.affine_inverse() * (_world.actors[fly.role].head as Node3D).global_transform
			spot = head * fly.perch
			lean = head.basis.orthonormalized()
			turn = 0.45
			if share >= 1.0: fly.doing = SITS
		if fly.doing == SITS: beat = 1.0 - smoothstep(0.0, 0.6, fly.age - fly.seconds)
		else:
			# It sets off fast from a pip and slows down before it lands on one.
			var eased := smoothstep(0.0, 1.0, share) if fly.doing == COMES else 1.0 - pow(1.0 - share, 2.0)
			var air_time := sin(PI * share)
			var lands := spot
			spot = fly.from.lerp(lands, eased) + Vector3(sin(clock * 4.3) * 0.12, float(how.arch) * (1.0 if fly.doing == COMES else 1.0 - 0.4 * share) + 0.06 * sin(clock * 9.0), cos(clock * 3.7) * 0.12) * air_time
			var ahead := spot - was
			if Vector2(ahead.x, ahead.z).length() > 0.002 and share < 0.85: turn = atan2(ahead.x, ahead.z)
			lean = Basis.IDENTITY
			if fly.doing == GOES and share >= 1.0: fly.doing = WANDERS
	fly.at = spot
	fly.yaw = lerp_angle(fly.yaw, turn, 1.0 - exp(-7.0 * delta))
	fly.node.visible = _here > 0.0
	# Out of the picture it goes up and away.
	fly.node.transform = Transform3D((lean * Basis(Vector3.UP, fly.yaw)).scaled(Vector3.ONE * SIZE * maxf(smoothstep(0.0, 0.7, _here), 0.001)), spot + Vector3.UP * (1.0 - _here) * 1.1)
	# At rest the wings open and close slowly, wide enough to be seen from above.
	Lively.wings(fly.node, lerpf(0.3 + 0.25 * sin(clock * 1.5), Lively.beat(clock, 0.5), beat))

# --- Where it sits -------------------------------------------------------------

## The spot on `actor`'s head (its head's space) where a butterfly sits clear of what it wears: high up, level, and with
## nothing standing round it for its wings to go through. Measured once per visit from what is drawn, so every hat works.
static func perch_on(actor: Node3D) -> Vector3:
	var fit: Script = LazyScripts.fetch("res://presentation/kit/wear_fit.gd")
	var head: Node3D = actor.head
	var solid: Array = []
	for part: MeshInstance3D in fit.solid_meshes(actor.upper_body):
		if not part.is_visible_in_tree(): continue
		var shape: TriangleMesh = part.mesh.generate_triangle_mesh()
		if shape == null: continue
		var place: Transform3D = fit.relative(actor.upper_body, part).affine_inverse() * fit.relative(actor.upper_body, head)
		solid.append([shape, place, (place.basis * Vector3.DOWN).normalized(), place.affine_inverse(), part == actor.sprout or actor.sprout.is_ancestor_of(part)])
	var tops := {}
	var leaves := {}
	for x in range(-OUT - RING, OUT + RING + 1):
		for z in range(-OUT - RING, OUT + RING + 1):
			var from := Vector3(x * CELL, 2.0, z * CELL)
			for each: Array in solid:
				var hit: Dictionary = each[0].intersect_ray(each[1] * from, each[2])
				if hit.is_empty(): continue
				var tall: float = (each[3] * (hit.position as Vector3)).y
				var into: Dictionary = leaves if each[4] else tops
				into[Vector2i(x, z)] = maxf(tall, float(into.get(Vector2i(x, z), -1.0)))
	var best := Vector3(0.0, 0.3, 0.0)
	var most := -INF
	for x in range(-OUT, OUT + 1):
		for z in range(-OUT, OUT + 1):
			var at := Vector2i(x, z)
			if not tops.has(at) or at.length() > OUT + 0.5: continue
			var top := float(tops[at])
			# The leaf sways, so nothing sits on it or right against it.
			var stands := 0.0
			for by_x in range(-RING, RING + 1):
				for by_z in range(-RING, RING + 1):
					var near := at + Vector2i(by_x, by_z)
					stands = maxf(stands, maxf(float(tops.get(near, -1.0)), float(leaves.get(near, -1.0))) - top - 0.02)
			var tilt := absf(float(tops.get(at + Vector2i.RIGHT, top - 0.1)) - float(tops.get(at + Vector2i.LEFT, top - 0.1))) + absf(float(tops.get(at + Vector2i.DOWN, top - 0.1)) - float(tops.get(at + Vector2i.UP, top - 0.1)))
			var good := top - stands * 6.0 - tilt * 1.5 - at.length() * CELL * 0.6
			if good <= most: continue
			most = good
			best = Vector3(x * CELL, top + 0.008, z * CELL)
	return best
