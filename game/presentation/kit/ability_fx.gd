extends RefCounted
## World kit: the short moments an ability's back item makes, each one burst
## under a parent node at a spot (like kit/splash_burst.gd; call `start`, then
## advance() each frame while it lasts):
##   SWAP: Teleport swap's sparkle, where a pip leaves and where it arrives:
##         six four-pointed stars in the two pips' colours and cream, spiralling
##         out and up from the spot, each swelling and shrinking away;
##   POP:  the Lifesaver's pop-back when it saves a pip: a soft ring of the
##         swim ring's red and cream pushing out round the pip, and a dozen
##         dots thrown up and out, falling back;
##   TRAIL: the Throw's flight: a soft trail of little stars left along the item's
##         arc (a few pooled stars, each swelling and shrinking where it was left),
##         which follows the item node until `release`;
##   DUST: where something comes down on ground (kit/impacts.gd plays it): a small
##         cream puff of soft dots drifting out and fading. A throw lost in water
##         makes the shared SplashBurst (kit/splash_burst.gd) instead.
##   BONK: two pips bumping into each other (kit/pip_bonk.gd): four small stars in
##         the trail's creams popping up and out from between them.
##   THROW RING: the Throw's wind-up on the ground under the pip (throw_rings):
##         a soft ring filling while it charges, turning into a small arrow at the
##         aim, gone on release; read from the recorded throw, so live, replay and
##         the friend's pip beside you show it alike.
## Everything follows the golden angle, so a burst is the same every time and
## draws with no randomness. Reduce motion draws the stars still, fading, and
## the ring alone. Visual only; the scene's clock never waits for it.
const Motion = preload("res://presentation/kit/motion.gd")
const SparkleStar = preload("res://presentation/kit/sparkle_star.gd")
const SplashBurst = preload("res://presentation/kit/splash_burst.gd")
const ThrowRing = preload("res://presentation/kit/throw_ring.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")

const SWAP := &"swap"
const POP := &"pop"
const TRAIL := &"trail"
const DUST := &"dust"
const BONK := &"bonk"
## How long each lasts, in seconds (a trail lasts until released, then its last star's life).
const LIFE := {SWAP: 0.85, POP: 0.7, DUST: 0.5, BONK: 0.5}
## The swap's star colours (the pips' peach and mint, and cream) and the pop's (the ring's red and cream).
const SWAP_COLORS: Array[Color] = [Color("f4c38d"), Color("91d6c6"), Color("fff3dc")]
const POP_COLORS: Array[Color] = [Color("e5584a"), Color("fff3e2")]
const STARS := 6
const BONK_STARS := 4
const DOTS := 12
## A star's size (its half width, metres, times the burst's size) and how far it spirals and rises.
const STAR_SIZE := 0.09
const STAR_OUT := 0.6
const STAR_RISE := 0.35
const STAR_TURN := 1.4
## A dot falls under this pull (m/s squared), thrown up at this much (m/s) and out at this much times the size.
const GRAVITY := 6.0
const DOT_UP := Vector2(1.1, 0.6)
const DOT_OUT := 1.1
const DOT_SIZE := 0.07
## The pop's ring: where it starts and ends (times the size) and its strength.
const RING_FROM := 0.55
const RING_TO := 1.9
const RING_ALPHA := 0.55
## The trail: stars kept (a phone's cap), seconds between two, each one's life, the longest a trail may
## follow, how far a star rises and strays (times the size), and its size (times STAR_SIZE).
const TRAIL_STARS := 8
const TRAIL_STARS_STILL := 4
const TRAIL_GAP := 0.045
const TRAIL_LIFE := 0.4
const TRAIL_MAX_AGE := 8.0
const TRAIL_RISE := 0.12
const TRAIL_STRAY := 0.08
const TRAIL_SCALE := 0.8
const TRAIL_COLORS: Array[Color] = [Color("fff3dc"), Color("ffd98a"), Color("f4c38d")]
## The dust puff: soft dots (a phone's cap), the cream they are, how far they drift out and rise, their size and strength.
const PUFFS := 7
const PUFFS_STILL := 3
const DUST_COLOR := Color("fbf3e4")
const DUST_OUT := 0.65
## The share of that it starts at, so the puff shows round what landed, not inside it.
const DUST_FROM := 0.35
const DUST_RISE := 0.12
const DUST_SIZE := 0.32
const DUST_ALPHA := 0.85

