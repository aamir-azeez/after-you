extends SceneTree
## The one distance falloff (services/sound_falloff.gd, SoundCues.PLACE): its ranges, that
## every level's place sounds name one, place loops fading and stopping as the listener
## moves, stage limits, the ears' own pip, and the sounds that are never placed. Time is
## stepped by hand: the soundscape's clock is set and its frames are called directly.

const Soundscape = preload("res://services/soundscape.gd")
const SoundFalloff = preload("res://services/sound_falloff.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const AudioMix = preload("res://services/audio_mix.gd")
const Registry = preload("res://services/chapter_registry.gd")
const DressingCatalog = preload("res://content/dressing/catalog.gd")
const Props = preload("res://presentation/kit/props.gd")

## The stamp keeper's own row, as he will sit in content/dressing/the_falls.gd (his prop
## kind and spot are his to set) and in SoundCues.EMITTERS. Only this test has him yet.
const KEEPER := "stamp_keeper"
const KEEPER_SOUND := {"clip": preload("res://tests/fixtures/stamp_keeper_hum.wav"), "db": -16.0, "reach": "landmark"}
const KEEPER_PROP := {"kind": "stamp_keeper", "sound": "stamp_keeper", "stages": ["the-last-stones"]}

## The Falls with one dressing prop that names the keeper's sound, as his row will.
class KeeperFalls:
	extends "res://presentation/the_falls_world.gd"
	func _load_dressing() -> void:
		super()
		var with_him: Dictionary = dressing.duplicate(true)
		with_him.props["*"] = with_him.props.get("*", []) + [{"kind": "crate", "at": [0, 0], "sound": "stamp_keeper"}]
		dressing = with_him

class Probe:
	extends "res://services/soundscape.gd"
	var clock := 0
	func _now_msec() -> int:
		return clock

## An island camera, places by anchor, place sounds, a stage and ears to move about.
class FakeWorld:
	extends Node3D
	var camera: Camera3D
	var points := {}
	var places: Array = []
	var stage := ""
	var ears := Vector3.ZERO
	var own := ""
	func _ready() -> void:
		camera = Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 14.4
		camera.position = Vector3(0, 13, 15)
		add_child(camera)
		camera.look_at(Vector3.ZERO)
	func sound_point(anchor: String) -> Variant:
		return points.get(anchor)
	func sound_emitters() -> Array:
		return places
	func sound_stage() -> String:
		return stage
	func sound_ears() -> Variant:
		return ears
	func sound_is_own(anchor: String) -> bool:
		return anchor == own

## A FakeWorld that says when a place sound comes, as island_world.gd does.
class TellingWorld:
	extends FakeWorld
	signal sound_places_changed
	func has_sound_places() -> bool:
		return not places.is_empty()

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	print("FAIL: " + what)

func _run() -> void:
	await process_frame
	_check_ranges()
	_check_levels()
	await _check_loops()
	await _check_one_shots()
	await _check_falls_world()
	AudioMix.reset()
	print("AFTER YOU SOUND FALLOFF: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check_ranges() -> void:
	_check(SoundFalloff.problems().is_empty(), "Ranges, cues, motions and place sounds are whole: %s" % [SoundFalloff.problems()])
	for name: String in SoundCues.PLACE.ranges:
		var spec: Dictionary = SoundCues.PLACE.ranges[name]
		var last := SoundFalloff.db(name, 0.0)
		var steady := last == 0.0 and SoundFalloff.db(name, spec.near) == 0.0
		for step in range(1, 601):
			var now := SoundFalloff.db(name, step * 0.1)
			# Never louder farther off, and no jump: 10 cm moves the loudness under 3% of full.
			steady = steady and now <= last and db_to_linear(last) - db_to_linear(now) < 0.03
			last = now
		_check(steady, "Range %s only gets quieter, without a step" % name)
		_check(is_equal_approx(SoundFalloff.db(name, spec.far), spec.db), "Range %s is at its far level at its far distance" % name)
		if SoundFalloff.held(name): _check(SoundFalloff.db(name, 500.0) >= -6.0, "Range %s never drops more than 6 dB: a sound needed stays heard" % name)
		else: _check(SoundFalloff.db(name, spec.far + spec.tail) == SoundFalloff.SILENT, "Range %s ends in silence" % name)

## Problems with one level's dressing: every prop that sounds names a place sound that has
## a range, and any stages it keeps to are the level's.
static func dressing_problems(key: String, dressing: Dictionary, stages: Array, table: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var props: Dictionary = dressing.get("props", {})
	for stage: String in props:
		for spec: Dictionary in Props.expand(props[stage]):
			var sound := str(spec.get("sound", ""))
			if sound.is_empty(): continue
			if not table.has(sound) or not SoundFalloff.has_range(str(table[sound].get("reach", ""))): found.append("%s places %s without a range" % [key, sound])
			for only: Variant in spec.get("stages", []):
				if not only in stages: found.append("%s keeps %s to a stage it does not have: %s" % [key, sound, only])
	return found

func _check_levels() -> void:
	var seen := 0
	for key: String in Registry.keys():
		var stages: Array = Registry.definition(key).get("stages", []).map(func(stage: Dictionary) -> String: return str(stage.id))
		var found := dressing_problems(key, DressingCatalog.for_key(key), stages, SoundCues.EMITTERS)
		_check(found.is_empty(), str(found))
		seen += 1
	_check(seen > 10, "Every registered level was read")
	var bad := {"props": {"*": [{"kind": "crate", "at": [0, 0], "sound": "nothing"}, KEEPER_PROP.merged({"at": [0, 0]})]}}
	_check(dressing_problems("x", bad, ["one"], {KEEPER: KEEPER_SOUND}).size() == 2, "A place sound with no range, or a stage that is not there, is caught")
	_check(not SoundFalloff.emitter_problems("x", {"clip": KEEPER_SOUND.clip, "db": -3.0}).is_empty(), "A place sound with no range is a problem")
	var falls := Registry.definition("the-falls@1")
	var with_keeper := {"props": {"*": [KEEPER_PROP.merged({"at": [0, 0]})]}}
	var table := SoundCues.EMITTERS.merged({KEEPER: KEEPER_SOUND})
	_check(dressing_problems("the-falls@1", with_keeper, falls.stages.map(func(stage: Dictionary) -> String: return str(stage.id)), table).is_empty() and SoundFalloff.emitter_problems(KEEPER, KEEPER_SOUND).is_empty(), "The keeper's row is whole")

func _setup() -> Array:
	AudioMix.reset()
	var world := FakeWorld.new()
	root.add_child(world)
	var probe := Probe.new()
	probe.emitter_table[KEEPER] = KEEPER_SOUND
	root.add_child(probe)
	probe.listen_to(world)
	return [probe, world]

## `seconds` of rendered frames at 60 a second, with a distance check every tenth of one.
## Answers the biggest change of any voice's loudness (of full scale) in one frame.
func _run_for(probe: Probe, seconds: float) -> float:
	var worst := 0.0
	var before := _levels(probe)
	for frame in range(int(seconds * 60.0)):
		probe.clock += 17
		if frame % 6 == 0: probe._sync_places()
		probe._process(1.0 / 60.0)
		var after := _levels(probe)
		for index in range(after.size()): worst = maxf(worst, absf(after[index] - before[index]))
		before = after
	return worst

static func _levels(probe: Probe) -> Array:
	return probe.place_voices.map(func(voice: AudioStreamPlayer) -> float: return db_to_linear(voice.volume_db) if voice.playing else 0.0)

static func _voice(probe: Probe, sound: String) -> AudioStreamPlayer:
	var index := probe._place_names.find(sound)
	return probe.place_voices[index] if index >= 0 else null

static func _playing(probe: Probe) -> int:
	return probe.place_voices.filter(func(voice: AudioStreamPlayer) -> bool: return voice.playing).size()

func _check_loops() -> void:
	var made := _setup()
	var probe: Probe = made[0]
	var world: FakeWorld = made[1]
	var spec := KEEPER_SOUND
	var reach: Dictionary = SoundCues.PLACE.ranges[spec.reach]
	world.places = [{"sound": KEEPER, "at": Vector3.ZERO, "stages": KEEPER_PROP.stages}]
	world.stage = "behind-the-falls"
	_run_for(probe, 1.0)
	_check(_playing(probe) == 0 and not probe.is_processing(), "The keeper is silent, and costs no frames, outside his stage")
	world.stage = "the-last-stones"
	world.ears = Vector3(0, 0, reach.far + reach.tail + 1.0)
	_run_for(probe, 1.0)
	_check(_playing(probe) == 0 and not probe.is_processing(), "Out of range in his stage, no voice plays")
	world.ears = Vector3(0, 0, reach.far + reach.tail - 0.01)
	_run_for(probe, 0.5)
	_check(_playing(probe) == 0 and not probe.is_processing(), "At the very edge of the range no voice starts and stops over and over")
	# Walking in: faint first, louder all the way, no frame jumping.
	var heard: Array[float] = []
	var worst := 0.0
	var walked := float(reach.far) + float(reach.tail) + 1.0
	while walked > 0.0:
		walked -= 0.5
		world.ears = Vector3(0, 0, maxf(walked, 0.0))
		worst = maxf(worst, _run_for(probe, 0.2))
		var voice := _voice(probe, KEEPER)
		heard.append(db_to_linear(voice.volume_db) if voice != null and voice.playing else 0.0)
	var rising := true
	for index in range(1, heard.size()): rising = rising and heard[index] >= heard[index - 1] - 0.0001
	_check(rising and heard[0] == 0.0 and is_equal_approx(linear_to_db(heard[-1]), float(spec.db)), "He is faint from far off and louder as you get closer, to his full level")
	_check(worst < db_to_linear(spec.db) * 0.1, "No frame steps his level by a tenth: no clicks (%f)" % worst)
	var voice := _voice(probe, KEEPER)
	_check(str(voice.bus).begins_with("Sfx") and str(voice.bus) == AudioMix.bus_for(AudioMix.pan_step(0.0), false), "Beside him he plays clear, in the middle, under the Sound slider")
	# Pan and muffling.
	world.ears = Vector3(8, 0, float(reach.dull) + 1.0)
	_run_for(probe, 0.3)
	_check(str(voice.bus).begins_with(AudioMix.FAR_PREFIX), "Far off he is muffled")
	# Walking away: fades out, then stops.
	world.ears = Vector3(0, 0, reach.far + reach.tail + 2.0)
	worst = _run_for(probe, 1.0)
	_check(_playing(probe) == 0 and not probe.is_processing() and worst < db_to_linear(spec.db) * 0.1, "Walking off he fades to nothing and his voice stops (%f)" % worst)
	# The loop runs on the clock: it comes back where it would have been.
	world.ears = Vector3.ZERO
	probe.clock = 23000
	var at := probe.loop_position(KEEPER)
	_check(is_equal_approx(at, fposmod(23.0, spec.clip.get_length())), "His loop stands where the clock says, heard or not")
	_run_for(probe, 0.5)
	# Covered (a screen over the world): stops at once, and comes back.
	probe.set_covered(true)
	_check(_playing(probe) == 0, "A screen over the world stops him")
	probe.set_covered(false)
	_run_for(probe, 0.5)
	_check(_playing(probe) == 1, "And he is back after it")
	# A new turn in another stage silences him.
	world.stage = "the-old-mill"
	_run_for(probe, 1.0)
	_check(_playing(probe) == 0, "Another stage: silent again")
	# Three voices for the loudest, one a sound at its nearest place; the Sound slider.
	for name: String in ["near", "next", "third", "far"]: probe.emitter_table[name] = KEEPER_SOUND
	world.places = [
		{"sound": "near", "at": Vector3(1, 0, 0), "stages": []}, {"sound": "near", "at": Vector3(90, 0, 0), "stages": []},
		{"sound": "next", "at": Vector3(0, 0, 10), "stages": []}, {"sound": "third", "at": Vector3(14, 0, 0), "stages": []},
		{"sound": "far", "at": Vector3(25, 0, 0), "stages": []}]
	_run_for(probe, 1.0)
	_check(_playing(probe) == 3 and _voice(probe, "far") == null and _voice(probe, "near") != null, "Only the %d loudest place sounds loop" % probe.place_voices.size())
	AudioMix.set_volumes(1.0, 0.0, 1.0)
	probe._sync_places()
	_check(_playing(probe) == 0, "The Sound slider at 0 stops them")
	AudioMix.reset()
	for node: Node in made: node.queue_free()
	await process_frame
	await _check_no_places()

## A world with no place sound is not looked at again until it says one has come.
func _check_no_places() -> void:
	var world := TellingWorld.new()
	root.add_child(world)
	var probe := Probe.new()
	probe.emitter_table[KEEPER] = KEEPER_SOUND
	root.add_child(probe)
	probe.listen_to(world)
	_check(probe._place_check.is_stopped(), "Nothing to place, nothing to check on a timer")
	world.places = [{"sound": KEEPER, "at": Vector3.ZERO, "stages": []}]
	world.sound_places_changed.emit()
	_check(not probe._place_check.is_stopped() and _voice(probe, KEEPER) != null, "A place sound that comes later is heard and watched")
	probe.listen_to(null)
	_check(not world.sound_places_changed.is_connected(probe._sync_places), "A world left behind is let go")
	probe.queue_free()
	world.queue_free()
	await process_frame

func _check_one_shots() -> void:
	var made := _setup()
	var probe: Probe = made[0]
	var world: FakeWorld = made[1]
	world.points = {"spirit:a": Vector3(14, 0, 0), "spirit:b": Vector3.ZERO, "control:l": Vector3(0, 0, 40), "bridge:x": Vector3(0, 0, 40), "pad:p": Vector3(14, 0, 0), "swing:s": Vector3(0, 0, 40)}
	world.own = "spirit:b"
	probe.begin_turn("the-falls@1", "foot-of-the-falls")
	var play := func(cue: String, source: String) -> AudioStreamPlayer:
		probe.consume_turn_events([cue], [source], false)
		var voice: AudioStreamPlayer = probe.long_voice if str(SoundCues.CUES[cue].get("voice", "")) == "long" else probe.voices[posmod(probe.next_voice - 1, probe.voices.size())]
		await process_frame
		return voice
	var own: AudioStreamPlayer = await play.call("seed_thrown", "b|seed_thrown")
	_check(str(own.bus) == AudioMix.SFX, "Your own pip's sounds are not placed")
	var friend: AudioStreamPlayer = await play.call("seed_thrown", "a|seed_thrown")
	_check(str(friend.bus) != AudioMix.SFX and str(friend.bus).begins_with("Sfx"), "Your friend's are")
	for clear: Array in [["goal_lit", "goal:lit|goal_lit"], ["flourish_stage", "a|stage_complete"], ["barrier_rattle", "rattle:g:a|rattle"], ["control_locked", "locked:l:a|locked"], ["bell_rung", "a|bell"]]:
		var voice: AudioStreamPlayer = await play.call(clear[0], clear[1])
		_check(str(voice.bus) == AudioMix.SFX, "%s is never placed" % clear[0])
	var lever: AudioStreamPlayer = await play.call("lever_pulled", "lever:l|lever:l")
	var full := float(Soundscape.CUE_DB) + float(SoundCues.CUES.lever_pulled.get("db", 0.0))
	_check(str(lever.bus).begins_with(AudioMix.FAR_PREFIX) and absf(lever.volume_db - full - float(SoundCues.PLACE.ranges.room.db)) <= 1.01, "A far lever is quieter by its range, muffled, and still heard")
	for swung: Array in [["winch_unwound", "swing_creak:s"], ["seed_thrown", "swing:s"], ["spirit_knocked", "knocked:s"]]:
		var source := Soundscape.event_source(swung[1], "b")
		_check(source == "b|" + str(swung[1]) and Soundscape.source_anchor(source) == "swing:s", "%s is heard from the swing, its identity unchanged" % swung[1])
		var far_swing: AudioStreamPlayer = await play.call(swung[0], source)
		_check(str(far_swing.bus).begins_with(AudioMix.FAR_PREFIX), "A far swing is muffled: %s" % swung[1])
	world.own = "swing:s"
	var in_lane: AudioStreamPlayer = await play.call("seed_thrown", "b|swing:s")
	_check(str(in_lane.bus) == AudioMix.SFX, "Standing in its lane, the swing is not placed")
	var pad: AudioStreamPlayer = await play.call("pad_pressed", "pad:p|pad:p")
	_check(str(pad.bus) != AudioMix.SFX, "A pad is heard from the pad")
	for node: Node in made: node.queue_free()
	await process_frame

## A real world: a dressing prop that names a sound is a place sound once however often the
## stage changes, and a pip standing in a swing's lane owns that swing.
func _check_falls_world() -> void:
	var definition := Registry.definition("the-falls@1")
	var world := KeeperFalls.new()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(2400, 1080)
	root.add_child(viewport)
	viewport.add_child(world)
	world.load_level(definition)
	world.show_stage(definition.stages[0])
	for frame in range(3): await process_frame
	for index in [1, 2, 0]:
		world.show_stage(definition.stages[index])
		for frame in range(3): await process_frame
		_check(world.sound_emitters().size() == 1 and world.sound_emitters()[0].sound == KEEPER, "Stage %d holds the prop's sound once: %s" % [index, world.sound_emitters()])
	_check(world.sound_stage() == str(definition.stages[0].id), "The world says which stage it shows")
	var slot: String = world.actors.keys()[0]
	world._active_player = slot
	world.new_pieces._in_lane = {"s": {slot: true}}
	_check(world.sound_is_own("swing:s") and not world.sound_is_own("swing:other"), "Only the swing whose lane your pip stands in is your own")
	world.queue_free()
	viewport.queue_free()
	await process_frame
