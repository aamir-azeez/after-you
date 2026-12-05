extends RefCounted
## World kit: the socket posts a control link plugs into, at a crossing's end or at its control. A link
## (kit/control_links.gd) plugs into a socket on the crossing's own drawn model, and a
## bridge's, stair's or door's own faces are low and tucked under the floor's drawn top
## (which reaches past each edge), so a short clean pipe often has no face to plug into
## there. Then, and only then, the link asks for a post: a stout stub post on the floor
## top butted against the edge of the way through at one end of the crossing, its four
## faces each carrying an iron socket ring at the height a pipe arrives (the model,
## assets/models/crossing_anchor.glb). The post is built as part of that link, so there is
## exactly the post a drawn link plugs into and none besides: control_links.gd asks for
## spots(), places the post to try it, drops it when the leg does not run clean, and keeps
## only the posts a drawn link ends on (keep()).
## At a control (a pad or lantern whose own faces are too low for a collar) the post stands
## flush against the control's model instead (around()).
## Where it may stand: flush against the way's side (never in the way, never past the
## floor's edge) at the crossing's end, on the floor, clear of every control (as drawn,
## foot and all), prop, tile, ring, start, barrier, other link's run and other post. A
## spot nearer the link's approach is tried first; a crowded one is passed over for the
## other side or the other end. Its colours come from the level's "link" look
## (kit/control_links.gd LOOKS), so a theme restyles it; a new level needs nothing.
## The posts are part of the crossing's model (models()), static, and marks and tags keep
## clear of them (discs()).
## Presentation only: nothing here feeds the simulation.

const Models = preload("res://presentation/kit/models.gd")
const FloorSpots = preload("res://presentation/kit/floor_spots.gd")
const OwnerMark = preload("res://presentation/kit/owner_mark.gd")
const Props = preload("res://presentation/kit/props.gd")
const DressingCatalog = preload("res://content/dressing/catalog.gd")

const MODEL := "res://assets/models/crossing_anchor.glb"
const PART := "crossing_anchor"
## The post's footprint (m, square) and the room kept round it.
const SIZE := 0.22
const GAP := 0.06
## The post stands this far (m) off the way's side (a hair, so the two never overlap).
const CONTACT := 0.003
## It stands this much (m) further out along the way, beside the crossing's end, at each
## of the spots tried at an end.
const SHIFTS := [0.02, 0.14]
## A pip's start disc (m): a post keeps this far from where one begins.
const START_RADIUS := 0.4

var _world: Object
var _view: Dictionary = {}
## The posts by instance id (a node a variable names stays whole in the static fold,
## and these only need finding): {at: {"id" (the crossing), "rect", "y"}}.
var _posts: Dictionary = {}
var _count := 0
var _floors: Array = []

func _init(world: Object) -> void:
	_world = world

## A new stage: its plan, with the posts of the last one taken down.
func prepare(view: Dictionary) -> void:
	clear()
	_view = view
	_floors = FloorSpots.floors_of(view)

## Takes the posts down.
func clear() -> void:
	for at: int in _posts: _free(at)
	_posts.clear()
	_count = 0

static func _free(at: int) -> void:
	var node := instance_from_id(at) as Node
	if node != null and is_instance_valid(node):
		if node.get_parent() != null: node.get_parent().remove_child(node)
		node.queue_free()

## The posts, by the crossing they belong to: {id: [roots]}, for the world's link_models.
func models() -> Dictionary:
	var found := {}
	for at: int in _posts:
		var node := instance_from_id(at)
		if node != null and is_instance_valid(node): found[_posts[at].id] = (found.get(_posts[at].id, []) as Array) + [node]
	return found

## The posts' footprints as things the marks and tags keep off ({rect, y, what}).
func discs() -> Array:
	return _posts.values().map(func(post: Dictionary) -> Dictionary: return {"rect": post.rect, "y": post.y, "what": "socket post of %s" % post.id})