var root: Node3D
var _kind: StringName = SWAP
var _age := 0.0
var _size := 0.5
var _reduced := false
## A kept burst (kept_dust) hides when it is over, to be played again, instead of going.
var _kept := false
## Whether any of it still shows.
var busy := true
var _bits: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
## The trail's item node, where it was last seen, when its next star is due, the star after this one, and whether it let go.
var _target: Node3D
var _last := Vector3.ZERO
var _since := TRAIL_GAP
var _next := 0
var _released := false

## Starts a burst of `kind` under `parent` at `at` (parent's space), for a pip
## `size` m across. Returns it; its advance() says while it lasts.
static func start(kind: StringName, parent: Node3D, at: Vector3, size: float, reduced: bool) -> RefCounted:
	var burst := new()
	burst._build(kind, parent, at, maxf(size, 0.1), reduced)
	return burst

## A DUST puff its owner keeps and plays again (kit/impacts.gd).
static func kept_dust(parent: Node3D, at: Vector3, size: float, reduced: bool) -> RefCounted:
	var burst := start(DUST, parent, at, size, reduced)
	burst._kept = true
	# Its first frame is drawn before its owner advances it.
	burst.advance(0.0)
	return burst

## Plays a kept burst from its start at another spot (its parent's space), `size` m across.
func again(at: Vector3, size: float) -> void:
	_age = 0.0
	_size = maxf(size, 0.1)
	root.position = at
	root.visible = true
	advance(0.0)

func reduced() -> bool:
	return _reduced

## The Throw's trail under `parent`, following `item` (a node of `parent`) until
## release(); its stars are `size` m across at most.
static func trail(parent: Node3D, item: Node3D, size: float, reduced: bool) -> RefCounted:
	var burst := new()
	burst._build(TRAIL, parent, Vector3.ZERO, maxf(size, 0.1), reduced)
	burst._target = item
	burst.advance(0.0)
	return burst

## What a tick's `events` ask of the Throw's flight: a thrown item starts its trail
## (kept in `trails`, item id to trail), a landing ends it (its dust is the world's,
## kit/impacts.gd), a lost item too, with the shared splash. `item_of` gives an item id's node
## (or null). Returns the new bursts to advance. Only ids a trail was started for
## land or are lost, so a stage's own throws and catches draw nothing here.
static func throw_bursts(events: Array, trails: Dictionary, item_of: Callable, reduced: bool) -> Array:
	var made := []
	for event: Variant in events:
		var tag := str(event)
		var id := tag.get_slice(":", 1)
		var item: Node3D = null
		if tag.begins_with("item_"): item = item_of.call(id) as Node3D
		if tag.begins_with("item_thrown:"):
			if item == null or not item.is_inside_tree() or item.get_parent() == null: continue
			var flight := trail(item.get_parent() as Node3D, item, 0.5, reduced)
			trails[id] = flight
			made.append(flight)
		elif (tag.begins_with("item_landed:") or tag.begins_with("item_lost:")) and trails.has(id):
			var flight: RefCounted = trails[id]
			trails.erase(id)
			var lost := tag.begins_with("item_lost:")
			var parent := flight.root.get_parent() as Node3D if is_instance_valid(flight.root) else null
			flight.release()
			if lost and parent != null: made.append(SplashBurst.start(parent, flight.spot(), 0.5, reduced))
	return made

