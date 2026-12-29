extends SceneTree

const RecordDownloads = preload("res://services/record_downloads.gd")
const Soundscape = preload("res://services/soundscape.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const SoundFalloff = preload("res://services/sound_falloff.gd")
const Celebration = preload("res://presentation/leaderboard_celebration.gd")
const ButtonTicks = preload("res://presentation/button_ticks.gd")
const ChapterControls = preload("res://presentation/chapter_controls.gd")
const AudioMix = preload("res://services/audio_mix.gd")
const LocalSave = preload("res://services/local_save.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")

class Probe:
	extends "res://services/soundscape.gd"
	var pulses: Array[int] = []
	var last_key := ""
	var played: Array[String] = []
	## The pitch-pick checks read the raw identity pitches; only the music moments checks turn the key on.
	var keyed := false
	func music_key() -> int:
		return super() if keyed else -1
	func _emit_haptic(duration_ms: int, _amplitude: float = -1.0) -> void:
		pulses.append(duration_ms)
	func _play_cue(key: String, step: float, gain: float, live_play: bool) -> void:
		super(key, step, gain, live_play)
		last_key = key
		played.append(key)

## A flow's host: Main, as far as play_on reads it.
class SoundHost:
	extends Object
	var soundscape: Node

## A screen, as far as the button tick reads it: a node with a soundscape.
class TickScreen:
	extends Control
	var soundscape: Node

## A world that only reports moving mechanisms.
class FakeWorld:
	extends Node3D
	signal mechanism_moving(kind: String, id: String, direction: int)
	func _process(_delta: float) -> void:
		pass

## A world with an island camera (island_world.gd's pose) and the places its
## sounds come from, by anchor (Soundscape.source_anchor).
class PlacedWorld:
	extends Node3D
	var camera: Camera3D
	var points := {}
	func _ready() -> void:
		camera = Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 14.4
		camera.position = Vector3(10, 13, 15)
		add_child(camera)
		camera.look_at(Vector3.ZERO)
	func sound_point(anchor: String) -> Variant:
		return points.get(anchor)

## Level controls, as far as the muffle reads them: a card shows or goes.
class FakeCover:
	extends Object
	signal cover_changed
	var shown := false
	func covering() -> bool:
		return shown
	func show_card(on: bool) -> void:
		shown = on
		cover_changed.emit()

class Tuned:
	extends Probe
	var clock := 0
	func _now_msec() -> int:
		return clock

## Notes the bus of the last cue it played.
class BusProbe:
	extends Tuned
	var last_bus := ""
	func _voice_cue(key: String, step: float, gain: float, bus: String) -> void:
		super(key, step, gain, bus)
		last_bus = bus

## Counts the button ticks it plays (the voice index wraps round its pool).
class TickProbe:
	extends Tuned
	var ticks := 0
	func _voice_cue(key: String, step: float, gain: float, bus: String) -> void:
		super(key, step, gain, bus)
		if key == ButtonTicks.CUE: ticks += 1

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _variation() -> void:
	_check_spread()
	_check_footsteps()
	_check_surface_steps()
	_check_cues()
	_check_miss_below_catch()
	_check_reunion_phrase()
	_check_muted()
	var trace := _sequence(20261010, "go-on-ahead")
	_check(trace.size() == 66 and trace == _sequence(7, "go-on-ahead"), "Two fresh soundscapes give the same pitches for the same turn, whatever their private generator")
	_check(trace != _sequence(20261010, "back-for-you"), "A different stage gives its own pitches")
	_check_sources()
	_check_retry()
	_check_memory_matches_live()
	_check_turn_constraints()
	_check_turn_reunions()
	_check_global_rng()

func _tuned(seed_value: int) -> Tuned:
	var probe := Tuned.new()
	probe.variation.seed = seed_value
	# These checks play hundreds of cues inside one frame.
	probe.max_cues_per_frame = 0
	root.add_child(probe)
	probe.configure({"haptics": false})
	return probe

static func _semitones(pitch: float) -> float:
	return 12.0 * log(pitch) / log(2.0)

static func _last_cue(probe: Tuned) -> AudioStreamPlayer:
	if SoundCues.CUES.get(probe.last_key, {}).get("voice", "") == "long": return probe.long_voice
	return probe.voices[(probe.next_voice + probe.voices.size() - 1) % probe.voices.size()]

static func _last_step(probe: Tuned) -> AudioStreamPlayer:
	return probe.step_voices[(probe.next_step - 1) % probe.step_voices.size()]

func _check_footsteps() -> void:
	var probe := _tuned(11)
	var distinct := {}
	var previous := 0.0
	var previous_stream: AudioStream = null
	var separated := true
	var bounded := true
	var same_clip := true
	for i in range(240):
		probe.play_footstep()
		var voice := _last_step(probe)
		var detune := _semitones(voice.pitch_scale)
		distinct[snappedf(detune, 0.01)] = true
		bounded = bounded and absf(detune) <= Soundscape.STEP_DETUNE + 0.001 and absf(voice.volume_db - Soundscape.STEP_DB) <= Soundscape.STEP_JITTER_DB + 0.001
		if i > 0:
			separated = separated and absf(detune - previous) >= Soundscape.STEP_MIN_MOVE - 0.001
			same_clip = same_clip and voice.stream == previous_stream
		previous = detune
		previous_stream = voice.stream
	_check(separated, "Consecutive footsteps never share a pitch")
	_check(bounded, "Footstep detune and gain stay within a subtle range around the original mix")
	_check(same_clip and probe.next_step == 240, "Every footstep is the same ground sound, without throttling")
	_check(distinct.size() >= 40, "Footsteps spread across many distinct pitches")
	probe.queue_free()

## Footsteps by ground and hops by landing: four takes a surface, short, taken in turn; two a hop kind; the same
## event always sounds the same.
func _check_surface_steps() -> void:
	for surface: String in SoundCues.STEP_SURFACES:
		var clips: Array = SoundCues.STEP_SURFACES[surface].clips
		var short := true
		for clip: AudioStream in clips: short = short and clip.get_length() <= 0.11
		_check(clips.size() >= 4 and short, "%s has four or more footsteps of 0.11 s or less" % surface)
		var probe := _tuned(31)
		var heard := {}
		for i in range(8):
			probe.play_footstep("p0", surface)
			heard[_last_step(probe).stream] = true
		_check(heard.size() == clips.size() and _last_step(probe).volume_db < -15.0, "%s steps take every clip in turn, softly" % surface)
		probe.queue_free()
	for kind: String in SoundCues.HOPS:
		var takes: Array = SoundCues.HOPS[kind].clips
		var tight := true
		for clip: AudioStream in takes: tight = tight and clip.get_length() >= 0.08 and clip.get_length() <= 0.16
		_check(takes.size() >= 2 and tight, "%s hop has two takes of 0.08 to 0.16 s" % kind)
		var first := _tuned(32)
		var again := _tuned(32)
		first.play_hop("p0", kind)
		again.play_hop("p0", kind)
		var a := _last_step(first)
		var b := _last_step(again)
		_check(a.stream == b.stream and is_equal_approx(a.pitch_scale, b.pitch_scale) and is_equal_approx(a.volume_db, b.volume_db), "%s hop sounds the same for the same event" % kind)
		first.queue_free()
		again.queue_free()

func _check_cues() -> void:
	var probe := _tuned(23)
	var keys: Array = Soundscape.CUE_RANGES.keys()
	_check(keys.size() == Soundscape.CLIPS.size(), "Every gameplay cue has its own pitch range")
	# A turn's cues; fixed cues and the flourishes have one pitch each (_check_fixed_cues, _check_music_moments).
	keys = keys.filter(func(key: String) -> bool: return not SoundCues.is_fixed(key) and not SoundCues.CUES[key].get("flourish", false))
	var order: Array = []
	for i in range(160):
		order.append(keys[i % keys.size()])
	for key: String in keys:
		for i in range(12):
			order.append(key)
	var last := {}
	var heard := {}
	var allowed := true
	var close := false
	var gains := true
	for key: String in order:
		probe.consume_events([key], false)
		var voice := _last_cue(probe)
		var step := _semitones(voice.pitch_scale)
		var span: Vector2 = Soundscape.CUE_RANGES[key]
		var clip := SoundCues.clip(SoundCues.CUES[key])
		var family: String = clip.resource_path
		allowed = allowed and voice.stream == clip and step >= span.x - 0.0001 and step <= span.y + 0.0001
		close = close or (last.has(family) and absf(step - last[family]) < Soundscape.CUE_MIN_MOVE - 0.0001)
		last[family] = step
		if not heard.has(key): heard[key] = []
		heard[key].append(step)
		var offset := voice.volume_db - Soundscape.CUE_DB - float(SoundCues.CUES[key].get("db", 0.0))
		var gain_span: Vector2 = SoundCues.CUES[key].get("gain", SoundCues.CUE_GAIN)
		gains = gains and offset >= gain_span.x - 0.001 and offset <= gain_span.y + 0.001
	var smooth := true
	for key: String in keys:
		var steps: Array = heard[key]
		var span: Vector2 = Soundscape.CUE_RANGES[key]
		var distinct := {}
		var off_grid := 0
		for step: float in steps:
			distinct[snappedf(step, 0.001)] = true
			if absf(step - roundf(step)) > 0.05: off_grid += 1
		smooth = smooth and distinct.size() == steps.size() and off_grid * 2 >= steps.size() and steps.max() - steps.min() >= (span.y - span.x) * 0.6
	_check(allowed, "One-shot cues stay inside their own pitch range")
	_check(not close, "No cue lands within the minimum move of its previous pitch, even when interleaved")
	_check(smooth, "Cue pitches slide across the whole range instead of a few fixed steps")
	_check(gains, "Cue gain varies around the existing level, and a miss is never louder")
	probe.queue_free()

func _check_miss_below_catch() -> void:
	var probe := _tuned(37)
	var miss_high := 0.0
	var catch_low := 100.0
	for i in range(60):
		probe.consume_events(["seed_caught"], true)
		catch_low = minf(catch_low, _last_cue(probe).pitch_scale)
		probe.consume_events(["seed_missed"], true)
		miss_high = maxf(miss_high, _last_cue(probe).pitch_scale)
	var ranges: Dictionary = Soundscape.CUE_RANGES
	_check(ranges.seed_missed.y <= 0.0 and ranges.seed_missed.y <= ranges.seed_caught.x, "The miss range never rises above the source pitch or any catch pitch")
	_check(miss_high <= catch_low + 0.00001 and miss_high <= 1.00001, "A played miss is never pitched above a played catch")
	probe.queue_free()

func _check_reunion_phrase() -> void:
	var probe := _tuned(53)
	var span: Vector2 = Soundscape.REUNION_RANGE
	var gains := true
	var valid := true
	var repeats := 0
	var rises := 0
	var falls := 0
	var notes: Array = []
	var previous := Soundscape.NO_PITCH
	for i in range(120):
		probe.clock += 1500 if i % 3 else 9000
		probe.play_reunion()
		var note := _semitones(probe.reunion_voice.pitch_scale)
		valid = valid and note >= span.x - 0.0001 and note <= span.y + 0.0001 and probe.reunion_voice.playing
		if previous != Soundscape.NO_PITCH:
			if absf(note - previous) < Soundscape.REUNION_MIN_MOVE - 0.0001: repeats += 1
			elif note > previous: rises += 1
			else: falls += 1
		notes.append(note)
		previous = note
		gains = gains and absf(probe.reunion_voice.volume_db - Soundscape.REUNION_DB) <= Soundscape.REUNION_JITTER_DB + 0.001
	_check(valid and repeats == 0, "Every meetup slides at least the minimum move away from the last one")
	_check(notes.min() <= span.x + 1.0 and notes.max() >= span.y - 1.0 and rises >= 20 and falls >= 20, "Meetup pitches wander up and down across the range instead of climbing a phrase")
	_check(gains, "Reunion gain stays around the existing level")
	probe.queue_free()

## The shared pitch picker: inclusive range, minimum move, deterministic.
func _check_spread() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ok := true
	for i in range(2000):
		var low := rng.randf_range(-6.0, 6.0)
		var span := Vector2(low, low + rng.randf_range(0.5, 9.0))
		var gap := rng.randf_range(0.1, 2.0)
		var previous: float = Soundscape.NO_PITCH if i % 7 == 0 else rng.randf_range(span.x - 3.0, span.y + 3.0)
		var unit := 0.0 if i % 11 == 0 else 1.0 if i % 13 == 0 else rng.randf()
		var pitch := Soundscape.spread_pitch(span, previous, gap, unit)
		var blocked := previous - gap <= span.x and previous + gap >= span.y
		var inside := pitch >= span.x - 0.00001 and pitch <= span.y + 0.00001
		var apart := previous == Soundscape.NO_PITCH or blocked or absf(pitch - previous) >= gap - 0.00001
		ok = ok and inside and apart and pitch == Soundscape.spread_pitch(span, previous, gap, unit)
	_check(ok, "The pitch picker stays in range, keeps the minimum move and gives the same pitch for the same unit")
	_check(is_equal_approx(Soundscape.spread_pitch(Vector2(-1, 1), Soundscape.NO_PITCH, 0.3, 0.5), 0.0), "With no previous pitch the whole range is open")
	_check(is_equal_approx(Soundscape.spread_pitch(Vector2(0, 1), 0.5, 2.0, 0.25), 0.25), "If nothing is far enough away the whole range is used")

func _check_muted() -> void:
	var probe := _tuned(41)
	for setting: String in ["sound", "background"]:
		if setting == "sound":
			probe.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false})
		else:
			probe.configure({"haptics": false})
			probe.set_backgrounded(true)
		var state := probe.variation.state
		for i in range(5):
			probe.play_footstep()
			probe.consume_events(["seed_caught", "seed_missed", "island_bloomed"], false)
			probe.play_reunion()
		var silent := not probe.reunion_voice.playing and not probe.ambience.playing
		for voice: AudioStreamPlayer in probe.voices + probe.step_voices:
			silent = silent and not voice.playing
		_check(silent and probe.next_step == 0 and probe.next_voice == 0 and probe.reunion_pitch == Soundscape.NO_PITCH, "Suppressed audio plays no footsteps, cues or reunions: " + setting)
		_check(probe.variation.state == state, "Suppressed Home meetups do not advance the private generator: " + setting)
	probe.queue_free()
	# A muted stretch of a turn still counts its events, so unmuting keeps the
	# pitches an always-audible run of the same turn would play.
	var heard := _turn_trace(_tuned(43), _turn_script(), -1)
	var resumed := _turn_trace(_tuned(44), _turn_script(), 9)
	_check(heard.size() == resumed.size() + 10 and heard.slice(10) == resumed, "Cues after a muted stretch keep the pitches of an unmuted turn")