## The post (a node placed here) a node of its drawn meshes belongs to, or null.
func post_of(node: Variant) -> Node:
	var at := node as Node
	while at != null:
		if _posts.has(at.get_instance_id()): return at
		at = at.get_parent()
	return null

## Where a post for a link into crossing `route` may stand, best first: [{"at" (the
## floor point of its middle), "rect"}], each flush against the way's side at one end of
## the crossing, clear of everything. `near` is where the link arrives (nearer spots come
## first); `avoid` is more things to keep off ({rect or centre and radius, y?, what});
## `own` is the control whose link this is (its own run, laid but not drawn that far, is
## no obstacle).
func spots(route: Dictionary, near: Vector3, avoid: Array, own: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if _world == null: return found
	var things: Array = _things().filter(func(thing: Dictionary) -> bool: return str(thing.get("what", "")) != "the link of %s" % own) + avoid
	var taken := _taken()
	var lane := FloorSpots.rect_of(route.rect_cm)
	var ends: Array = _world.call(&"_pair_gate_anchors", route)
	for end: Vector3 in ends:
		var out := _out_of(lane, end)
		var along_x := absf(out.x) > 0.5
		var edge := (lane.end.x if out.x > 0.0 else lane.position.x) if along_x else (lane.end.y if out.y > 0.0 else lane.position.y)
		var half := (lane.size.y if along_x else lane.size.x) * 0.5
		var middle := lane.get_center().y if along_x else lane.get_center().x
		for sign: float in [-1.0, 1.0]:
			for shift: float in SHIFTS:
				var run := edge + (out.x + out.y) * (SIZE * 0.5 + shift)
				var cross := middle + sign * (half + SIZE * 0.5 + CONTACT)
				var centre := Vector2(run, cross) if along_x else Vector2(cross, run)
				var spot := _spot(centre, end.y, things, taken)
				if spot.is_empty(): continue
				spot["reach"] = centre.distance_to(Vector2(near.x, near.z)) + shift
				found.append(spot)
	found.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.reach) < float(y.reach))
	return found

## Where a post for a link out of control `own` may stand, best first: flush against the
## sides of `box` (the control model's footprint on the plan, at floor height `y`), nearest
## `near` (where the link heads) first, clear of everything but the control itself.
func around(box: Rect2, y: float, near: Vector3, avoid: Array, own: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if _world == null: return found
	var things: Array = _things().filter(func(thing: Dictionary) -> bool: return str(thing.get("owner", "")) != own and str(thing.get("what", "")) != "the link of %s" % own) + avoid
	var taken := _taken()
	var reach := SIZE * 0.5 + CONTACT
	for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		for slide: float in [0.5, 0.2, 0.8]:
			var centre := Vector2.ZERO
			if absf(side.x) > 0.5:
				centre = Vector2((box.end.x + reach) if side.x > 0.0 else (box.position.x - reach), box.position.y + box.size.y * slide)
			else:
				centre = Vector2(box.position.x + box.size.x * slide, (box.end.y + reach) if side.y > 0.0 else (box.position.y - reach))
			var spot := _spot(centre, y, things, taken)
			if spot.is_empty(): continue
			spot["reach"] = centre.distance_to(Vector2(near.x, near.z)) + absf(slide - 0.5) * 0.2
			found.append(spot)
	found.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.reach) < float(y.reach))
	return found

## The spot of a post centred at `centre` on the floor at height `y`: {"at", "rect"}, or {}
## when it runs into the floor's edge or anything of `things` and `taken`.
func _spot(centre: Vector2, y: float, things: Array, taken: Array) -> Dictionary:
	var rect := Rect2(centre - Vector2.ONE * SIZE * 0.5, Vector2.ONE * SIZE)
	var standing := _floors.filter(func(floor: Dictionary) -> bool: return not floor.crossing and absf(float(floor.y) - y) < 0.06)
	if not FloorSpots.clash(rect, y, standing, things, taken, GAP).is_empty(): return {}
	return {"at": Vector3(centre.x, y, centre.y), "rect": rect}

