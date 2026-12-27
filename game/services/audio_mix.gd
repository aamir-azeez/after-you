extends Node
## The game's one mix: every bus and bus effect is built here, and the eases on
## them (muffle, doze, quiet, duck, hush, echo, the volume sliders) are driven here.
## Master <- Music, Ambience, Sfx, Ui; Sfx <- its pan buses (SfxPan0.., SfxFar0..)
## that placed cues play through. Numbers are SoundCues.MIX, PLACE and REVERBS.
##
## The state is shared by every Soundscape (the buses are the engine's, one set),
## so muffle and doze are requests by owner: the world is muffled while any owner
## asks, and an owner leaving (release) drops its requests. Every level is a pure
## function of the requests and the clock (apply), so an ease lands on the same
## value however often it is applied. Nothing here picks a clip or a pitch.

const LazyScripts = preload("res://services/lazy_scripts.gd")
const SoundCues = preload("res://services/sound_cues.gd")

const MUSIC := "Music"
const AMBIENCE := "Ambience"
const SFX := "Sfx"
const UI := "Ui"
## The buses a card muffles and a doze dulls; Ui (screen cues) stays clear.
const WORLD: Array[String] = [MUSIC, AMBIENCE, SFX]
const PAN_PREFIX := "SfxPan"
const FAR_PREFIX := "SfxFar"
const SILENT_DB := -80.0
## The three slider levels (Settings: Music volume, Sound volume, Background sounds).
const MUSIC_LEVEL := "music"
const SFX_LEVEL := "sound"
const AMBIENCE_LEVEL := "ambience"

## () -> seconds: the clock eases run on. Tests set a fake one.
static var clock: Callable
## Owners (instance ids) asking for the muffle, for the doze, and for no music and ambience at all.
static var _muffles := {}
static var _dozes := {}
static var _quiets := {}
## 0 to 1 eases: from, to, start, length (seconds).
static var _muffle := {"from": 0.0, "to": 0.0, "start": 0.0, "length": 0.0}
static var _doze := {"from": 0.0, "to": 0.0, "start": 0.0, "length": 0.0}
static var _quiet := {"from": 0.0, "to": 0.0, "start": 0.0, "length": 0.0}
## Dips with an attack, a hold and a release: level when struck, struck at, held until.
static var _duck := {"from": 0.0, "start": -INF, "until": -INF}
static var _hush := {"from": 0.0, "start": -INF, "until": -INF}
## Slider values, 0 to 1.
static var _volumes := {MUSIC_LEVEL: 1.0, SFX_LEVEL: 1.0, AMBIENCE_LEVEL: 1.0}
static var _reverb := ""
static var _driver: Node

## Builds the buses and their effects once; a bus already there (an older
## Music bus) is kept and given what it lacks.
static func ensure_buses() -> void:
	if AudioServer.get_bus_index(UI) >= 0 and AudioServer.get_bus_index(FAR_PREFIX + str(_pan_steps() - 1)) >= 0: return
	_master_effects()
	for bus in WORLD:
		var index := _bus(bus, "Master")
		if _effect(index, AudioEffectLowPassFilter) == null:
			AudioServer.add_bus_effect(index, AudioEffectLowPassFilter.new(), 0)
			AudioServer.set_bus_effect_enabled(index, 0, false)
	var sfx := AudioServer.get_bus_index(SFX)
	if _effect(sfx, AudioEffectReverb) == null:
		AudioServer.add_bus_effect(sfx, AudioEffectReverb.new())
		AudioServer.set_bus_effect_enabled(sfx, AudioServer.get_bus_effect_count(sfx) - 1, false)
	_bus(UI, "Master")
	var place: Dictionary = SoundCues.PLACE
	for step in range(_pan_steps()):
		var pan := pan_of(step)
		for far in [false, true]:
			var index := _bus(bus_for(step, far), SFX)
			if AudioServer.get_bus_effect_count(index) > 0: continue
			if far:
				var dull := AudioEffectLowPassFilter.new()
				dull.cutoff_hz = float(place.dull_hz)
				AudioServer.add_bus_effect(index, dull)
			var panner := AudioEffectPanner.new()
			panner.pan = pan
			AudioServer.add_bus_effect(index, panner)
			# The panner keeps the near side whole and adds the far side's share to it:
			# a mono sound gains 10 log10(1 + pan^2) dB of power; take it back.
			AudioServer.set_bus_volume_db(index, -10.0 * log(1.0 + pan * pan) / log(10.0))
	apply()

