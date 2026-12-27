extends RefCounted
## World kit: the part of an ending's set the level itself stands all the time
## (the dressing kind "ending_set", content/dressing/the_falls.gd). An ending
## scene (services/ending_scene.gd) marks a prop "standing": true when it is
## something the pips will walk over (the Falls' stepping rocks and the dock),
## so it is there from the first frame of the level and of the scene, never
## built or faded in when the scene starts. The scene's data stays the one
## place for where each stands (in metres from the scene's origin); this builds
## them under a prop root placed at that origin (the dressing prop's "at" and
## "y" are the ending's anchor: the same point as `ending_anchor`).
##
##   "model": the part (kit/models.gd), at its "at", turned "rot" degrees,
##            "scale"d, in its "colors".
##   "dock":  a short plank jetty on piles: the marsh jetty's own boardwalk
##            planks (kit/surfaces.gd "boardwalk") over `size` [length along x,
##            width] m, the walking top at "at" y, standing on piles that run
##            down to "bed" (m, default -0.6) under the origin.

const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Surfaces = preload("res://presentation/kit/surfaces.gd")

const ENDINGS := "res://content/endings/%s.gd"
## A dock's piles: how wide, how far in from the ends and sides, and their colour.
const PILE_RADIUS := 0.05
const PILE_INSET := 0.1
const PILE := Color("5f4733")
## How far under the planking the dock's beams lie, and how thick they are.
const BEAM := Color("6b5038")

## The scene's standing props ({id: spec}) of the ending named by `spec.ending`.
static func standing(spec: Dictionary) -> Dictionary:
	var path := ENDINGS % str(spec.get("ending", ""))
	if not ResourceLoader.exists(path): return {}
	var found: Dictionary = {}
	var data: Variant = (LazyScripts.fetch(path) as Script).get_script_constant_map().get("DATA", {})
	if not data is Dictionary: return found
	for id: String in data.get("props", {}):
		var prop: Dictionary = data.props[id]
		if bool(prop.get("standing", false)): found[id] = prop
	return found

## Builds every standing prop of the ending under `root`.
static func build(root: Node3D, spec: Dictionary) -> void:
	var found := standing(spec)
	for id: String in found:
		var prop: Dictionary = found[id]
		var at := _vector(prop.get("at", [0, 0, 0]))
		match str(prop.shape):
			"model":
				var colors: Dictionary = {}
				for slot: String in prop.get("colors", {}): colors[slot] = Color(str(prop.colors[slot]))
				var node := Models.still(str(prop.model), str(prop.part), colors, root, false)
				node.name = id
				node.position = at
				var turn: Array = prop.get("rot", [0, 0, 0])
				node.rotation_degrees = Vector3(float(turn[0]), float(turn[1]), float(turn[2]))
				node.scale = Vector3.ONE * float(prop.get("scale", 1.0))
			"dock": pier(root, id, Vector2(float((prop.size as Array)[0]), float((prop.size as Array)[1])), at, float((prop.get("rot", [0, 0, 0]) as Array)[1]), at.y - float(prop.get("bed", -0.6)))

## The footprint (metres, the dressing prop's space), height and base the
## dressing lint measures the set by: everything the set stands, about its origin.
static func extent(spec: Dictionary) -> Dictionary:
	var found := standing(spec)
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for id: String in found:
		var prop: Dictionary = found[id]
		var at := _vector(prop.get("at", [0, 0, 0]))
		var half := Vector2(float((prop.size as Array)[0]), float((prop.size as Array)[1])) * 0.5 if str(prop.shape) == "dock" else Vector2.ONE * 0.6 * float(prop.get("scale", 1.0))
		low = low.min(Vector2(at.x, at.z) - half)
		high = high.max(Vector2(at.x, at.z) + half)
	var origin := Vector2(float(spec.at[0]), float(spec.at[1])) / 100.0
	if found.is_empty(): return {"rect": Rect2(origin, Vector2.ZERO), "height": 0.0, "base": float(spec.get("y", 0)) / 100.0, "flat": true, "wall": false}
	return {"rect": Rect2(origin + low, high - low), "height": 0.3, "base": float(spec.get("y", 0)) / 100.0, "flat": false, "wall": false}

## A plank jetty on piles, `size` [length along its own x, width] m, its walking top at `at` under `root`, turned `turn`
## degrees, its piles running `deep` m down from the top: the ending's dock, and any prop of kind "pier" (kit/props.gd).
static func pier(root: Node3D, id: String, size: Vector2, at: Vector3, turn: float, deep: float) -> void:
	var length := size.x
	var width := size.y
	var deck := Node3D.new()
	deck.name = id
	deck.position = at
	deck.rotation.y = deg_to_rad(turn)
	root.add_child(deck)
	# The boardwalk planks (the marsh jetty's own), laid in the deck's own space from its corner.
	var rect_cm := [roundi(-length * 50.0), roundi(-width * 50.0), roundi(length * 50.0), roundi(width * 50.0)]
	Surfaces.build({"id": id, "rect_cm": rect_cm}, "boardwalk", deck, false)
	var bed := -deep
	var top := -0.1
	# Piles at the corners and the middle of each side, down to the bed, and a beam under each long side.
	var rows := maxi(2, int(length / 1.1) + 1)
	# A pier no deeper than its beams lies on the ground and has none.
	for row in range(rows if bed < top else 0):
		var along := lerpf(-length * 0.5 + PILE_INSET, length * 0.5 - PILE_INSET, float(row) / float(rows - 1))
		for side: float in [-1.0, 1.0]:
			var across := side * (width * 0.5 - PILE_INSET)
			Primitives.mesh_node(Primitives.shared_mesh("cylinder", PILE_RADIUS, top - bed, PILE_RADIUS), Primitives.shared_material(PILE), Vector3(along, (top + bed) * 0.5, across), deck).name = "DockPile"
	for side: float in [-1.0, 1.0]:
		Primitives.mesh_node(Primitives.cached_box(Vector3(length - PILE_INSET, 0.08, 0.08)), Primitives.shared_material(BEAM), Vector3(0.0, -0.17, side * (width * 0.5 - PILE_INSET)), deck).name = "DockBeam"

static func _vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))
