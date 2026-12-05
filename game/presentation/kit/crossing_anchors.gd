extends RefCounted
## World kit: the anchor posts at the ends of every crossing a control moves. A link
## (kit/control_links.gd) plugs into a socket on the crossing's own drawn model, and a
## bridge's, stair's or door's own faces are low and tucked under the floor's drawn top
## (which reaches past each edge), so a short clean pipe has no face to plug into. So each
## end of each such crossing gets a stout post on the floor top beside the way through
## (never in it), drawn from the crossing's model: its flat side shows the link a face at
## the height a pipe arrives, and its foot goes into the floor so that face reaches below
## the pipe's collar (kit/link_sockets.gd covers). A new level needs nothing of its own:
## the posts come from the stage's plan (the crossings its gates name), stand where the
## floor helper finds clear room (kit/floor_spots.gd: clear of controls, props, stairs,
## other posts, the way through), and take their colours from the level's "link" look
## (kit/control_links.gd LOOKS: timber and iron in a workshop, a darker timber on a
## harbour, stone and iron where those fit), so a theme restyles them.
## The posts are part of the crossing's model (models()), static, and marks and tags keep
## clear of them (discs()).
## Presentation only: nothing here feeds the simulation.

const Models = preload("res://presentation/kit/models.gd")
const FloorSpots = preload("res://presentation/kit/floor_spots.gd")
const OwnerMark = preload("res://presentation/kit/owner_mark.gd")
const PairTags = preload("res://presentation/kit/pair_tags.gd")
const Props = preload("res://presentation/kit/props.gd")
const DressingCatalog = preload("res://content/dressing/catalog.gd")

const MODEL := "res://assets/models/crossing_anchor.glb"
const PART := "crossing_anchor"
## The post's footprint (m, square) and the room kept round it.
const SIZE := 0.26
const GAP := 0.04
## A post stands this far (m) from the way through's edge, at least; the floor helper
## may nudge it up to RINGS steps of STEP from where it is first tried.
const BESIDE := 0.05
const STEP := 0.06
const RINGS := 4
## The way through reaches this far (m) past a crossing's end onto its floor.
const WAY_OUT := 0.5

var _world: Object
## The posts by crossing, as instance ids (a node a variable names stays whole in the
## static fold, and these only need finding).
var _nodes: Dictionary = {}
var _rects: Array[Dictionary] = []

func _init(world: Object) -> void:
	_world = world

## Takes the posts down.
func clear() -> void:
	for id: String in _nodes:
		for at: int in _nodes[id]:
			var node := instance_from_id(at) as Node
			if node != null and is_instance_valid(node):
				if node.get_parent() != null: node.get_parent().remove_child(node)
				node.queue_free()
	_nodes.clear()
	_rects.clear()

## The posts, by the crossing they belong to: {id: [roots]}, for the world's link_models.
func models() -> Dictionary:
	var found := {}
	for id: String in _nodes: found[id] = (_nodes[id] as Array).map(func(at: int) -> Variant: return instance_from_id(at))
	return found

## The posts' footprints as things the marks and tags keep off ({rect, y, what}).
func discs() -> Array:
	return _rects