static func _master_effects() -> void:
	var spec: Dictionary = SoundCues.MIX.master
	if _effect(0, AudioEffectHardLimiter) != null: return
	var squeeze := AudioEffectCompressor.new()
	squeeze.threshold = float(spec.threshold_db)
	squeeze.ratio = float(spec.ratio)
	squeeze.attack_us = float(spec.attack_us)
	squeeze.release_ms = float(spec.release_ms)
	AudioServer.add_bus_effect(0, squeeze)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = float(spec.ceiling_db)
	AudioServer.add_bus_effect(0, limiter)

## The bus named `bus_name`, added sending to `send` when missing.
static func _bus(bus_name: String, send: String) -> int:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, send)
	return index

static func _effect(bus: int, kind: Variant) -> AudioEffect:
	if bus < 0: return null
	for slot in range(AudioServer.get_bus_effect_count(bus)):
		var effect := AudioServer.get_bus_effect(bus, slot)
		if is_instance_of(effect, kind): return effect
	return null

static func _slot(bus: int, kind: Variant) -> int:
	for slot in range(AudioServer.get_bus_effect_count(bus)):
		if is_instance_of(AudioServer.get_bus_effect(bus, slot), kind): return slot
	return -1

# --- Placing: pan steps across the screen ------------------------------------

static func _pan_steps() -> int:
	return maxi(1, int(SoundCues.PLACE.pan_steps))

## The pan of step `step`: PLACE.pan at the left edge to +PLACE.pan at the right.
static func pan_of(step: int) -> float:
	var steps := _pan_steps()
	return 0.0 if steps < 2 else lerpf(-float(SoundCues.PLACE.pan), float(SoundCues.PLACE.pan), float(step) / float(steps - 1))

## The step a sound `x` across the screen pans to (-1 left edge, 1 right edge, past it held at the edge).
static func pan_step(x: float) -> int:
	return roundi((clampf(x, -1.0, 1.0) + 1.0) * 0.5 * float(_pan_steps() - 1))

static func bus_for(step: int, far: bool) -> String:
	return (FAR_PREFIX if far else PAN_PREFIX) + str(step)

# --- Requests ------------------------------------------------------------------

static func _now() -> float:
	return float(clock.call()) if clock.is_valid() else Time.get_ticks_usec() / 1000000.0

## `who` asks for (or stops asking for) the world muffled under a card.
static func set_muffled(who: Object, on: bool) -> void:
	_request(_muffles, _muffle, who, on, SoundCues.MIX.muffle)

## `who`'s pip dozes (or wakes): the world goes gently dull.
static func set_dozing(who: Object, on: bool) -> void:
	_request(_dozes, _doze, who, on, SoundCues.MIX.doze)

## `who`'s moment has neither music nor ambience in it: they fade right out, and come back after it. Voices and cues stay.
static func set_quiet(who: Object, on: bool) -> void:
	_request(_quiets, _quiet, who, on, SoundCues.MIX.quiet)

static func quiet() -> bool:
	return not _quiets.is_empty()

static func muffled() -> bool:
	return not _muffles.is_empty()

static func dozing() -> bool:
	return not _dozes.is_empty()

## Drops every request `who` made (it leaves the tree).
static func release(who: Object) -> void:
	set_muffled(who, false)
	set_dozing(who, false)
	set_quiet(who, false)