## Plain stand-ins until the Squirter's water, the Fishing rod's float and its ten catches have their models
## (services/ability_catalog.gd BACK_ITEMS_READY): one ball each, the catches coloured by what they are.
const PROP_LOOKS := {"shot": [0.08, Color("4fb4ea")], "cast": [0.06, Color("e5584a")]}
const CATCH_RADIUS := 0.12
const CATCH_COLORS: Array[Color] = [Color("8a5a34"), Color("9aa5b1"), Color("8fb8c8"), Color("f6c63a"), Color("fff1d6"), Color("7fb7d6"), Color("5f7f8f"), Color("4a7fe0"), Color("e5584a"), Color("f6bb2f")]
## How high (cm) the float sits: about the water's face.
const FLOAT_CM := -20

static func prop_stand_in(kind: String, parent: Node3D) -> Node3D:
	return Primitives.mesh_node(Primitives.sphere_mesh(PROP_LOOKS[kind][0]), Primitives.shared_material(PROP_LOOKS[kind][1]), Vector3.ZERO, parent)

## What a cast brought up, `index` of Abilities.CATCH_COUNT, not yet in the tree (spirit_visual.gd play_hurrah holds it up).
static func catch_stand_in(index: int) -> Node3D:
	var ball := MeshInstance3D.new()
	ball.mesh = Primitives.sphere_mesh(CATCH_RADIUS)
	ball.material_override = Primitives.shared_material(CATCH_COLORS[index])
	return ball

## The Throw's ground cue (kit/throw_ring.gd) under each pip that has a wind-up in
## `winds` (slot to Abilities.wind_at's dictionary): made when it starts, shown by
## its phase, faded out once the slot has none. `rings` (slot to cue) is the caller's;
## `actors` are the pips (slot to node), `world_basis` the simulation world's basis.
## Call once a frame, then ThrowRing.advance through `advance_rings`.
static func throw_rings(rings: Dictionary, winds: Dictionary, actors: Dictionary, world_basis: Basis, reduced: bool) -> void:
	for slot: Variant in winds:
		var pip := actors.get(slot) as Node3D
		if pip == null or not is_instance_valid(pip) or not pip.is_inside_tree(): continue
		var cue: RefCounted = rings.get(slot)
		if cue != null and (not is_instance_valid(cue.root) or cue.root.get_parent() != pip):
			cue.release()
			cue = null
		if cue == null:
			cue = ThrowRing.start(pip, reduced)
			rings[slot] = cue
		cue.set_wind(winds[slot], pip.global_basis.inverse() * world_basis)
	for slot: Variant in rings:
		if not winds.has(slot): (rings[slot] as RefCounted).set_wind({}, Basis.IDENTITY)

## One frame of every cue; the ones that have faded away are let go.
static func advance_rings(rings: Dictionary, delta: float) -> void:
	for slot: Variant in rings.keys():
		var cue: RefCounted = rings[slot]
		if not cue.advance(delta):
			cue.release()
			rings.erase(slot)

## Where the trail's item was last seen (its parent's space).
func spot() -> Vector3:
	return _last

## Stops following: the stars already left fade out on their own.
func release() -> void:
	_released = true

## One frame of `delta` seconds. True while any of it is still showing.
func advance(delta: float) -> bool:
	# The world (the root's parent) can be freed mid-effect, taking the stars with it.
	if not is_instance_valid(root):
		busy = false
		return false
	_age += maxf(delta, 0.0)
	if _kind == TRAIL: return _trail(delta)
	var life := _age / float(LIFE[_kind])
	var live := life < 1.0
	if live:
		if _kind == SWAP or _kind == BONK: _swirl(life)
		elif _kind == DUST: _puff(life)
		else: _pop(life)
	elif _kept: root.visible = false
	else: root.queue_free()
	busy = live
	return live

