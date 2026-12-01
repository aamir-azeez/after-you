extends SceneTree

const RelayScene = preload("res://relay_preview.gd")
const SoloReplayLaunch = preload("res://services/solo_replay_launch.gd")
const RelayJourney = preload("res://services/relay_journey.gd")
const RelayRegistry = preload("res://services/chapter_registry.gd")
const ChapterChain = preload("res://tests/chapter_chain.gd")

var checks := 0
var failures := 0
var relay_context_path := "user://solo-replay-context-relay-%d.json" % Time.get_ticks_usec()
var lighthouse_context_path := "user://solo-replay-context-lighthouse-%d.json" % Time.get_ticks_usec()
var journal_path := "user://solo-replay-context-journal-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var relay_chain := ChapterChain.read(RelayRegistry.RELAY)
	var relay_pair := _pair(relay_chain.pairs[0])
	var relay_value := _context(RelayRegistry.RELAY, 0, [relay_pair], "relay:attempt:0")
	_write_json(relay_context_path, relay_value)
	var relay_journey := RelayJourney.new(journal_path, null, RelayRegistry.RELAY)
	relay_journey.load_data()
	var accepted := true
	for turn: Dictionary in relay_chain.pairs[0].turns: accepted = accepted and relay_journey.accept_recording(turn)
	_check(accepted, "A verified accepted relay pair can back the playback context")
	var journal_before := FileAccess.get_file_as_bytes(journal_path)
	var relay_result: Dictionary = SoloReplayLaunch.consume(RelayScene.solo_replay_rules(RelayRegistry.RELAY, RelayRegistry.definition(RelayRegistry.RELAY), RelayRegistry.simulation_script(RelayRegistry.RELAY)), relay_context_path)
	_check(relay_result.get("status") == "consumed" and not FileAccess.file_exists(relay_context_path), "A valid relay playback context is safely parsed then consumed")
	_check(relay_result.get("context", {}).get("selected_stage_index") == 0 and relay_result.get("context", {}).get("accepted_pairs", []).size() == 1, "Relay playback retains the accepted prefix and selected stage")
	_check(FileAccess.get_file_as_bytes(journal_path) == journal_before, "Consuming the relay replay context leaves the gameplay journal unchanged")

	var lighthouse_chain := ChapterChain.read(RelayRegistry.LIGHTHOUSE)
	var lighthouse_pairs: Array = lighthouse_chain.pairs.slice(0, 2).map(_pair)
	var lighthouse_value := _context(RelayRegistry.LIGHTHOUSE, lighthouse_pairs.size() - 1, lighthouse_pairs, "lighthouse:attempt:0")
	_write_json(lighthouse_context_path, lighthouse_value)
	var lighthouse_result: Dictionary = SoloReplayLaunch.consume(RelayScene.solo_replay_rules(RelayRegistry.LIGHTHOUSE, RelayRegistry.definition(RelayRegistry.LIGHTHOUSE), RelayRegistry.simulation_script(RelayRegistry.LIGHTHOUSE)), lighthouse_context_path)
	_check(lighthouse_result.get("status") == "consumed" and not FileAccess.file_exists(lighthouse_context_path), "A valid Lighthouse playback context is safely parsed then consumed")
	_check(lighthouse_result.get("context", {}).get("accepted_pairs", []).size() == 2, "Lighthouse playback preserves all prior accepted stages for checkpoint reconstruction")
	_check(RelayRegistry.simulation_script(RelayRegistry.LIGHTHOUSE).verify_checkpoint(RelayRegistry.definition(RelayRegistry.LIGHTHOUSE), lighthouse_chain.checkpoints[2]).get("valid", false), "The Lighthouse playback prefix is independently replay-verified")

	var invalid_path := relay_context_path + ".invalid"
	_write_json(invalid_path, _context(RelayRegistry.RELAY, 1, [relay_pair], "relay:bad-prefix"))
	var invalid_result: Dictionary = SoloReplayLaunch.consume(RelayScene.solo_replay_rules(RelayRegistry.RELAY, RelayRegistry.definition(RelayRegistry.RELAY), RelayRegistry.simulation_script(RelayRegistry.RELAY)), invalid_path)
	_check(invalid_result.get("status") == "error" and not FileAccess.file_exists(invalid_path), "Invalid or incomplete prefixes fail closed and their file is removed so it cannot block a later open")

	_cleanup()
	print("Solo replay scene context: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _context(chapter_key: String, stage_index: int, pairs: Array, visibility_key: String) -> Dictionary:
	return {"schema_version": 1, "chapter_key": chapter_key, "selected_stage_index": stage_index,
		"accepted_pairs": pairs.duplicate(true), "visibility_key": visibility_key}

## A journal pair from a recorded stage: first turn, passes, closing turn.
static func _pair(recorded: Dictionary) -> Dictionary:
	var pair := {"a": recorded.a, "b": recorded.b}
	if recorded.turns.size() > 2: pair["passes"] = recorded.turns.slice(1, recorded.turns.size() - 1)
	return pair

func _write_json(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()

func _cleanup() -> void:
	for path: String in [relay_context_path, lighthouse_context_path, journal_path, journal_path + ".tmp", journal_path + ".backup", relay_context_path + ".invalid"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(message)
