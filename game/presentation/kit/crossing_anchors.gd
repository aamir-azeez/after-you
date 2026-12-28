extends RefCounted
## World kit: the sockets a control link plugs into when the model at its end has no clean
## face of its own (kit/control_links.gd plugs a link into a socket on the crossing's own
## drawn model first). A bridge's, stair's or door's own faces are low and tucked under the
## floor's drawn top, so a short clean link often has nothing to plug into there. Then, and
## only then, the link asks for a socket that belongs to the crossing itself (spots()):
##  - a socket bracket on one of the crossing's own end posts (a bridge's rail post, a
##    stair's newel): a timber block with an iron socket ring, strapped to the post's
##    landward or outer face by two iron clamps that fit the post's own width, at the height
##    the link arrives (assets/models/crossing_anchor.glb parts socket_bracket and
##    socket_clamp). The end posts are found from the crossing's real drawn meshes: tall,
##    slim, standing at an end beside its way, never in it.
##  - else a stout stub post (part crossing_anchor) butted flush against an end post's
##    landward or outer face, or, at a crossing with no end posts, flush against the side of
##    its drawn model at that end (CONTACT off it), each face carrying an iron socket ring.
## Each socket is built as part of its link, so there is exactly the socket a drawn link
## plugs into and none besides: control_links.gd asks for spots(), places one to try it,
## drops it when the leg does not run clean, and keeps only those a drawn link ends on
## (keep()).
## At a control (a pad or lantern whose own faces are too low for a collar) the post stands
## flush against the control's model instead (around()).
## Where a socket may go: off the way and its approach (never in the walkway), a post on the
## floor, clear of every control (as drawn, foot and all), prop, tile, ring, start, barrier,
## other link's run and other socket. A spot nearer the link's approach is tried first, a
## bracket always before a post. Its colours come from the level's "link" look
## (kit/control_links.gd LOOKS), so a theme restyles it; a new level needs nothing.
## The sockets are part of the crossing's model (models()), static, and marks and tags keep
## clear of them (discs()).
## Presentation only: nothing here feeds the simulation.

