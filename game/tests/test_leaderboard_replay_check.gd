extends SceneTree
## tests/leaderboard_replay_check.gd: the offline replay check the leaderboard
## job runs on waiting runs. A real whole run played with Forgiving catches off
## (First Steps through its witness) passes and is measured; a changed claim, a
## changed recording, an unfinished run, an assisted run and an unknown chapter fail.
const Check = preload("res://tests/leaderboard_replay_check.gd")
const Registry = preload("res://services/chapter_registry.gd")
const BlobCodec = preload("res://services/blob_codec.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const Witness = preload("res://tests/chapter_witness.gd")

var checks := 0
var failures := 0
func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay: failures += 1; push_error(message)

## `entry` with its checkpoint as a blob body, as the server sends a duel's run.
func _as_blob(entry: Dictionary, checkpoint: Dictionary) -> Dictionary:
	var bytes := JSON.stringify(checkpoint).to_utf8_buffer()
	var body := PackedByteArray([BlobCodec.ENCODING_DEFLATE]) + bytes.compress(FileAccess.COMPRESSION_DEFLATE)
	var blob := entry.duplicate()
	blob.erase("checkpoint")
	blob.merge({"body": Marshalls.raw_to_base64(body), "byte_length": bytes.size(), "proof_hash": BlobCodec.digest(bytes)}, true)
	return blob

func _entry(key: String, checkpoint: Dictionary, ticks: int) -> Dictionary:
	var descriptor := Registry.descriptor(key)
	return {"board": "%s@%d" % [descriptor.level_id, descriptor.level_version], "entry_id": "e".repeat(32), "proof_hash": "f".repeat(64), "ticks": ticks,
		"chapter": {"level_id": descriptor.level_id, "level_version": descriptor.level_version, "definition_hash": descriptor.definition_hash}, "checkpoint": checkpoint}

## The JSON round trip the job's input takes, so numbers arrive as the job reads them.
func _as_received(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))

## The chapter played through its witness routes with Forgiving catches off in
## every turn: {"final": its last checkpoint, "partial": the one before it,
## "ticks": its time on the board}.
func _unassisted_run(key: String) -> Dictionary:
	var stage_routes: Dictionary = Witness.routes(key)
	for stage: Dictionary in Registry.definition(key).stages: stage_routes[stage.id]["no_catch_assistance"] = ["a", "b"]
	var played := Witness.play(key, stage_routes)
	_check(played.error.is_empty(), "the witness plays %s through with Forgiving catches off: %s" % [key, played.error])
	var measured := Runs.run_time(key, played.checkpoints[-1])
	_check(measured.get("assisted") == false, "the unassisted run is not marked assisted")
	return {"final": played.checkpoints[-1], "partial": played.checkpoints[-2], "ticks": int(measured.get("ticks", -1))}

func _run() -> void:
	var chapter := Registry.FIRST_STEPS
	var run := _unassisted_run(chapter)
	var final: Dictionary = run.final
	var ticks: int = run.ticks

	var passed := Check.check(_as_received(_entry(chapter, final, ticks)))
	_check(passed.valid and passed.measured_ticks == ticks and passed.reason == "", "a real whole run passes and is measured: %s" % passed)

	var claimed := Check.check(_as_received(_entry(chapter, final, ticks - 1)))
	_check(not claimed.valid and claimed.reason == "time_mismatch" and claimed.measured_ticks == ticks, "a claimed time other than the measured one fails: %s" % claimed)

	var changed: Dictionary = final.duplicate(true)
	changed.proof.turns[0].recording_hash = "e".repeat(64)
	var replay := Check.check(_as_received(_entry(chapter, changed, ticks)))
	_check(not replay.valid and replay.reason.begins_with("replay_failed stage "), "a changed recording fails the replay: %s" % replay)

	var partial := Check.check(_as_received(_entry(chapter, run.partial, ticks)))
	_check(not partial.valid and partial.reason == "unfinished_run", "a run short of the last stage fails: %s" % partial)

	var relay_final: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-final-checkpoint.json"))
	var assisted := Check.check(_as_received(_entry(Registry.RELAY, relay_final, int(Runs.run_time(Registry.RELAY, relay_final).ticks))))
	_check(not assisted.valid and assisted.reason.begins_with("assisted_run stage "), "a run with catch assistance on never ranks: %s" % assisted)
	# A duel run's checkpoint arrives as a blob body, as the server stores and sends it, and is checked like any board run.
	var duel_entry := _as_blob(_entry(chapter, final, ticks), final)
	var wrong_hash := duel_entry.duplicate()
	wrong_hash.proof_hash = "0".repeat(64)
	_check(Check.check(_as_received(wrong_hash)).reason == "replay_error", "a duel body that does not match its hash goes to a person, never fails the run")
	var duel := Check.check(_as_received(duel_entry))
	_check(duel.valid and duel.measured_ticks == ticks, "a duel's unassisted run is replayed and measured: %s" % duel)
	_check(Check.verdict(_as_received(duel_entry)).keys().size() == 6, "a duel's verdict has the same six keys")
	var assisted_duel := Check.check(_as_received(_as_blob(_entry(Registry.RELAY, relay_final, int(Runs.run_time(Registry.RELAY, relay_final).ticks)), relay_final)))
	_check(not assisted_duel.valid and assisted_duel.reason.begins_with("assisted_run stage "), "a duel's run with an assisted turn fails, as a duel room never takes one: %s" % assisted_duel)

	var unknown := _entry(chapter, final, ticks)
	unknown.chapter.definition_hash = "0".repeat(64)
	_check(Check.check(_as_received(unknown)).reason == "unknown_chapter", "a chapter this build does not bundle fails")

	var board_bytes := JSON.stringify(final).to_utf8_buffer()
	var board_entry := _entry(chapter, final, ticks)
	board_entry.erase("checkpoint")
	board_entry.merge({"body": Marshalls.raw_to_base64(PackedByteArray([BlobCodec.ENCODING_DEFLATE]) + board_bytes.compress(FileAccess.COMPRESSION_DEFLATE)), "byte_length": board_bytes.size(), "proof_hash": BlobCodec.digest(board_bytes)}, true)
	var from_blob := Check.check(_as_received(board_entry))
	_check(from_blob.valid and from_blob.measured_ticks == ticks, "a board run sent as a blob body is decoded, replayed and measured: %s" % from_blob)
	var verdict := Check.verdict(_as_received(_entry(chapter, final, ticks)))
	_check(verdict.keys().size() == 6 and verdict.valid and verdict.board == Registry.FIRST_STEPS and verdict.proof_hash == "f".repeat(64), "a verdict carries exactly what the verdicts route takes: %s" % verdict)

	var job: Variant = load("res://tests/leaderboard_replay_job.gd")
	_check(job is GDScript and job.can_instantiate(), "the job's entry script compiles")

	print("Leaderboard replay check: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
