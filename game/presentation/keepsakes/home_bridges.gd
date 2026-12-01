extends RefCounted
## Home's bridges: the one between the two Home islands and one to each keepsake
## isle (home_isles.gd), all the same rope bridge (kit/pieces/taut_bridge.gd).
## Each hangs slack between its end posts until the exploring spirit steps on the
## crank board beside its Home-side end (kit/pieces/pad.gd "crank_board"): the
## drum turns, the ropes wind in as it does, the bridge pulls taut and carries the
## spirit across. It stays taut for the visit and lets go when Explore ends. The
## list comes from the level's gap and the isles' data (specs()); nothing here
## knows one bridge from another.
## Laid once into Home's terrain before Home folds it; their pieces live in the
## world's crossing_pieces (which the world advances) and crank_pads (which Home's
## layer winds with the bridge), and their
## decks stay whole through the fold (the world's pulled_decks).
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const TautBridge = preload("res://presentation/kit/pieces/taut_bridge.gd")
const Isles = preload("res://presentation/keepsakes/home_isles.gd")
const World = preload("res://presentation/island_world.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const NODE_NAME := "HomeBridges"
## How wide every Home bridge is (m).
const WIDTH := 1.2
## A crank board's size (m across, as the pad kit takes it), how far back from
## the island's edge along the bridge its middle stands, and how far to the side
## of the bridge's line (an isle's "crank_side", -1 or 1, picks which side, to keep
## clear of its neighbours): clear of the deck and its end posts, its windlass
## always on the far side from the bridge.
const PAD_RADIUS := 0.4
const PAD_BACK := 0.9
const PAD_SIDE := 1.3
## How high over the board's floor a spirit still stands on it (m).
const PAD_HEIGHT := 0.3

## Every bridge Home needs for the level and the isles built: {"id", "from",
## "to" (ground metres, island edge to island edge), "width", "cranks" (each
## crank board's middle in the bridge's frame, see frame(): x along the bridge from
## "from", z across)}, the level's own first. The board stands at the Home-side
## end, where the spirits live (the left island for the bridge between the two).
static func specs(level: Dictionary, isles: Array) -> Array:
	var gap: Array = level.get("gap", [-150, 150])
	var z := float(level.get("bridge", {}).get("z", 0)) / 100.0
	var list: Array = [_spec("home", Vector2(float(gap[0]) / 100.0, z), Vector2(float(gap[1]) / 100.0, z), -1.0)]
	var ends := Isles.bridges(isles)
	for id: String in ends: list.append(_spec(id, ends[id][0], ends[id][1], float(Isles.ISLES[id].get("crank_side", -1.0))))
	return list

static func _spec(id: String, from: Vector2, to: Vector2, side: float) -> Dictionary:
	return {"id": id, "from": from, "to": to, "width": WIDTH, "cranks": [Vector3(-PAD_BACK, 0.0, side * PAD_SIDE)]}

## Where a bridge's own frame stands on the ground: its origin at "from", x along
## the bridge, y up, z across.
static func frame(spec: Dictionary) -> Transform3D:
	var from: Vector2 = spec.from
	var along: Vector2 = (spec.to as Vector2) - from
	return Transform3D(Basis(Vector3.UP, atan2(-along.y, along.x)), Vector3(from.x, 0.0, from.y))

## Lays `list` (specs()) into `world`'s terrain, slack, once.
static func build(world: Node3D, list: Array) -> void:
	var terrain: Node3D = world.terrain
	if not is_instance_valid(terrain) or terrain.get_node_or_null(NODE_NAME) != null: return
	var holder := Node3D.new()
	holder.name = NODE_NAME
	terrain.add_child(holder)
	for spec: Dictionary in list:
		var from: Vector2 = spec.from
		var along: Vector2 = (spec.to as Vector2) - from
		var length := along.length()
		var width: float = spec.width
		var bridge := Node3D.new()
		bridge.name = "Bridge_" + str(spec.id)
		bridge.transform = frame(spec)
		holder.add_child(bridge)
		var deck := Node3D.new()
		deck.name = "Deck"
		bridge.add_child(deck)
		Deck.lay("rope", deck, width, width, true, 0.0, length, Deck.STONE_DROP, World.SHELL_BEVEL)
		Deck.rope_ends(bridge, Vector3.ZERO, width, width, true, 0.0, length)
		world.crossing_pieces[str(spec.id)] = TautBridge.build(deck, true, 0.0, length)
		world.pulled_decks.append(deck)
		var cranks: Array = []
		for spot: Vector3 in spec.cranks:
			var crank: RefCounted = Pad.build("crank_board", spot, PAD_RADIUS, bridge, {"owner": "p0", "driven": true})
			# The pad's windlass stands on its -z side: turn it about when the board is on the bridge's +z side.
			if spot.z > 0.0: crank.root.rotation.y = PI
			cranks.append(crank)
		world.crank_pads[str(spec.id)] = cranks