func _sequence(seed_value: int, stage: String) -> Array:
	var probe := _tuned(seed_value)
	probe.begin_turn("the-wishing-well@2", stage)
	var keys: Array = Soundscape.CUE_RANGES.keys()
	var trace: Array = []
	for i in range(30):
		probe.play_footstep("p0")
		trace.append([_last_step(probe).pitch_scale, _last_step(probe).volume_db])
		probe.consume_events([keys[i % keys.size()]], false)
		trace.append([_last_cue(probe).pitch_scale, _last_cue(probe).volume_db])
		if i % 5 == 0:
			probe.clock += 9000 if i % 10 == 0 else 2500
			probe.play_reunion()
			trace.append([probe.reunion_voice.pitch_scale, probe.reunion_voice.volume_db])
	probe.queue_free()
	return trace

## Directional sound: where a cue shows on the listened camera's screen. A cue
## left of the middle pans left, one off screen is quieter and a touch duller,
## pan never passes PLACE.pan, and the same turn plays the same cues at the same
## pitches and gains with or without a world to place them (only the bus and
## the fade follow the camera).
func _check_directional() -> void:
	var world := PlacedWorld.new()
	root.add_child(world)
	var view := world.camera.global_basis.orthonormalized()
	# The camera looks at the origin, on the ground: the middle of the screen.
	world.points = {"spirit:a": -view.x * 3.0, "spirit:b": view.x * 40.0, "control:west": Vector3.ZERO}
	var placed := _tuned(4)
	var plain := _tuned(4)
	placed.listen_to(world)
	await process_frame
	var size := world.camera.get_viewport().get_visible_rect().size
	# With no pip to hear from, the ears are the ground at the middle of the view.
	var expect := func(anchor: String) -> Dictionary:
		var at := world.camera.unproject_position(world.points[anchor])
		return Soundscape.placement(at.x / size.x * 2.0 - 1.0, SoundFalloff.distance(Vector3.ZERO, world.points[anchor]), "room")
	var turn := [["seed_thrown", "a|seed_thrown"], ["seed_caught", "b|seed_caught"], ["lever_pulled", "lever:west|lever:west"], ["island_bloomed", ""]]
	var heard := {}
	for probe: Tuned in [placed, plain]:
		probe.begin_turn("the-wishing-well@2", "go-on-ahead")
		var cues: Array = []
		for event: Array in turn:
			probe.consume_turn_events([event[0]], [event[1]], false)
			var voice: AudioStreamPlayer = _last_cue(probe)
			cues.append([voice.stream, voice.pitch_scale, voice.volume_db, str(voice.bus)])
		probe.play_footstep("a")
		var step: AudioStreamPlayer = _last_step(probe)
		cues.append([step.stream, step.pitch_scale, step.volume_db, str(step.bus)])
		heard[probe] = cues
	var near: Array = heard[placed]
	var flat: Array = heard[plain]
	var same := true
	for index in range(near.size()): same = same and near[index][0] == flat[index][0] and near[index][0] != null and is_equal_approx(near[index][1], flat[index][1])
	_check(same, "The same turn plays the same cues at the same pitches whether or not the camera places them")
	var left: Dictionary = expect.call("spirit:a")
	var far: Dictionary = expect.call("spirit:b")
	var middle: Dictionary = expect.call("control:west")
	var centre := AudioMix.bus_for(AudioMix.pan_step(0.0), false)
	_check(AudioMix.pan_step(0.0) * 2 == int(SoundCues.PLACE.pan_steps) - 1 and AudioMix.pan_of(AudioMix.pan_step(0.0)) == 0.0, "The middle pan step is centred")
	_check(near[0][3] == left.bus and AudioMix.pan_of(AudioMix.pan_step(-0.4)) < 0.0 and str(left.bus).begins_with(AudioMix.PAN_PREFIX) and str(left.bus) != centre and is_equal_approx(near[0][2], flat[0][2] + float(left.db)), "A cue left of the middle pans left, on screen and clear")
	_check(near[1][3] == far.bus and str(far.bus) == AudioMix.bus_for(int(SoundCues.PLACE.pan_steps) - 1, true) and is_equal_approx(near[1][2], flat[1][2] + float(SoundCues.PLACE.ranges.room.db)), "A cue far away to the right pans right, quieter by its range and duller")
	_check(near[2][3] == centre and is_equal_approx(near[2][2], flat[2][2]) and is_equal_approx(float(middle.db), 0.0), "A lever in the middle of the view is heard in the middle, unfaded")
	_check(near[3][3] == AudioMix.SFX and flat[0][3] == AudioMix.SFX and is_equal_approx(near[3][2], flat[3][2]), "A cue with no place plays centred on the Sfx bus")
	_check(near[4][3] == left.bus and is_equal_approx(near[4][2], flat[4][2] + float(left.db)), "A pip's step is heard from where it walks")
	# Pan follows screen x within its limit, the same spot always the same.
	var limit := float(SoundCues.PLACE.pan)
	var pans: Array[float] = []
	for x: float in [-3.0, -1.0, -0.5, 0.0, 0.5, 1.0, 3.0]: pans.append(AudioMix.pan_of(AudioMix.pan_step(x)))
	var rising := true
	for index in range(1, pans.size()): rising = rising and pans[index] >= pans[index - 1]
	_check(rising and is_equal_approx(pans[0], -limit) and is_equal_approx(pans[-1], limit) and pans.all(func(pan: float) -> bool: return absf(pan) <= limit + 0.0001), "Pan rises with screen x and stops at +-%.1f" % limit)
	_check(Soundscape.placement(0.3, 9.0, "room") == Soundscape.placement(0.3, 9.0, "room"), "A spot is heard the same every time")
	for step in range(int(SoundCues.PLACE.pan_steps)):
		for dull: bool in [false, true]:
			var index := AudioServer.get_bus_index(AudioMix.bus_for(step, dull))
			var panner: AudioEffectPanner = AudioMix._effect(index, AudioEffectPanner) if index >= 0 else null
			var low: AudioEffect = AudioMix._effect(index, AudioEffectLowPassFilter) if index >= 0 else null
			_check(index >= 0 and AudioServer.get_bus_send(index) == AudioMix.SFX and panner != null and is_equal_approx(panner.pan, AudioMix.pan_of(step)) and (low != null) == dull, "Pan bus %s sends to Sfx with its pan%s" % [AudioMix.bus_for(step, dull), " and a duller top" if dull else ""])
	var started := Time.get_ticks_usec()
	for cue in range(1000): placed._place("spirit:a")
	print("AFTER YOU SOUNDSCAPE: placing a cue %.2f us" % [float(Time.get_ticks_usec() - started) / 1000.0])
	for node: Node in [placed, plain, world]: node.queue_free()
	await process_frame

## A turn as [kind, cue or spirit, live role]: throws, a catch, footsteps and bridges.
func _turn_script() -> Array:
	var plan: Array = []
	for i in range(12):
		plan.append(["step", "p0" if i % 3 else "p1", "b"])
		if i == 2: plan.append(["event", "bridge_opened:west-relay", "b"])
		if i == 4: plan.append(["event", "seed_thrown", "b"])
		if i == 7: plan.append(["event", "seed_caught", "b"])
		if i == 9: plan.append(["event", "lever", "b"])
		if i == 10: plan.append(["event", "seed_thrown", "b"])
	return plan

