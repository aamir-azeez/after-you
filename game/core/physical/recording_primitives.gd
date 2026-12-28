extends RefCounted
## The recording format's shared pieces: the key list of a recorded turn, the quantised move input,
## its replay frames and the hash and shape checks every recording and proof reader uses.
const RecordingCodec = preload("res://core/v2/recording_codec.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Abilities = preload("res://core/physical/abilities.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const RECORD_KEYS := ["schema_version", "simulation_version", "level_id", "level_version", "definition_hash", "stage_id", "stage_version", "checkpoint_hash", "role", "player_slot", "tick_rate", "duration_ticks", "catch_assistance", "actions", "replay_checks", "final_state_hash", "completed", "outcome", "source_recording_hash", "recording_hash"]

## One input a tick, with the ability worn and used put back on (abilities.gd).
static func expand_recording_inputs(recording: Dictionary) -> Array:
	var frames: Array = []
	for run: Dictionary in RecordingCodec.actions(recording):
		for _index in range(int(run.ticks)):
			frames.append({"move_x": float(run.x) / 100.0, "move_z": float(run.z) / 100.0, "interact": bool(run.action)})
	return LowGravity.expand_frames(recording, ChatLines.expand_frames(recording, Abilities.expand_frames(recording, frames)))

static func recording_hash(recording: Dictionary) -> String:
	var body := recording.duplicate(true)
	body.erase("recording_hash")
	return Canonical.digest(body)

## The quantised frame; an ability worn or used (abilities.gd) rides along.
static func quantize_input(input: Dictionary) -> Dictionary:
	var frame := {"x": roundi(clampf(float(input.get("move_x", 0.0)), -1.0, 1.0) * 100.0), "z": roundi(clampf(float(input.get("move_z", 0.0)), -1.0, 1.0) * 100.0), "action": bool(input.get("interact", false))}
	if input.has(Abilities.WORN): frame[Abilities.WORN] = input[Abilities.WORN]
	if input.has(Abilities.USE): frame[Abilities.USE] = input[Abilities.USE]
	if input.has(ChatLines.USE): frame[ChatLines.USE] = input[ChatLines.USE]
	if input.get(LowGravity.PRESS) == true: frame[LowGravity.PRESS] = true
	return frame

static func valid_input(input: Dictionary) -> bool:
	for key: Variant in input:
		if key not in ["move_x", "move_z", "interact", Abilities.WORN, Abilities.USE, ChatLines.USE, LowGravity.PRESS]: return false
	if input.has(Abilities.WORN) and not Abilities.valid_worn(input[Abilities.WORN]): return false
	if input.has(Abilities.USE) and not Abilities.valid_use(input[Abilities.USE]): return false
	if input.has(ChatLines.USE) and not ChatLines.valid_use(input[ChatLines.USE]): return false
	for key: String in ["move_x", "move_z"]:
		var value: Variant = input.get(key, 0.0)
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(value)) or absf(float(value)) > 1.0: return false
	return input.get("interact", false) is bool

static func exact_keys(value: Dictionary, expected: Array) -> bool:
	if value.size() != expected.size(): return false
	for key: String in expected:
		if not value.has(key): return false
	return true

static func integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) == floor(float(value))

static func is_hash(value: Variant) -> bool:
	if not value is String or value.length() != 64: return false
	for character in value:
		if character not in "0123456789abcdef": return false
	return true

## A pip's state on a start spot, the level's or a stage's own.
static func start_state(start: Dictionary) -> Dictionary:
	return {"x":start.position_cm[0],"z":start.position_cm[1],"height":int(start.height_cm),"surface_id":str(start.surface_id)}
