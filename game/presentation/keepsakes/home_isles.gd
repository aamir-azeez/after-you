extends RefCounted
## Home's extra islands for the keepsakes, as the older Home had: a tide isle
## beside the right island, two journey isles behind, each joined to a Home
## island by a rope bridge (home_bridges.gd), and a brook isle behind the tide
## isle, joined to it by one. The two Home islands themselves come from the
## level (bounds, gap and bridge).
##
## A keepsake names its island in its descriptor (content/chapters/index.gd);
## an isle is built only when a keepsake Home stands stands on it, so a build
## that sells nothing has the tide isle and no journey isles. The isles are
## plain geometry made once into Home's terrain, before Home folds it
## (home_stage.gd), so they draw in Home's own shared batches; nothing keeps
## hold of their nodes. A second Home over the same terrain finds them made.
const NODE_NAME := "HomeIsles"
## Home's own grass (the Home level's palette).
const GRASS := Color("a6c9a0")
## Each isle's dressing pattern (island_world.gd island_dressing), so no two match.
const DRESSING := {"tide": 1, "journey_left": 2, "journey_right": 3, "brook": 4}
## Each isle: its middle and size in metres, its bridge from the Home island's
## (or, for the brook isle, the tide isle's) edge to the isle's edge, and for an
## isle further out than Home's view pans, how far it must pan (home_stage.gd
## HOME_PAN) to bring the isle's keepsakes into view. Every gap is GAP wide, the
## level's own between the Home islands too (home_layout.gd), so a bridge spans
## the same everywhere.
const ISLES := {
	"tide": {"center": Vector2(11.8, 0.2), "size": Vector2(5.4, 7.0), "bridge": [Vector2(6.1, 0.0), Vector2(9.1, 0.0)], "crank_side": 1.0},
	"journey_left": {"center": Vector2(-4.3, -10.7), "size": Vector2(5.6, 9.6), "bridge": [Vector2(-3.5, -2.9), Vector2(-3.5, -5.9)]},
	"journey_right": {"center": Vector2(4.3, -10.7), "size": Vector2(5.6, 9.6), "bridge": [Vector2(3.7, -2.9), Vector2(3.7, -5.9)], "crank_side": 1.0},
	"brook": {"center": Vector2(13.4, -10.3), "size": Vector2(5.6, 8.0), "bridge": [Vector2(13.9, -3.3), Vector2(13.9, -6.3)], "pan": Vector2(0.75, 0.45)},
}
const GAP := 3.0

static func is_isle(id: String) -> bool:
	return ISLES.has(id)

## The isles `ids` names, made under `terrain` once.
static func build(world: Node3D, terrain: Node3D, ids: Array) -> void:
	if not is_instance_valid(terrain) or terrain.get_node_or_null(NODE_NAME) != null: return
	var holder := Node3D.new()
	holder.name = NODE_NAME
	terrain.add_child(holder)
	for id: String in ISLES:
		if not ids.has(id): continue
		var isle: Dictionary = ISLES[id]
		var land := Node3D.new()
		land.name = "Isle_" + id
		holder.add_child(land)
		var middle: Vector2 = isle.center
		var size: Vector2 = isle.size
		world.island_shell(middle.x, middle.y, size.x, size.y, GRASS, land)
		# Roots only: its pebbles and tufts are laid by home_scatter.gd.
		world.island_dressing(middle.x, middle.y, size.x, size.y, DRESSING[id], land, false)

## How far Home's view pans with the isles `ids` built: `least`, or further
## where an isle asks for it.
static func pan(ids: Array, least: Vector2) -> Vector2:
	var result := least
	for id: String in ids:
		if ISLES.has(id): result = result.max(ISLES[id].get("pan", least))
	return result

## Each isle's floor (inset from its edges), by id.
static func floors(ids: Array, inset: float) -> Dictionary:
	var result := {}
	for id: String in ISLES:
		if not ids.has(id): continue
		var isle: Dictionary = ISLES[id]
		result[id] = Rect2((isle.center as Vector2) - (isle.size as Vector2) * 0.5, isle.size).grow(-inset)
	return result

## Each built isle's bridge: [from, to] on the ground, by isle id.
static func bridges(ids: Array) -> Dictionary:
	var result := {}
	for id: String in ISLES:
		if ids.has(id): result[id] = ISLES[id].bridge
	return result