## Puts a post each side of each end of every crossing the stage's gates name, where
## there is room, on the floor top; `look` is the link look (control_links.gd LOOKS).
func build(view: Dictionary, look: Dictionary) -> void:
	clear()
	var terrain: Node3D = _world.get("terrain")
	if terrain == null: return
	var wanted: Dictionary = {}
	for pair: Dictionary in PairTags.pairs_of(view):
		for route: Dictionary in pair.gates: wanted[str(route.id)] = route
	if wanted.is_empty(): return
	var floors := FloorSpots.floors_of(view)
	var things := FloorSpots.scenery(view, _world, OwnerMark.reach_of("p1"), false)
	things.append_array(_props(view))
	var colors := {
		"post": look.timber,
		"cap": (look.timber as Color).darkened(0.18),
		"band": look.iron,
	}
	for id: String in wanted:
		var route: Dictionary = wanted[id]
		var lane := FloorSpots.rect_of(route.rect_cm)
		var anchors: Array = _world.call(&"_pair_gate_anchors", route)
		for end in range(anchors.size()):
			var at: Vector3 = anchors[end]
			var out := _out_of(lane, at)
			var side := Vector2(-out.y, out.x)
			var way := _way(lane, out, at)
			var mine: Array = things + [{"rect": way, "y": at.y, "what": "the way through %s" % id}]
			for sign: float in [-1.0, 1.0]:
				var room := (lane.size.x if absf(side.x) > 0.5 else lane.size.y) * 0.5 + SIZE * 0.5 + BESIDE
				var base := FloorSpots.flat(at) + side * sign * room
				var spot := FloorSpots.find({"size": Vector2.ONE * SIZE, "ends": [_on(base, at.y), _on(base + out * 0.12, at.y), _on(base - out * 0.12, at.y)], "gap": GAP, "step": STEP, "rings": RINGS, "fine": true}, floors, mine, _rects)
				if not (spot.clash as Array).is_empty():
					continue
				var centre := Vector2((spot.at as Vector3).x, (spot.at as Vector3).z)
				if (way as Rect2).intersects(Rect2(centre - Vector2.ONE * SIZE * 0.5, Vector2.ONE * SIZE)): continue
				var post := Models.still(MODEL, PART, colors, terrain)
				post.name = "Anchor_%s_%d%s" % [id, end, "a" if sign < 0.0 else "b"]
				post.position = Vector3(centre.x, (spot.at as Vector3).y, centre.y)
				_nodes[id] = (_nodes.get(id, []) as Array) + [post.get_instance_id()]
				_rects.append({"rect": Rect2(centre - Vector2.ONE * SIZE * 0.5, Vector2.ONE * SIZE), "y": (spot.at as Vector3).y, "what": "anchor post of %s" % id})

## The floor point of `at` (x, z) at height `y`.
static func _on(at: Vector2, y: float) -> Vector3:
	return Vector3(at.x, y, at.y)

## The direction (a unit axis step, x and z) from `lane`'s middle to the end point `at`.
static func _out_of(lane: Rect2, at: Vector3) -> Vector2:
	var away := FloorSpots.flat(at) - lane.get_center()
	return Vector2(signf(away.x), 0.0) if absf(away.x) / maxf(lane.size.x, 0.01) >= absf(away.y) / maxf(lane.size.y, 0.01) else Vector2(0.0, signf(away.y))

## The way through at an end: the crossing's width, from the crossing's end out onto its
## floor WAY_OUT past the end's place `at`.
static func _way(lane: Rect2, out: Vector2, at: Vector3) -> Rect2:
	var edge := lane.end.x if out.x > 0.5 else (lane.position.x if out.x < -0.5 else (lane.end.y if out.y > 0.5 else lane.position.y))
	var far := (at.x if absf(out.x) > 0.5 else at.z) + (out.x + out.y) * WAY_OUT
	var low := minf(edge, far)
	var length := absf(far - edge)
	if absf(out.x) > 0.5: return Rect2(low, lane.position.y, length, lane.size.y)
	return Rect2(lane.position.x, low, lane.size.x, length)

## The dressing's solid props on the shown stage, as things to keep off ({rect, y?, what}).
func _props(view: Dictionary) -> Array:
	var found: Array = []
	if _world.get("dressing") == null or (_world.dressing as Dictionary).is_empty(): return found
	var heights: Dictionary = {}
	for island: Dictionary in view.get("islands", []): heights[str(island.id)] = float(island.get("height_cm", 0)) / 100.0
	for spec: Dictionary in Props.expand(DressingCatalog.stage_props(_world.dressing, str(_world.call(&"_dressing_stage_id")))):
		var extent := Props.extent(spec)
		if bool(extent.get("flat", false)): continue
		var entry := {"rect": extent.rect, "what": "prop %s" % spec.get("kind", "")}
		if heights.has(str(spec.get("surface", ""))): entry["y"] = heights[str(spec.surface)]
		found.append(entry)
	return found
