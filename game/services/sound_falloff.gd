extends RefCounted
## The one distance falloff: how loud and how muffled a sound `distance` metres from the ears
## is, by the named range it picked (SoundCues.PLACE.ranges). Every placed cue, step and loop
## (services/soundscape.gd) goes through here. Pure maths: no nodes, no state.

const SoundCues = preload("res://services/sound_cues.gd")
## What db() answers for a sound out of its range.
const SILENT := -80.0

static func has_range(name: String) -> bool:
	return SoundCues.PLACE.ranges.has(name)

## True when the range never goes silent: the only kind a sound a player needs may pick.
static func held(name: String) -> bool:
	return has_range(name) and float(SoundCues.PLACE.ranges[name].tail) <= 0.0

## dB to add at `distance`: 0 within `near`, easing to `db` at `far`; a range with a `tail`
## then fades on to silence over that many metres, evenly in amplitude, so it ends without a step.
static func db(name: String, distance: float) -> float:
	var spec: Dictionary = SoundCues.PLACE.ranges[name]
	var near := float(spec.near)
	var far := float(spec.far)
	var tail := float(spec.tail)
	if distance <= far: return float(spec.db) * clampf((distance - near) / (far - near), 0.0, 1.0)
	if tail <= 0.0: return float(spec.db)
	var left := 1.0 - (distance - far) / tail
	return SILENT if left <= 0.0 else maxf(float(spec.db) + linear_to_db(left), SILENT)

## Whether a sound that far is heard with its top taken off.
static func dull(name: String, distance: float) -> bool:
	return distance > float(SoundCues.PLACE.ranges[name].dull)

## Metres across the ground: height never makes a sound farther (a waterfall's lip is high up).
static func distance(from: Vector3, to: Vector3) -> float:
	return Vector2(to.x - from.x, to.z - from.z).length()

## Problems with the ranges and everything that names one, for the soundscape tests.
static func problems() -> Array[String]:
	var found: Array[String] = []
	var ranges: Dictionary = SoundCues.PLACE.ranges
	for name: String in ranges:
		var spec: Dictionary = ranges[name]
		if not (float(spec.near) >= 0.0 and float(spec.far) > float(spec.near) and float(spec.db) <= 0.0 and float(spec.tail) >= 0.0 and float(spec.dull) > float(spec.near)): found.append("Range %s is not a falloff" % name)
	for kind: String in SoundCues.PLACE.reach:
		if not held(str(SoundCues.PLACE.reach[kind])): found.append("A %s's cues need a range that never goes silent" % kind)
	for key: String in SoundCues.CUES:
		var cue: Dictionary = SoundCues.CUES[key]
		if cue.has("reach") and not held(str(cue.reach)): found.append("Cue %s needs a range that never goes silent" % key)
	for kind: String in SoundCues.MOTION:
		if not held(str(SoundCues.MOTION[kind].get("reach", ""))): found.append("Motion %s needs a range that never goes silent" % kind)
	for name: String in SoundCues.EMITTERS:
		found.append_array(emitter_problems(name, SoundCues.EMITTERS[name]))
	for kind: String in SoundCues.PROP_SOUNDS:
		if not SoundCues.EMITTERS.has(SoundCues.PROP_SOUNDS[kind]): found.append("Prop %s names an unknown place sound" % kind)
	return found

static func emitter_problems(name: String, spec: Dictionary) -> Array[String]:
	var found: Array[String] = []
	if not has_range(str(spec.get("reach", ""))): found.append("Place sound %s has no range" % name)
	if not (spec.get("clip") is AudioStreamWAV): found.append("Place sound %s has no WAV clip" % name)
	if not (spec.get("db") is float): found.append("Place sound %s has no level" % name)
	if not spec.get("bus") in ["sound", "ambience"]: found.append("Place sound %s needs a slider: sound or ambience" % name)
	return found
