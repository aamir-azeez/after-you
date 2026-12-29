extends RefCounted
## Walks one pip on the real play screen by its stick, tick by tick, and keeps what the rules did beside what was drawn
## (tests/test_steady_walk.gd): each row is {tick, stick (Vector2), at (cm), up (off its feet), way (radians the drawn pip
## turns to), faces (radians it is drawn at now), wobble (its teeter's pose), bump (its jolt), refused (kinds)}.
const Registry = preload("res://services/chapter_registry.gd")
const FRAME := 1.0 / 60.0
var tree: SceneTree
var game: Node
var slot := ""

func open(on: SceneTree, key: String, parent: Node = null) -> bool:
	tree = on
	Registry.new_runs_bonk = true # A run of now, not a recorded one (tests/recorded_rules.gd).
	game = load("res://relay_preview.gd").new()
	game.chapter_key = key
	game.settings = {"sound": false, "haptics": false, "reduced_motion": false, "assistance": true, "photo_prompts": false, "left_handed": false}
	(parent if parent != null else tree.root).add_child(game)
	for _i in range(3000):
		if not game.building() and game.mode == "ready": break
		await tree.process_frame
	if game.mode != "ready": return false
	game._begin()
	game.set_physics_process(false)
	game.set_process(false)
	for _i in range(10): await tree.process_frame
	game.world.set_process(false)
	game.mode = "play"
	game.running = true
	slot = str(game.sim.active_slot)
	return true

func close() -> void:
	game.queue_free()
	await tree.process_frame

## Puts the pip down at `at` (cm) on floor `surface`, `height` cm up on a sloping one, and lets it come to rest there.
func put(at: Vector2i, surface: String, height: int = -1) -> void:
	game.sim._players[slot] = {"x": at.x, "z": at.y, "height": height if height >= 0 else _height(surface), "surface_id": surface}
	game.world.present(game.sim.snapshot(), true)
	walk(Vector2.ZERO, 40)

func _height(surface: String) -> int:
	for island: Dictionary in game.sim.level.islands:
		if str(island.id) == surface: return int(island.height_cm)
	return 0

## Holds the stick at `stick` for `ticks` (Jump pressed on the first when `jump`); `drawn` is called after every drawn frame.
func walk(stick: Vector2, ticks: int, jump: bool = false, drawn: Callable = Callable()) -> Array:
	var rows: Array = []
	for index in range(ticks):
		var input := {"move_x": stick.x, "move_z": stick.y, "interact": false}
		if jump and index == 0: input["jump"] = true
		game.advance_input(input)
		var actor: Node3D = game.world.actors[slot]
		for _frame in range(2):
			game.world._process(FRAME)
			if drawn.is_valid(): await drawn.call()
		var player: Dictionary = game.sim._players[slot]
		rows.append({"tick": int(game.sim.tick), "stick": stick, "at": Vector2i(int(player.x), int(player.z)), "up": player.has("air") or player.has("hop"),
			"way": float(actor.facing_target), "faces": float(actor.facing.rotation.y), "wobble": actor.teeter_pose(), "bump": actor._bump_age < actor.BUMP_DURATION})
	return rows

static func toward(stick: Vector2) -> float:
	return atan2(stick.x, stick.y)

static func table(rows: Array) -> String:
	var lines: Array[String] = []
	for row: Dictionary in rows:
		lines.append("%4d stick %4d at %5d,%5d %s turns to %4d faces %4d wobble %.2f %.2f%s" % [row.tick, roundi(rad_to_deg(toward(row.stick))) if row.stick != Vector2.ZERO else 999, row.at.x, row.at.y, "up  " if row.up else "feet",
			roundi(rad_to_deg(row.way)), roundi(rad_to_deg(row.faces)), row.wobble.x, row.wobble.y, " BUMP" if row.bump else ""])
	return "\n".join(lines)