## The posts so far, as things to keep off.
func _taken() -> Array:
	return _posts.values().map(func(post: Dictionary) -> Dictionary: return {"rect": post.rect, "y": post.y, "what": "socket post of %s" % post.id})

## Puts a post of crossing `id` at `spot` (spots()), coloured by link look `look`
## (control_links.gd LOOKS); the node.
func place(id: String, spot: Dictionary, look: Dictionary) -> Node3D:
	var terrain: Node3D = _world.get("terrain")
	var colors := {"post": look.timber, "cap": (look.timber as Color).darkened(0.18), "band": look.iron}
	var post := Models.still(MODEL, PART, colors, terrain)
	_count += 1
	post.name = "Anchor_%s_%d" % [id, _count]
	post.position = spot.at
	_posts[post.get_instance_id()] = {"id": id, "rect": spot.rect, "y": (spot.at as Vector3).y}
	return post

## Takes one post down (a spot that did not do).
func drop(post: Node) -> void:
	if post == null: return
	_posts.erase(post.get_instance_id())
	_free(post.get_instance_id())

## The posts not in `used` (instance ids).
func unused(used: Dictionary) -> Array[Node]:
	var found: Array[Node] = []
	for at: int in _posts:
		var node := instance_from_id(at) as Node
		if not used.has(at) and node != null and is_instance_valid(node): found.append(node)
	return found

## Keeps only the posts in `used` (instance ids), taking the rest down: the posts of
## links that ended up drawn as nothing.
func keep(used: Dictionary) -> void:
	for at: int in _posts.keys():
		if not used.has(at):
			_posts.erase(at)
			_free(at)

## The direction (a unit axis step, x and z) from `lane`'s middle to the end point `at`.
static func _out_of(lane: Rect2, at: Vector3) -> Vector2:
	var away := FloorSpots.flat(at) - lane.get_center()
	return Vector2(signf(away.x), 0.0) if absf(away.x) / maxf(lane.size.x, 0.01) >= absf(away.y) / maxf(lane.size.y, 0.01) else Vector2(0.0, signf(away.y))

## What a post keeps off besides the links' own: the stage's scenery, the dressing's solid
## props, the marks placed and where each pip begins.
func _things() -> Array:
	var found: Array = FloorSpots.scenery(_view, _world, maxf(OwnerMark.reach_of("p0"), OwnerMark.reach_of("p1")), false)
	found.append_array(_props())
	var marks: Variant = _world.get("owner_marks")
	if marks != null: found.append_array(marks.discs())
	var starts: Variant = _view.get("starts", {})
	if starts is Dictionary:
		for slot: String in starts:
			var start: Variant = (starts[slot] as Dictionary).get("position_cm") if starts[slot] is Dictionary else starts[slot]
			if start is Array and (start as Array).size() >= 2: found.append({"centre": Vector2(float(start[0]), float(start[1])) / 100.0, "radius": START_RADIUS, "what": "start of %s" % slot})
	return found

## The dressing's solid props on the shown stage, as things to keep off ({rect, y?, what}).
func _props() -> Array:
	var found: Array = []
	if _world.get("dressing") == null or (_world.dressing as Dictionary).is_empty(): return found
	var heights: Dictionary = {}
	for island: Dictionary in _view.get("islands", []): heights[str(island.id)] = float(island.get("height_cm", 0)) / 100.0
	for spec: Dictionary in Props.expand(DressingCatalog.stage_props(_world.dressing, str(_world.call(&"_dressing_stage_id")))):
		var extent := Props.extent(spec)
		if bool(extent.get("flat", false)): continue
		var entry := {"rect": extent.rect, "what": "prop %s" % spec.get("kind", "")}
		if heights.has(str(spec.get("surface", ""))): entry["y"] = heights[str(spec.surface)]
		found.append(entry)
	return found
