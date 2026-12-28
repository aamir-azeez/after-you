extends SceneTree

const Surfaces = preload("res://presentation/kit/surfaces.gd")
const SoundCues = preload("res://services/sound_cues.gd")

## What a foot has to carry above this pitch (Hz) to be heard on a phone or laptop speaker, which lose
## everything below it. The original footstep sat at about -52 dB there once played; each ground must
## come within this many dB of it (the thumps of the first surface set were 8 to 11 dB under).
const AUDIBLE_HZ := 300.0
const ORIGINAL_DB := -52.0
const SLACK_DB := 3.0
## The takes of one hop kind may differ by this much above AUDIBLE_HZ.
const PAIR_DB := 1.5
## How many takes a hop kind has; every other kind has two.
const HOP_TAKES := {"space": 3}

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_clips()
	_hop_clips()
	await _walk()
	print("GRASS STEPS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Every ground's step clips exist, are not silent, and carry enough above AUDIBLE_HZ at the level they play at.
func _clips() -> void:
	for surface: String in ["wood", "stone", "grass", "sand"]:
		var surfaces: Dictionary = SoundCues.STEP_SURFACES
		_check(surfaces.has(surface), "A step sound for %s" % surface)
		_heard(surfaces[surface], 4, surface + " step")

func _heard(take_set: Dictionary, takes: int, label: String) -> void:
	_check(take_set.clips.size() == takes, "%d takes for the %s" % [takes, label])
	for clip: AudioStreamWAV in take_set.clips:
		_check(clip != null and clip.get_length() > 0.05, "The %s clip has a body" % label)
		var level := _audible_db(clip) + float(take_set.db)
		_check(level >= ORIGINAL_DB - SLACK_DB, "The %s is heard on a small speaker: %.1f dB above %d Hz, the old footstep %.0f" % [label, level, int(AUDIBLE_HZ), ORIGINAL_DB])

## The RMS (dB) of a clip's 16-bit samples after a one-pole high-pass at AUDIBLE_HZ.
## Measures the source samples: the imported clip is QOA-compressed, so its `data` is an encoded
## bitstream, not 16-bit PCM.
func _audible_db(clip: AudioStreamWAV) -> float:
	var source := AudioStreamWAV.load_from_file(clip.resource_path, {"compress/mode": 0})
	var data := source.data
	var rc := 1.0 / (TAU * AUDIBLE_HZ)
	var dt := 1.0 / float(source.mix_rate)
	var alpha := rc / (rc + dt)
	var previous_in := 0.0
	var previous_out := 0.0
	var total := 0.0
	var count := data.size() / 2
	for i in range(count):
		var x := float(data.decode_s16(i * 2)) / 32768.0
		var y := alpha * (previous_out + x - previous_in)
		previous_in = x
		previous_out = y
		total += y * y
	return 10.0 * log(maxf(total / maxf(float(count), 1.0), 1e-12)) / log(10.0)

## The hop landings too: real, non-silent takes that carry enough above AUDIBLE_HZ, a little over the
## quietest footstep (a landing is heard over a stride), and the takes of a kind within PAIR_DB.
func _hop_clips() -> void:
	var hops: Dictionary = SoundCues.HOPS
	var quietest_step := 0.0
	for surface: String in SoundCues.STEP_SURFACES:
		for clip: AudioStreamWAV in SoundCues.STEP_SURFACES[surface].clips:
			quietest_step = minf(quietest_step, _audible_db(clip) + float(SoundCues.STEP_SURFACES[surface].db))
	for kind: String in hops:
		_heard(hops[kind], int(HOP_TAKES.get(kind, 2)), kind + " hop")
		var levels: Array = hops[kind].clips.map(func(c: AudioStreamWAV) -> float: return _audible_db(c) + float(hops[kind].db))
		_check(levels.max() - levels.min() <= PAIR_DB, "The %s hop's takes are even: %.1f to %.1f dB" % [kind, levels.min(), levels.max()])
		for level: float in levels:
			_check(level >= quietest_step, "The %s hop (%.1f dB) is not under the quietest footstep (%.1f dB)" % [kind, level, quietest_step])

## Walking First Steps' grass: the world emits the grass step, and the soundscape plays one of its takes.
func _walk() -> void:
	var path := "user://grass-steps-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	# Loaded here, not preloaded: the chapter screen reaches back into the cue table.
	var Chapter: GDScript = load("res://cooperative_preview.gd")
	var Journey: GDScript = load("res://services/relay_journey.gd")
	var Retained: GDScript = load("res://tests/retained_chapter_fixture.gd")
	var key: String = (load("res://services/chapter_registry.gd") as GDScript).FIRST_STEPS
	var screen: Node3D = Chapter.new()
	screen.chapter_key = key
	_check(Retained.seed(path, key), "Retained walking fixtures load")
	var journal: RefCounted = Journey.new(path, null, key)
	journal.load_data()
	_check(journal.accept_recording(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/first-steps-v2-a-little-lift-a.json"))), "A source recording is accepted")
	screen.journey = journal
	screen.settings = {"haptics": false, "reduced_motion": false}
	root.add_child(screen)
	screen.set_physics_process(false)
	screen.world.set_process(false)
	var deadline := Time.get_ticks_msec() + 30000
	while screen.mode == "loading" and Time.get_ticks_msec() < deadline: await process_frame
	screen.set_process(false)
	screen._begin()
	var heard: Array = []
	screen.world.footstep.connect(func(_who: String, surface: String): heard.append(surface))
	var sound: Node = screen.soundscape
	var grass: Array = SoundCues.STEP_SURFACES.grass.clips
	for actor: Node3D in screen.world.actors.values():
		if actor.visible: actor.advance_motion(Vector3(0.42, 0, 0), 0.175, false)
	_check(heard == ["grass", "grass"], "Both pips on First Steps' meadow step on grass: %s" % [heard])
	_check(sound.step_voices[0].playing and grass.has(sound.step_voices[0].stream) and grass.has(sound.step_voices[1].stream), "The soundscape plays grass takes for them")
	# A step on no registered ground (a bridge or planks) is a wood step, never the louder generic footstep.
	heard.clear()
	for actor: Node3D in screen.world.actors.values():
		if actor.visible:
			actor.global_position = Vector3(500, 40, 500)
			actor.advance_motion(Vector3(0.42, 0, 0), 0.175, false)
	_check(not heard.is_empty() and heard.all(func(surface: String) -> bool: return surface == "wood"), "A step on a crossing is heard as wood: %s" % [heard])
	# A hop landing (each kind, as the stone hops and an ending's floors name them) plays one of its takes.
	var before: int = sound.next_step
	for kind: String in SoundCues.HOPS:
		for actor: Node3D in screen.world.actors.values():
			if actor.visible:
				actor.hop_landed.emit(kind)
				var slot: Node =sound.step_voices[(sound.next_step - 1) % sound.step_voices.size()]
				_check(slot.playing and SoundCues.HOPS[kind].clips.has(slot.stream), "A %s hop landing plays its own take" % kind)
	_check(sound.next_step > before, "Hopping fires hop cues")
	var wood := Node3D.new()
	root.add_child(wood)
	Surfaces.build({"id": "t", "rect_cm": [0, 0, 400, 400]}, "timber", wood)
	_check(Surfaces.step_at(root.get_tree().get_nodes_in_group(&"contact_ground").filter(func(g: Node) -> bool: return wood.is_ancestor_of(g)), Vector3(2, 0, 2)) == "wood", "A timber floor is heard as wood")
	screen.queue_free()
	wood.queue_free()
	await process_frame
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