## Plays a turn and returns each sound's pitch and gain. Sounds before
## `muted_until` play muted and are left out of the trace.
func _turn_trace(probe: Tuned, plan: Array, muted_until: int, chapter: String = "relay-isles@3", stage: String = "relay") -> Array:
	probe.begin_turn(chapter, stage)
	var trace: Array = []
	for index in range(plan.size()):
		var item: Array = plan[index]
		probe.configure({"haptics": false} if index > muted_until else {"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false})
		if item[0] == "step":
			probe.play_footstep(item[1])
			if index > muted_until: trace.append(["step", item[1], _last_step(probe).pitch_scale, _last_step(probe).volume_db])
		else:
			var cue: String = "seed_landed" if item[1] == "lever" else "bridge_opened" if str(item[1]).begins_with("bridge_opened") else item[1]
			probe.consume_turn_events([cue], [Soundscape.event_source(item[1], item[2])], false)
			if index > muted_until: trace.append([item[1], _last_cue(probe).pitch_scale, _last_cue(probe).volume_db])
	probe.queue_free()
	return trace

func _check_sources() -> void:
	_check(Soundscape.event_source("seed_thrown", "b") == "a|seed_thrown" and Soundscape.event_source("seed_thrown", "a") == "a|seed_thrown", "A throw always belongs to the first spirit, live or remembered")
	_check(Soundscape.event_source("seed_caught", "b") == "b|seed_caught" and Soundscape.event_source("island_bloomed", "b") == "b|island_bloomed", "Catch and bloom belong to the second spirit")
	_check(Soundscape.event_source("lever", "a") == "a|lever" and Soundscape.event_source("drop", "b") == "b|drop", "A lever or a drop belongs to whoever is playing")
	_check(Soundscape.event_source("bridge_opened:west-relay", "b") == "bridge_opened:west-relay|bridge_opened:west-relay", "A bridge is named by the bridge, not by a spirit")
	_check(Soundscape.event_source("selector:hall-lamp", "b") == Soundscape.event_source("selector:hall-lamp", "a"), "A switch sounds the same whether the memory or the live spirit sets it")
	_check(Soundscape.event_source("beacon_lit", "b") == "b|beacon_lit" and Soundscape.event_source("court_activated", "a") == "b|court_activated", "Lighting the beacon or the court belongs to the second spirit")

func _check_retry() -> void:
	var probe := _tuned(61)
	var first := _turn_trace(probe, _turn_script(), -1)
	var again := _tuned(61)
	again.begin_turn("relay-isles@3", "relay")
	for item: Array in _turn_script().slice(0, 6):
		if item[0] == "step": again.play_footstep(item[1])
	var retry := _turn_trace(again, _turn_script(), -1)
	_check(first == retry, "A retry restarts the turn and reproduces every pitch")
	# The retry throws later, after more steps: the first throw still sounds the same.
	var later := _turn_script()
	later.insert(4, ["step", "p0", "b"])
	later.insert(4, ["step", "p1", "b"])
	var delayed := _turn_trace(_tuned(62), later, -1)
	_check(_cue_pitches(first, "seed_thrown") == _cue_pitches(delayed, "seed_thrown") and _cue_pitches(first, "seed_caught") == _cue_pitches(delayed, "seed_caught"), "A throw that happens later in a retry keeps its pitch")
	_check(_turn_trace(_tuned(63), _turn_script(), -1, "relay-isles@3", "garden") != first, "Another stage gives the same events other pitches")

func _check_memory_matches_live() -> void:
	# Turn A: the first spirit (slot p0) walks, opens the bridge and throws twice.
	var live: Array = []
	for i in range(8):
		live.append(["step", "p0", "a"])
		if i == 2: live.append(["event", "bridge_opened:west-relay", "a"])
		if i == 4: live.append(["event", "seed_thrown", "a"])
		if i == 6: live.append(["event", "seed_thrown", "a"])
	# Turn B replays that memory with the second spirit's own steps and catch
	# woven in at different moments.
	var remembered: Array = []
	for item: Array in live:
		remembered.append([item[0], item[1], "b"])
	for at: int in [0, 3, 3, 8, 11]: remembered.insert(at, ["step", "p1", "b"])
	remembered.insert(9, ["event", "seed_caught", "b"])
	var a_trace := _turn_trace(_tuned(71), live, -1)
	var b_trace := _turn_trace(_tuned(72), remembered, -1)
	var memory: Array = b_trace.filter(func(item): return item[0] == "seed_thrown" or str(item[0]).begins_with("bridge") or (item[0] == "step" and item[1] == "p0"))
	_check(memory.size() == a_trace.size() and memory == a_trace, "The memory's steps, bridge and throws sound exactly as they did live")

func _check_turn_constraints() -> void:
	var probe := _tuned(81)
	probe.begin_turn("first-steps@2", "a-place-to-grow")
	var previous := {}
	var repeated := false
	var miss_high := -100.0
	var catch_low := 100.0
	var step_previous := {}
	var separated := true
	for i in range(120):
		var spirit := "p0" if i % 2 else "p1"
		probe.play_footstep(spirit)
		var detune := _semitones(_last_step(probe).pitch_scale)
		if step_previous.has(spirit): separated = separated and absf(detune - step_previous[spirit]) >= Soundscape.STEP_MIN_MOVE - 0.001
		step_previous[spirit] = detune
		for event: String in ["seed_thrown", "seed_missed", "seed_caught"]:
			probe.consume_turn_events([event], [Soundscape.event_source(event, "b")], false)
			var step := _semitones(_last_cue(probe).pitch_scale)
			repeated = repeated or (previous.has(event) and absf(step - previous[event]) < Soundscape.CUE_MIN_MOVE - 0.0001)
			previous[event] = step
			if event == "seed_missed": miss_high = maxf(miss_high, step)
			if event == "seed_caught": catch_low = minf(catch_low, step)
	_check(not repeated and miss_high <= 0.0001 and catch_low >= -0.0001 and miss_high <= catch_low + 0.0001, "In a turn, a miss stays at or below its source, a catch at or above it, and a spirit's cues keep the minimum move")
	_check(separated, "Each spirit's neighbouring footsteps differ in a turn")
	probe.queue_free()

func _check_turn_reunions() -> void:
	var notes: Array = []
	for copy in range(2):
		var probe := _tuned(91 + copy)
		probe.begin_turn("relay-isles@3", "relay")
		var trace: Array = []
		for i in range(12):
			probe.play_reunion()
			trace.append(probe.reunion_voice.pitch_scale)
		notes.append(trace)
		probe.queue_free()
	var varied := true
	for i in range(1, notes[0].size()): varied = varied and absf(_semitones(notes[0][i]) - _semitones(notes[0][i - 1])) >= Soundscape.REUNION_MIN_MOVE - 0.0001
	_check(notes[0] == notes[1] and varied, "In a chapter the n-th meetup always plays the same pitch, well away from the last one")
	var home := _tuned(93)
	home.begin_turn("relay-isles@3", "relay")
	home.clear_turn()
	var heard: Array = []
	for i in range(40):
		home.play_reunion()
		heard.append(home.reunion_pitch)
	var changing := true
	for i in range(1, heard.size()): changing = changing and absf(heard[i] - heard[i - 1]) >= Soundscape.REUNION_MIN_MOVE - 0.0001
	var off_grid := 0
	for pitch: float in heard:
		if absf(pitch - roundf(pitch)) > 0.05: off_grid += 1
	_check(not home.in_turn() and changing and heard.size() == 40, "Back on Home the meetup chime is random again and always moves")
	_check(off_grid >= 20, "Home meetup pitches come from the continuous range, not whole semitones")
	home.queue_free()

static func _cue_pitches(trace: Array, cue: String) -> Array:
	return trace.filter(func(item): return item[0] == cue).map(func(item): return item[1])

func _check_global_rng() -> void:
	seed(4242)
	var expected: Array[int] = []
	for i in range(8):
		expected.append(randi())
	seed(4242)
	var probe := Tuned.new()
	root.add_child(probe)
	probe.configure({"haptics": false})
	var world := FakeWorld.new()
	root.add_child(world)
	probe.listen_to(world, "home")
	for i in range(40):
		probe.play_footstep()
		probe.consume_events(["seed_caught", "seed_missed", "seed_landed", "island_bloomed"], false)
		probe.clock += 7000 * (i % 2)
		probe.play_reunion()
		probe._on_call_due()
	var after: Array[int] = []
	for i in range(8):
		after.append(randi())
	_check(after == expected, "Audio variation never reads or advances the global random sequence")
	world.queue_free()
	probe.queue_free()
	randomize()

func _check_cue_table() -> void:
	var problems := SoundCues.problems()
	_check(problems.is_empty(), "Every cue, loop, mechanism and bed is complete: " + str(problems))
	_check(SoundCues.CUES.seed_missed.gain.y <= 0.0, "A miss is never louder than its source")
	for key: String in SoundCues.LOOPS:
		var looped := Soundscape._looping(SoundCues.LOOPS[key].clip)
		_check(looped.loop_mode == AudioStreamWAV.LOOP_FORWARD and looped.loop_end == roundi(looped.get_length() * looped.mix_rate), "Loop %s repeats across its whole length" % key)

## Bird calls: never the same variant twice running, each pitch inside its
## span and moved from the last, every gap inside the table's range, and the
## same seed gives the same calls.
func _check_call_picks() -> void:
	var spec: Dictionary = SoundCues.CALLS.birds
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var last := -1
	var pitch := Soundscape.NO_PITCH
	var repeated := 0
	var outside := 0
	var still := 0
	var used := {}
	var picks: Array = []
	for i in range(2000):
		var pick := Soundscape.next_call(spec, rng, last, pitch)
		if pick.variant == last: repeated += 1
		if pick.gap < spec.gap.x or pick.gap > spec.gap.y or pick.gain < spec.gain.x or pick.gain > spec.gain.y or pick.pitch < spec.pitch.x - 0.001 or pick.pitch > spec.pitch.y + 0.001: outside += 1
		if pitch != Soundscape.NO_PITCH and absf(pick.pitch - pitch) < float(spec.min_move) - 0.001: still += 1
		used[pick.variant] = true
		last = pick.variant
		pitch = pick.pitch
		picks.append(pick)
	_check(repeated == 0, "Two bird calls in a row never use the same variant")
	_check(outside == 0, "Every bird call's gap, gain and pitch fall inside the table's spans")
	_check(still == 0, "Each bird call moves its pitch from the last one")
	_check(used.size() == spec.variants.size(), "Every bird variant gets its turn")
	rng.seed = 5150
	var again := Soundscape.next_call(spec, rng, -1, Soundscape.NO_PITCH)
	_check(again == picks[0], "The same seed gives the same bird calls")
	var lone := {"variants": [{"clip": SoundCues.BIRDS_1}], "pitch": Vector2.ZERO, "gain": Vector2.ZERO, "gap": Vector2(1.0, 1.0), "min_move": 0.0}
	_check(Soundscape.next_call(lone, rng, 0, 0.0).variant == 0, "A set with one variant still sings it")

## Birds sing one call at a time on their own voice, wait out the call and
## its gap, and stop with the sound, the background or the hidden world.
func _check_calls() -> void:
	var probe := _tuned(97)
	var world := FakeWorld.new()
	root.add_child(world)
	var spec: Dictionary = SoundCues.CALLS.birds
	probe.listen_to(world, "home")
	_check(probe._call_timer.time_left >= spec.first.x - 0.05 and probe._call_timer.time_left <= spec.first.y, "Home's first bird waits inside its first span")
	_check(not probe.call_voice.playing, "No bird sings the moment Home shows")
	var last_stream: AudioStream = null
	var repeats := 0
	var gaps_inside := true
	for i in range(30):
		probe._on_call_due()
		var voice := probe.call_voice
		if voice.stream == last_stream: repeats += 1
		last_stream = voice.stream
		var gap := probe._call_timer.wait_time - voice.stream.get_length() / voice.pitch_scale
		if gap < spec.gap.x - 0.01 or gap > spec.gap.y + 0.01: gaps_inside = false
	_check(repeats == 0, "Consecutive bird calls on Home never play the same clip")
	_check(gaps_inside, "Each bird call waits for its own end and then a gap inside the table's range")
	_check(probe.call_voice.playing and probe.call_voice.volume_db <= float(spec.db) and probe.call_voice.pitch_scale < 1.0, "A bird sings below the table's level and below its recorded pitch")
	var due := probe._call_timer.time_left
	probe._sync_loops()
	_check(probe.call_voice.playing and is_equal_approx(probe._call_timer.time_left, due), "The regular world check never restarts the birds")
	probe._call_timer.stop()
	probe._sync_loops()
	_check(probe.calling == "birds" and not probe._call_timer.is_stopped(), "The world check arms a set of calls whose timer stopped")
	probe.begin_turn("relay-isles@3", "relay")
	_check(probe.calling.is_empty() and probe._call_timer.is_stopped(), "A chapter without birds stops them")
	probe.clear_turn()
	_check(probe.calling == "birds" and not probe._call_timer.is_stopped(), "Back on Home the birds wait to sing again")
	world.visible = false
	probe._sync_loops()
	_check(probe.calling.is_empty() and probe._call_timer.is_stopped(), "A hidden Home stops its birds")
	# A long frame of checks before this would fire the timer before the fade's step.
	await process_frame
	await create_timer(Soundscape.LOOP_FADE + 0.1).timeout
	_check(not probe.call_voice.playing, "A bird mid-call fades out when Home hides")
	world.visible = true
	probe._sync_loops()
	_check(probe.calling == "birds" and not probe.call_voice.playing and probe._call_timer.time_left >= spec.first.x - 0.05, "Showing Home again waits before the first bird")
	probe._on_call_due()
	probe.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false})
	_check(not probe.call_voice.playing and probe._call_timer.is_stopped() and probe.calling.is_empty(), "Sound off silences a bird at once")
	probe._on_call_due()
	_check(not probe.call_voice.playing, "No bird sings while sound is off")
	probe.configure({"haptics": false})
	_check(probe.calling == "birds" and not probe._call_timer.is_stopped(), "Sound back on lets the birds sing again")
	probe._on_call_due()
	probe.set_backgrounded(true)
	_check(not probe.call_voice.playing and probe._call_timer.is_stopped(), "Backgrounding silences the birds")
	probe.set_backgrounded(false)
	_check(probe.calling == "birds" and not probe._call_timer.is_stopped(), "Coming back to the foreground lets the birds sing again")
	world.visible = false
	probe._on_call_due()
	_check(not probe.call_voice.playing, "No bird sings for a world that has hidden before the world check")
	probe.queue_free()
	world.queue_free()

## A bell rings out on its own voice; a hitch's pile of cues is thinned to a
## few per frame without changing the pitch of any cue after it.
func _check_long_voice_and_cap() -> void:
	var probe := _tuned(71)
	probe.consume_events(["bell_rung"], false)
	_check(probe.long_voice.playing and probe.long_voice.stream == SoundCues.BELL and probe.next_voice == 0, "The bell rings on its own voice")
	for i in range(Soundscape.CUE_VOICES + 2): probe.consume_events(["seed_landed"], false)
	_check(probe.long_voice.playing, "A burst of short cues never cuts the bell's tail")
	probe.queue_free()
	var capped := _tuned(71)
	var free := _tuned(71)
	capped.max_cues_per_frame = Soundscape.MAX_CUES_PER_FRAME
	capped.begin_turn("relay-isles@3", "relay")
	free.begin_turn("relay-isles@3", "relay")
	var burst: Array = []
	for key: String in SoundCues.CUES:
		if burst.size() < Soundscape.MAX_CUES_PER_FRAME + 4 and SoundCues.CUES[key].get("voice", "") != "long": burst.append(key)
	capped.consume_turn_events(burst, [], false)
	free.consume_turn_events(burst, [], false)
	_check(capped.next_voice == Soundscape.MAX_CUES_PER_FRAME % Soundscape.CUE_VOICES, "One frame plays at most MAX_CUES_PER_FRAME cues")
	var kept := Soundscape.choose_cues(burst, Soundscape.MAX_CUES_PER_FRAME)
	var ranked := true
	for index in range(burst.size()):
		for other in range(burst.size()):
			if kept[index] == 0 and kept[other] == 1: ranked = ranked and SoundCues.priority(burst[other]) >= SoundCues.priority(burst[index])
	_check(Array(kept).count(1) == Soundscape.MAX_CUES_PER_FRAME and ranked, "A crowded frame keeps its highest-priority cues: " + str(kept))
	_check(Soundscape.choose_cues(["bridge_opened", "bridge_opened", "bridge_opened"], 2) == PackedByteArray([1, 0, 0]), "Repeats of one cue in a crowded frame sound once, as the first")
	_check(Soundscape.choose_cues(["bridge_opened", "water_rise"], 0) == PackedByteArray([0, 0]), "A frame a hitch already filled plays nothing more")
	var repeated := _tuned(71)
	repeated.max_cues_per_frame = 2
	repeated.consume_events(["bridge_opened", "bridge_opened", "bridge_opened"], false)
	repeated.consume_events(["seed_landed"], false)
	_check(repeated.next_voice == 2, "Merged repeats leave the frame's room for the next cue")
	repeated.queue_free()
	# The next frame's cue sounds as if nothing had been dropped.
	capped._cue_frame = -1
	capped.consume_turn_events(["seed_caught"], [], false)
	free.consume_turn_events(["seed_caught"], [], false)
	_check(is_equal_approx(_last_cue(capped).pitch_scale, _last_cue(free).pitch_scale), "Cues dropped in a hitch still count, so later pitches stay the same")
	capped.queue_free()
	free.queue_free()

## Turn of the Tide's busiest pinned ticks (tests/fixtures/golden/sound_trace.json,
## turn-of-the-tide@3): six, seven and ten cues in one tick, more than the cue
## voices. Every kind of cue still sounds once, the water and the valve always,
## each at exactly the pitch and gain its identity gives it, the same in any
## fresh soundscape (live, memory, retry or replay).
const BUSY_TICKS := [
	[["bridge_closed_water", "closing:stones-1"], ["bridge_closed_water", "closing:stones-2"], ["bridge_opened_water", "bridge_opened:jetty-1"],
		["bridge_opened_water", "bridge_opened:jetty-2"], ["valve_turned", "selector:tide"], ["water_rise", "water:tide|water"]],
	[["bridge_closed_water", "closing:jetty-1"], ["bridge_closed_water", "closing:jetty-2"], ["bridge_opened_water", "bridge_opened:sand-1"],
		["bridge_opened_water", "bridge_opened:slipway"], ["valve_turned", "selector:tide"],
		["water_fall", "water:tide|water"]],
	[["bridge_closed_water", "closing:sand-1"], ["bridge_closed_water", "closing:slipway"],
		["bridge_closed_water", "closing:race-stage"], ["bridge_opened_water", "bridge_opened:stones-1"], ["bridge_opened_water", "bridge_opened:stones-2"],
		["bridge_opened_water", "bridge_opened:stones-3"], ["valve_turned", "selector:tide"],
		["water_rise", "water:tide|water"]],
]