static func _request(owners: Dictionary, ramp: Dictionary, who: Object, on: bool, spec: Dictionary) -> void:
	if who == null: return
	var id := who.get_instance_id()
	if on == owners.has(id): return
	if on: owners[id] = true
	else: owners.erase(id)
	var now := _now()
	var target := 0.0 if owners.is_empty() else 1.0
	if is_equal_approx(float(ramp.to), target): return
	var at := _eased(ramp, now)
	ramp.from = at
	ramp.to = target
	ramp.start = now
	ramp.length = float(spec["in" if target > at else "out"]) * absf(target - at)
	_wake()

## Music (and Ambience a little) dips under a reward or UI moment for `seconds`
## (MIX.duck.hold when not given), then comes back slowly.
static func duck(seconds: float = -1.0) -> void:
	var spec: Dictionary = SoundCues.MIX.duck
	_strike(_duck, spec, float(spec.hold) if seconds < 0.0 else seconds)

## The big finish starts: Music and Ambience dip, then swell back in.
static func hush() -> void:
	var spec: Dictionary = SoundCues.MIX.hush
	_strike(_hush, spec, float(spec.hold))

static func _strike(dip: Dictionary, spec: Dictionary, hold: float) -> void:
	var now := _now()
	var level := _dipped(dip, spec, now)
	dip.from = level
	dip.start = now
	dip.until = maxf(float(dip.until), now + float(spec.attack) * (1.0 - level) + maxf(hold, 0.0))
	_wake()

## Slider values, 0 to 1 each (Settings: Music, Sound, Ambience).
static func set_volumes(music: float, sound: float, ambience: float) -> void:
	_volumes = {MUSIC_LEVEL: clampf(music, 0.0, 1.0), SFX_LEVEL: clampf(sound, 0.0, 1.0), AMBIENCE_LEVEL: clampf(ambience, 0.0, 1.0)}
	apply()

## The level a Settings slider holds now (a *_LEVEL name), 0 to 1.
static func volume(level: String) -> float:
	return float(_volumes[level])

## A slider's 0 to 1 as dB: squared, so half is about -12 dB; 0 is silent.
static func slider_db(value: float) -> float:
	return SILENT_DB if value <= 0.0 else linear_to_db(value * value)

## The place's echo (a REVERBS name, "" for none) on the Sfx bus.
static func set_reverb(preset: String) -> void:
	if not SoundCues.REVERBS.has(preset): preset = ""
	if preset == _reverb: return
	_reverb = preset
	var sfx := AudioServer.get_bus_index(SFX)
	var slot := _slot(sfx, AudioEffectReverb) if sfx >= 0 else -1
	if slot < 0: return
	if not preset.is_empty():
		var spec: Dictionary = SoundCues.REVERBS[preset]
		var room: AudioEffectReverb = AudioServer.get_bus_effect(sfx, slot)
		room.room_size = float(spec.room_size)
		room.damping = float(spec.damping)
		room.spread = float(spec.spread)
		room.hipass = float(spec.hipass)
		room.predelay_msec = float(spec.predelay_ms)
		room.wet = float(spec.wet)
		room.dry = 1.0
	AudioServer.set_bus_effect_enabled(sfx, slot, not preset.is_empty())

static func reverb() -> String:
	return _reverb

## Back to a clear mix with no requests (tests).
static func reset() -> void:
	_muffles.clear()
	_dozes.clear()
	_quiets.clear()
	for ramp: Dictionary in [_muffle, _doze, _quiet]:
		ramp.from = 0.0
		ramp.to = 0.0
		ramp.length = 0.0
	for dip: Dictionary in [_duck, _hush]:
		dip.from = 0.0
		dip.start = -INF
		dip.until = -INF
	_volumes = {MUSIC_LEVEL: 1.0, SFX_LEVEL: 1.0, AMBIENCE_LEVEL: 1.0}
	set_reverb("")
	apply()

# --- Levels --------------------------------------------------------------------

static func _eased(ramp: Dictionary, now: float) -> float:
	if float(ramp.length) <= 0.0: return float(ramp.to)
	return lerpf(float(ramp.from), float(ramp.to), clampf((now - float(ramp.start)) / float(ramp.length), 0.0, 1.0))

