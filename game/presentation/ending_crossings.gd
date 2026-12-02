extends RefCounted
## The bridges an ending's pips walk over (presentation/ending_player.gd, the one
## path for every chapter's ending): found from the compiled walk, and any that
## hangs slack when the scene begins is pulled taut first, by the same deck piece
## the game opens it with (kit/pieces/taut_bridge.gd), before a pip sets foot on
## it. A pip never walks a slack bridge. Presentation only: the world is put back
## from its snapshot when the scene ends.
const EndingScene = preload("res://services/ending_scene.gd")
const TautBridge = preload("res://presentation/kit/pieces/taut_bridge.gd")
const Motion = preload("res://presentation/kit/motion.gd")

## How often the walk is sampled (seconds), and how far past a bridge's drawn
## edge (m) and how far from its deck (m, up or down) a pip still counts as on it.
const SAMPLE := 0.05
const EDGE := 0.05
const REACH := 0.35
## The pause before the first step, over the pull itself: the ropes wind in over
## TautBridge.SECONDS, the deck snaps level and settles over Motion.ARRIVAL_SECONDS.
const SETTLE := 0.2

## The scene's lead (seconds) when `count` bridges are pulled before it.
static func lead(count: int) -> float:
	return 0.0 if count <= 0 else TautBridge.SECONDS + Motion.ARRIVAL_SECONDS + SETTLE

## The ids of the world's crossings that the compiled walk runs over and that
## hang slack now (shut), in the level's order. Empty for a world with no
## pulled decks.
static func shut_on_route(world: Node3D, compiled: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var pieces: Variant = world.get("crossing_pieces")
	var level: Variant = world.get("current_level")
	var terrain: Variant = world.get("terrain")
	if not pieces is Dictionary or not level is Dictionary or not terrain is Node3D or not world.has_method("drawn_rect"): return found
	var walked: Array[Vector3] = []
	var t := 0.0
	while t <= float(compiled.duration) + SAMPLE:
		for role: String in EndingScene.ROLES: walked.append(EndingScene.position_of(compiled, role, minf(t, float(compiled.duration))))
		t += SAMPLE
	for bridge: Dictionary in level.get("bridges", []):
		var id := str(bridge.get("id", ""))
		if not (pieces as Dictionary).has(id) or (pieces[id] as RefCounted).is_open(): continue
		var rect: Array = world.call("drawn_rect", bridge)
		var deck: Vector3 = world.to_local(((pieces[id] as RefCounted).get("deck") as Node3D).global_position)
		var low: Vector3 = world.to_local((terrain as Node3D).to_global(Vector3(float(rect[0]) / 100.0, 0.0, float(rect[1]) / 100.0)))
		var high: Vector3 = world.to_local((terrain as Node3D).to_global(Vector3(float(rect[2]) / 100.0, 0.0, float(rect[3]) / 100.0)))
		var area := Rect2(Vector2(minf(low.x, high.x), minf(low.z, high.z)), Vector2(absf(high.x - low.x), absf(high.z - low.z))).grow(EDGE)
		for point: Vector3 in walked:
			if area.has_point(Vector2(point.x, point.z)) and absf(point.y - deck.y) <= REACH:
				found.append(id)
				break
	return found