func _check_busy_ticks() -> void:
	for tick: Array in BUSY_TICKS:
		var keys: Array = []
		var sources: Array = []
		for cue: Array in tick:
			keys.append(cue[0])
			sources.append(cue[1] if str(cue[1]).contains("|") else cue[1] + "|" + cue[1])
		# What each cue's identity gives it, one cue per frame so nothing is capped.
		var free := _tuned(91)
		free.begin_turn("turn-of-the-tide@3", "set-the-tide")
		var owed := {}
		for index in range(keys.size()):
			free.consume_turn_events([keys[index]], [sources[index]], true)
			if not owed.has(keys[index]): owed[keys[index]] = _voice_sound(_last_cue(free))
		free.queue_free()
		var expected: Array = owed.values()
		expected.sort()
		var heard: Array = []
		for run in range(2):
			var capped := _tuned(92 + run)
			capped.max_cues_per_frame = Soundscape.MAX_CUES_PER_FRAME
			capped.begin_turn("turn-of-the-tide@3", "set-the-tide")
			capped.consume_turn_events(keys, sources, run == 0)
			var sounding: Array = []
			for voice: AudioStreamPlayer in capped.voices + [capped.long_voice]:
				if voice.playing: sounding.append(_voice_sound(voice))
			sounding.sort()
			heard.append(sounding)
			capped.queue_free()
		_check(heard[0] == expected, "A busy tick of %d cues plays each kind once at its own pitch, the water and the valve included: %s vs %s" % [keys.size(), heard[0], expected])
		_check(heard[0] == heard[1], "A busy tick sounds the same in a fresh soundscape, live or replayed")
	# A crowded tick whose first cue waits for the memory (memory_wait.gd): the
	# held cue takes no place, the rest are chosen, and the held ones are
	# chosen again when they sound.
	var waiting := _tuned(95)
	waiting.max_cues_per_frame = 2
	waiting.consume_turn_events(["bridge_opened", "seed_landed", "bridge_closed", "water_rise"], [], false, PackedInt32Array([0]))
	_check(_sounding(waiting) == [SoundCues.LAND.resource_path, SoundCues.WATER_SURGE.resource_path] and waiting.held_cue_count() == 1, "A crowded tick's held cue takes no place; the water and the first other cue sound: " + str(_sounding(waiting)))
	waiting.queue_free()
	var held := _tuned(96)
	held.consume_turn_events(["bridge_opened", "bridge_opened", "water_rise"], [], false, PackedInt32Array([0, 1, 2]))
	held.max_cues_per_frame = 1
	_check(held.release_held_cues() == 3 and _sounding(held) == [SoundCues.WATER_SURGE.resource_path], "Held cues released into a crowded frame keep the water first: " + str(_sounding(held)))
	held.queue_free()

static func _sounding(probe: Tuned) -> Array:
	var paths: Array = []
	for voice: AudioStreamPlayer in probe.voices:
		if voice.playing: paths.append(voice.stream.resource_path)
	paths.sort()
	return paths

static func _voice_sound(voice: AudioStreamPlayer) -> Array:
	return [voice.stream.resource_path, snappedf(voice.pitch_scale, 0.00001), snappedf(voice.volume_db, 0.0001)]

func _check_loops() -> void:
	var probe := _tuned(83)
	var world := FakeWorld.new()
	root.add_child(world)
	probe.listen_to(world, "home")
	_check(probe.calling == "birds" and not probe._call_timer.is_stopped() and _all_loops_silent(probe), "Home sings its bird calls while its world is on screen, on no bed or loop voice")
	probe.begin_turn("turn-of-the-tide@3", "set-the-tide")
	await create_timer(0.2).timeout
	_check(_loop_playing(probe, "water_near") and probe.calling == "shore" and not probe._call_timer.is_stopped(), "A chapter swaps the birds for its own water and its shore")
	world.mechanism_moving.emit("bucket", "bucket", -1)
	var reel := _loop_voice(probe, "reel")
	_check(reel != null and is_equal_approx(reel.pitch_scale, 1.0), "A lowering bucket turns the shared reel at its own pitch")
	world.mechanism_moving.emit("bucket", "bucket", 1)
	_check(reel != null and is_equal_approx(reel.pitch_scale, Soundscape.semitones_to_pitch(SoundCues.MOTION.bucket.rise)), "Winding the bucket up raises the reel")
	world.mechanism_moving.emit("ladder", "ladder", -1)
	world.mechanism_moving.emit("fold", "cliff-steps", 1)
	world.mechanism_moving.emit("fold", "long-stair", 1)
	var turning := 0
	for voice: AudioStreamPlayer in probe.loop_voices:
		if voice.playing and str(voice.get_meta("sounding", "")) != "": turning += 1
	_check(turning == Soundscape.LOOP_VOICES, "Mechanism loops never exceed their voices")
	for id: String in ["bucket", "ladder", "cliff-steps", "long-stair"]:
		world.mechanism_moving.emit("fold" if id.contains("-") else id, id, 0)
	_check(_loop_voice(probe, "reel") == null, "A mechanism that stops lets its loop go")
	# A world that keeps reporting a move it never finishes goes quiet after
	# the move's time, turning or not, until it stops; running water never does.
	world.mechanism_moving.emit("drawbridge", "drawbridge", -1)
	_check(_loop_voice(probe, "reel") != null, "A lowering drawbridge turns the reel")
	probe._motions.drawbridge.since -= int(SoundCues.MOTION_MAX_SECONDS * 1000.0) + 1
	probe._sync_loops()
	_check(_loop_voice(probe, "reel") == null and probe._motions.has("drawbridge"), "A move still reported after its time lets its reel go")
	world.mechanism_moving.emit("drawbridge", "drawbridge", 1)
	_check(_loop_voice(probe, "reel") == null, "Turning back and forth does not start the time again")
	world.mechanism_moving.emit("drawbridge", "drawbridge", 0)
	world.mechanism_moving.emit("drawbridge", "drawbridge", 1)
	_check(_loop_voice(probe, "reel") != null, "A new move after stopping sounds again")
	world.mechanism_moving.emit("drawbridge", "drawbridge", 0)
	_check(not Soundscape.motion_spent({"kind": "spout", "since": 0}, 3600000) and Soundscape.motion_spent({"kind": "lift", "since": 0}, int(SoundCues.MOTION_MAX_SECONDS * 1000.0) + 1), "Running water pours as long as it runs; a winch's move is bounded")
	world.mechanism_moving.emit("bucket", "bucket", -1)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	probe._sync_loops()
	_check(_loop_voice(probe, "reel") == null, "A world whose frames do not run moves nothing")
	world.process_mode = Node.PROCESS_MODE_INHERIT
	world.mechanism_moving.emit("bucket", "bucket", 0)
	world.mechanism_moving.emit("spout", "spout", 1)
	world.set_process(false)
	await create_timer(Soundscape.WORLD_CHECK_SECONDS + 0.15).timeout
	_check(_loop_voice(probe, "spout") == null and _loop_playing(probe, "water_near"), "A paused world keeps its bed but stills its mechanisms")
	world.set_process(true)
	world.visible = false
	await create_timer(Soundscape.WORLD_CHECK_SECONDS + 0.15).timeout
	_check(not _loop_playing(probe, "water_near") and _loop_voice(probe, "spout") == null, "A hidden world plays no bed or loop")
	world.visible = true
	await create_timer(Soundscape.WORLD_CHECK_SECONDS + 0.15).timeout
	_check(_loop_playing(probe, "water_near") and _loop_voice(probe, "spout") != null, "Showing the world again brings back what still sounds")
	# The pause card muffles the world instead of hushing it: the water and the shore play on, duller.
	var card := FakeCover.new()
	probe.muffle_under(card)
	card.show_card(true)
	probe._on_call_due()
	_check(AudioMix.muffled() and probe.call_voice.playing, "A shore wash still plays under a card, muffled")
	await create_timer(Soundscape.WORLD_CHECK_SECONDS + 0.15).timeout
	_check(_loop_playing(probe, "water_near") and probe.calling == "shore", "A card over the level keeps its bed and shore")
	card.show_card(false)
	_check(not AudioMix.muffled(), "Closing the card lets the world ring clear")
	probe.muffle_under(null)
	card.free()
	probe.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false})
	_check(_all_loops_silent(probe), "Sound off stops every loop and bed at once")
	probe.configure({"haptics": false})
	probe.set_backgrounded(true)
	_check(_all_loops_silent(probe), "Backgrounding stops every loop and bed at once")
	probe.queue_free()
	world.queue_free()

static func _all_loops_silent(probe: Tuned) -> bool:
	for voice: AudioStreamPlayer in probe.loop_voices + probe.bed_voices:
		if voice.playing: return false
	return true

## The voice playing a loop's clip, if any (loops play a looping copy).
static func _loop_voice(probe: Tuned, loop: String) -> AudioStreamPlayer:
	var clip: AudioStreamWAV = SoundCues.LOOPS[loop].clip
	var db: float = SoundCues.LOOPS[loop].db
	for voice: AudioStreamPlayer in probe.loop_voices + probe.bed_voices:
		if voice.playing and str(voice.get_meta("sounding", "")) != "" and voice.stream.data == clip.data and is_equal_approx(float(voice.get_meta("target_db", 0.0)), db):
			return voice
	return null

static func _loop_playing(probe: Tuned, loop: String) -> bool:
	return _loop_voice(probe, loop) != null

## Fixed cues (keepsakes and screens): one pitch per cue and variant, the
## keepsakes' first pitch as it always was, and no turn's pitch ever moves.
func _check_fixed_cues() -> void:
	var unchanged := true
	for key: String in SoundCues.CUES:
		var span: Vector2 = SoundCues.CUES[key].range
		unchanged = unchanged and Soundscape.fixed_pitch(key) == lerpf(span.x, span.y, Soundscape.identity_unit(["keepsake", key]))
	_check(unchanged, "Every keepsake beat keeps the one pitch it had before drops had variants")
	var pinned := {"well_plunk": -0.387539, "water_rise": 0.764946, "island_bloomed": 3.383716, "bell_rung": 0.767959}
	for key: String in pinned:
		_check(absf(Soundscape.fixed_pitch(key) - float(pinned[key])) < 0.00001, "The %s keepsake beat keeps its pinned pitch: %f" % [key, Soundscape.fixed_pitch(key)])
	var drops: Array = []
	var walk := true
	var drip_span: Vector2 = SoundCues.CUES.drip.range
	for variant in range(8):
		var pitch := Soundscape.fixed_pitch("drip", variant)
		walk = walk and pitch >= drip_span.x and pitch <= drip_span.y and pitch == Soundscape.fixed_pitch("drip", variant)
		if variant > 0: walk = walk and absf(pitch - float(drops[-1])) >= Soundscape.CUE_MIN_MOVE - 0.0001
		drops.append(pitch)
	_check(walk, "A run of drops stays in its span, moves each drop and is the same run every time: " + str(drops))
	var exact := true
	for key: String in SoundCues.CUES:
		if key.begins_with("ui_"): exact = exact and SoundCues.is_fixed(key) and SoundCues.CUES[key].range.x == SoundCues.CUES[key].range.y and Soundscape.fixed_pitch(key, 3) == SoundCues.CUES[key].range.x
	_check(exact, "Each screen confirmation has one exact pitch")
	for kind: String in Celebration.TIERS:
		_check(SoundCues.CUES.has(str(Celebration.TIERS[kind].get("cue", ""))), "The %s celebration names a cue" % kind)
	# The same turn with fixed cues between its events sounds exactly the same.
	var plain := _tuned(41)
	var busy := _tuned(42)
	var heard: Array = [[], []]
	for index in range(2):
		var probe: Tuned = [plain, busy][index]
		probe.begin_turn("turn-of-the-tide@3", "slack-water")
		for event: String in ["water_rise", "bridge_opened", "water_rise", "bridge_closed"]:
			if probe == busy:
				# A keepsake beat and screen sounds on the turn's own clips, and water.
				probe.play_fixed_cue("drip", 2)
				probe.play_fixed_cue("water_rise")
				probe.play_fixed_cue("ui_worn")
				probe.play_fixed_cue("ui_first")
			probe.consume_turn_events([event], ["b|" + event], true)
			heard[index].append(_voice_sound(_last_cue(probe)))
	_check(heard[0] == heard[1], "Keepsake and screen cues never move a turn's pitches: %s" % [heard])
	var played := busy.next_voice
	busy.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false})
	busy.play_fixed_cue("ui_bought")
	busy.configure({"haptics": false})
	busy.set_backgrounded(true)
	busy.play_fixed_cue("ui_bought")
	busy.set_backgrounded(false)
	_check(busy.next_voice == played, "Sound off or the app in the background plays no fixed cue")
	# A new frame: the turn above already rang ui_first in this one.
	await process_frame
	busy.play_fixed_cue("ui_first")
	_check(busy.long_voice.playing and busy.long_voice.stream == SoundCues.BELL and is_equal_approx(busy.long_voice.pitch_scale, 1.0), "First place rings the bell on its own voice at its pitch")
	busy.play_fixed_cue("not-a-cue")
	_check(busy.next_voice == played, "An unknown fixed cue is silent")
	var host := Node.new()
	Soundscape.play_on(host, "ui_bought")
	Soundscape.play_on(null, "ui_bought")
	_check(busy.next_voice == played, "A host with no soundscape plays nothing and does not fail")
	host.free()
	var owner := Tuned.new()
	owner.max_cues_per_frame = 0
	root.add_child(owner)
	owner.configure({"haptics": false})
	var main_like := SoundHost.new()
	main_like.soundscape = owner
	Soundscape.play_on(main_like, "ui_bought")
	_check(owner.next_voice == 1 and owner.voices[0].playing and owner.voices[0].stream == SoundCues.PURCHASE, "A host's soundscape plays the cue asked of it")
	# Two Pollen lines on one card: the same cue twice in a frame sounds once.
	owner.play_fixed_cue("ui_pollen")
	owner.play_fixed_cue("ui_pollen")
	owner.play_fixed_cue("drip", 1)
	owner.play_fixed_cue("drip", 2)
	_check(owner.next_voice == 4, "The same fixed cue twice in one frame sounds once; another variant still sounds")
	await process_frame
	owner.play_fixed_cue("ui_pollen")
	_check(owner.next_voice == 0, "and the next frame may sound it again")
	main_like.free()
	owner.queue_free()
	plain.queue_free()
	busy.queue_free()