## How deep a dip is now, 0 to 1: up over its attack, held, down over its release.
static func _dipped(dip: Dictionary, spec: Dictionary, now: float) -> float:
	var start := float(dip.start)
	var until := float(dip.until)
	if now < start or now >= until + float(spec.release): return 0.0
	if now >= until: return 1.0 - (now - until) / float(spec.release)
	var attack := float(spec.attack) * (1.0 - float(dip.from))
	return 1.0 if attack <= 0.0 or now >= start + attack else lerpf(float(dip.from), 1.0, (now - start) / attack)

## Every bus's level and filter at `now` ({bus: {db, hz}}), from the requests alone.
static func levels(now: float) -> Dictionary:
	var mix: Dictionary = SoundCues.MIX
	var muffle := _eased(_muffle, now)
	var doze := _eased(_doze, now)
	var ducked := _dipped(_duck, mix.duck, now)
	var hushed := _dipped(_hush, mix.hush, now)
	var dull := muffle * float(mix.muffle.db) + doze * float(mix.doze.db)
	var open := float(mix.open_hz)
	var hz := minf(_toward(open, float(mix.muffle.hz), muffle), _toward(open, float(mix.doze.hz), doze))
	var dip := hushed * float(mix.hush.db) + slider_db(1.0 - _eased(_quiet, now))
	return {
		MUSIC: {"db": slider_db(_volumes[MUSIC_LEVEL]) + dull + ducked * float(mix.duck.music_db) + dip, "hz": hz},
		AMBIENCE: {"db": slider_db(_volumes[AMBIENCE_LEVEL]) + dull + ducked * float(mix.duck.ambience_db) + dip, "hz": hz},
		SFX: {"db": slider_db(_volumes[SFX_LEVEL]) + dull, "hz": hz},
		UI: {"db": slider_db(_volumes[SFX_LEVEL]), "hz": open},
	}

## A cutoff eased on a log scale (even to the ear) from `open` toward `to`.
static func _toward(open: float, to: float, amount: float) -> float:
	return open * pow(to / open, clampf(amount, 0.0, 1.0))

## Sets every bus to its level now. Safe to call any number of times.
static func apply(now: float = NAN) -> void:
	if is_nan(now): now = _now()
	var open := float(SoundCues.MIX.open_hz)
	var all := levels(now)
	for bus: String in all:
		var index := AudioServer.get_bus_index(bus)
		if index < 0: continue
		var db := float(all[bus].db)
		AudioServer.set_bus_mute(index, db <= SILENT_DB)
		AudioServer.set_bus_volume_db(index, maxf(db, SILENT_DB))
		var slot := _slot(index, AudioEffectLowPassFilter)
		if slot < 0: continue
		var hz := float(all[bus].hz)
		(AudioServer.get_bus_effect(index, slot) as AudioEffectLowPassFilter).cutoff_hz = hz
		AudioServer.set_bus_effect_enabled(index, slot, hz < open * 0.99)

## True while any ease or dip is still moving at `now`.
static func moving(now: float) -> bool:
	var mix: Dictionary = SoundCues.MIX
	for ramp: Dictionary in [_muffle, _doze, _quiet]:
		if float(ramp.length) > 0.0 and now < float(ramp.start) + float(ramp.length): return true
	return now < float(_duck.until) + float(mix.duck.release) or now < float(_hush.until) + float(mix.hush.release)

## Applies now and keeps a driver stepping the eases each frame until they settle.
static func _wake() -> void:
	apply()
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null: return
	if not is_instance_valid(_driver):
		_driver = LazyScripts.fetch("res://services/audio_mix.gd").new()
		_driver.name = "AudioMix"
		tree.root.add_child.call_deferred(_driver)
	_driver.set_process(true)

func _process(_delta: float) -> void:
	var now := _now()
	apply(now)
	if not moving(now): set_process(false)
