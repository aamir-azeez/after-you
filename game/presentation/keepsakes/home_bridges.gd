extends RefCounted
## Home's bridges: the one between the two Home islands and one to each keepsake
## isle (home_isles.gd), all the same rope bridge (kit/pieces/taut_bridge.gd).
## Each hangs slack between its end posts until the exploring spirit walks onto
## the planks in front of its Home-side end (the approach plate, a kit board laid
## flush with the ground and the deck, sinking underfoot): the winch on the end
## posts (kit/pieces/rope_winch.gd) turns, the ropes wind in as it does, the
## bridge pulls taut and carries the spirit across. It stays taut for the visit
## and lets go when Explore ends. The list comes from the level's gap and the
## isles' data (specs()); nothing here knows one bridge from another.
## Laid once into Home's terrain before Home folds it; their pieces live in the
## world's crossing_pieces (which the world advances) and bridge_cranks (which
## Home's layer winds with the bridge), and their decks stay whole through the
## fold (the world's pulled_decks).
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const TautBridge = preload("res://presentation/kit/pieces/taut_bridge.gd")
const Isles = preload("res://presentation/keepsakes/home_isles.gd")
const World = preload("res://presentation/island_world.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const RopeWinch = preload("res://presentation/kit/pieces/rope_winch.gd")
const NODE_NAME := "HomeBridges"
## How wide every Home bridge is (m).
const WIDTH := 1.2
## The approach plate: how far back from the bridge's end it runs (m, the layer
## keeps props this clear, BRIDGE_ROOM), as wide as the deck's slats, and how far
## its planks start under the ground, so their top stands a little over the
## ground and sinks level with the deck's slats underfoot.
const PLATE_LONG := 0.9
const PLATE_SUNK := 0.035
## How high over the board's floor a spirit still stands on it (m).
const PAD_HEIGHT := 0.3

## Every bridge Home needs for the level and the isles built: {"id", "from",
## "to" (ground metres, island edge to island edge), "width"}, the level's own
## first. The plate and winch stand at the Home-side end, where the spirits live
## (the left island for the bridge between the two).
static func specs(level: Dictionary, isles: Array) -> Array:
	var gap: Array = level.get("gap", [-150, 150])
	var z := float(level.get("bridge", {}).get("z", 0)) / 100.0
	var list: Array = [_spec("home", Vector2(float(gap[0]) / 100.0, z), Vector2(float(gap[1]) / 100.0, z))]
	var ends := Isles.bridges(isles)
	for id: String in ends: list.append(_spec(id, ends[id][0], ends[id][1]))
	return list

static func _spec(id: String, from: Vector2, to: Vector2) -> Dictionary:
	return {"id": id, "from": from, "to": to, "width": WIDTH}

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
		var plate: RefCounted = Pad.build("board", Vector3(-PLATE_LONG * 0.5, -PLATE_SUNK, 0.0), PLATE_LONG * 0.5, bridge,
			{"owner": "p0", "size": Vector2(PLATE_LONG, width * Deck.SLAT_SHARE)})
		world.bridge_cranks[str(spec.id)] = {"plate": plate, "winch": RopeWinch.build(bridge, width, -Deck.POST_OUT)}