## Every button's tick: one hook under the root, a confirmed press only, on the
## nearest screen's soundscape, quiet in-run controls, once per frame.
func _check_button_ticks() -> void:
	var tap: Dictionary = SoundCues.CUES[ButtonTicks.CUE]
	_check(Soundscape.CUE_DB + float(tap.db) < Soundscape.STEP_DB - Soundscape.STEP_JITTER_DB, "A button's tick plays under the quietest footstep")
	ButtonTicks.install(self)
	ButtonTicks.install(self)
	await process_frame
	var hooks := root.get_children().filter(func(child: Node) -> bool: return child.get_script() == ButtonTicks)
	_check(hooks.size() == 1, "Installing the tick twice in one frame keeps one hook under the root")
	var screen := TickScreen.new()
	root.add_child(screen)
	# As in the app: the screen showing is the tree's current scene.
	current_scene = screen
	var probe := TickProbe.new()
	probe.max_cues_per_frame = 0
	screen.add_child(probe)
	probe.configure({"haptics": false})
	screen.soundscape = probe
	var box := VBoxContainer.new()
	screen.add_child(box)
	var button := Button.new()
	box.add_child(button)
	button.mouse_entered.emit()
	button.focus_entered.emit()
	_check(probe.ticks == 0, "Hover and focus make no tick")
	button.button_down.emit()
	var voice := probe.voices[0]
	_check(probe.ticks == 1 and voice.stream == SoundCues.TICK and is_equal_approx(voice.volume_db, Soundscape.CUE_DB + float(tap.db)) and is_equal_approx(voice.pitch_scale, 1.0) and voice.bus == AudioMix.UI, "A press going down ticks at once on its screen's soundscape, at its one pitch, through the Ui bus")
	button.button_up.emit()
	button.pressed.emit()
	_check(probe.ticks == 1, "Letting go of a press that ticked going down makes no second tick")
	var toggle := CheckButton.new()
	box.add_child(toggle)
	toggle.pressed.emit()
	button.pressed.emit()
	_check(probe.ticks == 1, "Presses in one frame tick once")
	await process_frame
	# A card that closes itself first (its handler runs before the tick) still ticks.
	var closer := Button.new()
	closer.pressed.connect(func() -> void: box.remove_child(closer))
	box.add_child(closer)
	closer.pressed.emit()
	_check(probe.ticks == 2 and not closer.is_inside_tree(), "A button its own press takes out of the tree ticks on the screen still showing")
	closer.free()
	await process_frame
	# Leaving a room: its handler takes the whole room away before the tick, so
	# the tick lands on the screen left showing, never on the room's (gone) one.
	var room := TickScreen.new()
	screen.add_child(room)
	var room_sound := TickProbe.new()
	room_sound.max_cues_per_frame = 0
	room.add_child(room_sound)
	room_sound.configure({"haptics": false})
	room.soundscape = room_sound
	var leave := Button.new()
	leave.pressed.connect(func() -> void: screen.remove_child(room))
	room.add_child(leave)
	leave.pressed.emit()
	_check(probe.ticks == 3 and room_sound.ticks == 0, "Leave ticks on the screen it returns to: %d %d" % [probe.ticks, room_sound.ticks])
	room.free()
	await process_frame
	# Quiet: the controls a run is played with, and a button that plays its own sound.
	var controls := ChapterControls.new()
	screen.add_child(controls)
	await process_frame
	for control: Button in [controls.action_button, controls.finish_button, controls.fast_forward_button]: control.pressed.emit()
	var reactions := Control.new()
	var face := Button.new()
	reactions.add_child(face)
	controls.dock_beside_finish(reactions, Vector2(120, 54))
	face.pressed.emit()
	_check(probe.ticks == 3 and ButtonTicks.soundscape_for(controls.action_button) == null, "The controls a run is played with never tick over its cues")
	controls.pause_button.pressed.emit()
	_check(probe.ticks == 4, "Pause ticks: it makes no cue of its own")
	await process_frame
	var card_button := controls.button("Play", func() -> void: pass)
	controls.overlay.add_child(card_button)
	card_button.pressed.emit()
	_check(probe.ticks == 5, "A card's button over the chapter ticks")
	await process_frame
	var own := Button.new()
	ButtonTicks.quiet(own)
	box.add_child(own)
	own.pressed.emit()
	_check(probe.ticks == 5, "A button that plays its own sound does not tick as well")
	ButtonTicks.quiet(own, false)
	own.pressed.emit()
	_check(probe.ticks == 6, "A button let tick again ticks (the Wardrobe's button toward Buy)")
	await process_frame
	# The nearest screen's soundscape: a room inside Main ticks on the room's.
	var inner := TickScreen.new()
	screen.add_child(inner)
	var inner_sound := TickProbe.new()
	inner_sound.max_cues_per_frame = 0
	inner.add_child(inner_sound)
	inner_sound.configure({"haptics": false})
	inner.soundscape = inner_sound
	var room_button := Button.new()
	inner.add_child(room_button)
	room_button.pressed.emit()
	_check(inner_sound.ticks == 1 and probe.ticks == 6, "A button ticks on the nearest screen's soundscape only")
	await process_frame
	probe.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false})
	button.pressed.emit()
	probe.configure({"haptics": false})
	probe.set_backgrounded(true)
	button.pressed.emit()
	probe.set_backgrounded(false)
	_check(probe.ticks == 6, "Sound off or the app in the background makes no tick")
	# A press that opens a room or a replay covers its screen first, then ticks.
	var opener := Button.new()
	opener.pressed.connect(func() -> void: probe.set_covered(true))
	box.add_child(opener)
	opener.pressed.emit()
	_check(probe.covered and probe.ticks == 7, "A press that covers its own screen (opening a room or a replay) still ticks")
	await process_frame
	# Photo transfer: a child with no sound of its own over the covered screen.
	var transfer := Control.new()
	screen.add_child(transfer)
	var transfer_button := Button.new()
	transfer.add_child(transfer_button)
	transfer_button.pressed.emit()
	_check(probe.ticks == 8, "A button on a child with no sound ticks on the covered screen under it")
	transfer.free()
	probe.set_covered(false)
	await process_frame
	var bare := Button.new()
	root.add_child(bare)
	bare.pressed.emit()
	_check(probe.ticks == 8, "A button under no screen with sound is silent and does not fail")
	bare.free()
	# Real clicks: a release over the button ticks, and a Sound tile turned off
	# is silent (its toggled runs before pressed).
	var view := SubViewport.new()
	view.size = Vector2i(400, 300)
	view.handle_input_locally = true
	screen.add_child(view)
	var panel := TickScreen.new()
	panel.soundscape = probe
	panel.size = Vector2(400, 300)
	view.add_child(panel)
	var plain := Button.new()
	plain.position = Vector2(10, 10)
	plain.size = Vector2(120, 50)
	panel.add_child(plain)
	var tile := CheckButton.new()
	tile.button_pressed = true
	tile.position = Vector2(10, 100)
	tile.size = Vector2(120, 50)
	tile.toggled.connect(func(on: bool) -> void: probe.configure({"haptics": false} if on else {"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false}))
	panel.add_child(tile)
	await process_frame
	_click(view, Vector2(40, 30), true)
	_check(probe.ticks == 9, "Pressing down on a button ticks at once")
	_click(view, Vector2(40, 30), false)
	_check(probe.ticks == 9 and not plain.has_meta(ButtonTicks.DOWN), "Letting go over it makes no second tick")
	await process_frame
	_click(view, Vector2(40, 120), true)
	_click(view, Vector2(40, 120), false)
	_check(not tile.button_pressed and probe.ticks == 9, "Turning the Sound tile off makes no tick")
	await process_frame
	_click(view, Vector2(40, 120), true)
	_click(view, Vector2(40, 120), false)
	_check(tile.button_pressed and probe.ticks == 10, "Turning it back on ticks")
	# In a scrolling list a press going down may start a drag: it ticks on the confirmed press only.
	var list := ScrollContainer.new()
	box.add_child(list)
	var row := Button.new()
	list.add_child(row)
	await process_frame
	row.button_down.emit()
	_check(probe.ticks == 10, "A button in a scrolling list makes no tick going down")
	row.button_up.emit()
	row.pressed.emit()
	_check(probe.ticks == 11, "and ticks once its press is confirmed")
	current_scene = null
	screen.queue_free()
	for hook: Node in hooks: hook.queue_free()
	await process_frame

## Covered by a full-screen child: the world hushes, a fixed cue still plays.
func _check_covered() -> void:
	var probe := _tuned(71)
	var world := FakeWorld.new()
	root.add_child(world)
	probe.listen_to(world, "home")
	probe.begin_turn("turn-of-the-tide@3", "set-the-tide")
	await create_timer(0.2).timeout
	probe.consume_turn_events(["water_rise"], ["b|water_rise"], false)
	var sounding: AudioStreamPlayer = _last_cue(probe)
	_check(probe.ambience.playing and _loop_playing(probe, "water_near") and sounding.playing, "Before covering: ambience, bed and a cue sound")
	probe.set_covered(true)
	_check(not probe.ambience.playing and _all_loops_silent(probe) and probe.calling.is_empty(), "Covering hushes the ambience, beds and calls at once")
	_check(sounding.playing, "A cue already sounding finishes under the cover (the opening press's tick)")
	var played := probe.next_voice
	probe.consume_turn_events(["bridge_opened"], ["bridge_opened:x|bridge_opened:x"], false)
	probe.play_footstep("a")
	probe.play_reunion()
	_check(probe.next_voice == played and not probe.reunion_voice.playing and not probe.step_voices.any(func(voice: AudioStreamPlayer) -> bool: return voice.playing), "Covered, no turn cue, step or meetup sounds")
	probe.play_fixed_cue("ui_tap")
	_check(probe.next_voice != played, "Covered, a button's tick still plays")
	await process_frame
	probe.set_backgrounded(true)
	played = probe.next_voice
	probe.play_fixed_cue("ui_tap")
	_check(probe.next_voice == played and not sounding.playing, "In the background nothing plays, not even a tick")
	probe.set_backgrounded(false)
	_check(probe.covered and not probe.ambience.playing, "Coming back from the background keeps a covered screen hushed")
	probe.set_covered(false)
	await create_timer(Soundscape.WORLD_CHECK_SECONDS + 0.15).timeout
	_check(probe.ambience.playing and _loop_playing(probe, "water_near") and probe.calling == "shore", "Uncovering brings the ambience, bed and shore back")
	probe.queue_free()
	world.queue_free()

## The mix (services/audio_mix.gd): every player on its bus, a limiter on
## Master, and each ease (card muffle, duck, doze, hush, echo, sliders) landing
## on its numbers at exact times of a fake clock, then clearing.
func _check_mix() -> void:
	var now := [0.0]
	AudioMix.clock = func() -> float: return now[0]
	AudioMix.reset()
	var mix: Dictionary = SoundCues.MIX
	var db := func(bus: String) -> float: return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))
	var cutoff := func(bus: String) -> float:
		var index := AudioServer.get_bus_index(bus)
		var slot := AudioMix._slot(index, AudioEffectLowPassFilter)
		return (AudioServer.get_bus_effect(index, slot) as AudioEffectLowPassFilter).cutoff_hz if slot >= 0 and AudioServer.is_bus_effect_enabled(index, slot) else INF
	var at := func(seconds: float) -> void:
		now[0] = seconds
		AudioMix.apply(seconds)
	# The buses: Master <- Music, Ambience, Sfx, Ui; a soft limiter last on Master.
	var sends := true
	for bus: String in [AudioMix.MUSIC, AudioMix.AMBIENCE, AudioMix.SFX, AudioMix.UI]: sends = sends and AudioServer.get_bus_index(bus) > 0 and AudioServer.get_bus_send(AudioServer.get_bus_index(bus)) == "Master"
	_check(sends, "Music, Ambience, Sfx and Ui each send to Master")
	var last := AudioServer.get_bus_effect_count(0) - 1
	var limiter: AudioEffect = AudioServer.get_bus_effect(0, last) if last >= 0 else null
	var squeeze: AudioEffect = AudioMix._effect(0, AudioEffectCompressor)
	_check(limiter is AudioEffectHardLimiter and is_equal_approx((limiter as AudioEffectHardLimiter).ceiling_db, float(mix.master.ceiling_db)) and squeeze is AudioEffectCompressor and (squeeze as AudioEffectCompressor).ratio <= 2.0, "Master has a gentle compressor, then a soft limiter at %.0f dB" % float(mix.master.ceiling_db))
	var flat := true
	for bus: String in [AudioMix.MUSIC, AudioMix.AMBIENCE, AudioMix.SFX, AudioMix.UI]: flat = flat and is_equal_approx(db.call(bus), 0.0) and cutoff.call(bus) == INF
	_check(flat, "With nothing on, every bus is at full level and unfiltered")
	# Every player on its bus.
	var probe := BusProbe.new()
	probe.max_cues_per_frame = 0
	root.add_child(probe)
	probe.configure({"haptics": false})
	var world := FakeWorld.new()
	root.add_child(world)
	probe.listen_to(world, "home")
	_check(probe.ambience.bus == AudioMix.AMBIENCE and probe.call_voice.bus == AudioMix.AMBIENCE and probe.bed_voices.all(func(voice: AudioStreamPlayer) -> bool: return voice.bus == AudioMix.AMBIENCE), "Ambience, beds and calls play on Ambience")
	_check(probe.music_voices.all(func(voice: AudioStreamPlayer) -> bool: return voice.bus == AudioMix.MUSIC), "Music plays on Music")
	_check(probe.reunion_voice.bus == AudioMix.SFX and probe.loop_voices.all(func(voice: AudioStreamPlayer) -> bool: return voice.bus == AudioMix.SFX) and probe.step_voices.all(func(voice: AudioStreamPlayer) -> bool: return voice.bus == AudioMix.SFX), "The meetup, mechanisms and steps play on Sfx")
	probe._play_cue("ui_tap", 0.0, 0.0, false)
	var turn_bus := probe.last_bus
	probe.play_fixed_cue("ui_tap")
	var screen_bus := probe.last_bus
	probe.play_reaction(["run", "smile"])
	var card_bus := str(probe.voices[(probe.next_voice + probe.voices.size() - 1) % probe.voices.size()].bus)
	_check(turn_bus == AudioMix.SFX and screen_bus == AudioMix.UI and card_bus == AudioMix.UI, "A turn's cue plays on Sfx; a screen cue and a card's pop on Ui: %s %s %s" % [turn_bus, screen_bus, card_bus])
	AudioMix.reset()
	# A card over the level: the world eases dull and a little down, the screen's own sounds stay clear.
	var card := FakeCover.new()
	probe.muffle_under(card)
	at.call(1.0)
	card.show_card(true)
	at.call(1.0 + float(mix.muffle["in"]) * 0.5)
	var halfway: float = db.call(AudioMix.MUSIC)
	at.call(1.0 + float(mix.muffle["in"]) + 0.01)
	var muffled := true
	for bus: String in AudioMix.WORLD: muffled = muffled and is_equal_approx(db.call(bus), float(mix.muffle.db)) and is_equal_approx(cutoff.call(bus), float(mix.muffle.hz))
	_check(halfway < 0.0 and halfway > float(mix.muffle.db) and muffled, "A card eases Music, Ambience and Sfx to a %d Hz low-pass, %.0f dB down, over %.2f s" % [int(mix.muffle.hz), float(mix.muffle.db), float(mix.muffle["in"])])
	_check(is_equal_approx(db.call(AudioMix.UI), 0.0) and cutoff.call(AudioMix.UI) == INF, "and the Ui bus stays clear")
	at.call(2.0)
	card.show_card(false)
	at.call(2.0 + float(mix.muffle.out) + 0.01)
	_check(is_equal_approx(db.call(AudioMix.MUSIC), 0.0) and cutoff.call(AudioMix.SFX) == INF and not AudioMix.muffled(), "Closing the card eases the world back clear")
	probe.set_covered(true, false)
	_check(AudioMix.muffled(), "A screen over this one that leaves its music on (Photo transfer) muffles it")
	probe.set_covered(false)
	_check(not AudioMix.muffled(), "and uncovering clears it")
	probe.set_covered(true)
	_check(not AudioMix.muffled(), "A room with its own music hushes this screen instead")
	probe.set_covered(false)
	# A duck: fast down, held, slow back.
	at.call(10.0)
	probe.duck(0.5)
	at.call(10.0 + float(mix.duck.attack))
	var ducked: float = db.call(AudioMix.MUSIC)
	var ambience_ducked: float = db.call(AudioMix.AMBIENCE)
	var sfx_ducked: float = db.call(AudioMix.SFX)
	at.call(10.0 + float(mix.duck.attack) + 0.5 + float(mix.duck.release) * 0.5)
	var recovering: float = db.call(AudioMix.MUSIC)
	at.call(10.0 + float(mix.duck.attack) + 0.5 + float(mix.duck.release) + 0.01)
	_check(is_equal_approx(ducked, float(mix.duck.music_db)) and is_equal_approx(ambience_ducked, float(mix.duck.ambience_db)) and is_equal_approx(sfx_ducked, 0.0), "A duck dips Music %.0f dB and Ambience %.1f dB within %.0f ms" % [float(mix.duck.music_db), float(mix.duck.ambience_db), float(mix.duck.attack) * 1000.0])
	_check(is_equal_approx(recovering, float(mix.duck.music_db) * 0.5) and is_equal_approx(db.call(AudioMix.MUSIC), 0.0), "and comes back over %.1f s" % float(mix.duck.release))
	at.call(20.0)
	probe.play_fixed_cue("ui_bought")
	at.call(20.0 + float(mix.duck.attack))
	_check(is_equal_approx(db.call(AudioMix.MUSIC), float(mix.duck.music_db)), "A purchase's cue ducks the music")
	at.call(30.0)
	# Dozing: gently dull, in slowly, out fast on waking.
	probe.set_dozing(true)
	at.call(30.0 + float(mix.doze["in"]) + 0.01)
	var dozed: float = db.call(AudioMix.SFX)
	var dozed_hz: float = cutoff.call(AudioMix.MUSIC)
	probe.set_dozing(false)
	at.call(30.0 + float(mix.doze["in"]) + float(mix.doze.out) + 0.02)
	_check(is_equal_approx(dozed, float(mix.doze.db)) and is_equal_approx(dozed_hz, float(mix.doze.hz)), "A dozing pip dulls the world to %d Hz, %.1f dB" % [int(mix.doze.hz), float(mix.doze.db)])
	_check(is_equal_approx(db.call(AudioMix.SFX), 0.0) and cutoff.call(AudioMix.MUSIC) == INF, "Waking pops it back within %.2f s" % float(mix.doze.out))
	# A quiet moment: no music or ambience at all, and the rest as it was.
	AudioMix.set_quiet(probe, true)
	at.call(32.0 + float(mix.quiet["in"]))
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioMix.MUSIC)) and AudioServer.is_bus_mute(AudioServer.get_bus_index(AudioMix.AMBIENCE)) and is_equal_approx(db.call(AudioMix.SFX), 0.0), "A quiet moment has neither music nor ambience")
	AudioMix.set_quiet(probe, false)
	at.call(36.0 + float(mix.quiet["in"]) + float(mix.quiet.out))
	_check(is_equal_approx(db.call(AudioMix.MUSIC), 0.0) and is_equal_approx(db.call(AudioMix.AMBIENCE), 0.0), "and they come back after it")
	# The big finish: music and ambience hush for a breath, then swell back.
	at.call(40.0)
	probe.start_scene_music("the-wishing-well@2")
	at.call(40.0 + float(mix.hush.attack))
	var hushed: float = db.call(AudioMix.MUSIC)
	at.call(40.0 + float(mix.hush.attack) + float(mix.hush.hold) + float(mix.hush.release) + 0.01)
	_check(is_equal_approx(hushed, float(mix.hush.db)) and is_equal_approx(db.call(AudioMix.AMBIENCE), 0.0) and not AudioMix.moving(now[0]), "An ending scene hushes the music %.0f dB, then it swells back in" % float(mix.hush.db))
	# Echo by place, from chapter data.
	probe.begin_turn("the-wishing-well@2", "go-on-ahead")
	var sfx := AudioServer.get_bus_index(AudioMix.SFX)
	var room_slot := AudioMix._slot(sfx, AudioEffectReverb)
	var room: AudioEffectReverb = AudioServer.get_bus_effect(sfx, room_slot)
	_check(SoundCues.reverb("the-wishing-well@2") == "well" and AudioMix.reverb() == "well" and AudioServer.is_bus_effect_enabled(sfx, room_slot) and is_equal_approx(room.wet, float(SoundCues.REVERBS.well.wet)) and is_equal_approx(room.dry, 1.0), "The well's chapter data gives the cues a soft echo")
	probe.begin_turn("turn-of-the-tide@3", "set-the-tide")
	_check(AudioMix.reverb() == "" and not AudioServer.is_bus_effect_enabled(sfx, room_slot), "A place with no echo set has none")
	# The sliders: squared, so half is about -12 dB, and nothing at 0; saved with the settings.
	probe.configure({"haptics": false, "music_volume": 0.5, "sound_volume": 0.0, "ambience_volume": 1.0})
	var ui := AudioServer.get_bus_index(AudioMix.UI)
	_check(is_equal_approx(db.call(AudioMix.MUSIC), linear_to_db(0.25)) and AudioServer.is_bus_mute(sfx) and AudioServer.is_bus_mute(ui) and is_equal_approx(db.call(AudioMix.AMBIENCE), 0.0), "The sliders set Music, Sound (Sfx and Ui) and Ambience")
	var saved: Dictionary = LocalSave._with_defaults(JSON.parse_string(JSON.stringify({"settings": {"music_volume": 0.5, "sound_volume": 0.0}})))
	_check(is_equal_approx(float(saved.settings.music_volume), 0.5) and is_equal_approx(float(saved.settings.sound_volume), 0.0) and is_equal_approx(float(saved.settings.ambience_volume), 1.0), "The slider levels come back from the save, full by default")
	probe.configure({"haptics": false})
	_check(not AudioServer.is_bus_mute(sfx) and is_equal_approx(db.call(AudioMix.MUSIC), 0.0), "Back to full")
	# A screen leaving drops its requests.
	probe.set_dozing(true)
	probe.muffle_under(card)
	card.show_card(true)
	probe.queue_free()
	world.queue_free()
	await process_frame
	_check(not AudioMix.muffled() and not AudioMix.dozing(), "A screen that leaves takes its muffle and doze with it")
	card.free()
	AudioMix.clock = Callable()
	AudioMix.reset()