func _swirl(life: float) -> void:
	var grown: float = 0.5 if _reduced else Motion.ease("out", life)
	for index in range(_bits.size()):
		var bit := _bits[index]
		var turn: float = float(bit.get_meta("angle")) + (0.0 if _reduced else STAR_TURN * grown)
		var out := _size * STAR_OUT * float(bit.get_meta("reach")) * grown
		bit.position = Vector3(cos(turn) * out, _size * STAR_RISE * grown, sin(turn) * out)
		bit.scale = Vector3.ONE * (_size * STAR_SIZE * float(bit.get_meta("vary")) * sin(PI * life))

func _pop(life: float) -> void:
	var grown: float = 1.0 if _reduced else Motion.ease("out", life)
	var width := _size * lerpf(RING_FROM, RING_TO, grown)
	_ring.scale = Vector3(width, 1.0, width)
	(_ring.material_override as StandardMaterial3D).albedo_color.a = RING_ALPHA * (1.0 - life) * (1.0 - life * 0.5)
	for bit in _bits:
		var velocity: Vector3 = bit.get_meta("velocity")
		var height := velocity.y * _age - 0.5 * GRAVITY * _age * _age
		bit.visible = height > -0.01
		bit.position = (bit.get_meta("from") as Vector3) + Vector3(velocity.x * _age, height, velocity.z * _age)
		bit.scale = Vector3.ONE * (_size * DOT_SIZE * float(bit.get_meta("vary")) * clampf(2.0 - 2.0 * life, 0.0, 1.0))

## One frame of the dust puff: dots drifting out and up, swelling a little and fading together.
func _puff(life: float) -> void:
	var grown: float = 0.6 if _reduced else Motion.ease("out", life)
	(_bits[0].material_override as StandardMaterial3D).albedo_color.a = DUST_ALPHA * (1.0 - life)
	for bit in _bits:
		var turn: float = bit.get_meta("angle")
		var out := _size * DUST_OUT * float(bit.get_meta("reach")) * lerpf(DUST_FROM, 1.0, grown)
		bit.position = Vector3(cos(turn) * out, _size * DUST_RISE * grown, sin(turn) * out)
		bit.scale = Vector3.ONE * (_size * DUST_SIZE * float(bit.get_meta("vary")) * lerpf(0.7, 1.2, grown))

## One frame of the trail: a star dropped at the item when one is due, every star
## swelling and shrinking where it was left. True while it follows or any star shows.
func _trail(delta: float) -> bool:
	if not _released and (_age > TRAIL_MAX_AGE or not is_instance_valid(_target) or not _target.is_inside_tree()): _released = true
	if not _released:
		_last = (root.get_parent() as Node3D).to_local(_target.global_position)
		_since += maxf(delta, 0.0)
		if _since >= TRAIL_GAP:
			_since = 0.0
			var bit := _bits[_next % _bits.size()]
			var turn := float(_next) * 2.399963
			bit.set_meta("born", _age)
			bit.set_meta("from", _last + Vector3(cos(turn), 0.0, sin(turn)) * _size * TRAIL_STRAY)
			_next += 1
	var live := not _released
	for bit in _bits:
		var life := (_age - float(bit.get_meta("born"))) / TRAIL_LIFE
		bit.visible = life >= 0.0 and life < 1.0
		if not bit.visible: continue
		live = true
		var rise := 0.0 if _reduced else _size * TRAIL_RISE * Motion.ease("out", life)
		bit.position = (bit.get_meta("from") as Vector3) + Vector3(0.0, rise, 0.0)
		bit.scale = Vector3.ONE * (_size * STAR_SIZE * TRAIL_SCALE * float(bit.get_meta("vary")) * sin(PI * life))
	if not live and is_instance_valid(root): root.queue_free()
	return live

