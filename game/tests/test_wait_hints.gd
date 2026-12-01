extends SceneTree
## Wait hints (presentation/wait_hints.gd): in the live spirit's turn beside a
## memory, a crossing it has done its part for says why it is still shut while
## the memory's part is not there yet.
## - A chapter turns them on with descriptor data alone (a made-up stage and
##   descriptor here); no chapter ships with the data now, since open controls
##   carry no owner to tell the live part from the memory's.
## - The chapter screen turns them on only for a second turn being played
##   beside a memory, never a first turn or a replay.
## - No hint names a friend: every phrase reads right beside your own ghost.
const ChapterIndex = preload("res://content/chapters/index.gd")
const WaitHints = preload("res://presentation/wait_hints.gd")
var checks := 0
var failures := 0

## The chapter screen with everything but the wait's start left out.
class Preview extends "res://relay_preview.gd":
	pass

## Records what the screen asks of the world's hints.
class HintWorld extends Node3D:
	var calls: Array = []
	func set_wait_hints(on: bool, ticks: int = -1) -> void: calls.append([on, ticks])

## The screen's simulation, as far as the wait's start reads it.
class StillSim extends RefCounted:
	func snapshot() -> Dictionary: return {}

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	_data_alone()
	_screen_wiring()
	_solo_wording()
	print("WAIT HINTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A made-up stage and descriptor: the hints come from the data alone.
func _data_alone() -> void:
	var stage := {"id": "made-up", "first_player_slot": "p0",
		"controls": [{"id": "water", "owner_slot": "p0", "values": ["low", "high"], "initial": "low"}, {"id": "dial", "owner_slot": "p1", "values": ["a", "b"], "initial": "a"}],
		"levers": [{"id": "pull", "owner_slot": "p1"}, {"id": "own", "owner_slot": "p0"}],
		"pressure_pads": [{"id": "perch", "owner_slot": "p0", "surface_id": "deck", "height_cm": 0, "position_cm": [0, 0], "radius_cm": 20}],
		"gates": [
			{"route_id": "bridge", "when": {"all": [{"lever_id": "pull"}, {"control_id": "water", "value": "high"}, {"pad_id": "perch"}]}},
			{"route_id": "either", "when": {"any": [{"lever_id": "pull"}, {"lever_id": "own"}]}},
			{"route_id": "theirs", "when": {"all": [{"lever_id": "own"}, {"control_id": "water", "value": "high"}]}},
			{"route_id": "dialled", "when": {"all": [{"control_id": "dial", "value": "b"}, {"lever_id": "own"}]}}]}
	var descriptor := {"water_levels": {"water": ["low", "high"]},
		"wait_hints": {"reasons": {"water": {"too_low": "Lift the water for the {crossing}"}, "perch": "Sit on the perch", "own": "Their lever"},
			"fallback": "Not yet", "never": "Shut for good", "crossings": {"bridge": "rope bridge"}}}
	var hints := WaitHints.new()
	hints.setup(stage, descriptor, "crossing")
	hints.set_memory_ticks(100)
	var away := {"surface_id": "deck", "height": 0, "x": 300, "z": 0}
	var on_perch := {"surface_id": "deck", "height": 0, "x": 0, "z": 0}
	var state := {"role": "b", "tick": 10, "players": {"p0": away, "p1": away}, "mechanisms": {"levers": {"pull": false, "own": false}, "controls": {"water": "low", "dial": "a"}}, "bridges": {}}
	hints.update(state)
	_check(hints.shown.is_empty(), "Data alone: nothing while the live spirit has not done its part")
	state.mechanisms = {"levers": {"pull": true, "own": false}, "controls": {"water": "low", "dial": "a"}}
	hints.update(state)
	_check(_texts(hints) == ["Lift the water for the rope bridge"], "Data alone: the memory's first unmet term, its side of the water level and the crossing's name (%s)" % str(_texts(hints)))
	_check(hints.shown.size() == 1 and hints.shown[0].anchor == "pull", "Data alone: the hint stands over the live spirit's lever; an \"any\" gate and gates without its part give none")
	_check(hints.candidates().map(func(candidate: Dictionary) -> String: return candidate.route) == ["bridge", "dialled"] and hints.reachable().reasons == {"water": ["too_low"], "perch": [""], "own": [""]}, "Data alone: the crossings it can hint about and what it can say (%s)" % str(hints.reachable()))
	state.mechanisms = {"levers": {"pull": true, "own": false}, "controls": {"water": "high", "dial": "a"}}
	hints.update(state)
	_check(_texts(hints) == ["Sit on the perch"], "Data alone: the next unmet term in the gate's order")
	state.players = {"p0": on_perch, "p1": away}
	hints.update(state)
	_check(hints.shown.is_empty(), "Data alone: none once the memory's part is there")
	state.players = {"p0": away, "p1": away}
	state.tick = 99
	hints.update(state)
	_check(_texts(hints) == ["Sit on the perch"], "Data alone: while the memory still plays it says why, as a wait")
	state.tick = 100
	hints.update(state)
	_check(_texts(hints) == ["Shut for good"], "Data alone: the never phrase once the memory has ended without its part")
	state.bridges = {"bridge": true}
	hints.update(state)
	_check(hints.shown.is_empty(), "Data alone: none once the crossing is open")
	var none := WaitHints.new()
	none.setup(stage, {"water_levels": descriptor.water_levels}, "crossing")
	_check(none.candidates().is_empty(), "A chapter without wait_hints data has no hints")

## The chapter screen turns hints on, with the memory's length, for a second
## turn being played beside a memory: a friend's room or solo play alike
## (WaitHints.wanted), never a first turn or a replay.
func _screen_wiring() -> void:
	var prior := {"duration_ticks": 418}
	var cases := [["a friend's room, second turn", RefCounted.new(), "b", true, [true, 418]],
		["a friend's room, first turn", RefCounted.new(), "a", true, [false, -1]],
		["a friend's room, a memory with no length", RefCounted.new(), "b", true, [true, -1]],
		["a friend's room, a replay", RefCounted.new(), "b", false, [false, 418]],
		["solo play, second turn", null, "b", true, [true, 418]],
		["solo play, first turn", null, "a", true, [false, -1]],
		["solo play, a replay", null, "b", false, [false, 418]]]
	for item: Array in cases:
		var preview := Preview.new()
		var world := HintWorld.new()
		preview.world = world
		preview.sim = StillSim.new()
		preview.settings = {}
		preview.online_session = item[1]
		preview._begin_memory_wait(item[2], prior if item[0].ends_with("second turn") or item[0].ends_with("replay") else {}, item[3])
		var asked: Array = world.calls[-1] if not world.calls.is_empty() else []
		_check(asked.size() == 2 and asked[0] == item[4][0] and (not asked[0] or asked[1] == item[4][1]), "The screen asks for hints %s in %s (%s)" % ["on" if item[4][0] else "off", item[0], str(asked)])
		preview.online_session = null
		world.free()
		preview.free()

## Hints show beside the player's own ghost in solo play too, so no chapter's
## hint names a friend: every phrase reads right whoever left the memory.
func _solo_wording() -> void:
	for key: String in ChapterIndex.keys():
		var hints: Dictionary = ChapterIndex.data(key).get("wait_hints", {})
		var phrases: Array = [hints.get("fallback", ""), hints.get("never", "")] + hints.get("crossings", {}).values()
		for reason: Variant in hints.get("reasons", {}).values():
			phrases.append_array(reason.values() if reason is Dictionary else [reason])
		for phrase: Variant in phrases:
			_check(not str(phrase).to_lower().contains("friend"), "%s: a wait hint reads right beside your own ghost (%s)" % [key, str(phrase)])

static func _texts(hints: WaitHints) -> Array:
	return hints.shown.map(func(hint: Dictionary) -> String: return str(hint.text))

func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
	return value