static func _click(view: SubViewport, at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	view.push_input(event, true)

## Under Reduce motion a mechanism snaps, so the world reports no movement.
func _check_reduced_motion() -> void:
	var world: Node3D = preload("res://presentation/island_world.gd").new()
	var heard: Array = []
	world.mechanism_moving.connect(func(kind: String, id: String, direction: int): heard.append([kind, id, direction]))
	world.note_motion("ladder", "ladder", -1)
	world.note_motion("ladder", "ladder", -1)
	world.note_motion("ladder", "ladder", 0)
	_check(heard == [["ladder", "ladder", -1], ["ladder", "ladder", 0]], "A world reports a mechanism only when it starts and stops")
	heard.clear()
	world.reduced_motion = true
	world.note_motion("ladder", "ladder", 1)
	world.note_motion("spout", "spout", 1, false)
	_check(heard == [["spout", "spout", 1]], "Reduce motion silences moving mechanisms but not running water")
	world.free()

## A new level, as Home builds at launch, reports no moving drawbridge (whose
## reel sounded through the splash).
func _check_bridge_at_rest() -> void:
	var world: Node3D = preload("res://presentation/island_world.gd").new()
	var heard: Array = []
	world.mechanism_moving.connect(func(kind: String, id: String, direction: int): heard.append([kind, id, direction]))
	root.add_child(world)
	var home: Script = preload("res://presentation/home_layout.gd")
	world.load_level(home.LEVEL)
	world.present(home.opening(), true)
	for i in range(4): await process_frame
	_check(heard.is_empty(), "A new level reports no moving bridge: %s" % [heard])
	world.queue_free()

## Music moments: every pitched chime lands on its level's scale after the identity pick, the same
## event sounds the same twice, and each flourish plays once in the level's key.
func _check_music_moments() -> void:
	var on_scale := true
	for key_pc: int in SoundCues.MUSIC_KEYS.values():
		for cue: String in SoundCues.TONES:
			var tone: Dictionary = SoundCues.TONES[cue]
			var degrees: Array = SoundCues.CHORD_ROOTS if tone.get("chord", false) else SoundCues.PENTATONIC
			var span: Vector2 = SoundCues.CUES[cue].range
			for i in range(11):
				var note := float(tone.root) + Soundscape.snap_to_key(lerpf(span.x, span.y, i / 10.0), tone, key_pc)
				on_scale = on_scale and absf(note - roundf(note)) < 0.0001 and posmod(roundi(note) - key_pc, 12) in degrees
	_check(on_scale, "Every tonal cue snaps onto a note of its key's scale for every key")
	var keys_known := true
	var chapters: Array = ChapterRegistry.keys().filter(func(key: String) -> bool: return key not in ChapterRegistry.UNRELEASED)
	for key: String in ["home"] + chapters:
		var track := Soundscape.track_of(key.get_slice("@", 0), SoundCues.Index.data(key))
		var known := SoundCues.MUSIC_KEYS.has(track.get_file().get_basename().trim_suffix(Soundscape.SECOND_TRACK)) and (FileAccess.file_exists(track) or not Soundscape.downloaded_track(track).is_empty())
		if not known: push_error("No music key or file for %s: %s" % [key, track])
		keys_known = keys_known and known
	_check(keys_known, "Every place's track has a key")
	for chapter: String in ["first-steps@2", "relay-isles@3", "the-falls@1"]:
		var pitches: Array = []
		for run in range(2):
			var probe := _tuned(60 + run)
			probe.keyed = true
			probe.begin_turn(chapter, "s1")
			probe.consume_events(["island_bloomed", "seed_caught", "goal_lit", "item_taken"], true)
			var run_pitches: Array = []
			for voice in probe.voices: run_pitches.append(voice.pitch_scale)
			pitches.append(run_pitches)
			var pc := probe.music_key()
			var heard := _semitones(probe.voices[0].pitch_scale) + float(SoundCues.TONE_BLOOM.root)
			_check(pc >= 0 and absf(heard - roundf(heard)) < 0.0001 and posmod(roundi(heard) - pc, 12) in SoundCues.CHORD_ROOTS, "%s: the bloom sits in the level's key (%d)" % [chapter, pc])
			probe.queue_free()
		_check(pitches[0] == pitches[1], "%s: the same events sound at the same pitches twice" % chapter)
	var once := _tuned(70)
	once.keyed = true
	once.begin_turn("relay-isles@3", "s1")
	once.consume_events(["flourish_stage"], true)
	_check(once.played == ["flourish_stage"] and once.long_voice.playing, "A stage finishing plays its flourish once")
	_check(is_equal_approx(once.long_voice.pitch_scale, Soundscape.semitones_to_pitch(SoundCues.flourish_shift(5))), "The flourish plays in the level's key (Relay Isles, F)")
	once.queue_free()
	var fixed := _tuned(71)
	fixed.keyed = true
	fixed.music_path = "res://assets/audio/music/the-falls-2.ogg"
	fixed.play_fixed_cue("flourish_chapter")
	_check(fixed.long_voice.playing and is_equal_approx(fixed.long_voice.pitch_scale, Soundscape.semitones_to_pitch(2.0)), "A fixed flourish follows the playing track's key (second track shares it)")
	fixed.queue_free()

func _check(condition: bool, message: String) -> void:
	checks+=1
	if not condition:
		failures+=1
		push_error(message)

## Records: the chosen record plays in place of Home's track by the Home and Menus
## switches, levels keep their own music, and a preview plays over whatever is current.
func _check_records() -> void:
	var probe := _tuned(93)
	var clip := AudioStreamWAV.new()
	clip.data = PackedByteArray([0, 0, 0, 0])
	var dir := Soundscape.MUSIC_DIR
	var rec := RecordDownloads.path("low_tide")
	var other := RecordDownloads.path("night_porch")
	var have := {dir + "home.ogg": true, dir + "a-walk.ogg": true, rec: true, other: true}
	probe.music_loader = func(path: String) -> AudioStream: return clip if have.has(path) else null
	var chosen := [""]
	var on_home := [true]
	probe.record_source = func() -> String: return chosen[0]
	probe.screen_is_home = func() -> bool: return on_home[0]
	var world := FakeWorld.new()
	root.add_child(world)
	var changes := [0]
	probe.record_changed.connect(func() -> void: changes[0] += 1)
	probe.listen_to(world, "home")
	_check(probe.music_path == dir + "home.ogg" and probe.record_playing().is_empty(), "With no record chosen Home plays home.ogg")
	chosen[0] = RecordDownloads.path("stargazing")
	probe.refresh_music()
	_check(probe.music_path == dir + "home.ogg" and probe.record_playing().is_empty(), "A chosen record that is not on the phone yet leaves Home's track playing")
	chosen[0] = rec
	probe.refresh_music()
	_check(probe.music_path == rec and probe.record_playing() == rec and changes[0] == 1, "A chosen record plays in place of Home's track on Home, and says so")
	probe.configure({"haptics": false, "record_home": false})
	_check(probe.music_path == dir + "home.ogg" and probe.record_playing().is_empty(), "The Home switch off puts Home's own track back on Home")
	on_home[0] = false
	probe.refresh_music()
	_check(probe.music_path == rec, "In menus the Menus switch (on) plays the record while Home's is off")
	probe.configure({"haptics": false, "record_home": true, "record_menus": false})
	_check(probe.music_path == dir + "home.ogg", "The Menus switch off keeps Home's track in menus")
	on_home[0] = true
	probe.refresh_music()
	_check(probe.music_path == rec, "Home's switch still plays it on Home with Menus off")
	probe.configure({"haptics": false, "record_home": true, "record_menus": true})
	probe.set_covered(true, false)
	probe.listen_to(null, "")
	_check(probe.music_path == rec, "A cover with no music of its own over Home plays the record under the Menus switch")
	probe.configure({"haptics": false, "record_home": true, "record_menus": false})
	_check(probe.music_path == dir + "home.ogg", "A cover over Home with Menus off keeps Home's track")
	probe.configure({"haptics": false, "record_home": true, "record_menus": true})
	probe.set_covered(false)
	probe.listen_to(world, "home")
	probe.begin_turn("a-walk@2", "s")
	_check(probe.music_path == dir + "a-walk.ogg" and probe.record_playing().is_empty(), "A level keeps its own music with a record chosen")
	probe.clear_turn()
	_check(probe.music_path == rec, "Leaving the level brings the record back")
	probe.configure({"music_volume": 0.0, "haptics": false})
	_check(probe.music_path.is_empty() and probe.record_playing().is_empty(), "The Music setting silences the record too")
	probe.configure({"haptics": false})
	var shown := [0]
	probe.preview_changed.connect(func() -> void: shown[0] += 1)
	_check(not probe.play_preview(RecordDownloads.dir().path_join("missing.ogg")) and probe.preview_path.is_empty(), "A record with no file does not preview")
	_check(probe.play_preview(other) and probe.music_path == other and probe.preview_path == other and probe.record_playing() == other and shown[0] == 1, "A preview plays the record over the current music")
	_check(probe._music_section == 0, "A preview starts at the top")
	probe.stop_preview()
	_check(probe.preview_path.is_empty() and probe.music_path == rec and shown[0] == 2, "Stop returns to the track that was current")
	chosen[0] = ""
	probe.refresh_music()
	probe.play_preview(other)
	probe.stop_preview()
	_check(probe.music_path == dir + "home.ogg", "With no record chosen a preview stops back to Home's track")
	probe.stop_preview()
	_check(shown[0] == 4, "Stopping with no preview changes nothing")
	probe.play_preview(other)
	_check(not probe.play_preview(RecordDownloads.dir().path_join("missing.ogg")) and probe.preview_path.is_empty() and probe.music_path == dir + "home.ogg", "A record with no file stops the preview before it")
	probe.play_preview(other)
	probe._on_music_finished(probe._music_voice)
	_check(probe.preview_path.is_empty() and probe.music_path == dir + "home.ogg", "A preview plays once, then the place's track comes back")
	probe.configure({"music_volume": 0.0, "haptics": false})
	_check(probe.play_preview(other) and probe.music_path.is_empty(), "With Music at 0 a preview starts nothing")
	probe.stop_preview()
	_check(probe.music_path.is_empty(), "Stopped with Music at 0 it stays silent")
	probe.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false})
	probe.play_preview(other)
	_check(probe.music_path.is_empty(), "Sound off silences a preview")
	probe.stop_preview()
	probe.configure({"haptics": false})
	chosen[0] = rec
	probe.refresh_music()
	probe.play_preview(rec)
	var again: AudioStreamPlayer = probe._music_voice
	_check(probe.music_path == rec and again.playing, "Trying the chosen record plays it again from its top")
	probe.stop_preview()
	_check(probe.music_path == rec, "Stop leaves the chosen record playing")
	world.queue_free()

