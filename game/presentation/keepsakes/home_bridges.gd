extends RefCounted
## Home's bridges: the one between the two Home islands and one to each keepsake
## isle (home_isles.gd), all the same rope bridge (kit/pieces/taut_bridge.gd).
## Each hangs slack between its end posts until the exploring spirit comes
## within NOTICE of it, pulls taut, carries the spirit across, and lets go again
## once the spirit is past RELEASE. The list comes from the level's gap and the
## isles' data (specs()); nothing here knows one bridge from another.
## Laid once into Home's terrain before Home folds it; their pieces live in the
## world's crossing_pieces, which the world advances, and their decks stay whole
## through the fold (the world's pulled_decks).
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const TautBridge = preload("res://presentation/kit/pieces/taut_bridge.gd")
const Isles = preload("res://presentation/keepsakes/home_isles.gd")
const World = preload("res://presentation/island_world.gd")
const NODE_NAME := "HomeBridges"
## How wide every Home bridge is (m).
const WIDTH := 1.2
## The spirit this close to a bridge (m, along it and to its sides) pulls it
## taut, and lets it go past RELEASE, so it never flickers at one distance and
## is never let go under the spirit.
const NOTICE := 1.0
const RELEASE := 1.6

## Every bridge Home needs for the level and the isles built: {"id", "from",
## "to" (ground metres, island edge to island edge), "width"}, the level's own
## first.
static func specs(level: Dictionary, isles: Array) -> Array:
	var gap: Array = level.get("gap", [-150, 150])
	var z := float(level.get("bridge", {}).get("z", 0)) / 100.0
	var list: Array = [{"id": "home", "from": Vector2(float(gap[0]) / 100.0, z), "to": Vector2(float(gap[1]) / 100.0, z), "width": WIDTH}]
	var ends := Isles.bridges(isles)
	for id: String in ends:
		list.append({"id": id, "from": ends[id][0], "to": ends[id][1], "width": WIDTH})
	return list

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
		bridge.position = Vector3(from.x, 0.0, from.y)
		bridge.rotation.y = atan2(-along.y, along.x)
		holder.add_child(bridge)
		var deck := Node3D.new()
		deck.name = "Deck"
		bridge.add_child(deck)
		Deck.lay("rope", deck, width, width, true, 0.0, length, Deck.STONE_DROP, World.SHELL_BEVEL)
		Deck.rope_ends(bridge, Vector3.ZERO, width, width, true, 0.0, length)
		world.crossing_pieces[str(spec.id)] = TautBridge.build(deck, true, 0.0, length)
		world.pulled_decks.append(deck)
