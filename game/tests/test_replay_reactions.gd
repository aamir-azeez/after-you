extends "res://tests/ability_witness.gd"
## End-of-turn reactions in the shared replay viewer (presentation/shared_replay_view.gd) and the
## reactions a leaderboard replay brings (services/leaderboard_replay.gd reactions).
const View = preload("res://presentation/shared_replay_view.gd")
const CheckpointPairs = preload("res://services/checkpoint_pairs.gd")
const EndReactionScreen = preload("res://presentation/end_reaction_screen.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const LeaderboardReplay = preload("res://services/leaderboard_replay.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"

class Api extends Node:
	var player_id := HOST
	var device_token := "synthetic-token"
	var base_url := "https://example.invalid"
	func request_json(_method: int, _path: String, _body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		return {"ok": false, "status": 0, "code": "no_reply"}

class Owner extends RefCounted:
	func identity() -> Dictionary: return {"ready": true, "player_id": HOST, "epoch": 1}

## A Callable holds no reference to it, so the suite does.
var _owner := Owner.new()

func _suite() -> String:
	return "replay_reactions"

func _run() -> void:
	_sent()
	_timing()
	_whose()
	await _in_the_viewer()
	print("AFTER YOU REPLAY REACTIONS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _sent() -> void:
	var a := "a".repeat(64)
	var b := "b".repeat(64)
	var good := {"schema_version": 1, "tracks": {a: [{"tick": 3.0, "id": "happy"}]}, "faces": {b: "heart"}}
	_check(LeaderboardReplay.reactions({"reactions": good}) == {"tracks": {a: [{"tick": 3, "id": "happy"}]}, "faces": {b: "heart"}}, "A run's reactions are read")
	var forged := {"schema_version": 1, "tracks": {a: [{"tick": 3, "id": "happy", "text": "x"}], b: "text"}, "faces": {a: "A message!", b: 7}}
	_check(LeaderboardReplay.reactions({"reactions": forged}).is_empty(), "Text and anything out of shape is left out")
	for answer: Variant in [{}, {"reactions": "x"}, {"reactions": {"schema_version": 2, "tracks": {}, "faces": {}}}, null]:
		_check(LeaderboardReplay.reactions(answer).is_empty(), "A run without reactions, or an older server's, has none")

func _turn(hash_value: String, duration: int, handoff: int) -> Dictionary:
	return {"recording_hash": hash_value, "duration_ticks": duration, OpenTurns.HANDOFF_TICK: handoff}

func _whose() -> void:
	var ctx := {"definition": {"stages": [{"id": "s", "first_player_slot": "p0"}]}}
	for pair: Array in [["a", "p1"], ["b", "p0"], ["a", "p0"], ["b", "p1"]]:
		_check(EndReactionScreen.slot_of(ctx, {"stage_id": "s", "role": pair[0], "player_slot": pair[1]}) == pair[1], "A turn's reaction goes over the pip that played it (%s, %s)" % pair)
	_check(EndReactionScreen.slot_of(ctx, {"stage_id": "s", "role": "b"}) == "p1", "A recording that names no pip goes by its turn")

## The tick each turn's end falls on, by the hashes popped there.
func _ends_of(view: View) -> Dictionary:
	var result := {}
	for tick: int in view._ends: result[tick] = view._ends[tick].map(func(turn: Dictionary) -> String: return turn.recording_hash)
	return result

func _timing() -> void:
	var turns := [_turn("a", 100, 0), _turn("b", 80, 0), _turn("c", 60, 30)]
	var stretches: Array = [{"turn": 1, "ticks": 30}, {"turn": 2, "ticks": -1}]
	var view := View.new()
	view._stretch = 0
	view._end = 30
	view._plan_ends(turns, 1, stretches)
	_check(_ends_of(view) == {30: ["a"]}, "A turn taken over before its end waits for the next stretch; the one before it ends by the stretch's end (%s)" % str(_ends_of(view)))
	view._stretch = 1
	view._end = 60
	view._plan_ends(turns, 2, stretches)
	_check(_ends_of(view) == {50: ["b"], 60: ["c"]}, "Each turn pops where it ends on the stretch's clock (%s)" % str(_ends_of(view)))
	view.free()

func _bubbles(view: View) -> int:
	return view.controls.hud.get_children().filter(func(child: Node) -> bool: return child is EndReactions.Bubble and not child.is_queued_for_deletion()).size()

func _in_the_viewer() -> void:
	var checkpoint: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/first-steps-v2-final-checkpoint.json"))
	var pair: Dictionary = CheckpointPairs.pairs(Registry.FIRST_STEPS, checkpoint, 0)[0]
	var view := View.new()
	view.entry = {"schema_version": 1, "room": {"family": "chapter", "room_id": ROOM, "host_id": HOST, "guest_id": GUEST, "chapter_key": Registry.FIRST_STEPS, "title": "First Steps"}, "pair": pair}
	var api := Api.new()
	root.add_child(api)
	view.api = api
	view.identity = _owner.identity
	view.settings = {"sound": false, "haptics": false, "reduced_motion": true}
	var turns: Array = OpenTurns.pair_turns(pair)
	var faces := {}
	for turn: Dictionary in turns: faces[turn.recording_hash] = "heart"
	view.board_reactions = {"faces": faces, "tracks": {str(turns[-1].recording_hash): [{"tick": 1, "id": "sad"}]}}
	root.add_child(view)
	while view.mode in ["ready", "loading", "preparing"]: await process_frame
	view.set_physics_process(false)
	view._stretch = View._stretches(turns).size() - 1
	view._start_part()
	_check(view.run_player._runs.size() == 1, "A leaderboard run's own track plays without this phone holding it")
	var planned := 0
	for tick: int in view._ends: planned += view._ends[tick].size()
	_check(planned >= 1 and view._ends.has(view._end), "The stretch knows where its turns end")
	# A stretch that ends with the stage still in play holds on the bubbles.
	view._finished()
	_check(view.mode == "bloom" and view.completion_remaining == EndReactionScreen.REPLAY_HOLD_REDUCED and _bubbles(view) == view._ends[view._end].size(),
		"The reaction pops as the turn ends, and the replay holds on it (%s, %d)" % [view.mode, _bubbles(view)])
	view.queue_free()
	api.queue_free()
	await process_frame