const Models = preload("res://presentation/kit/models.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const FloorSpots = preload("res://presentation/kit/floor_spots.gd")
const OwnerMark = preload("res://presentation/kit/owner_mark.gd")
const Props = preload("res://presentation/kit/props.gd")
const DressingCatalog = preload("res://content/dressing/catalog.gd")

const MODEL := "res://assets/models/crossing_anchor.glb"
const PART := "crossing_anchor"
const BRACKET := "socket_bracket"
const CLAMP := "socket_clamp"
## The post's footprint (m, square) and the room kept round it.
const SIZE := 0.22
const GAP := 0.06
## A post stands this far (m) off what it is butted against (a hair, so the two never overlap).
const CONTACT := 0.003
## A bracket's face (m, across and up), how far its front stands off the post, and its
## clamps' heights about its middle (the model's own measures).
const BRACKET_FACE := Vector2(0.16, 0.18)
const BRACKET_DEPTH := 0.065
const CLAMP_AT := [-0.06, 0.06]
## A clamp is this much wider than its post, so the two never share a face.
const CLAMP_EASE := 1.06
## An end post: a still part of the crossing's own drawn model no wider than UPRIGHT_WIDE
## (m) on the plan, standing on its end's floor (its foot no more than UPRIGHT_FOOT above
## it) and at least UPRIGHT_TALL above it, within END_REACH of the end of the way.
const UPRIGHT_WIDE := 0.15
const UPRIGHT_TALL := 0.3
const UPRIGHT_FOOT := 0.1
const END_REACH := 0.6
## How far (m) a flush post may ease off its model, a step at a time, to find its floor.
const EASE := [0.0, 0.02, 0.04]
## A bracket's middle keeps this far (m) above its floor and below its post's top.
const BRACKET_LOW := 0.12
const BRACKET_TOP := 0.1
## The walkway a socket keeps out of: the way, and its approach this far (m) past each end.
const APPROACH := 1.0
## A pip's start disc (m): a post keeps this far from where one begins.
const START_RADIUS := 0.4

var _world: Object
var _view: Dictionary = {}
## The sockets by instance id (a node a variable names stays whole in the static fold,
## and these only need finding): {at: {"id" (the crossing), "rect", "y"}}.
var _posts: Dictionary = {}
var _count := 0
var _floors: Array = []

func _init(world: Object) -> void:
	_world = world

## A new stage: its plan, with the sockets of the last one taken down.
func prepare(view: Dictionary) -> void:
	clear()
	_view = view
	_floors = FloorSpots.floors_of(view)

## Takes the sockets down.
func clear() -> void:
	for at: int in _posts: _free(at)
	_posts.clear()
	_count = 0

static func _free(at: int) -> void:
	var node := instance_from_id(at) as Node
	if node != null and is_instance_valid(node):
		if node.get_parent() != null: node.get_parent().remove_child(node)
		node.queue_free()

## The sockets, by the crossing they belong to: {id: [roots]}, for the world's link_models.
func models() -> Dictionary:
	var found := {}
	for at: int in _posts:
		var node := instance_from_id(at)
		if node != null and is_instance_valid(node): found[_posts[at].id] = (found.get(_posts[at].id, []) as Array) + [node]
	return found

## The sockets' footprints as things the marks and tags keep off ({rect, y, what}).
func discs() -> Array:
	return _taken()

## The socket (a root placed here) a node of its drawn meshes belongs to, or null.
func post_of(node: Variant) -> Node:
	if not (node is Node) or not is_instance_valid(node): return null
	var at := node as Node
	while at != null:
		if _posts.has(at.get_instance_id()): return at
		at = at.get_parent()
	return null

## Where a socket for a link into crossing `route` may go, best first: brackets on its end
## posts, then posts flush against them (or against its drawn model's side at an end that
## has none): [{"kind" ("bracket" or "post"), "at" (a post's floor point, a bracket's point
## on its post's face), "rect" (its footprint on the plan), "y" (the floor's height), "box"
## (where its meshes lie), "aim"? (a bracket's ring, where its link aims)}]. `parts` are the
## crossing's own drawn meshes, each {"box", "moving"}; `near` is where the link arrives
## (nearer spots come first); `avoid` is more things to keep off ({rect or centre and
## radius, y?, what}); `own` is the control whose link this is (its own run, laid but not
## drawn that far, is no obstacle).
func spots(route: Dictionary, near: Vector3, parts: Array, avoid: Array, own: String) -> Array[Dictionary]:
	var brackets: Array[Dictionary] = []
	var posts: Array[Dictionary] = []
	if _world == null: return brackets
	var things: Array = _things().filter(func(thing: Dictionary) -> bool: return str(thing.get("what", "")) != "the link of %s" % own) + avoid
	var taken := _taken()
	var lane := FloorSpots.rect_of(route.rect_cm)
	var ends: Array = _world.call(&"_pair_gate_anchors", route)
	for end: Vector3 in ends:
		var out := _out_of(lane, end)
		var walkway := _walkway(lane, out)
		var uprights := _uprights(parts, lane, out, end.y)
		for post: AABB in uprights:
			for face: Vector2 in _faces(post, lane, out):
				var bracket := _bracket(post, face, end.y, near, avoid + taken, walkway)
				if not bracket.is_empty(): brackets.append(bracket)
				var half := (post.size.x if absf(face.x) > 0.5 else post.size.z) * 0.5
				var flush := _post(_plan_centre(post) + face * (half + SIZE * 0.5 + CONTACT), end.y, things, taken, walkway, near)
				if not flush.is_empty(): posts.append(flush)
		if uprights.is_empty():
			for tries: Array in _beside(parts, lane, out, end):
				for centre: Vector2 in tries:
					var flush := _post(centre, end.y, things, taken, walkway, near)
					if flush.is_empty(): continue
					posts.append(flush)
					break
	var nearest := func(x: Dictionary, y: Dictionary) -> bool: return float(x.reach) < float(y.reach)
	brackets.sort_custom(nearest)
	posts.sort_custom(nearest)
	return brackets + posts

## The end posts of a crossing at the end its way leaves along `out` (floor height `y`): the
## still `parts` that stand tall and slim on that floor beside the way's end, outside the
## way, one box per post.
static func _uprights(parts: Array, lane: Rect2, out: Vector2, y: float) -> Array[AABB]:
	var found: Array[AABB] = []
	var along_x := absf(out.x) > 0.5
	var edge := _edge(lane, out)
	var middle := lane.get_center().y if along_x else lane.get_center().x
	var half := (lane.size.y if along_x else lane.size.x) * 0.5
	for part: Dictionary in parts:
		if bool(part.get("moving", false)): continue
		var box: AABB = part.box
		if box.size.x > UPRIGHT_WIDE or box.size.z > UPRIGHT_WIDE: continue
		if box.position.y > y + UPRIGHT_FOOT or box.end.y < y + UPRIGHT_TALL: continue
		var centre := _plan_centre(box)
		var run := (centre.x if along_x else centre.y) - edge
		var cross := absf((centre.y if along_x else centre.x) - middle) - half
		if absf(run) > END_REACH or cross < 0.0 or cross > END_REACH: continue
		if found.any(func(seen: AABB) -> bool: return _plan_centre(seen).distance_to(centre) < 0.03): continue
		found.append(box)
	return found

## The faces of end post `post` a socket may sit on: its landward one (along `out`) and its
## outer one (away from the way), as plan directions.
static func _faces(post: AABB, lane: Rect2, out: Vector2) -> Array[Vector2]:
	var away := _plan_centre(post) - lane.get_center()
	var outer := Vector2(0.0, signf(away.y)) if absf(out.x) > 0.5 else Vector2(signf(away.x), 0.0)
	return [out, outer]

## A bracket on face `face` of end post `post` (floor height `y`), its ring at the height the
## link arrives (`near`), or {} when the post is too short for one or it would meet anything
## of `keep_off` or the walkway.
func _bracket(post: AABB, face: Vector2, y: float, near: Vector3, keep_off: Array, walkway: Rect2) -> Dictionary:
	var low := maxf(y + BRACKET_LOW, post.position.y + BRACKET_FACE.y * 0.5)
	var high := post.end.y - BRACKET_TOP
	if high < low: return {}
	var height := clampf(near.y, low, high)
	var along_x := absf(face.x) > 0.5
	var half := (post.size.x if along_x else post.size.z) * 0.5
	var on := _plan_centre(post) + face * half
	var middle := on + face * BRACKET_DEPTH * 0.5
	var size := Vector2(BRACKET_DEPTH, BRACKET_FACE.x) if along_x else Vector2(BRACKET_FACE.x, BRACKET_DEPTH)
	var rect := Rect2(middle - size * 0.5, size)
	if rect.intersects(walkway): return {}
	for thing: Dictionary in keep_off:
		if thing.has("y") and absf(float(thing.y) - y) > FloorSpots.SAME_FLOOR: continue
		if FloorSpots.hits(rect.grow(GAP * 0.5), thing): return {}
	var normal := Vector3(face.x, 0.0, face.y)
	var ring := Vector3(on.x, height, on.y) + normal * BRACKET_DEPTH
	# A face turned away from where the link arrives comes after every face toward it.
	var reach := ring.distance_to(near) + (0.0 if normal.dot(near - ring) > 0.0 else 2.0)
	var spread := Vector3(0.3, 0.0, 0.3)
	var box := AABB(Vector3(post.position.x, height - 0.2, post.position.z) - spread, Vector3(post.size.x, 0.4, post.size.z) + spread * 2.0)
	return {"kind": "bracket", "at": Vector3(on.x, height, on.y), "normal": normal, "post": post, "rect": rect, "y": y, "box": box, "aim": ring, "reach": reach}

## A post centred at `centre` on the floor at height `y`, or {} when it runs into the floor's
## edge, the walkway or anything of `things` and `taken`.
func _post(centre: Vector2, y: float, things: Array, taken: Array, walkway: Rect2, near: Vector3) -> Dictionary:
	var spot := _spot(centre, y, things, taken)
	if spot.is_empty() or (spot.rect as Rect2).intersects(walkway): return {}
	var rect: Rect2 = spot.rect
	spot["kind"] = "post"
	spot["y"] = y
	spot["box"] = AABB(Vector3(rect.position.x, y - 0.2, rect.position.y), Vector3(rect.size.x, 0.8, rect.size.y)).grow(0.1)
	spot["reach"] = centre.distance_to(Vector2(near.x, near.z))
	return spot

## Where a post may stand flush against the side of a crossing's drawn model at the end its
## way leaves along `out` (an end with no end posts): beside the model's last stretch there,
## on either side, or butted against its end face just beside the way, from the real boxes
## of `parts` within END_REACH of that end. Each spot comes as its tries, closest first
## (eased off a hair at a time where the floor's edge is not quite square with the model).
static func _beside(parts: Array, lane: Rect2, out: Vector2, end: Vector3) -> Array:
	var y := end.y
	var found: Array = []
	var along_x := absf(out.x) > 0.5
	var edge := _edge(lane, out)
	var step := out.x + out.y
	var plan := Rect2()
	var any := false
	for part: Dictionary in parts:
		var box: AABB = part.box
		if box.end.y < y - 0.3 or box.position.y > y + 1.0: continue
		var rect := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
		var from := rect.position.x if along_x else rect.position.y
		var to := rect.end.x if along_x else rect.end.y
		if from > edge + END_REACH or to < edge - END_REACH: continue
		# A rock or a cheek off to the side of the way is no part of its end.
		var near_side := rect.position.y if along_x else rect.position.x
		var far_side := rect.end.y if along_x else rect.end.x
		if near_side > (lane.end.y if along_x else lane.end.x) + SIZE or far_side < (lane.position.y if along_x else lane.position.x) - SIZE: continue
		plan = rect if not any else plan.merge(rect)
		any = true
	if not any: return found
	var tip := (plan.end.x if along_x else plan.end.y) if step > 0.0 else (plan.position.x if along_x else plan.position.y)
	var run := tip - step * SIZE * 0.5
	for side: float in [-1.0, 1.0]:
		var rim := (plan.end.y if along_x else plan.end.x) if side > 0.0 else (plan.position.y if along_x else plan.position.x)
		var tries: Array[Vector2] = []
		for ease: float in EASE:
			var cross := rim + side * (SIZE * 0.5 + CONTACT + ease)
			tries.append(Vector2(run, cross) if along_x else Vector2(cross, run))
		found.append(tries)
	# In line with the model, butted against its end face (or the floor's edge where the way
	# runs on past it) just outside the way's sides, where it still covers some of that face.
	var base := maxf(maxf(tip * step, edge * step), (end.x if along_x else end.z) * step) * step
	var low := plan.position.y if along_x else plan.position.x
	var high := plan.end.y if along_x else plan.end.x
	for side: float in [-1.0, 1.0]:
		var rim := (lane.end.y if along_x else lane.end.x) if side > 0.0 else (lane.position.y if along_x else lane.position.x)
		var cross := rim + side * (SIZE * 0.5 + 0.012)
		if minf(high, cross + SIZE * 0.5) - maxf(low, cross - SIZE * 0.5) < 0.05: continue
		var tries: Array[Vector2] = []
		for ease: float in EASE:
			var ahead := base + step * (SIZE * 0.5 + CONTACT + ease)
			tries.append(Vector2(ahead, cross) if along_x else Vector2(cross, ahead))
		found.append(tries)
	return found

## The line across the way `lane` at the end it leaves along `out`.
static func _edge(lane: Rect2, out: Vector2) -> float:
	if absf(out.x) > 0.5: return lane.end.x if out.x > 0.0 else lane.position.x
	return lane.end.y if out.y > 0.0 else lane.position.y

## The walkway a socket keeps out of: the way `lane` and its approach APPROACH past the end
## it leaves along `out`.
static func _walkway(lane: Rect2, out: Vector2) -> Rect2:
	var ahead := Rect2(lane.position + Vector2(minf(out.x, 0.0), minf(out.y, 0.0)) * APPROACH, lane.size + out.abs() * APPROACH)
	return ahead.grow(-0.01)

static func _plan_centre(box: AABB) -> Vector2:
	return Vector2(box.position.x + box.size.x * 0.5, box.position.z + box.size.z * 0.5)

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
	if not FloorSpots.clash(rect, y, standing, things + taken, GAP).is_empty(): return {}
	return {"at": Vector3(centre.x, y, centre.y), "rect": rect}

## The sockets so far, as things to keep off.
func _taken() -> Array:
	return _posts.values().map(func(post: Dictionary) -> Dictionary: return {"rect": post.rect, "y": post.y, "what": "socket of %s" % post.id})

## Puts the socket of crossing `id` at `spot` (spots(), or around()'s post), coloured by link
## look `look` (control_links.gd LOOKS); its root node.
func place(id: String, spot: Dictionary, look: Dictionary) -> Node3D:
	var terrain: Node3D = _world.get("terrain")
	var colors := {"post": look.timber, "cap": (look.timber as Color).darkened(0.18), "band": look.iron}
	var root: Node3D
	if str(spot.get("kind", "post")) == "bracket":
		var post: AABB = spot.post
		var at: Vector3 = spot.at
		var normal: Vector3 = spot.normal
		root = Node3D.new()
		terrain.add_child(root)
		root.position = Vector3(post.position.x + post.size.x * 0.5, at.y, post.position.z + post.size.z * 0.5)
		var bracket := Models.still(MODEL, BRACKET, colors, root, false)
		bracket.transform = Transform3D(Basis(Vector3.UP, atan2(normal.x, normal.z)), at - root.position)
		for rise: float in CLAMP_AT:
			var clamp := Models.still(MODEL, CLAMP, colors, root, false)
			clamp.transform = Transform3D(Basis.from_scale(Vector3(post.size.x * CLAMP_EASE, 1.0, post.size.z * CLAMP_EASE)), Vector3(0.0, rise, 0.0))
	else:
		root = Models.still(MODEL, PART, colors, terrain)
		root.position = spot.at
		ContactShadows.mark(root)
	_count += 1
	root.name = "Anchor_%s_%d" % [id, _count]
	_posts[root.get_instance_id()] = {"id": id, "rect": spot.rect, "y": float(spot.get("y", (spot.at as Vector3).y))}
	return root

## Takes one socket down (a spot that did not do).
func drop(post: Node) -> void:
	if post == null: return
	_posts.erase(post.get_instance_id())
	_free(post.get_instance_id())

## The sockets not in `used` (instance ids).
func unused(used: Dictionary) -> Array[Node]:
	var found: Array[Node] = []
	for at: int in _posts:
		var node := instance_from_id(at) as Node
		if not used.has(at) and node != null and is_instance_valid(node): found.append(node)
	return found

## Keeps only the sockets in `used` (instance ids), taking the rest down: those of links
## that ended up drawn as nothing.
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
