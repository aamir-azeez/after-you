extends RefCounted
## The leaderboard replay check, run offline by the scheduled job
## (tests/leaderboard_replay_job.gd, .github/workflows/leaderboard-check.yml),
## never in the app: tests/ is left out of every export.
##
## A waiting run arrives as the server stored it (backend leaderboards/board.ts
## ReplayWork): its chapter key, its claimed ticks and the room's final
## checkpoint, whose proof nests every pair of the finishing branch, in the
## shared blob format (`body` in base64 and its `byte_length`,
## services/blob_codec.gd), which must decode to the bytes `proof_hash` names.
## An inline `checkpoint` is still read, as the tests pass it. The check:
## - resolves the chapter from the bundled registry only, never from the packet;
## - needs the checkpoint to close the chapter (stage_index == stage count);
## - replays every pair with that chapter family's own verifier,
##   ChapterRegistry.simulation_script(key).verify_checkpoint, which replays
##   each recording and derives each checkpoint exactly;
## - refuses any turn with catch assistance on, a duel's run too (a duel's
##   room refuses them, backend v2/room.ts);
## - measures the run as every replayed turn's ticks (a stage's carry-over
##   turns counted once on their shared timeline) and compares it with the
##   claimed time.
## It proves the recordings are valid and the time is real, not that no retry
## happened on the phone.
const Registry = preload("res://services/chapter_registry.gd")
const Typed = preload("res://services/typed_values.gd")
const BlobCodec = preload("res://services/blob_codec.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
## A stored run's checkpoint is at most this long (backend board.ts MAX_PROOF_CHARS, duels/rules.ts MAX_DUEL_PROOF_CHARS).
const MAX_CHECKPOINT_BYTES := 1_900_000

## {valid, measured_ticks, reason}; reason is "" when valid, else a code and,
## where known, the stage it went wrong at (the server keeps it for a person).
static func check(entry: Dictionary) -> Dictionary:
	var key := Registry.resolve(entry.get("chapter"))
	if key.is_empty(): return _result(false, 0, "unknown_chapter")
	var definition := Registry.definition(key)
	var checkpoint: Variant = _checkpoint(entry)
	# A body that does not decode to the bytes its hash names is the server's fault, not the run's: a person looks.
	if entry.has("body") and checkpoint == null: return _result(false, 0, "replay_error")
	if not checkpoint is Dictionary or definition.is_empty(): return _result(false, 0, "malformed_checkpoint")
	var stages: int = definition.stages.size()
	if not Typed.equal(checkpoint.get("stage_index"), stages): return _result(false, 0, "unfinished_run")
	var engine: Script = Registry.simulation_script(key)
	if engine == null: return _result(false, 0, "unknown_chapter")
	var verified: Dictionary = engine.verify_checkpoint(definition, checkpoint)
	if not verified.get("valid", false): return _result(false, 0, _failed_at(engine, definition, checkpoint, str(verified.get("error", ""))))
	var measured := 0
	var current: Dictionary = checkpoint
	for index in range(stages, 0, -1):
		var proof: Variant = current.get("proof")
		if not Typed.equal(current.get("stage_index"), index) or not proof is Dictionary: return _result(false, measured, "broken_chain stage %d" % index)
		# Every turn of the stage: a and b, or every open turn (core/physical/open_turns.gd).
		var turns := OpenTurns.proof_turns(proof)
		if turns.is_empty(): return _result(false, measured, "broken_chain stage %d" % index)
		var lengths := []
		for turn: Variant in turns:
			if not turn is Dictionary or not Typed.whole_number(turn.get("duration_ticks")): return _result(false, measured, "broken_chain stage %d" % index)
			if not Typed.equal(turn.get("catch_assistance"), false): return _result(false, measured, "assisted_run stage %d" % index)
			lengths.append(int(turn.duration_ticks))
		# Carry-over turns overlap on one shared timeline: a stage counts once (OpenTurns.timeline_shares).
		var carried := turns.all(func(turn: Dictionary) -> bool: return turn.has(OpenTurns.HANDOFF_TICK))
		for share: int in (OpenTurns.timeline_shares(lengths) if carried else lengths): measured += share
		current = Registry.previous_checkpoint(key, current)
	if not Typed.equal(current.get("stage_index"), 0): return _result(false, measured, "broken_chain")
	if not Typed.whole_number(entry.get("ticks")) or int(entry.ticks) != measured: return _result(false, measured, "time_mismatch")
	return _result(true, measured, "")

## The first stage whose proof does not replay, with the engine's own words. The server takes 120 characters at most.
static func _failed_at(engine: Script, definition: Dictionary, checkpoint: Dictionary, error: String) -> String:
	var chain: Array = []
	var current: Variant = checkpoint
	while current is Dictionary and current.get("proof") is Dictionary:
		chain.push_front(current)
		current = current.proof.get("checkpoint")
	for stage in range(chain.size()):
		var verified: Dictionary = engine.verify_checkpoint(definition, chain[stage])
		if not verified.get("valid", false): return ("replay_failed stage %d: %s" % [stage + 1, str(verified.get("error", ""))]).left(120)
	return ("replay_failed: %s" % error).left(120)

## The run's final checkpoint, decoded from its blob body (or inline, as tests pass it).
static func _checkpoint(entry: Dictionary) -> Variant:
	if not entry.has("body"): return entry.get("checkpoint")
	if not entry.body is String or not Typed.whole_number(entry.get("byte_length")): return null
	var bytes := BlobCodec.verified(Marshalls.base64_to_raw(entry.body), int(entry.byte_length), str(entry.get("proof_hash", "")), MAX_CHECKPOINT_BYTES)
	return null if bytes.is_empty() else JSON.parse_string(bytes.get_string_from_utf8())

## The verdict the backend's verdicts route takes for one entry.
static func verdict(entry: Dictionary) -> Dictionary:
	var result := check(entry)
	return {"board": str(entry.get("board", "")), "entry_id": str(entry.get("entry_id", "")), "proof_hash": str(entry.get("proof_hash", "")),
		"valid": result.valid, "measured_ticks": result.measured_ticks, "reason": result.reason}

static func _result(valid: bool, measured: int, reason: String) -> Dictionary:
	return {"valid": valid, "measured_ticks": measured, "reason": reason}
