extends RefCounted
## Whole runs in the shared blob format, as a board replay, a duel's run or a
## race ghost carries one: {board, ticks, proof_hash, byte_length, body}, where
## `board` is the run's chapter key. Each registered chapter's whole run is the
## final checkpoint its own fixtures keep (the same runs the backend's
## developer-bests.ts times). Shared by test_race_ghost.gd,
## test_recording_codec.gd and test_recording_codec_runs.gd.
const BlobCodec = preload("res://services/blob_codec.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Golden = preload("res://tests/golden_support.gd")

static func rows() -> Array:
	var found: Array = []
	for key: String in Registry.keys():
		var value := Golden.fixture(Golden.fixture_prefixes(key).chapter + "final-checkpoint.json")
		var bytes := JSON.stringify(Canonical.normalized(value)).to_utf8_buffer()
		found.append({"board": key, "ticks": int(Runs.run_time(key, value).get("ticks", -1)), "proof_hash": BlobCodec.digest(bytes), "byte_length": bytes.size(), "body": Marshalls.raw_to_base64(BlobCodec.encode(bytes))})
	return found

## The row for chapter `key`, or {}.
static func row(key: String) -> Dictionary:
	for item: Dictionary in rows():
		if item.board == key: return item
	return {}
