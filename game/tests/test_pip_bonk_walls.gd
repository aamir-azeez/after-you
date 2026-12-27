extends SceneTree
## On every narrow floor of the levels whose worlds have walls round their water (kit/water_bodies.gd),
## a pip its friend bonks off (kit/drowning.gd) goes up over the wall and falls clear of every
## wall: a body's box on its way, from where it stands to the water, meets none.
const Registry = preload("res://services/chapter_registry.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const Drowning = preload("res://presentation/kit/drowning.gd")
const Preview = preload("res://relay_preview.gd")
const KEYS := ["turn-of-the-tide@3", "fog-marsh@1"]
const TIMES := 24
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	for key: String in KEYS: await _level(key)
	print("PIP BONK WALLS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _level(key: String) -> void:
	var game: Node = Preview.new()
	game.chapter_key = key
	game.settings = {"sound": false, "haptics": false, "reduced_motion": false, "assistance": true}
	root.add_child(game)
	for _frame in range(6000):
		if not game.building() and game.mode == "ready": break
		await process_frame
	_check(game.mode == "ready", "%s's world stands" % key)
	var walls: Array[AABB] = game.world.waters.standing_walls()
	var level := Registry.definition(key)
	var crossings: Array = level.get("bridges", []) + level.get("stairs", [])
	var routes: Dictionary = {}
	for route: Dictionary in crossings: routes[str(route.id)] = true
	for floor: Dictionary in level.islands + crossings:
		var rect: Array = floor.rect_cm
		var spots := 0
		var hit := ""
		for x in range(int(rect[0]) + PipContact.FOOT_CM, int(rect[2]) - PipContact.FOOT_CM + 1, 8):
			for z in range(int(rect[1]) + PipContact.FOOT_CM, int(rect[3]) - PipContact.FOOT_CM + 1, 8):
				var here := Vector2i(x, z)
				var height := PipContact._height(floor, here)
				var spans := PipContact.spans(level, routes, {"x": x, "z": z, "height": height, "surface_id": str(floor.id)}, "p0")
				if not spans.any(PipContact.is_narrow): continue
				var over := PipContact.way_over(level, spans, here, Vector2i(1, 1))
				if over.is_empty(): continue
				spots += 1
				if hit.is_empty(): hit = _meets(game.world, walls, Vector3(x, height, z) / 100.0, Vector3(over[0], height, over[1]) / 100.0, str(floor.id))
		if spots > 0: _check(hit.is_empty(), "%s/%s: a pip bonked off falls through no wall (%s)" % [key, floor.id, hit])
	root.remove_child(game)
	game.free()

## The first wall a pip bonked from `from` over the side toward `to` meets, "" for none.
func _meets(world: Node3D, walls: Array[AABB], from: Vector3, to: Vector3, floor: String) -> String:
	var kit := Drowning.new(world)
	kit._top = from
	kit._shoved = to
	kit._go_over(floor)
	var push := kit._shoved - from
	var size := Vector3(0.4, 0.6, 0.4)
	# Standing at a wall it may lean on it, so its way counts from when it starts across.
	for index in range(ceili(TIMES * Drowning.OVER_FROM), TIMES):
		kit._age = Drowning.OVER * index / TIMES
		var body := AABB(kit._shove_at(push, kit._shove_across()) - Vector3(0.2, -0.02, 0.2), size)
		for wall: AABB in walls:
			if wall.end.y > from.y + 0.02 and wall.intersects(body): return "%s on its way from %s" % [wall, from]
	var fall := AABB(kit._shoved - Vector3(0.2, 3.0, 0.2), size + Vector3(0.0, 3.0, 0.0))
	fall = fall.merge(AABB(fall.position + push.normalized() * kit._drift, fall.size))
	for wall: AABB in walls:
		if wall.intersects(fall): return "%s as it falls from %s" % [wall, from]
	return ""

func _check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
	print("FAIL: " + message)
