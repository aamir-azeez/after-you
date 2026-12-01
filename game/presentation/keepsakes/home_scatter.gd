extends RefCounted
## Home's ground scatter: the pebbles, grass tufts and clover on the Home islands
## and the keepsake isles, placed so it reads as put there by hand. Each island
## gets a handful of clumps, never an even carpet: a clump is a few tufts, a
## stone with small ones beside it, a stone with grass hugging one side, or flat
## clover, spaced a varied distance apart (some hug the rim, some stand alone),
## with gaps between. Every piece takes its own shape out of the ground_bits and
## wild_bits models, its own turn, lean, size and a slight tint, and nothing
## stands where `blocked` says a spirit or a keepsake needs the ground (the
## keepsakes' footprints and walks, the bridges' ends, the plate and goal).
## Seeded by the island's name, so every build lays the same ground.
## Built once into Home's terrain before Home folds it (home_keepsake_layer.gd).
const Models = preload("res://presentation/kit/models.gd")
const NAME := "HomeScatter"
const BITS := "res://assets/models/ground_bits.glb"
const WILD := "res://assets/models/wild_bits.glb"
const WILD_PARTS := ["rock", "tuft"]
## Single stones, small clumps of them, and the grass shapes.
const STONES := ["pebble_a", "pebble_b", "pebble_c"]
const HEAPS := ["pebble_pair", "pebble_three"]
const TUFTS := ["tuft_a", "tuft_b", "tuft_c", "tuft"]
## A boulder with a smaller stone beside it, for the odd bigger rock.
const ROCK := "rock"
## The parts that come from wild_bits (props.gd's rock and tuft); the rest are ground_bits'.
## An island holds about one clump per CLUMP_AREA square metres, and a loner for every LONER_AREA.
const CLUMP_AREA := 5.5
const LONER_AREA := 8.0
## Nothing stands nearer than this to the island's edge, or to what `blocked` guards (m).
const EDGE := 0.35
const ROOM := 0.3
## Clumps stand at least this far from each other (a random distance between the two).
const APART := Vector2(1.1, 2.2)
## The share of clumps that hug the rim.
const RIM_SHARE := 0.4
const LIFT := -0.006
const GRASS := Color("5f8f62")
const GRASS_LIGHT := Color("80ab74")
const LEAF := Color("72a468")
const STONE := Color("cfccb0")
const STONE_LIGHT := Color("e2dfc8")
## Tint steps a piece may wear (lighter, as is, darker), so materials stay few.
const TINTS := [0.07, 0.0, -0.08]

## Lays every island of `islands` ({id: Rect2 in island metres}) under `parent`, once.
## `blocked` is (point: Vector2, margin: float) -> bool: true where ground is not free.
static func build(parent: Node3D, islands: Dictionary, blocked: Callable) -> void:
	if not is_instance_valid(parent) or parent.get_node_or_null(NAME) != null: return
	var holder := Node3D.new()
	holder.name = NAME
	parent.add_child(holder)
	for id: String in islands: _island(holder, id, islands[id], blocked)