## The ambience is -26 dB under sounding music and glides to -20 dB while it rests or is off.
func _check_ambience_levels() -> void:
	var probe := _tuned(93)
	var have := {}
	var clip := AudioStreamWAV.new()
	clip.data = PackedByteArray([0, 0, 0, 0])
	probe.music_loader = func(path: String) -> AudioStream: return clip if have.has(path) else null
	var world := FakeWorld.new()
	root.add_child(world)
	var dir := Soundscape.MUSIC_DIR
	var at := func(db: float) -> bool:
		if probe._ambience_glide != null and probe._ambience_glide.is_valid(): probe._ambience_glide.custom_step(60.0)
		return is_equal_approx(probe.ambience.volume_db, db)
	probe.listen_to(world, "home")
	_check(at.call(-20.0), "With no music the ambience sits at -20 dB")
	have[dir + "home.ogg"] = true
	have[dir + "a-walk.ogg"] = true
	probe.refresh_music()
	_check(at.call(-26.0), "Under music it sits at -26 dB")
	probe._on_music_finished(probe._music_voice)
	var rise := probe._ambience_glide
	rise.custom_step(2.5)
	_check(probe.ambience.volume_db > -25.0 and probe.ambience.volume_db < -21.0, "In the rest it comes up slowly, over about 5 s")
	probe.refresh_music()
	_check(probe._ambience_glide == rise and at.call(-20.0), "An unchanged state leaves the glide alone")
	probe.start_scene_music("home")
	_check(at.call(-26.0), "An ending that brings the music back lowers it")
	var glide := probe._ambience_glide
	probe.begin_turn("a-walk@2", "s")
	_check(probe._ambience_glide == glide and is_equal_approx(probe.ambience.volume_db, -26.0), "A level change between tracks does not move it")
	probe.begin_turn("other@1", "s")
	_check(at.call(-20.0), "A level with no music yet brings it up")
	probe.clear_turn()
	probe.listen_to(world, "home")
	probe.configure({"music_volume": 0.0, "haptics": false})
	_check(at.call(-20.0), "Music off in Settings leaves it at -20 dB")
	probe.configure({"haptics": false})
	_check(at.call(-26.0), "Music on again lowers it")
	probe.set_backgrounded(true)
	probe.set_backgrounded(false)
	_check(probe.ambience.playing and at.call(-26.0), "Back from the background with music it is low again")
	probe.queue_free()
	world.queue_free()

## Music: the track a place gets, silence for a missing file, and every way it
## goes quiet. The loader hands out a tiny silent clip for the paths in `have`.
func _check_music() -> void:
	var probe := _tuned(91)
	var have := {}
	var clip := AudioStreamWAV.new()
	clip.data = PackedByteArray([0, 0, 0, 0])
	probe.music_loader = func(path: String) -> AudioStream: return clip if have.has(path) else null
	var world := FakeWorld.new()
	root.add_child(world)
	var dir := Soundscape.MUSIC_DIR
	_check(Soundscape.track_of("home", {}) == dir + "home.ogg" and Soundscape.track_of("a-walk@2", {}) == dir + "a-walk.ogg", "A place with no music field looks for MUSIC_DIR/<id>.ogg, Home included")
	_check(Soundscape.track_of("a-walk@2", {"music": "res://x/own.ogg"}) == "res://x/own.ogg" and Soundscape.track_of("", {}).is_empty(), "A music field wins; no place has no track")
	_check(AudioServer.get_bus_index(Soundscape.MUSIC_BUS) >= 0 and probe.music_voices.all(func(voice: AudioStreamPlayer) -> bool: return voice.bus == Soundscape.MUSIC_BUS), "The music voices sit on the Music bus")
	probe.listen_to(world, "home")
	_check(probe.music_path.is_empty(), "A missing file plays nothing")
	have[dir + "home.ogg"] = true
	probe.listen_to(world, "home")
	_check(probe.music_path == dir + "home.ogg" and probe.music_voices.any(func(voice: AudioStreamPlayer) -> bool: return voice.playing), "Home plays home.ogg")
	have[dir + "a-walk.ogg"] = true
	probe.begin_turn("a-walk@2", "s")
	var first := probe._music_voice
	_check(probe.music_path == dir + "a-walk.ogg" and probe._music_voice != null and probe._music_voice != probe.music_voices[0 if first == probe.music_voices[1] else 1], "A level plays its own track by the path rule")
	probe.begin_turn("a-walk@2", "t")
	_check(probe._music_voice == first, "The same track keeps playing across stages")
	have.erase(dir + "other.ogg")
	probe.begin_turn("other@1", "s")
	_check(probe.music_path.is_empty() and probe._music_voice == null, "A level with no file leaves silence")
	probe.begin_turn("a-walk@2", "s")
	_check(not probe.music_path.is_empty(), "Back on a track")
	probe.configure({"music_volume": 0.0, "haptics": false})
	_check(probe.music_path.is_empty() and not probe.music_voices.any(func(voice: AudioStreamPlayer) -> bool: return voice.playing), "The Music setting silences it at once")
	probe.configure({"haptics": false})
	_check(not probe.music_path.is_empty(), "Music back on plays again")
	probe.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false})
	_check(probe.music_path.is_empty() and not probe.music_voices.any(func(voice: AudioStreamPlayer) -> bool: return voice.playing), "Sound off silences music")
	probe.configure({"haptics": false})
	_check(not probe.music_path.is_empty(), "Music is on unless the save says otherwise")
	probe.set_backgrounded(true)
	_check(probe.music_path.is_empty() and not probe.music_voices.any(func(voice: AudioStreamPlayer) -> bool: return voice.playing), "Backgrounded silences music")
	probe.set_backgrounded(false)
	probe.set_covered(true, false)
	_check(probe.music_path == dir + "a-walk.ogg" and probe._music_voice.playing, "A cover with no music of its own (a menu) keeps the music going")
	probe.set_covered(true)
	_check(probe.music_path.is_empty(), "A cover that plays its own music (a level, a replay) steps this one aside")
	probe.set_covered(false)
	_check(probe.music_path == dir + "a-walk.ogg", "Uncovered, the same track is back")
	var held := probe._music_voice
	world.free()
	probe.listen_to(null, "")
	_check(probe.music_path == dir + "a-walk.ogg" and probe._music_voice == held, "Pause or waiting (no new place, no world) keeps the level track without restarting")
	probe.clear_turn()
	_check(probe.music_path == dir + "a-walk.ogg" and probe._music_voice == held, "A screen with no place or world plays the last place's music")
	probe.listen_to(null, "home")
	_check(probe.music_path == dir + "home.ogg", "Home with no world plays home")
	var home_voice := probe._music_voice
	probe.set_covered(true, false)
	probe.listen_to(null, "")
	_check(probe.music_path == dir + "home.ogg" and probe._music_voice == home_voice, "Menus after Home keep home playing, not restarting")
	probe.set_covered(false)
	probe.set_backgrounded(true)
	_check(probe.music_path.is_empty(), "The background silences music with no world")
	probe.set_backgrounded(false)
	probe.configure({"music_volume": 0.0, "haptics": false})
	_check(probe.music_path.is_empty(), "Music off silences it with no world")
	probe.configure({"haptics": false})
	world = FakeWorld.new()
	root.add_child(world)
	probe.listen_to(world, "home")
	probe.begin_turn("a-walk@2", "s")
	probe.clear_turn()
	_check(probe.music_path == dir + "home.ogg", "Leaving a turn goes back to Home's track")
	_check_music_rests(probe, world, have)