func _build(kind: StringName, parent: Node3D, at: Vector3, size: float, reduced: bool) -> void:
	_kind = kind
	_size = size
	_reduced = reduced
	root = Node3D.new()
	root.name = "AbilityFx"
	root.position = at
	parent.add_child(root)
	if kind == SWAP or kind == BONK:
		var colors := SWAP_COLORS if kind == SWAP else TRAIL_COLORS
		for index in range(STARS if kind == SWAP else BONK_STARS):
			var vary := 0.7 + 0.3 * fposmod(float(index) * 0.618034, 1.0)
			var star := MeshInstance3D.new()
			star.name = "SwapStar" if kind == SWAP else "BonkStar"
			star.mesh = SparkleStar.star()
			star.material_override = SparkleStar.look(colors[index % colors.size()])
			star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			star.set_meta("angle", float(index) * 2.399963)
			star.set_meta("reach", 0.55 + 0.45 * fposmod(float(index) * 0.381966, 1.0))
			star.set_meta("vary", vary)
			root.add_child(star)
			_bits.append(star)
	elif kind == TRAIL:
		for index in range(TRAIL_STARS_STILL if reduced else TRAIL_STARS):
			var star := MeshInstance3D.new()
			star.name = "ThrowStar"
			star.mesh = SparkleStar.star()
			star.material_override = SparkleStar.look(TRAIL_COLORS[index % TRAIL_COLORS.size()])
			star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			star.set_meta("born", -10.0)
			star.set_meta("from", Vector3.ZERO)
			star.set_meta("vary", 0.7 + 0.3 * fposmod(float(index) * 0.618034, 1.0))
			star.visible = false
			root.add_child(star)
			_bits.append(star)
		return
	elif kind == DUST:
		var dot := SphereMesh.new()
		dot.radius = 0.5
		dot.height = 1.0
		dot.radial_segments = 12
		dot.rings = 5
		var look := _flat(DUST_COLOR, true)
		for index in range(PUFFS_STILL if reduced else PUFFS):
			var puff := MeshInstance3D.new()
			puff.name = "DustPuff"
			puff.mesh = dot
			puff.material_override = look
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			puff.set_meta("angle", float(index) * 2.399963)
			puff.set_meta("reach", 0.5 + 0.5 * fposmod(float(index) * 0.381966, 1.0))
			puff.set_meta("vary", 0.7 + 0.3 * fposmod(float(index) * 0.618034, 1.0))
			root.add_child(puff)
			_bits.append(puff)
	else:
		_ring = MeshInstance3D.new()
		_ring.name = "PopRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.46
		torus.outer_radius = 0.5
		torus.rings = 20
		torus.ring_segments = 6
		_ring.mesh = torus
		_ring.material_override = _flat(POP_COLORS[0], true)
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.position = Vector3(0.0, 0.12, 0.0)
		root.add_child(_ring)
		if not reduced:
			var dot := SphereMesh.new()
			dot.radius = 0.5
			dot.height = 1.0
			dot.radial_segments = 6
			dot.rings = 3
			var looks := [_flat(POP_COLORS[0], false), _flat(POP_COLORS[1], false)]
			for index in range(DOTS):
				var turn := float(index) * 2.399963
				var vary := 0.7 + 0.3 * fposmod(float(index) * 0.618034, 1.0)
				var out := size * DOT_OUT * (0.4 + 0.6 * fposmod(float(index) * 0.381966, 1.0))
				var bit := MeshInstance3D.new()
				bit.name = "PopDot"
				bit.mesh = dot
				bit.material_override = looks[index % 2]
				bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bit.set_meta("velocity", Vector3(cos(turn) * out, lerpf(DOT_UP.x, DOT_UP.y, vary) + 0.3, sin(turn) * out))
				bit.set_meta("from", Vector3(cos(turn), 0.1, sin(turn)) * size * 0.25)
				bit.set_meta("vary", vary)
				root.add_child(bit)
				_bits.append(bit)
	advance(0.0)

## An unshaded flat colour (the ring's own, so its alpha is its own).
static func _flat(color: Color, fading: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	if fading:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