static func _island(holder: Node3D, id: String, rect: Rect2, blocked: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("home-scatter/" + id)
	var land := Node3D.new()
	land.name = id
	holder.add_child(land)
	var inner := rect.grow(-EDGE)
	var area := rect.size.x * rect.size.y
	var centres: Array[Vector2] = []
	var want := clampi(roundi(area / CLUMP_AREA), 3, 9)
	var tries := 0
	while centres.size() < want and tries < 300:
		tries += 1
		var at := _spot(rng, inner, rng.randf() < RIM_SHARE)
		var apart := rng.randf_range(APART.x, APART.y)
		if blocked.call(at, ROOM) or centres.any(func(other: Vector2) -> bool: return other.distance_to(at) < apart): continue
		centres.append(at)
	for centre: Vector2 in centres: _clump(land, rng, centre, inner, blocked)
	var loners := clampi(roundi(area / LONER_AREA), 1, 4)
	tries = 0
	while loners > 0 and tries < 200:
		tries += 1
		var at := _spot(rng, inner, false)
		if blocked.call(at, ROOM) or centres.any(func(other: Vector2) -> bool: return other.distance_to(at) < 0.8): continue
		_put(land, rng, [STONES[rng.randi() % STONES.size()], TUFTS[rng.randi() % TUFTS.size()]][rng.randi() % 2], at, rng.randf_range(1.3, 2.0))
		loners -= 1

## A point on the island: anywhere inside `inner`, or (`rim`) within a stride of one of its edges.
static func _spot(rng: RandomNumberGenerator, inner: Rect2, rim: bool) -> Vector2:
	var at := Vector2(rng.randf_range(inner.position.x, inner.end.x), rng.randf_range(inner.position.y, inner.end.y))
	if not rim: return at
	var depth := rng.randf_range(0.0, 0.55)
	match rng.randi() % 4:
		0: at.x = inner.position.x + depth
		1: at.x = inner.end.x - depth
		2: at.y = inner.position.y + depth
		_: at.y = inner.end.y - depth
	return at

static func _clump(land: Node3D, rng: RandomNumberGenerator, centre: Vector2, inner: Rect2, blocked: Callable) -> void:
	var pick := rng.randf()
	if pick < 0.38:
		# Grass: a few tufts, the biggest near the middle.
		for index in range(rng.randi_range(3, 6)):
			var spread := 0.05 + 0.4 * sqrt(rng.randf())
			_beside(land, rng, TUFTS[rng.randi() % TUFTS.size()] if rng.randf() < 0.85 else "clover", centre, spread, rng.randf() * TAU, rng.randf_range(1.0, 1.9) * (1.15 - spread * 0.6), inner, blocked)
	elif pick < 0.62:
		# Stones: one bigger, and small ones that gathered beside it.
		if rng.randf() < 0.3: _beside(land, rng, ROCK, centre, 0.0, 0.0, rng.randf_range(0.9, 1.4), inner, blocked)
		else: _beside(land, rng, STONES[rng.randi() % STONES.size()], centre, 0.0, 0.0, rng.randf_range(1.6, 2.6), inner, blocked)
		for index in range(rng.randi_range(1, 3)):
			var part: String = HEAPS[rng.randi() % HEAPS.size()] if rng.randf() < 0.4 else STONES[rng.randi() % STONES.size()]
			_beside(land, rng, part, centre, rng.randf_range(0.22, 0.55), rng.randf() * TAU, rng.randf_range(1.1, 1.7), inner, blocked)
	elif pick < 0.88:
		# A stone with grass hugging one side of it.
		var side := rng.randf() * TAU
		_beside(land, rng, STONES[rng.randi() % STONES.size()], centre, 0.0, 0.0, rng.randf_range(1.7, 2.7), inner, blocked)
		for index in range(rng.randi_range(2, 4)):
			_beside(land, rng, TUFTS[rng.randi() % TUFTS.size()], centre, rng.randf_range(0.2, 0.5), side + rng.randf_range(-0.9, 0.9), rng.randf_range(1.1, 1.8), inner, blocked)
	else:
		# Clover lying flat, with a short tuft in it.
		for index in range(rng.randi_range(2, 4)):
			_beside(land, rng, "clover", centre, 0.04 + 0.3 * sqrt(rng.randf()), rng.randf() * TAU, rng.randf_range(1.5, 2.6), inner, blocked)
		_beside(land, rng, "tuft_b", centre, 0.3, rng.randf() * TAU, rng.randf_range(1.2, 1.7), inner, blocked)

## `part` at `spread` from `centre` toward `angle`, unless that spot is not free.
static func _beside(land: Node3D, rng: RandomNumberGenerator, part: String, centre: Vector2, spread: float, angle: float, size: float, inner: Rect2, blocked: Callable) -> void:
	var at := centre + Vector2(cos(angle), sin(angle)) * spread
	if not inner.has_point(at) or blocked.call(at, ROOM * 0.5): return
	_put(land, rng, part, at, size)

static func _put(land: Node3D, rng: RandomNumberGenerator, part: String, at: Vector2, size: float) -> void:
	var tint: float = TINTS[rng.randi() % TINTS.size()]
	var colors := {"stone": _tint(STONE, tint), "stone_light": _tint(STONE_LIGHT, tint), "grass": _tint(GRASS, tint), "grass_light": _tint(GRASS_LIGHT, tint), "leaf": _tint(LEAF, tint)}
	var node := Models.still(WILD if part in WILD_PARTS else BITS, part, colors, land, false)
	var lean := Vector3(rng.randf_range(-0.07, 0.07), rng.randf() * TAU, rng.randf_range(-0.07, 0.07))
	var stretch := rng.randf_range(0.85, 1.2)
	node.transform = Transform3D(Basis.from_euler(lean) * Basis.from_scale(Vector3(size * stretch, size * rng.randf_range(0.85, 1.15), size / stretch)), Vector3(at.x, LIFT, at.y))

static func _tint(color: Color, by: float) -> Color:
	return color.lightened(by) if by >= 0.0 else color.darkened(-by)
