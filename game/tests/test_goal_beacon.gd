extends SceneTree
## The goal beacon (presentation/kit/goal_beacon.gd), turned on by a chapter's
## descriptor "goal_beacon" and built by cooperative_world:
## - its end spots come from the hashed stage alone: every stage of every
##   cooperative and journey chapter gets its first turn's spots (but a route
##   that ends on a condition alone) and its second turn's goal;
## - Turn of the Tide's Slack Water gets three post beacons for the
##   first turn and the lantern's for the second, hidden until the screen plays
##   a live turn and the open turns guide is due (test_open_hints.gd has the
##   guide's timing); an open post's lamp is lit and its pieces move while a
##   shut one stands grey and still with its lamp out; beside a post the live
##   spirit sees only its ring; Reduce motion holds them still; the beacon
##   never folds;
## - with the posts off screen the edge pointer shows; it is worked out again
##   only when the camera moves;
## - no other chapter asks for the beacon in its descriptor.
const Registry = preload("res://services/chapter_registry.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const TideWitness = preload("res://tests/turn_of_the_tide_v3_witness.gd")
const GoalBeacon = preload("res://presentation/kit/goal_beacon.gd")
const PadKit = preload("res://presentation/kit/pieces/pad.gd")
const CooperativeCatalog = preload("res://core/cooperative/stage_catalog.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const SLACK := "slack-water"
const TIDE := "turn-of-the-tide@3"
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(2340, 1080)
	_spots_of()
	_slack(TIDE)
	_opt_in()
	print("GOAL BEACON: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _spots_of() -> void:
	for key: String in Registry.keys():
		if str(ChapterIndex.data(key).family) not in ["cooperative", "journey"]: continue
		var level := Registry.definition(key)
		for stage: Dictionary in level.stages:
			# The stage as cooperative_world builds it.
			var view: Dictionary = CooperativeCatalog.stage_definition(level, str(stage.id))
			var policy: Dictionary = view.get("source_policy", {})
			var condition_only: bool = str(policy.get("kind", "")) in ["route_endpoint", "signal_route"] and not policy.has("endpoint")
			_check(condition_only or not GoalBeacon.spots_of(view, "a").is_empty(), "%s %s: the first turn's end spots are found (%s)" % [key, stage.id, policy.get("kind", "")])
			_check(not GoalBeacon.spots_of(view, "b").is_empty(), "%s %s: the second turn's goal is found" % [key, stage.id])

## Stage one LOW, then Slack Water's first turn from its start.
func _slack(key: String) -> void:
	var level := Registry.definition(key)
	var one := _stage_one(key)
	if one.is_empty(): return
	var a := Simulation.new()
	_check(Registry.reset_simulation(a, key, level, SLACK, one.checkpoint, {}, "a"), "%s Slack Water starts" % key)
	var world := _world(key, level, one.checkpoint, false)
	var beacon: GoalBeacon = world._goal_beacon
	_check(is_instance_valid(beacon) and beacon._beacons.a.size() == 3 and beacon._beacons.b.size() == 1, "%s builds three post beacons and the lantern's" % key)
	if not is_instance_valid(beacon): return
	world.present(a.snapshot(), true)
	_check(not beacon.visible and not beacon.shown(), "%s: hidden until the screen plays a live turn" % key)
	world.set_goal_beacon_live(true)
	_check(not beacon.visible, "%s: live, the guide waits at the start" % key)
	world.present(_due(a.snapshot()), false)
	_check(beacon.visible and beacon._beacons.a.all(func(item: Dictionary) -> bool: return item.root.visible) and not beacon._beacons.b[0].root.visible, "%s: live, the first turn's posts show and the lantern's does not" % key)
	_check(beacon._beacons.a.all(func(item: Dictionary) -> bool: return _tint(item) != item.tints[0]), "%s: every post is shut at the start, so every beacon stands dim" % key)
	var open: Dictionary = _due(a.snapshot())
	open.bridges = a.snapshot().bridges.duplicate()
	open.bridges[str(beacon._spots.a[0].surface)] = true
	world.present(open, false)
	var index := 0
	_check( _tint(beacon._beacons.a[index]) == beacon._beacons.a[index].tints[0] and _tint(beacon._beacons.a[(index + 1) % 3]) != beacon._beacons.a[(index + 1) % 3].tints[0], "%s: an open post burns bright while the shut ones stay dim" % key)
	var lit: Dictionary = beacon._beacons.a[index]
	# The shut post that stands farthest from the lit one: the spirit beside the lit post is not near it.
	var shut: Dictionary = beacon._beacons.a[1]
	for other: Dictionary in beacon._beacons.a.slice(1):
		if (other.root as Node3D).position.distance_to((lit.root as Node3D).position) > (shut.root as Node3D).position.distance_to((lit.root as Node3D).position): shut = other
	_check(_lamp(lit) == GoalBeacon.LAMP_LIT and _lamp(shut) == GoalBeacon.LAMP_OUT and _motion(lit) == 1.0 and _motion(shut) == 0.0, "%s: the open post's lamp is lit and it moves; a shut one's is out and it stands still" % key)
	var beside: Dictionary = open.duplicate()
	beside.players = open.players.duplicate(true)
	beside.players[str(open.active_slot)].x = int(roundf((lit.root as Node3D).position.x * 100.0))
	beside.players[str(open.active_slot)].z = int(roundf((lit.root as Node3D).position.z * 100.0)) - 85
	world.present(beside, false)
	_check(lit.nodes[GoalBeacon.RING].visible and not lit.nodes[GoalBeacon.LAMP].visible and shut.nodes[GoalBeacon.LAMP].visible, "%s: beside a post the live spirit sees only its ring" % key)
	world.present(_due(a.snapshot()), false)
	# The pointer: the posts are far west of the bell, so off screen.
	world._frame_camera()
	beacon.follow(world.camera)
	_check(not beacon.on_screen(world.camera) and beacon._pointer.visible, "%s: at the start every post is off screen and the edge pointer shows" % key)
	_check(beacon._pointer.rotation > PI * 0.5 or beacon._pointer.rotation < -PI * 0.5, "%s: the pointer points west, toward the posts (%.2f rad)" % [key, beacon._pointer.rotation])
	var placed := beacon.placements
	beacon.follow(world.camera)
	beacon.follow(world.camera)
	_check(beacon.placements == placed, "%s: a still camera works the pointer out no more" % key)
	# Played to its post, the first turn is the second one's memory.
	_check(TideWitness._play(a, TideWitness.routes(key)[SLACK].turns[0]).is_empty(), "%s: the first turn's recorded route plays to a post" % key)
	# The second turn's beacon stands at the lantern.
	var b := Simulation.new()
	Registry.reset_simulation(b, key, level, SLACK, one.checkpoint, a.export_recording(), "b")
	world.present(_due(b.snapshot()), false)
	_check(beacon.visible and beacon._beacons.b[0].root.visible and not beacon._beacons.a[0].root.visible, "%s: the second turn's beacon shows at the lantern" % key)
	world.set_goal_beacon_live(false)
	_check(not beacon.visible, "%s: out of live play it hides" % key)
	_check(beacon in world._static_keep(), "%s: the beacon is kept out of the static fold" % key)
	_check(_motion(beacon._beacons.b[0]) == 1.0, "%s: the lantern's open beacon moves" % key)
	world.free()
	var still := _world(key, level, one.checkpoint, true)
	_check(_motion(still._goal_beacon._beacons.a[0]) == 0.0, "%s: Reduce motion holds every piece still" % key)
	still.free()

## Only Turn of the Tide's descriptor asks for the beacon (every open turns
## chapter gets the guide without it); a pad's beacon ring fits its pad.
func _opt_in() -> void:
	var key := TIDE
	var level := Registry.definition(key)
	var descriptor: Dictionary
	var world: Node3D
	for other: String in ChapterIndex.keys():
		if not other.begins_with("turn-of-the-tide"): _check(not ChapterIndex.data(other).goal_beacon, "%s leaves the beacon off" % other)
	# A pad's beacon ring breathes on the pad's board, inside its square
	# outline (kit/pieces/pad.gd rim_inside), and a
	# seat on a pad (a stand-in seating the bollard step) leaves that beacon no ring.
	for seated: bool in [false, true]:
		descriptor = ChapterIndex.data(key).duplicate(true)
		if seated: descriptor.seats = {"bollard-pad": {"kind": "bollard", "size": 1.6}}
		world = Registry.world_script(key).new()
		world.descriptor_override = descriptor
		root.add_child(world)
		world.reduced_motion = true
		world.set_process(false)
		world.load_level(level)
		world.show_stage(level.stages[0])
		var rings: Array = world._goal_beacon._beacons.a.map(func(beacon: Dictionary) -> float: return ((beacon.nodes[GoalBeacon.RING] as MeshInstance3D).mesh as TorusMesh).outer_radius)
		var widest := 0.0
		for outer: float in rings: widest = maxf(widest, outer * (1.0 + GoalBeacon.BREATH))
		_check(rings.size() == 3 and widest <= PadKit.rim_inside("board", 0.20) - GoalBeacon.INSIDE_CLEAR + 0.0001, "Each step's beacon ring breathes inside its 20 cm pad's outline: %s" % [rings])
		var shown: Array = world._goal_beacon._beacons.a.map(func(beacon: Dictionary) -> bool: return beacon.ring)
		if not seated: _check(shown == [true, true, true], "Every step keeps its beacon's ring, the bollard step's too: nobody sits there")
		else: _check(shown == [true, true, false], "A seat on the bollard step's pad takes its beacon's ring; the other steps keep theirs")
		world.free()

## `state` as the guide's wait ends: the open turns guide shows its beacons once due.
func _due(state: Dictionary) -> Dictionary:
	var due: Dictionary = state.duplicate()
	due.tick = GoalBeacon.GUIDE_AFTER_TICKS
	return due

func _stage_one(key: String) -> Dictionary:
	var played: Dictionary = TideWitness.play(key, {"set-the-tide": TideWitness.routes(key)["set-the-tide"]})
	var stage: Dictionary = played.stages[0]
	_check(stage.ok, "%s stage one plays: %s" % [key, stage.error])
	return {"turns": played.pairs[0].turns, "checkpoint": played.checkpoints[1]} if stage.ok else {}

func _world(key: String, level: Dictionary, checkpoint: Dictionary, reduced: bool) -> Node3D:
	var world: Node3D = Registry.world_script(key).new()
	root.add_child(world)
	world.reduced_motion = reduced
	world.set_process(false)
	world.load_level(level)
	world.show_stage(level.stages[1])
	world.present_history(checkpoint)
	return world

func _tint(beacon: Dictionary) -> Color:
	return Color((beacon.materials[0] as ShaderMaterial).get_shader_parameter("tint"))

func _motion(beacon: Dictionary) -> float:
	return float((beacon.materials[0] as ShaderMaterial).get_shader_parameter("motion"))

func _lamp(beacon: Dictionary) -> Color:
	return Color((beacon.materials[GoalBeacon.LAMP] as ShaderMaterial).get_shader_parameter("tint"))

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