## A track plays once, rests, then plays from the next section; every start fades in.
func _check_music_rests(probe: Soundscape, world: Node3D, have: Dictionary) -> void:
	var dir := Soundscape.MUSIC_DIR
	var sections: Array = SoundCues.MUSIC_SECTIONS["home"]
	_check(ResourceLoader.exists(dir + "home.ogg") and load(dir + "home.ogg") is AudioStreamOggVorbis and not (load(dir + "home.ogg") as AudioStreamOggVorbis).loop, "home.ogg exists, loads and is imported with loop off")
	_check(Soundscape._sections_of(dir + "new-level.ogg") == [0.0] and sections.size() > 1 and sections[0] == 0.0, "A track with no section data starts at 0 only; Home has several")
	var voice: AudioStreamPlayer = probe._music_voice
	var track := voice.stream
	_check(not ("loop" in track and track.loop) and not (track is AudioStreamWAV and track.loop_mode != AudioStreamWAV.LOOP_DISABLED), "The track does not loop")
	_check(probe._music_section == 0 and is_equal_approx(voice.volume_db, Soundscape.SILENT_DB) and voice.has_meta("fade"), "The first start is section 0 and fades in from silence")
	# The track ends: a gap of 30 to 90 s starts (default picker), nothing else plays.
	probe._on_music_finished(voice)
	var left := probe._music_gap.time_left
	_check(not probe._music_gap.is_stopped() and left >= SoundCues.MUSIC_GAP_MIN - 0.01 and left <= SoundCues.MUSIC_GAP_MAX + 0.01, "The finish starts a gap within 30 to 90 s")
	var picks := []
	for i in range(40): picks.append(probe._pick_music_gap())
	_check(picks.all(func(g: float) -> bool: return g >= 30.0 and g <= 90.0) and picks.min() != picks.max(), "Gaps are random within the range")
	# An older voice finishing mid-crossfade does not start a gap.
	probe._music_gap.stop()
	var other: AudioStreamPlayer = probe.music_voices[1 if voice == probe.music_voices[0] else 0]
	probe._on_music_finished(other)
	_check(probe._music_gap.is_stopped(), "Only the sounding voice's finish starts a gap")
	# Gap end: next section, fades in from silence, wraps after the last one.
	probe.music_gap_picker = func() -> float: return 42.0
	for step in range(1, sections.size() + 1):
		probe._on_music_finished(probe._music_voice)
		_check(is_equal_approx(probe._music_gap.time_left, 42.0), "The injected gap length is used")
		probe._music_gap.stop()
		probe._on_music_gap_due()
		_check(probe._music_section == step % sections.size() and is_equal_approx(probe._music_voice.volume_db, Soundscape.SILENT_DB) and probe._music_voice.playing, "Gap %d ends at section %d and fades in" % [step, step % sections.size()])
	# A place change cancels a pending gap and starts the new track at once, from its start.
	probe._on_music_finished(probe._music_voice)
	have[dir + "a-walk.ogg"] = true
	probe.begin_turn("a-walk@2", "s")
	_check(probe._music_gap.is_stopped() and probe.music_path == dir + "a-walk.ogg" and probe._music_voice.playing and probe._music_section == 0 and is_equal_approx(probe._music_voice.volume_db, Soundscape.SILENT_DB), "A place change cancels the gap and starts the new track at once, fading in")
	# Hush stops the gap clock; music back resumes at the track's next section.
	probe.clear_turn()
	_check(probe.music_path == dir + "home.ogg" and probe._music_section == 0, "Back at Home from another place starts at 0")
	probe._on_music_finished(probe._music_voice)
	probe.set_backgrounded(true)
	_check(probe._music_gap.is_stopped(), "Hush stops the gap timer")
	probe.set_backgrounded(false)
	_check(probe._music_voice.playing and probe._music_section == 1 and is_equal_approx(probe._music_voice.volume_db, Soundscape.SILENT_DB), "The same track after a hush starts at its next section, fading in")
	probe.configure({"music_volume": 0.0, "haptics": false})
	probe.configure({"haptics": false})
	_check(probe._music_section == 2, "Music off and on again also resumes at the next section")
	_check_two_tracks(probe, have)
	_check_scene_music(probe, world)

## An ending scene has its level's track: a rest is cut short, and a screen with
## no place yet (a finished chapter reopened) takes the scene's chapter.
func _check_scene_music(probe: Soundscape, world: Node3D) -> void:
	var dir := Soundscape.MUSIC_DIR
	probe._on_music_finished(probe._music_voice)
	var due := probe._next_section(probe.music_path)
	probe.start_scene_music("a-walk@2")
	_check(probe._music_gap.is_stopped() and probe.music_path == dir + "home.ogg" and probe._music_voice.playing and probe._music_section == due, "An ending during a rest brings the place's track back at once, at its next section")
	probe.listen_to(world, "")
	probe.start_scene_music("a-walk@2")
	_check(probe.place() == "a-walk@2" and probe.music_path == dir + "a-walk.ogg" and probe._music_voice.playing, "An ending on a screen with no place plays its level's track")
	# A rewatch: steps and hops count from the scene's start, so each play sounds the same.
	var heard := func() -> Array:
		probe.restart_steps()
		for i in range(3): probe.play_footstep("p0")
		probe.play_hop("p0", SoundCues.HOPS.keys()[0])
		return [probe._ordinals.duplicate(), probe._step_detunes.duplicate()]
	probe.play_footstep("p0")
	_check(heard.call() == heard.call(), "An ending's steps and hops sound the same on every rewatch")

## Places the owner picked one track for: it comes back after each rest.
const ONE_TRACK := ["pip-school"]

## A place with a second track (<name>-2.ogg) switches tracks after every rest,
## each track carrying on from its own next section.
func _check_two_tracks(probe: Soundscape, have: Dictionary) -> void:
	var dir := Soundscape.MUSIC_DIR
	var home := dir + "home.ogg"
	var second := dir + "home-2.ogg"
	_check(Soundscape.partner_of(home) == second and Soundscape.partner_of(second) == home, "The first and second tracks are each other's partner")
	_check(Soundscape._sections_of(second) == SoundCues.MUSIC_SECTIONS["home"], "The second track shares its place's section times")
	var missing := SoundCues.MUSIC_SECTIONS.keys().filter(func(place: String) -> bool: return place not in ONE_TRACK and Soundscape.downloaded_track(dir + place + "-2.ogg").is_empty() and not (ResourceLoader.exists(dir + place + "-2.ogg") and load(dir + place + "-2.ogg") is AudioStreamOggVorbis and not (load(dir + place + "-2.ogg") as AudioStreamOggVorbis).loop))
	_check(missing.is_empty(), "Every place with music has a second track, imported with loop off (missing: %s)" % [missing])
	have[second] = true
	var starts := []
	for i in range(4):
		probe._on_music_finished(probe._music_voice)
		probe._music_gap.stop()
		probe._on_music_gap_due()
		starts.append([probe._music_section_path, probe._music_section])
	_check(starts == [[second, 0], [home, 3], [second, 1], [home, 4]], "After each rest the other track plays, each from its own next section (%s)" % [starts])
	probe._on_music_finished(probe._music_voice)
	probe._music_gap.stop()
	probe._on_music_gap_due()
	probe.set_backgrounded(true)
	probe.set_backgrounded(false)
	_check(probe._music_section_path == second and probe._music_section == 3 and probe.music_path == home, "A hush resumes the track last heard at its next section")
	have.erase(second)
	for i in range(2):
		probe._on_music_finished(probe._music_voice)
		probe._music_gap.stop()
		probe._on_music_gap_due()
	_check(probe._music_section_path == home and probe._music_section == 1, "With no second track the one track plays on from its next section")

func _run() -> void:
	var sound := Probe.new()
	sound.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics":true})
	root.add_child(sound)
	await process_frame
	_check(not sound.ambience.playing,"Saved mute is respected before the audio node enters the tree")
	sound.play_footstep()
	_check(sound.next_step==0,"Saved mute also suppresses walking sounds")
	sound.play_reunion()
	_check(not sound.reunion_voice.playing,"Saved mute suppresses reunion sound")
	_check(is_equal_approx(sound.REUNION.get_length(),0.65),"Reunion uses the single approved greeting, not the repeated audition")
	var bed := sound.ambience.stream as AudioStreamWAV
	_check(bed.loop_end==roundi(bed.get_length()*bed.mix_rate),"Imported compressed audio loops across its full duration")
	_check(bed.loop_end>=bed.mix_rate*15,"The ambient loop is not truncated to encoded-byte length")
	sound.consume_events(["seed_caught"],true)
	_check(sound.next_voice==0 and sound.pulses==[35],"Haptic catch feedback works independently of sound mute")
	sound.pulses.clear()
	sound.configure({"haptics":false})
	_check(sound.ambience.playing,"Enabling sound starts ambience")
	sound.play_reunion()
	_check(sound.reunion_voice.playing and sound.pulses.is_empty(),"Reunion plays independently without adding vibration")
	sound.play_footstep()
	var first_step: AudioStream = sound.step_voices[0].stream
	sound.play_footstep()
	_check(sound.next_step == 2 and sound.step_voices[0].playing and sound.step_voices[1].playing, "Simultaneous player and ghost contacts remain independently audible")
	_check(sound.step_voices[1].stream == first_step, "Overlapping contacts keep one ground sound")
	sound.play_footstep()
	_check(sound.next_step == 3 and sound.step_voices.size() == 3 and sound.step_voices[2].playing and sound.step_voices[2].stream == first_step, "The third contact is not rate-limited or coalesced")
	_check(absf(sound.step_voices[0].volume_db - Soundscape.STEP_DB) <= Soundscape.STEP_JITTER_DB + 0.001 and Soundscape.STEP_DB == -23.0 and sound.step_voices[0].stream.get_length() <= 0.11, "The original overlapping mix uses the short revised clips")
	sound.consume_events(["seed_caught","island_bloomed"],true)
	_check(sound.next_voice==2 and sound.pulses.is_empty(),"Disabling haptics leaves audible gameplay feedback enabled")
	sound.haptic(22, 0.35)
	_check(sound.pulses.is_empty(),"A big change never buzzes with Haptics off")
	sound.configure({"haptics":true})
	sound.haptic(22, 0.35)
	_check(sound.pulses==[22],"A big change buzzes once with Haptics on")
	sound.pulses.clear()
	sound.consume_events(["seed_caught","island_bloomed"],false)
	_check(sound.next_voice==4 and sound.pulses.is_empty(),"Replay events play sound without vibrating the device")
	sound.set_backgrounded(true)
	_check(not sound.reunion_voice.playing,"Backgrounding stops an in-flight reunion")
	sound.play_reunion()
	_check(not sound.reunion_voice.playing,"Background suppresses new reunion audio")
	_check(not sound.ambience.playing,"Backgrounding stops ambience")
	var all_stopped := true
	for voice in sound.voices:
		all_stopped=all_stopped and not voice.playing
	_check(all_stopped,"Backgrounding stops in-flight effects")
	sound.play_footstep()
	_check(sound.next_step==3 and not sound.step_voices[0].playing and not sound.step_voices[1].playing and not sound.step_voices[2].playing,"Backgrounding stops and suppresses every overlapping walking sound")
	var before := sound.next_voice
	sound.consume_events(["seed_caught","island_bloomed"],true)
	_check(sound.next_voice==before and sound.pulses.is_empty(),"Background events cause neither audio nor vibration")
	sound.set_backgrounded(false)
	_check(sound.ambience.playing,"Returning foreground resumes allowed ambience")
	sound.play_reunion()
	_check(sound.reunion_voice.playing,"A new foreground reunion plays immediately")
	sound.stop_reunion()
	_check(not sound.reunion_voice.playing and sound.ambience.playing,"Pausing a reunion leaves the ambience preference alone")
	sound.play_reunion()
	sound.play_footstep()
	_check(sound.next_step == 4, "Returning foreground permits a new contact immediately")
	sound.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics":false})
	_check(not sound.reunion_voice.playing,"Turning sound off stops an in-flight reunion")
	sound.set_backgrounded(true)
	sound.set_backgrounded(false)
	_check(not sound.ambience.playing,"Returning foreground preserves the saved mute setting")
	sound.consume_events(["unknown_event"],true)
	_check(sound.next_voice==before and sound.pulses.is_empty(),"Unrecognized simulation events remain silent")
	_variation()
	_check_cue_table()
	_check_long_voice_and_cap()
	_check_busy_ticks()
	_check_call_picks()
	await _check_calls()
	await _check_loops()
	_check_reduced_motion()
	await _check_bridge_at_rest()
	await _check_fixed_cues()
	await _check_button_ticks()
	await _check_covered()
	await _check_directional()
	await _check_mix()
	_check_music()
	_check_ambience_levels()
	_check_records()
	_check_music_moments()
	sound.queue_free()
	await process_frame
	# Let the audio thread consume its queued stop commands before shutting down.
	await create_timer(0.15).timeout
	print("AFTER YOU SOUNDSCAPE: %d checks, %d failures" % [checks,failures])
	quit(1 if failures>0 else 0)
