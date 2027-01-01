extends Node
## Presentation-only sound. Consume events once per simulation step, never snapshot.
## In a recorded turn, pitch and gain derive from the event identity
## (chapter, stage, cause, kind, ordinal). Home meetups stay random.
## Where a turn's cue, a step or a looping place sound is heard (SoundCues.PLACE,
## services/sound_falloff.gd): pan from where it shows on the listened world's
## camera, loudness and muffling from its distance to the ears. A cue is placed
## after its identity is set, so placing never changes which cue plays or its pitch. Every player plays through services/audio_mix.gd's
## buses: music on Music, beds and calls on Ambience, a world's cues, steps and
## mechanisms on Sfx (placed ones through its pan buses), screen cues on Ui.

const LazyScripts = preload("res://services/lazy_scripts.gd")
const RecordDownloads = preload("res://services/record_downloads.gd")
const LevelMusic = preload("res://services/level_music.gd")
const FileDownloads = preload("res://services/file_downloads.gd")
const LevelMusicNotice = preload("res://presentation/level_music_notice.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
const AudioMix = preload("res://services/audio_mix.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const SoundFalloff = preload("res://services/sound_falloff.gd")
const TalkVoice = preload("res://services/talk_voice.gd")
## Cue name -> clip and pitch range (semitones), both from sound_cues.gd.
static var CLIPS: Dictionary = _cue_table("clip")
static var CUE_RANGES: Dictionary = _cue_table("range")
# A cause's consecutive cues on one clip are at least this far apart.
const CUE_MIN_MOVE := 0.5
# Levels, spans and clips are sound_cues.gd's; these names read them.
const CUE_DB: float = SoundCues.CUE_DB
const STEP_DB: float = SoundCues.FOOTSTEPS.db
const STEP_JITTER_DB: float = SoundCues.FOOTSTEPS.gain.y
# Footstep detune in semitones: +/-1.0 is about +/-6%; consecutive contacts
# of one spirit always differ by at least STEP_MIN_MOVE.
const STEP_DETUNE: float = SoundCues.FOOTSTEPS.detune.y
const STEP_MIN_MOVE: float = SoundCues.FOOTSTEPS.min_move
# Each meetup slides to a pitch at least REUNION_MIN_MOVE from the last one.
const REUNION_RANGE: Vector2 = SoundCues.REUNION.range
const REUNION_MIN_MOVE: float = SoundCues.REUNION.min_move
const REUNION_DB: float = SoundCues.REUNION.db
const REUNION_JITTER_DB: float = SoundCues.REUNION.gain.y
## No previous pitch yet: every pitch in the range is allowed.
const NO_PITCH := INF
## Events caused by the first spirit (the replayed memory) and by the second.
## Any other event belongs to the live role.
const FIRST_SPIRIT_EVENTS := ["seed_taken", "seed_thrown", "seed_landed", "seed_missed", "garden_opened", "lift_ready", "handoff_offer"]
const SECOND_SPIRIT_EVENTS := ["seed_caught", "island_bloomed", "garden_bloomed", "relay_filled", "stage_complete", "lift_boarded", "lift_arrived", "loft_opened", "bell", "handoff_claim", "beacon_lit", "court_activated"]
## A bridge or switch is named by itself. Levers, mirrors, routes and water
## levels are named by their object from the snapshot (chapter_sound_map.gd),
## so either spirit's use sounds the same; other events keep the live role.

## Short-cue voices, loop voices (moving mechanisms) and bed layers. A full pool
## drops the newest loop instead of cutting one that plays. A place's calls
## (birds) share one more voice, so two calls never overlap.
const CUE_VOICES := 5
const LOOP_VOICES := 3
const BED_VOICES := 2
## More cues than this in one rendered frame (a hitch that ran several
## simulation ticks at once) are counted but not played, so they never stack
## and never take a voice another cue started in the same frame. A tick with
## more cues than the frame has room for chooses which sound (choose_cues).
const MAX_CUES_PER_FRAME := CUE_VOICES
## Loops and beds fade in and out instead of clicking.
const LOOP_FADE := 0.15
const SILENT_DB := -60.0
## Place sounds: how often distances are read, the seconds a voice takes to come or go,
## and how fast its level follows a walking pip (dB a second).
const PLACE_CHECK_SECONDS := 0.1
const PLACE_FADE := 0.25
const PLACE_SLEW_DB := 40.0
## Music: its own bus, a short crossfade, and the folder a place's track is
## looked for in when its chapter descriptor sets none.
const MUSIC_BUS: String = AudioMix.MUSIC
const MUSIC_DIR := "res://assets/audio/music/"
## A place's second track: MUSIC_DIR/<name>-2.ogg beside its first (partner_of).
const SECOND_TRACK := "-2"
const MUSIC_HOME := "home"
const MUSIC_FADE := 1.0
## A level's music that lands while the level is up comes in more slowly.
const ARRIVAL_FADE := 3.0
## Every track, record and preview plays at this level. Set so the music bed's mean above 300 Hz (what a laptop
## or phone speaker plays) sits about 8 to 10 dB under the footsteps' and hops' peaks (measured with ffmpeg,
## 2026-12-11); the level layers (SoundCues.LOOPS) keep their step under it.
const MUSIC_DB := -22.0
## How long a turn's end card, the chapter's end card or the letter ducks the music.
const CARD_DUCK: float = SoundCues.MIX.card
## How often a listened world is checked for being on screen and moving.
const WORLD_CHECK_SECONDS := 0.25

## Music follows backgrounded, and stays silent while a covering child plays
## music of its own (`music_covered`). The Settings sliders (AudioMix) set how
## loud each bus is; a bus at 0 is muted and its sounds are not started at all
## (`_sfx_on`, `_ambience_on`, `_music_on`).
var haptics_enabled := true
var backgrounded := false
## A full-screen child (a room, a shared replay, Photo transfer) covers this
## screen: its world, ambience, steps and turn cues hush as when backgrounded,
## but a fixed cue (a button's tick, a confirmation) still plays, so a press
## that opens the child or a button on a child with no sound of its own ticks.
var covered := false
## The covering child has its own Soundscape and plays its own music, so this
## one's music steps aside. Photo transfer and the like leave it false: the
## music carries on under them.
var music_covered := false
## The place whose music is current: the last place seen (a turn's chapter or
## the idle place), kept so a screen with no world plays where you came from.
var _music_place := ""
var ambience: AudioStreamPlayer
## The level the ambience sits at or is gliding to (_level_ambience).
var _ambience_db := float(SoundCues.LOOPS.ambience.rest_db)
var _ambience_glide: Tween
var voices: Array[AudioStreamPlayer] = []
var next_voice := 0
const FOOTSTEPS: Array = SoundCues.FOOTSTEPS.clips
const REUNION: AudioStream = SoundCues.REUNION.clip
var step_voices: Array[AudioStreamPlayer] = []
var next_step := 0
var reunion_voice: AudioStreamPlayer
# Private generator for Home meetups and ambient calls; never reads or advances
# the global RNG.
var variation := RandomNumberGenerator.new()
var reunion_pitch := NO_PITCH
# The turn whose events are playing, and its per-spirit identity state.
var turn_chapter := ""
var turn_stage := ""
var last_steps := {}
var _ordinals := {}
var _step_detunes := {}
var _turn_reunion := NO_PITCH
var _sources: Array = []
var _hold := PackedInt32Array()
## Cues a turn held back (presentation/memory_wait.gd): each keeps the pitch
## and gain it got on its own tick and sounds when released.
var _held_cues: Array[Dictionary] = []
## Bells and other ringing tails: never taken by a burst of short cues.
var long_voice: AudioStreamPlayer
## Where the cue being voiced now is heard ({bus, db}, placement); null: unplaced.
var _placing: Variant = null
var max_cues_per_frame := MAX_CUES_PER_FRAME
var _cue_frame := -1
var _frame_cues := 0
## Fixed cues (play_fixed_cue) already heard this frame, as "key|variant".
var _frame_fixed := {}
## A batch with more cues than its frame has room for: per cue that would play,
## 1 sounds and 0 is counted but silent (choose_cues). Empty: every cue takes
## the next free place in the frame, in order.
var _plan := PackedByteArray()
var _plan_at := 0
## Loop players, and the looping copy of each LOOPS clip (built once).
var loop_voices: Array[AudioStreamPlayer] = []
var bed_voices: Array[AudioStreamPlayer] = []
var _looped: Dictionary = {}
## Mechanisms the world says are moving: id -> {kind, direction}.
var _motions: Dictionary = {}
## Which loop voice plays which mechanism or bed: id -> voice.
var _sounding: Dictionary = {}
var _world: Node3D
## Place sounds (SoundCues.EMITTERS; tests add to their own copy): the looping voices,
## and per voice the sound it has, its fade (0 to 1), its level now and wanted.
var emitter_table: Dictionary = SoundCues.EMITTERS.duplicate()
var place_voices: Array[AudioStreamPlayer] = []
var _place_names: Array[String] = []
var _place_fade := PackedFloat32Array()
var _place_db := PackedFloat32Array()
var _place_target := PackedFloat32Array()
var _place_wanted := PackedByteArray()
var _place_check: Timer
## The loudest sounds found by one check, kept to allocate nothing.
var _best_names: Array[String] = []
var _best_db := PackedFloat32Array()
var _best_at := PackedVector3Array()
## The two music voices (one sounds, the other takes over in a crossfade), the
## one sounding now, and the path it plays ("" is silence).
var music_voices: Array[AudioStreamPlayer] = []
var music_path := ""
var _music_voice: AudioStreamPlayer
## The place whose downloaded music was last asked for, and how long the next start fades in.
var _music_asked := ""
var _music_fade := MUSIC_FADE
## The rest between two plays, the track's last started section, and the track
## that section belongs to (kept across hush so music resumes at the next one).
var _music_gap: Timer
var _music_section := 0
var _music_section_path := ""
## The section each of the place's two tracks last started at, by file.
var _music_sections := {}
## () -> seconds: how long the next rest lasts. Tests replace it.
var music_gap_picker: Callable = _pick_music_gap
## (path) -> AudioStream, or null when there is no such file.
var music_loader: Callable = _load_music
## The place whose bed plays outside a recorded turn ("home" on Home).
var idle_place := ""
## Records (services/records.gd): where the chosen record plays in place of
## Home's track. `record_source` () -> the chosen record's music file, "" for
## none; `screen_is_home` () -> whether the Home island is the screen shown
## (unset: it is); the two switches come from the settings (configure). The
## track in `preview_path` plays over whatever is current until stop_preview.
var record_source: Callable
var screen_is_home: Callable
var record_home := true
var record_menus := true
var preview_path := ""
## The record file sounding now, "" for none (a pill names it): changed when it changes.
signal record_changed
## The preview started, stopped or ended by itself (the Wardrobe redraws).
signal preview_changed
var _record_shown := ""
var _world_check: Timer
## The calls (SoundCues.CALLS) of the place on screen, the one voice they sing
## on, the timer to the next call, and the last call's variant and pitch.
var call_voice: AudioStreamPlayer
var calling := ""
## A character's words (services/talk_voice.gd): one player for every small hit, made with the first word and kept.
var talk_voice: AudioStreamPlayer
const TALK_HITS := 10
var _talk_clips := {}
var _call_timer: Timer
var _last_call := -1
var _call_pitch := NO_PITCH
## Why this screen's world is muffled now (a card over it, a screen over it
## that leaves its music playing): reason -> true (AudioMix.set_muffled).
var _muffled_by := {}
## The level controls whose cards muffle the world (muffle_under).
var _cover: Object

func _init() -> void:
	variation.randomize()

static func _cue_table(field: String) -> Dictionary:
	var table := {}
	for key: String in SoundCues.CUES: table[key] = SoundCues.CUES[key][field]
	return table

func _ready() -> void:
	reunion_voice=AudioStreamPlayer.new()
	reunion_voice.stream=REUNION
	reunion_voice.volume_db=REUNION_DB
	AudioMix.ensure_buses()
	reunion_voice.bus = AudioMix.SFX
	add_child(reunion_voice)
	for i in range(3):
		var voice := AudioStreamPlayer.new()
		voice.volume_db=STEP_DB
		voice.bus = AudioMix.SFX
		add_child(voice)
		step_voices.append(voice)
	for i in range(CUE_VOICES):
		var voice := AudioStreamPlayer.new()
		voice.volume_db = CUE_DB
		voice.bus = AudioMix.SFX
		add_child(voice)
		voices.append(voice)
	long_voice = AudioStreamPlayer.new()
	long_voice.bus = AudioMix.SFX
	add_child(long_voice)
	for i in range(LOOP_VOICES):
		var voice := AudioStreamPlayer.new()
		voice.bus = AudioMix.SFX
		add_child(voice)
		loop_voices.append(voice)
	for i in range(BED_VOICES):
		var voice := AudioStreamPlayer.new()
		voice.bus = AudioMix.AMBIENCE
		add_child(voice)
		bed_voices.append(voice)
	ambience = AudioStreamPlayer.new()
	ambience.stream = _looped_clip("ambience")
	ambience.volume_db = _ambience_db
	ambience.bus = AudioMix.AMBIENCE
	add_child(ambience)
	_world_check = Timer.new()
	_world_check.wait_time = WORLD_CHECK_SECONDS
	_world_check.timeout.connect(_sync_loops)
	add_child(_world_check)
	for i in range(int(SoundCues.PLACE.voices)):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		place_voices.append(voice)
		_place_names.append("")
		_best_names.append("")
	_place_fade.resize(place_voices.size())
	_place_db.resize(place_voices.size())
	_place_target.resize(place_voices.size())
	_place_wanted.resize(place_voices.size())
	_best_db.resize(place_voices.size())
	_best_at.resize(place_voices.size())
	_place_check = Timer.new()
	_place_check.wait_time = PLACE_CHECK_SECONDS
	_place_check.timeout.connect(_sync_places)
	add_child(_place_check)
	set_process(false)
	call_voice = AudioStreamPlayer.new()
	call_voice.bus = AudioMix.AMBIENCE
	add_child(call_voice)
	_call_timer = Timer.new()
	_call_timer.one_shot = true
	_call_timer.timeout.connect(_on_call_due)
	add_child(_call_timer)
	for i in range(2):
		var voice := AudioStreamPlayer.new()
		voice.bus = MUSIC_BUS
		voice.finished.connect(_on_music_finished.bind(voice))
		add_child(voice)
		music_voices.append(voice)
	_music_gap = Timer.new()
	_music_gap.one_shot = true
	_music_gap.timeout.connect(_on_music_gap_due)
	add_child(_music_gap)
	if is_instance_valid(FileDownloads.current): FileDownloads.current.arrived.connect(_on_download_arrived)
	_update_ambience()

## The Settings volume sliders (0 to 1) on the mix's buses; shared by every screen.
## A bus brought to 0 stops what it was sounding (the music through `refresh_music`).
func apply_volumes(settings: Dictionary) -> void:
	AudioMix.set_volumes(float(settings.get("music_volume", 1.0)), float(settings.get("sound_volume", 1.0)), float(settings.get("ambience_volume", 1.0)))
	if not _sfx_on(): _stop_effects()
	_update_ambience()

func _sfx_on() -> bool:
	return AudioMix.volume(AudioMix.SFX_LEVEL) > 0.0

func _ambience_on() -> bool:
	return AudioMix.volume(AudioMix.AMBIENCE_LEVEL) > 0.0

func _music_on() -> bool:
	return AudioMix.volume(AudioMix.MUSIC_LEVEL) > 0.0

## A screen leaving takes its muffle and doze with it.
func _exit_tree() -> void:
	AudioMix.release(self)

## A looping copy of an imported clip, across its full length.
static func _looping(clip: AudioStreamWAV) -> AudioStreamWAV:
	var looped: AudioStreamWAV = clip.duplicate()
	looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
	looped.loop_begin = 0
	# Imported WAVs may be QOA-compressed; encoded bytes are not PCM frames.
	looped.loop_end = roundi(looped.get_length() * looped.mix_rate)
	return looped

func configure(settings: Dictionary) -> void:
	record_home = bool(settings.get("record_home", true))
	record_menus = bool(settings.get("record_menus", true))
	haptics_enabled = bool(settings.get("haptics", true))
	apply_volumes(settings)

func set_backgrounded(value: bool) -> void:
	backgrounded = value
	if value:
		_stop_effects()
	_update_ambience()
	_sync_reverb()

## Covers or uncovers this screen (`covered`). Covering lets a one-shot cue
## already sounding finish (the tick of the press that opened the child).
## `own_music`: the child plays its own music, so this screen's goes quiet;
## else its music plays on under the child, muffled.
func set_covered(value: bool, own_music := true) -> void:
	covered = value
	music_covered = value and own_music
	_set_muffled("covered", value and not own_music)
	if value:
		_stop_effects(true)
	_update_ambience()
	_sync_reverb()

## Muffles this screen's world while `controls` (presentation/chapter_controls.gd)
## show a card, menu or letter over it, and lets it ring clear again after.
func muffle_under(controls: Object) -> void:
	if is_instance_valid(_cover) and _cover.cover_changed.is_connected(_on_cover_changed): _cover.cover_changed.disconnect(_on_cover_changed)
	_cover = controls if controls != null and controls.has_signal("cover_changed") else null
	if _cover != null: _cover.cover_changed.connect(_on_cover_changed)
	_on_cover_changed()

func _on_cover_changed() -> void:
	_set_muffled("card", is_instance_valid(_cover) and bool(_cover.covering()))

func _set_muffled(reason: String, on: bool) -> void:
	if on: _muffled_by[reason] = true
	else: _muffled_by.erase(reason)
	AudioMix.set_muffled(self, not _muffled_by.is_empty())

## The player's pip dozes (presentation/memory_wait.gd) or wakes: the world goes
## gently dull while it sleeps and pops back on waking.
func set_dozing(on: bool) -> void:
	AudioMix.set_dozing(self, on)

## Music (and Ambience a little) dips for `seconds` under a reward or UI moment,
## then comes back slowly (SoundCues.MIX.duck; its own hold when not given).
func duck(seconds: float = -1.0) -> void:
	if _sfx_on() and not backgrounded: AudioMix.duck(seconds)

## One small hit of a character's voice (`blip`: services/talk_voice.gd plan().blips), `louder` decibels up, with the music down under it.
func say_blip(who: String, blip: Array, louder: float = 0.0) -> void:
	if not _sfx_on() or _hushed(): return
	if talk_voice == null:
		talk_voice = AudioStreamPlayer.new()
		talk_voice.stream = AudioStreamPolyphonic.new()
		talk_voice.stream.polyphony = TALK_HITS
		talk_voice.bus = AudioMix.SFX
		add_child(talk_voice)
	if not talk_voice.playing: talk_voice.play()
	(talk_voice.get_stream_playback() as AudioStreamPlaybackPolyphonic).play_stream(_talk_clip(who, int(blip[1])), 0.0, float(blip[3]) + louder, semitones_to_pitch(float(blip[2])))
	duck()

## Loads a speaker's hits before the first word, so none is late.
func warm_talk(who: String) -> void:
	for index: int in int(TalkVoice.VOICES.get(who, TalkVoice.QUIET).hits): _talk_clip(who, index)

func _talk_clip(who: String, index: int) -> AudioStream:
	var path := TalkVoice.clip_path(who, index)
	if not _talk_clips.has(path): _talk_clips[path] = LazyScripts.fetch(path)
	return _talk_clips[path]

func stop_talk() -> void:
	if is_instance_valid(talk_voice): talk_voice.stop()

## The echo of the place on screen (SoundCues.REVERBS), set by the screen heard.
func _sync_reverb() -> void:
	if not _hushed(): AudioMix.set_reverb(SoundCues.reverb(place()))

## True while nothing but a fixed cue may sound: the app is in the background
## or a full-screen child covers this screen.
func _hushed() -> bool:
	return backgrounded or covered

## Plays the world's moving mechanisms and its place's bed while that world is
## on screen. `place` names the bed outside a recorded turn ("home").
func listen_to(world: Node3D, place: String = "") -> void:
	if is_instance_valid(_world) and _world.has_signal("mechanism_moving") and _world.mechanism_moving.is_connected(_on_mechanism_moving):
		_world.mechanism_moving.disconnect(_on_mechanism_moving)
	if is_instance_valid(_world) and _world.has_signal("sounded") and _world.sounded.is_connected(play_at):
		_world.sounded.disconnect(play_at)
	if is_instance_valid(_world) and _world.has_signal("sound_places_changed") and _world.sound_places_changed.is_connected(_sync_places):
		_world.sound_places_changed.disconnect(_sync_places)
	_world = world
	idle_place = place
	_motions.clear()
	if is_instance_valid(world) and world.has_signal("mechanism_moving"):
		world.mechanism_moving.connect(_on_mechanism_moving)
	if is_instance_valid(world) and world.has_signal("sounded"):
		world.sounded.connect(play_at)
	if is_instance_valid(world) and world.has_signal("sound_places_changed"):
		world.sound_places_changed.connect(_sync_places)
	_sync_loops()
	_sync_music()
	_sync_reverb()

## Starts a recorded turn: call wherever its simulation resets to tick zero.
func begin_turn(chapter: String, stage: String) -> void:
	var place_changed := chapter != turn_chapter
	turn_chapter = chapter
	turn_stage = stage
	last_steps.clear()
	_ordinals.clear()
	_step_detunes.clear()
	_turn_reunion = NO_PITCH
	_held_cues.clear()
	# A flourish still waiting its turn belongs to the stage being left.
	if is_instance_valid(long_voice): _kill_fade(long_voice)
	if place_changed:
		_sync_loops()
		_sync_music()
		_sync_reverb()

## Leaves recorded play, e.g. for Home, where meetups are random again.
func clear_turn() -> void:
	begin_turn("", "")

func in_turn() -> bool:
	return not turn_chapter.is_empty()

## "cause|event" for a simulation event. Bridges are keyed by the bridge itself.
static func event_source(event: String, live_role: String) -> String:
	# Named by what moved, whoever played it: the same crossing, spirit or control
	# sounds the same live, in memory, on retry and in replay.
	if event.begins_with("bridge_open") or event.begins_with("selector:") or event.begins_with("closing:") or event.begins_with("drowned:") or event.begins_with("fell:") or event.begins_with("dropped:") or event.begins_with("lifesaved:") or event.begins_with("yoyoed:") or event.begins_with("splashed:") or event.begins_with("caught:") or event.begins_with("ability:") or event.begins_with("item_lost:") or event.begins_with("bonk:") or event.begins_with("boosted:") or event.begins_with("on_head:") or event == "swapped": return event + "|" + event
	if event in FIRST_SPIRIT_EVENTS: return "a|" + event
	if event in SECOND_SPIRIT_EVENTS: return "b|" + event
	return live_role + "|" + event

## The piece a named cause sounds from (island_world sound_anchors): its
## kind of anchor. Rattles, locked controls and teeters sound from the pip that pushed.
const ANCHOR_KINDS := {"lever": "control", "selector": "control", "route": "control", "water": "control",
	"mirror": "mirror", "pad": "pad", "bridge_open": "bridge", "bridge_opened": "bridge", "closing": "bridge", "goal": "goal"}

## Where a source (event_source, chapter_sound_map.gd) is heard from, for the
## world's sound_point: "<kind>:<id>" for a piece, "spirit:<role or slot>" for
## the pip that caused it, "" for nowhere in particular.
static func source_anchor(source: String) -> String:
	# A swinging hazard is heard from where it swings, whoever's turn it is (its cue's
	# identity, and so its pitch, stays the turn's).
	var event := source.get_slice("|", 1)
	if event.get_slice(":", 0) in ["swing", "swing_creak", "knocked"]: return "swing:" + event.get_slice(":", 1)
	var cause := source.get_slice("|", 0)
	var head := cause.get_slice(":", 0)
	var id := cause.get_slice(":", 1)
	if ANCHOR_KINDS.has(head): return "%s:%s" % [ANCHOR_KINDS[head], id]
	if head in ["rattle", "locked", "teeter"]: return "spirit:" + cause.get_slice(":", 2)
	if head in ["drowned", "fell", "dropped", "boosted", "on_head"]: return "spirit:" + id
	return "" if cause.is_empty() or cause.contains(":") else "spirit:" + cause

## Plays one tick of a recorded turn; sources[i] comes from event_source.
## Cues at the `hold` indices get their identity now but wait for
## release_held_cues().
func consume_turn_events(events: Array, sources: Array, live_play: bool, hold: PackedInt32Array = PackedInt32Array()) -> void:
	_sources = sources
	_hold = hold
	consume_events(events, live_play)
	_sources = []
	_hold = PackedInt32Array()

## Counts events replayed silently (a resumed draft) so later cues keep their
## identity. Cues at the `hold` indices are kept for release_held_cues().
func note_turn_events(events: Array, sources: Array, hold: PackedInt32Array = PackedInt32Array()) -> void:
	for index in range(events.size()):
		var key := str(events[index])
		if not CLIPS.has(key): continue
		var source := _source_at(sources, index)
		var cue := _cue_variation(key, source)
		if index in hold: _held_cues.append({"key": key, "step": cue.step, "gain": cue.gain, "live": false, "source": source})

## Sounds every held cue in the order it was held, at its own pitch.
func release_held_cues() -> int:
	var held := _held_cues.duplicate()
	_held_cues.clear()
	if _crowded(held.size()):
		var keys: Array = []
		for cue: Dictionary in held: keys.append(str(cue.key))
		_plan_cues(keys)
	for cue: Dictionary in held: _play_placed(str(cue.key), float(cue.step), float(cue.gain), bool(cue.live), str(cue.get("source", "")))
	_plan.clear()
	return held.size()

func drop_held_cues() -> void:
	_held_cues.clear()

func held_cue_count() -> int:
	return _held_cues.size()

func consume_events(events: Array, live_play: bool) -> void:
	var sources := _sources
	_plan_batch(events)
	for index in range(events.size()):
		var event: Variant = events[index]
		var key := str(event)
		if not CLIPS.has(key):
			continue
		# Identity advances even when muted, so unmuting keeps later pitches.
		var source := _source_at(sources, index)
		var cue := _cue_variation(key, source)
		if index in _hold:
			_held_cues.append({"key": key, "step": cue.step, "gain": cue.gain, "live": live_play, "source": source})
			continue
		_play_placed(key, float(cue.step), float(cue.gain), live_play, source)
	_plan.clear()

## Plays a turn's cue where its source happened, once its identity is set:
## the place moves only its pan and fade, never which cue or its pitch.
func _play_placed(key: String, step: float, gain: float, live_play: bool, source: String) -> void:
	var cue: Dictionary = SoundCues.CUES[key]
	_placing = null if cue.get("clear", false) else _place(source_anchor(source), str(cue.get("reach", "")))
	_play_cue(key, step, gain, live_play)
	_placing = null

## Plans a batch whose cues (not held) outnumber the room left in this frame.
## Only such a batch allocates; any other leaves the plan empty.
func _plan_batch(events: Array) -> void:
	var count := 0
	for index in range(events.size()):
		if CLIPS.has(str(events[index])) and not index in _hold: count += 1
	if not _crowded(count): return
	var keys: Array = []
	for index in range(events.size()):
		if CLIPS.has(str(events[index])) and not index in _hold: keys.append(str(events[index]))
	_plan_cues(keys)

## True when `count` cues would sound and this frame has some room, but not
## for them all. A full frame needs no plan: every cue is counted but silent.
func _crowded(count: int) -> bool:
	if count < 2 or max_cues_per_frame <= 0 or not _sfx_on() or _hushed() or voices.is_empty(): return false
	_roll_frame()
	var room := max_cues_per_frame - _frame_cues
	return room > 0 and count > room

func _plan_cues(keys: Array) -> void:
	_plan = choose_cues(keys, maxi(0, max_cues_per_frame - _frame_cues))
	_plan_at = 0

## Which of a tick's cues (`keys`, in order) sound when only `room` can: each
## cue once (repeats of a cue merge into its first), then the highest priority
## (sound_cues.gd), earlier first among equals. 1 sounds, 0 is counted but
## silent. It reads only the keys and the room, so a tick chooses the same
## live, as the memory, on a retry and in a replay.
static func choose_cues(keys: Array, room: int) -> PackedByteArray:
	var plan := PackedByteArray()
	plan.resize(keys.size())
	plan.fill(0)
	var firsts: Array[int] = []
	var seen := {}
	for index in range(keys.size()):
		if seen.has(keys[index]): continue
		seen[keys[index]] = true
		firsts.append(index)
	var level := SoundCues.DEFAULT_PRIORITY
	for index: int in firsts: level = maxi(level, SoundCues.priority(str(keys[index])))
	var left := room
	while left > 0 and level >= SoundCues.DEFAULT_PRIORITY:
		for index: int in firsts:
			if left > 0 and SoundCues.priority(str(keys[index])) == level:
				plan[index] = 1
				left -= 1
		level -= 1
	return plan

func _play_cue(key: String, step: float, gain: float, live_play: bool) -> void:
	if _hushed():
		return
	if _sfx_on() and not voices.is_empty() and _cue_allowed():
		var under := str(SoundCues.CUES[key].get("with", ""))
		if not under.is_empty(): _voice_cue(under, 0.0, gain, AudioMix.SFX)
		_voice_cue(key, step, gain, AudioMix.SFX)
	var haptic := int(SoundCues.CUES[key].get("haptic_ms", 0))
	if live_play and haptics_enabled and haptic > 0: _emit_haptic(haptic)

## A planned batch's cue sounds if the plan chose it; any other takes the
## frame's next free place.
func _cue_allowed() -> bool:
	if _plan.is_empty(): return _frame_allows_cue()
	var take := _plan_at < _plan.size() and _plan[_plan_at] == 1
	_plan_at += 1
	if take: _frame_cues += 1
	return take

## True for the first max_cues_per_frame cues of this rendered frame.
func _frame_allows_cue() -> bool:
	_roll_frame()
	if max_cues_per_frame > 0 and _frame_cues >= max_cues_per_frame: return false
	_frame_cues += 1
	return true

## Starts counting a new rendered frame's cues.
func _roll_frame() -> void:
	var frame := Engine.get_process_frames()
	if frame != _cue_frame:
		_cue_frame = frame
		_frame_cues = 0
		if not _frame_fixed.is_empty(): _frame_fixed.clear()

static func semitones_to_pitch(semitones: float) -> float:
	return pow(2.0, semitones / 12.0)

## A stable 32-bit digest of an identity; the same on every install.
static func identity_hash(parts: Array) -> int:
	var text := PackedStringArray()
	for part: Variant in parts: text.append(str(part))
	return "|".join(text).md5_text().substr(0, 8).hex_to_int()

static func identity_unit(parts: Array) -> float:
	return float(identity_hash(parts)) / 4294967295.0

## A pitch in `span` (semitones, inclusive) at least `gap` from `previous`.
## `unit` in [0, 1] walks the allowed pitches evenly, low to high, so the
## same unit always gives the same pitch. If nothing is far enough from
## `previous`, the whole span is allowed.
static func spread_pitch(span: Vector2, previous: float, gap: float, unit: float) -> float:
	var below := maxf(0.0, minf(previous - gap, span.y) - span.x)
	var above_start := maxf(previous + gap, span.x)
	var above := maxf(0.0, span.y - above_start)
	if below + above <= 0.0:
		return lerpf(span.x, span.y, unit)
	var at := unit * (below + above)
	return span.x + at if below > 0.0 and at <= below else above_start + (at - below)

func _source_at(sources: Array, index: int) -> String:
	return str(sources[index]) if index < sources.size() else ""

func _next_ordinal(key: String) -> int:
	var ordinal: int = _ordinals.get(key, 0)
	_ordinals[key] = ordinal + 1
	return ordinal

## Pitch (semitones) and gain from the cue identity. Each cause keeps its
## consecutive cues on one clip apart; that state is never shared between
## the live player and the memory.
func _cue_variation(key: String, source: String) -> Dictionary:
	var cause := source.get_slice("|", 0)
	var kind := source.get_slice("|", 1) if source.contains("|") else key
	var id := [turn_chapter, turn_stage, cause, kind, key, _next_ordinal(cause + "|" + kind + "|" + key)]
	var chain: String = cause + "|" + SoundCues.clip(SoundCues.CUES[key]).resource_path
	var step := spread_pitch(CUE_RANGES.get(key, Vector2.ZERO), float(last_steps.get(chain, NO_PITCH)), CUE_MIN_MOVE, identity_unit(id + ["step"]))
	last_steps[chain] = step
	var span: Vector2 = SoundCues.CUES[key].get("gain", SoundCues.CUE_GAIN)
	return {"step": _keyed(key, step), "gain": lerpf(span.x, span.y, identity_unit(id + ["gain"]))}

## The key the music in this moment sits in (SoundCues.MUSIC_KEYS): in a turn its level's, so a
## retry and a replay agree; otherwise the track playing (a Home record's own), else the last
## place's. -1 when the track has no key.
func music_key() -> int:
	var track := track_of(turn_chapter, SoundCues.Index.data(turn_chapter)) if in_turn() else music_path
	if track.is_empty(): track = track_of(_music_place, SoundCues.Index.data(_music_place))
	return int(SoundCues.MUSIC_KEYS.get(track.get_file().get_slice(".", 0).trim_suffix(SECOND_TRACK), -1))

## A tonal cue's pitch in the music's key, applied after the identity pick (so the same event
## keeps the same pitch): a flourish plays its fixed shift for the key, a chime snaps to the
## key's scale, every other cue is left as it is.
func _keyed(key: String, step: float) -> float:
	var pc := music_key()
	if pc < 0: return step
	if SoundCues.CUES[key].get("flourish", false): return SoundCues.flourish_shift(pc)
	return snap_to_key(step, SoundCues.TONES[key], pc) if SoundCues.TONES.has(key) else step

## `step` semitones on a clip whose tonic is tone.root, moved to the nearest note of key
## `key_pc`'s pentatonic (a chord clip: the nearest I, IV or V root). Ties go down.
static func snap_to_key(step: float, tone: Dictionary, key_pc: int) -> float:
	if key_pc < 0: return step
	var degrees: Array = SoundCues.CHORD_ROOTS if tone.get("chord", false) else SoundCues.PENTATONIC
	var root := float(tone.root)
	var heard := root + step
	var best := heard
	var gap := INF
	for note in range(int(floor(heard)) - 7, int(floor(heard)) + 9):
		if not posmod(note - key_pc, 12) in degrees: continue
		if absf(note - heard) < gap - 0.0001:
			gap = absf(note - heard)
			best = note
	return best - root

## The light tick a tapped control gives (a Settings tile), when haptics are on.
const TAP_HAPTIC_MS := 12
func tap_haptic() -> void:
	if haptics_enabled and not _hushed(): _emit_haptic(TAP_HAPTIC_MS)

## A big change's buzz (presentation/kit/big_change.gd), when haptics are on.
func haptic(duration_ms: int, amplitude: float) -> void:
	if haptics_enabled and not _hushed(): _emit_haptic(duration_ms, amplitude)

## Only a phone buzzes. mplitude (0 to 1) softens it where the phone can;
## -1 is the phone's own strength.
func _emit_haptic(duration_ms: int, amplitude: float = -1.0) -> void:
	if PlatformSupport.is_phone():
		Input.vibrate_handheld(duration_ms, amplitude)

## One contact of a spirit's foot; `spirit` is its slot or role in this world, `surface` what it stands on
## (SoundCues.STEP_SURFACES; "" or an unknown one plays the original footsteps), `louder` (dB) than in play.
func play_footstep(spirit: String = "", surface: String = "", louder: float = 0.0) -> void:
	var ordinal := _next_ordinal(spirit + "|footstep")
	var id := [turn_chapter, turn_stage, spirit, "footstep", ordinal]
	# Neighbouring steps of one spirit never share a pitch.
	var detune := spread_pitch(SoundCues.FOOTSTEPS.detune, float(_step_detunes.get(spirit, NO_PITCH)), STEP_MIN_MOVE, identity_unit(id + ["pitch"]))
	_step_detunes[spirit] = detune
	if not _sfx_on() or _hushed() or step_voices.is_empty():
		return
	# Heard where the spirit is; the step's identity above never reads it.
	var placed: Variant = _place("spirit:" + spirit) if not spirit.is_empty() else null
	var voice := _step_voice(placed)
	var clips: Array = SoundCues.STEP_SURFACES[surface].clips if SoundCues.STEP_SURFACES.has(surface) else FOOTSTEPS
	voice.stream=clips[ordinal % clips.size()]
	voice.pitch_scale = semitones_to_pitch(detune)
	var span: Vector2 = SoundCues.FOOTSTEPS.gain
	var base_db: float = float(SoundCues.STEP_SURFACES[surface].db) if SoundCues.STEP_SURFACES.has(surface) else STEP_DB
	voice.volume_db = base_db + louder + lerpf(span.x, span.y, identity_unit(id + ["gain"])) + (float(placed.db) if placed != null else 0.0)
	voice.play()
	next_step+=1

## A pip's feet coming down after a hop (`kind`, SoundCues.HOPS: stone, log, or a floor's material): placed, pitched and gained like a
## footstep, from the hop's own identity (chapter, stage, spirit, kind, ordinal), never a free-running random.
func play_hop(spirit: String, kind: String) -> void:
	if not SoundCues.HOPS.has(kind): return
	var look: Dictionary = SoundCues.HOPS[kind]
	var ordinal := _next_ordinal(spirit + "|hop:" + kind)
	var id := [turn_chapter, turn_stage, spirit, "hop:" + kind, ordinal]
	var detune := spread_pitch(look.detune, float(_step_detunes.get(spirit + "|hop", NO_PITCH)), float(look.min_move), identity_unit(id + ["pitch"]))
	_step_detunes[spirit + "|hop"] = detune
	if not _sfx_on() or _hushed() or step_voices.is_empty(): return
	var placed: Variant = _place("spirit:" + spirit) if not spirit.is_empty() else null
	var voice := _step_voice(placed)
	var takes: Array = look.clips
	voice.stream = takes[(ordinal + (1 if spirit in ["p1", "b"] else 0)) % takes.size()]
	voice.pitch_scale = semitones_to_pitch(detune)
	var span: Vector2 = look.gain
	voice.volume_db = float(look.db) + lerpf(span.x, span.y, identity_unit(id + ["gain"])) + (float(placed.db) if placed != null else 0.0)
	voice.play()
	next_step+=1

## The step voice whose turn it is, on the bus its placing pans it to (Sfx unplaced).
func _step_voice(placed: Variant) -> AudioStreamPlayer:
	var voice := step_voices[next_step % step_voices.size()]
	voice.bus = str(placed.bus) if placed != null else AudioMix.SFX
	return voice

## `keep_cues`: one-shot cues already sounding finish (covering, not backgrounding).
func _stop_effects(keep_cues: bool = false) -> void:
	stop_reunion()
	if not keep_cues:
		for voice in voices:
			voice.stop()
		if is_instance_valid(long_voice): long_voice.stop()
		stop_talk()
	# Nor does a waiting flourish outlast the screen.
	if is_instance_valid(long_voice): _kill_fade(long_voice)
	for voice in step_voices:
		voice.stop()
	if is_instance_valid(call_voice): call_voice.stop()

## The next meetup's pitch: spread_pitch, but over the notes of the music's key, so the slide stays
## in range and at least REUNION_MIN_MOVE from `previous` after snapping (snapping afterwards could
## land two draws on one note).
func _reunion_step(previous: float, unit: float) -> float:
	var pc := music_key()
	if pc < 0: return spread_pitch(REUNION_RANGE, previous, REUNION_MIN_MOVE, unit)
	var root: float = SoundCues.TONE_REUNION.root
	var options: Array[float] = []
	for note in range(int(ceil(root + REUNION_RANGE.x)), int(floor(root + REUNION_RANGE.y)) + 1):
		var step := note - root
		if posmod(note - pc, 12) in SoundCues.PENTATONIC and (previous == NO_PITCH or absf(step - previous) >= REUNION_MIN_MOVE): options.append(step)
	if options.is_empty(): return snap_to_key(spread_pitch(REUNION_RANGE, previous, REUNION_MIN_MOVE, unit), SoundCues.TONE_REUNION, pc)
	return options[mini(int(unit * options.size()), options.size() - 1)]

## In a turn the n-th meetup plays a fixed pitch; on Home it is random. Either
## way it slides at least REUNION_MIN_MOVE away from the last meetup.
func play_reunion() -> void:
	var pitch := NO_PITCH
	var gain := 0.0
	if in_turn():
		var id := [turn_chapter, turn_stage, "", "reunion", _next_ordinal("|reunion")]
		pitch = _reunion_step(_turn_reunion, identity_unit(id + ["note"]))
		_turn_reunion = pitch
		gain = lerpf(SoundCues.REUNION.gain.x, SoundCues.REUNION.gain.y, identity_unit(id + ["gain"]))
	if not _sfx_on() or _hushed() or not is_instance_valid(reunion_voice): return
	if pitch == NO_PITCH:
		reunion_pitch = _reunion_step(reunion_pitch, variation.randf())
		pitch = reunion_pitch
		gain = variation.randf_range(SoundCues.REUNION.gain.x, SoundCues.REUNION.gain.y)
	reunion_voice.pitch_scale = semitones_to_pitch(pitch)
	reunion_voice.volume_db = REUNION_DB + gain
	reunion_voice.play()

## An end-of-run reaction's pop (presentation/end_reactions.gd). Its pitch and
## gain come only from `identity` (the run and the face), so the same reaction
## sounds the same when picked, on the friend's card and in a rewatch. It never
## advances a turn's cue identities, so no other cue moves.
func play_reaction(identity: Array) -> void:
	if not _sfx_on() or _hushed() or voices.is_empty() or not _frame_allows_cue(): return
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	# A card's pop: a screen sound, clear of the world's muffle.
	voice.bus = AudioMix.UI
	voice.stream = SoundCues.REACTION.clip
	voice.pitch_scale = semitones_to_pitch(reaction_pitch(identity))
	voice.volume_db = CUE_DB + float(SoundCues.REACTION.db) + reaction_gain(identity)
	voice.play()

## A cue outside any recorded turn, at one pitch from its name and `variant`
## (it plays while `covered`, never while backgrounded)
## alone (fixed_pitch): a Home keepsake's beat and the water it pours
## (presentation/home_keepsake_layer.gd), and a screen's confirmations (the
## Wardrobe, the Pollen store and line, a leaderboard celebration, a Settings
## toggle). The same cue and variant sound the same on every tap, and it never
## advances a turn's cue identities.
## The same cue and variant twice in one rendered frame (two Pollen lines on one
## card) sounds once, as a crowded tick merges its repeats. `lift` raises it that many
## semitones (the Throw's charge climbing with its power), a whole number so a
## repeat of the same step still merges.
func play_fixed_cue(key: String, variant: int = 0, lift: int = 0, bus: String = AudioMix.UI) -> void:
	if not CLIPS.has(key) or not _sfx_on() or backgrounded or voices.is_empty(): return
	_roll_frame()
	var heard := "%s|%d|%d" % [key, variant, lift]
	if _frame_fixed.has(heard) or not _frame_allows_cue(): return
	_frame_fixed[heard] = true
	_voice_cue(key, _keyed(key, fixed_pitch(key, variant)) + float(lift), 0.0, bus)
	if SoundCues.DUCKS.has(key): duck(float(SoundCues.DUCKS[key]))

## Cuts off a fixed cue that is still sounding (a talk's sound picture put aside).
func stop_cue(key: String) -> void:
	if not SoundCues.CUES.has(key) or voices.is_empty(): return
	var clip := SoundCues.clip(SoundCues.CUES[key])
	for voice: AudioStreamPlayer in voices + [long_voice]:
		if voice.stream == clip: voice.stop()

## A fixed cue the listened world asks for (island_world `sounded`), heard from `at` (a global point; null: nowhere in
## particular). Two of one cue and variant in a frame are one.
func play_at(key: String, variant: int, at: Variant) -> void:
	if _hushed(): return
	_placing = _place_point(at, str(SoundCues.CUES[key].get("reach", "room")))
	play_fixed_cue(key, variant, 0, AudioMix.SFX)
	_placing = null

## Plays `key` on `host`'s soundscape when it has one (a flow's host contract).
static func play_on(host: Object, key: String) -> void:
	var soundscape: Variant = host.get("soundscape") if host != null else null
	if is_instance_valid(soundscape) and soundscape is Node and soundscape.has_method("play_fixed_cue"): soundscape.play_fixed_cue(key)

## Sounds one cue on its voice at `step` semitones and `gain` dB, through `bus`
## (Sfx for a world's cue, Ui for a screen's). A turn's cue the world placed
## (_placing) plays through the pan bus of where it happened instead.
func _voice_cue(key: String, step: float, gain: float, bus: String) -> void:
	var cue: Dictionary = SoundCues.CUES[key]
	var long: bool = cue.get("voice", "") == "long"
	var voice: AudioStreamPlayer = long_voice if long else voices[next_voice]
	if cue.get("flourish", false) and voice.get_meta("whole", false) and voice.playing:
		_voice_after(voice, key, step, gain, bus)
		return
	if long: voice.set_meta("whole", cue.get("whole", false))
	voice.bus = str(_placing.bus) if _placing != null else bus
	voice.stream = SoundCues.clip(cue)
	voice.pitch_scale = semitones_to_pitch(step)
	voice.volume_db = CUE_DB + float(cue.get("db", 0.0)) + gain + (float(_placing.db) if _placing != null else 0.0)
	_kill_fade(voice)
	voice.play(float(cue.get("from", 0.0)))
	if cue.has("for") and voice.is_inside_tree():
		var ends := voice.create_tween()
		ends.tween_interval(float(cue["for"]))
		ends.tween_callback(voice.stop)
		voice.set_meta("fade", ends)
	if not long:
		next_voice = (next_voice + 1) % voices.size()

## Sounds `key` once what `voice` is playing has ended, then to be heard whole
## itself (the level's flourish follows the stage's). Anything else that takes
## the voice first, or leaves the stage, drops it (_kill_fade).
func _voice_after(voice: AudioStreamPlayer, key: String, step: float, gain: float, bus: String) -> void:
	voice.set_meta("whole", false)
	_kill_fade(voice)
	var after := voice.create_tween()
	after.tween_interval(maxf(0.0, voice.stream.get_length() - voice.get_playback_position()) / voice.pitch_scale)
	after.tween_callback(func() -> void:
		_voice_cue(key, step, gain, bus)
		voice.set_meta("whole", true))
	voice.set_meta("fade", after)

# --- Placing: where on the listened camera's screen (SoundCues.PLACE) ---------

## The listened world's camera, if it shows one.
func _view_camera() -> Camera3D:
	var camera: Variant = _world.get("camera") if is_instance_valid(_world) else null
	return camera if is_instance_valid(camera) and camera is Camera3D and (camera as Camera3D).is_inside_tree() else null

## How a sound `x` across the screen (-1 one edge, 1 the other) and `distance` metres
## from the ears is heard in range `reach`: {bus, db}. Reads nothing else, so one spot
## always sounds the same.
static func placement(x: float, distance: float, reach: String) -> Dictionary:
	return {"bus": AudioMix.bus_for(AudioMix.pan_step(x), SoundFalloff.dull(reach, distance)), "db": SoundFalloff.db(reach, distance)}

## Where the listened world is heard from: its followed pip, else the ground at the
## middle of the camera's view. null with neither.
func _ears(camera: Camera3D) -> Variant:
	var pip: Variant = _world.sound_ears() if _world.has_method("sound_ears") else null
	if pip is Vector3: return pip
	var forward := -camera.global_basis.z
	if absf(forward.y) < 0.001: return null
	return camera.global_position - forward * (camera.global_position.y / forward.y)

## Where `at` shows across the camera's screen, -1 to 1 (0 behind it or with no screen).
func _screen_x(camera: Camera3D, at: Vector3) -> float:
	var width := camera.get_viewport().get_visible_rect().size.x
	return 0.0 if width <= 0.0 or camera.is_position_behind(at) else camera.unproject_position(at).x / width * 2.0 - 1.0

## Where an anchor (source_anchor) is heard, in range `reach` (its kind's when ""), or
## null when it plays unplaced, centred and whole: no camera shows the world, the world
## cannot place it, or it is the ears' own pip.
func _place(anchor: String, reach: String = "") -> Variant:
	if anchor.is_empty() or not is_instance_valid(_world) or not _world.has_method("sound_point"): return null
	if _world.has_method("sound_is_own") and _world.sound_is_own(anchor): return null
	if reach.is_empty(): reach = str(SoundCues.PLACE.reach.get(anchor.get_slice(":", 0), "room"))
	return _place_point(_world.sound_point(anchor), reach)

## {bus, db} for a sound at global point `at`, null without a point or a view to hear it in.
func _place_point(at: Variant, reach: String) -> Variant:
	var camera := _view_camera()
	if camera == null or not at is Vector3: return null
	var ears: Variant = _ears(camera)
	if not ears is Vector3: return null
	return placement(_screen_x(camera, at), SoundFalloff.distance(ears, at), reach)

# --- Place sounds: loops at places in the level (SoundCues.EMITTERS) ----------

## Finds the loudest of the world's place sounds that are in range in this stage, one
## voice a sound (at its nearest place), and fades voices to match.
func _sync_places() -> void:
	if place_voices.is_empty(): return
	var found := 0
	var emitters: Array = []
	if not _hushed() and is_instance_valid(_world) and _world.is_visible_in_tree() and _world.has_method("sound_emitters"): emitters = _world.sound_emitters()
	var camera := _view_camera() if not emitters.is_empty() else null
	var ears: Variant = _ears(camera) if camera != null and _sfx_on() else null
	if ears is Vector3:
		var stage := str(_world.sound_stage()) if _world.has_method("sound_stage") else turn_stage
		for name: String in emitter_table:
			var spec: Dictionary = emitter_table[name]
			var nearest := INF
			var at := Vector3.ZERO
			for emitter: Dictionary in emitters:
				if emitter.sound != name or not (emitter.stages.is_empty() or stage in emitter.stages): continue
				var there: Vector3 = _world.to_global(emitter.at)
				var far := SoundFalloff.distance(ears, there)
				if far < nearest:
					nearest = far
					at = there
			if nearest == INF or not SoundFalloff.has_range(spec.reach): continue
			var fall := SoundFalloff.db(spec.reach, nearest)
			# Quieter than a voice can be set is out of range.
			if float(spec.db) + fall <= SILENT_DB: continue
			found = _keep_loudest(found, name, float(spec.db) + fall, at)
	for index in range(place_voices.size()): _place_wanted[index] = 0
	# A sound already on a voice keeps it; a new one takes a silent voice.
	for pass_new in [false, true]:
		for pick in range(found):
			var voice := _place_names.find(_best_names[pick])
			if (voice < 0) != pass_new: continue
			var starting := voice < 0
			if starting:
				voice = _place_names.find("")
				if voice < 0: continue
			_aim_place(voice, pick, camera, ears, starting)
	var instant := _hushed() or not _sfx_on()
	for index in range(place_voices.size()):
		if _place_wanted[index] == 1 or _place_names[index].is_empty(): continue
		if instant: _stop_place(index)
		else: _place_target[index] = SILENT_DB
	# A world with no place sound has nothing to look for; it says when one comes (listen_to).
	var watch: bool = not instant and is_instance_valid(_world) and _world.has_method("sound_emitters") and (not _world.has_method("has_sound_places") or _world.has_sound_places())
	if _place_check.is_inside_tree():
		if watch and _place_check.is_stopped(): _place_check.start()
		elif not watch: _place_check.stop()
	set_process(_place_names.any(_has_sound))

static func _has_sound(name: String) -> bool:
	return not name.is_empty()

## Puts a sound into the loudest-first list of one check; answers how many it holds.
func _keep_loudest(found: int, name: String, db: float, at: Vector3) -> int:
	var slot := found
	while slot > 0 and _best_db[slot - 1] < db: slot -= 1
	if slot >= _best_names.size(): return found
	for move in range(mini(found, _best_names.size() - 1), slot, -1):
		_best_names[move] = _best_names[move - 1]
		_best_db[move] = _best_db[move - 1]
		_best_at[move] = _best_at[move - 1]
	_best_names[slot] = name
	_best_db[slot] = db
	_best_at[slot] = at
	return mini(found + 1, _best_names.size())

func _aim_place(index: int, pick: int, camera: Camera3D, ears: Vector3, starting: bool) -> void:
	var name := _best_names[pick]
	var spec: Dictionary = emitter_table[name]
	var voice := place_voices[index]
	var at := _best_at[pick]
	var side := AudioMix.pan_step(_screen_x(camera, at))
	var bus: StringName = AudioMix.bus_for(side, SoundFalloff.dull(spec.reach, SoundFalloff.distance(ears, at)))
	if voice.bus != bus: voice.bus = bus
	_place_wanted[index] = 1
	_place_target[index] = _best_db[pick]
	if not starting: return
	_place_names[index] = name
	_place_fade[index] = 0.0
	_place_db[index] = _best_db[pick]
	if not _looped.has(name): _looped[name] = _looping(SoundCues.clip(spec))
	voice.stream = _looped[name]
	voice.volume_db = SILENT_DB
	voice.play(loop_position(name))

## Where a place sound's loop stands now: it runs on the clock, heard or not, so one that
## comes back after walking away, a pause, a skip or a replay is where it would have been.
func loop_position(name: String) -> float:
	return fposmod(float(_now_msec()) / 1000.0, SoundCues.clip(emitter_table[name]).get_length())

func _now_msec() -> int:
	return Time.get_ticks_msec()

func _stop_place(index: int) -> void:
	_place_names[index] = ""
	_place_fade[index] = 0.0
	place_voices[index].stop()

## Glides every place voice to its level; idle (not processing) when none sounds.
func _process(delta: float) -> void:
	var busy := false
	for index in range(place_voices.size()):
		if _place_names[index].is_empty(): continue
		var leaving := _place_target[index] <= SILENT_DB
		_place_fade[index] = move_toward(_place_fade[index], 0.0 if leaving else 1.0, delta / PLACE_FADE)
		if leaving and _place_fade[index] <= 0.0:
			_stop_place(index)
			continue
		if not leaving: _place_db[index] = move_toward(_place_db[index], _place_target[index], delta * PLACE_SLEW_DB)
		place_voices[index].volume_db = maxf(_place_db[index] + linear_to_db(maxf(_place_fade[index], 0.001)), SILENT_DB)
		busy = true
	if not busy: set_process(false)

## Variant 0 is the cue's one pitch (its identity keeps the "keepsake" salt,
## so every keepsake beat keeps the pitch it always had). Variant n walks on
## from it, each step at least CUE_MIN_MOVE from the one before where the span
## allows, so a run of drops moves and is the same run on every tap.
static func fixed_pitch(key: String, variant: int = 0) -> float:
	var span: Vector2 = SoundCues.CUES.get(key, {}).get("range", Vector2.ZERO)
	var pitch := lerpf(span.x, span.y, identity_unit(["keepsake", key]))
	for step in range(1, variant + 1):
		pitch = spread_pitch(span, pitch, CUE_MIN_MOVE, identity_unit(["keepsake", key, step]))
	return pitch

static func reaction_pitch(identity: Array) -> float:
	var span: Vector2 = SoundCues.REACTION.range
	return lerpf(span.x, span.y, identity_unit(["end_reaction"] + identity + ["step"]))

static func reaction_gain(identity: Array) -> float:
	var span: Vector2 = SoundCues.REACTION.gain
	return lerpf(span.x, span.y, identity_unit(["end_reaction"] + identity + ["gain"]))

## A reaction made during a run (presentation/run_reaction_player.gd): the same
## pop, its pitch and gain from the turn being played, the spirit's slot, the
## reaction's index in its recorded track and its face. Neighbouring reactions of
## one track never share a pitch, and that walk reads only the track, so a
## reaction sounds the same live, as the friend's memory, on retry and in a replay.
## It never advances a turn's cue identities.
func play_run_reaction(slot: String, track: Array, index: int) -> void:
	if index < 0 or index >= track.size() or not _sfx_on() or _hushed() or voices.is_empty() or not _frame_allows_cue(): return
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	var placed: Variant = _place("spirit:" + slot)
	voice.bus = str(placed.bus) if placed != null else AudioMix.SFX
	voice.stream = SoundCues.REACTION.clip
	voice.pitch_scale = semitones_to_pitch(run_reaction_pitch(turn_chapter, turn_stage, slot, track, index))
	var span: Vector2 = SoundCues.REACTION.gain
	voice.volume_db = CUE_DB + float(SoundCues.REACTION.db) + lerpf(span.x, span.y, identity_unit(_run_reaction_id(turn_chapter, turn_stage, slot, track, index) + ["gain"])) + (float(placed.db) if placed != null else 0.0)
	voice.play()

static func run_reaction_pitch(chapter: String, stage: String, slot: String, track: Array, index: int) -> float:
	var pitch := NO_PITCH
	for step in range(index + 1):
		pitch = spread_pitch(SoundCues.REACTION.range, pitch, CUE_MIN_MOVE, identity_unit(_run_reaction_id(chapter, stage, slot, track, step) + ["step"]))
	return pitch

static func _run_reaction_id(chapter: String, stage: String, slot: String, track: Array, index: int) -> Array:
	return ["run_reaction", chapter, stage, slot, index, str(track[index].get("id", ""))]

func stop_reunion() -> void:
	if is_instance_valid(reunion_voice): reunion_voice.stop()

func _update_ambience() -> void:
	if not is_instance_valid(ambience):
		return
	if _hushed() or not _ambience_on():
		ambience.stop()
	elif not ambience.playing:
		ambience.play()
	_sync_loops()
	_sync_music()

# --- Music: one track per place, on its own bus -------------------------------

## A place's track: its chapter descriptor's "music", else
## MUSIC_DIR/<chapter id>.ogg ("home" for Home). Only a path: whether the file
## exists is the loader's answer.
static func track_of(place: String, chapter: Dictionary) -> String:
	if place.is_empty(): return ""
	var set := str(chapter.get("music", ""))
	return set if not set.is_empty() else "%s%s.ogg" % [MUSIC_DIR, place.get_slice("@", 0)]

## The current place's track. A place with none on screen (a menu with no
## world, a level still loading) keeps the last place's; before any, silence.
func music_track() -> String:
	if not place().is_empty(): _music_place = place()
	var track := track_of(_music_place, SoundCues.Index.data(_music_place))
	return _record_for(track) if track == track_of(MUSIC_HOME, {}) else track

## The chosen record's file in place of Home's track while its switch is on:
## Home's switch on the Home island, Menus' on every other screen (a screen with
## no world, or one covering Home). Anything else keeps `track`.
func _record_for(track: String) -> String:
	if not record_source.is_valid(): return track
	var chosen := str(record_source.call())
	if chosen.is_empty(): return track
	var on_home: bool = not covered and (not screen_is_home.is_valid() or bool(screen_is_home.call()))
	if not (record_home if on_home else record_menus): return track
	# Until its file is on the phone, the place's own track keeps playing.
	return chosen if music_loader.call(chosen) != null else track

## Plays the record at `path` over whatever is current, from its start, until
## stop_preview (the Wardrobe's listen before buying; never with Music at 0 or
## the app in the background).
## False when the file is missing, and then no earlier preview keeps playing over that record.
func play_preview(path: String) -> bool:
	if path.is_empty() or music_loader.call(path) == null:
		stop_preview()
		return false
	preview_path = path
	# The chosen record already sounding starts again from its top.
	if music_path == path: music_path = ""
	_sync_music()
	preview_changed.emit()
	return true

## Back to the current place's track (Home's chosen record included).
func stop_preview() -> void:
	if preview_path.is_empty(): return
	preview_path = ""
	_sync_music()
	preview_changed.emit()

## Brings the music in line with the screen and the chosen record (Main calls it when the
## screen, the wardrobe's look or a switch changes).
func refresh_music() -> void:
	_sync_music()

## An ending scene starts: its level's track sounds through it. A screen with no
## place yet takes the scene's chapter as its place, and a track resting between
## plays comes back in now, at its next section, rather than leaving the scene silent.
## Music and ambience hush for a breath first, then the ending swells in (AudioMix.hush).
func start_scene_music(chapter: String) -> void:
	if place().is_empty() and not chapter.is_empty():
		idle_place = chapter
		_sync_loops()
		_sync_reverb()
	if _sfx_on() and not backgrounded: AudioMix.hush()
	_sync_music()
	if music_path.is_empty() or _music_gap == null or _music_gap.is_stopped(): return
	_music_gap.stop()
	_on_music_gap_due()

## An ending scene starts: the pips' steps and hops count from its start, so
## every rewatch sounds the same.
func restart_steps() -> void:
	for key: String in _ordinals.keys():
		if key.ends_with("|footstep") or key.contains("|hop:"): _ordinals.erase(key)
	_step_detunes.clear()

func _music_hushed() -> bool:
	return backgrounded or music_covered

func _load_music(path: String) -> AudioStream:
	if RecordDownloads.is_path(path): return RecordDownloads.stream(path)
	var track := downloaded_track(path)
	if not track.is_empty():
		var there := LevelMusic.ready(track)
		var stream := LevelMusic.stream(track)
		# A damaged file was just removed: the level asks for it again.
		if there and stream == null and not LevelMusic.ready(track):
			_music_asked = ""
			_sync_music.call_deferred()
		return stream
	return LazyScripts.fetch(path) as AudioStream if ResourceLoader.exists(path) else null

## The download a music path names (services/level_music.gd), "" for a track in the app.
static func downloaded_track(path: String) -> String:
	var track := path.get_file().get_basename()
	return track if path.begins_with(MUSIC_DIR) and LevelMusic.Files.FILES.has(track) else ""

## Plays the current place's track once, then rests (nature sounds only) and
## plays it again from the next section; crossfades when the track changes.
## It plays on every screen, menus, pause, waiting and screens with no world
## included (Home's track on Home and its menus, the level's through a level);
## silence only when Music is at 0, the app is in the background, a
## child with its own music covers this screen or the file is missing.
func _sync_music() -> void:
	if music_voices.is_empty(): return
	_want_level_music()
	var path := ""
	if _music_on() and not _music_hushed():
		path = preview_path if not preview_path.is_empty() else music_track()
	var stream: AudioStream = music_loader.call(path) if not path.is_empty() else null
	if stream == null: path = ""
	if path == music_path: return
	var instant := path.is_empty() and (not _music_on() or _music_hushed())
	if instant:
		# Music went to 0, or the app is hushed: a voice still fading out goes too.
		for voice in music_voices: _fade_music(voice, SILENT_DB, true, true)
	var old := _music_voice
	music_path = path
	_music_voice = null
	_music_gap.stop()
	if old != null: _fade_music(old, SILENT_DB, instant, true)
	_note_record()
	if path.is_empty():
		_level_ambience()
		return
	# The place's track last heard resumes at its next section; a new place starts its first track at 0.
	var file := path
	if _music_section_path == partner_of(path):
		var second: AudioStream = music_loader.call(_music_section_path)
		if second != null:
			file = _music_section_path
			stream = second
	elif _music_section_path != path: _music_sections.clear()
	# A preview starts at the top of the record.
	_start_music(file, stream, 0 if path == preview_path else _next_section(file), old)

## A level on screen (not one a child covers) whose tracks are downloads asks for them once:
## it is how a friend's room or a replay brings a level's music without Full Journey.
func _want_level_music() -> void:
	var here := place()
	if here == _music_asked or music_covered or LevelMusic.tracks(here).is_empty(): return
	_music_asked = here
	LevelMusicNotice.level_opened(here)

## The level up now was silent for want of this file: it fades in.
func _on_download_arrived(id: String) -> void:
	if not id in LevelMusic.tracks(place()) or not music_path.is_empty(): return
	_music_fade = ARRIVAL_FADE
	_sync_music()
	_music_fade = MUSIC_FADE

## Tells listeners (the pill) when the record sounding changed.
func _note_record() -> void:
	var now := music_path if RecordDownloads.is_path(music_path) else ""
	if now == _record_shown: return
	_record_shown = now
	record_changed.emit()

## The record file sounding now ("" when none is).
func record_playing() -> String:
	return _record_shown

## Whether music is sounding right now: false in the rest between plays and while no track is chosen
## (the pill's disc turns only while it is).
func music_sounding() -> bool:
	return not music_path.is_empty() and is_instance_valid(_music_voice) and _music_voice.playing and (_music_gap == null or _music_gap.is_stopped())

## The ambience sits low under sounding music and comes up while there is none. Called where
## music starts or stops; an unchanged level leaves a glide already on its way alone.
func _level_ambience() -> void:
	var mix: Dictionary = SoundCues.LOOPS.ambience
	var sounding := music_sounding()
	var db := float(mix.db if sounding else mix.rest_db)
	if db == _ambience_db: return
	_ambience_db = db
	if _ambience_glide != null: _ambience_glide.kill()
	if not ambience.playing:
		ambience.volume_db = db
		return
	_ambience_glide = ambience.create_tween()
	_ambience_glide.tween_property(ambience, "volume_db", db, _music_fade if sounding else float(mix.rise))

## A place's second track sits beside its first as <name>-2.ogg; each is the
## other's partner, and the two take turns after every rest.
static func partner_of(path: String) -> String:
	var base := path.get_basename()
	var other := base.trim_suffix(SECOND_TRACK) if base.ends_with(SECOND_TRACK) else base + SECOND_TRACK
	return "%s.%s" % [other, path.get_extension()]

## Both tracks of a place share its section times.
static func _sections_of(path: String) -> Array:
	return SoundCues.MUSIC_SECTIONS.get(path.get_file().get_slice(".", 0).trim_suffix(SECOND_TRACK), SoundCues.MUSIC_DEFAULT_SECTIONS)

## The section after the one `file` last started at, 0 if it has not played here.
func _next_section(file: String) -> int:
	return (int(_music_sections[file]) + 1) % _sections_of(file).size() if _music_sections.has(file) else 0

## Starts the track once (no loop) at a section, fading in from silence.
func _start_music(path: String, stream: AudioStream, section: int, old: AudioStreamPlayer) -> void:
	var next: AudioStreamPlayer = music_voices[1] if old == music_voices[0] else music_voices[0]
	next.stop()
	_kill_fade(next)
	var track: AudioStream = stream.duplicate()
	if "loop" in track: track.loop = false
	elif track is AudioStreamWAV: track.loop_mode = AudioStreamWAV.LOOP_DISABLED
	next.stream = track
	next.volume_db = SILENT_DB
	_music_section = section
	_music_section_path = path
	_music_sections[path] = section
	next.play(float(_sections_of(path)[section]))
	_music_voice = next
	_fade_music(next, MUSIC_DB, false, false)
	_level_ambience()

## The sounding track ended: rest for a while, then play again.
func _on_music_finished(voice: AudioStreamPlayer) -> void:
	if voice != _music_voice or music_path.is_empty(): return
	# A preview plays once, then the place's own track comes back (the same record, if it is the chosen one: it rests as any track does).
	var ended := preview_path
	if not ended.is_empty() and music_path == ended:
		preview_path = ""
		_sync_music()
		preview_changed.emit()
		if music_path != ended: return
	_music_gap.start(maxf(float(music_gap_picker.call()), 0.01))
	_level_ambience()

func _pick_music_gap() -> float:
	return randf_range(SoundCues.MUSIC_GAP_MIN, SoundCues.MUSIC_GAP_MAX)

## The rest is over: the place's other track if it has one, else the same
## track, from that track's next section.
func _on_music_gap_due() -> void:
	if music_path.is_empty(): return
	var file := partner_of(_music_section_path)
	var stream: AudioStream = music_loader.call(file)
	if stream == null:
		file = _music_section_path
		stream = music_loader.call(file)
	if stream == null: return
	var old := _music_voice
	_music_voice = null
	_start_music(file, stream, _next_section(file), old)

func _fade_music(voice: AudioStreamPlayer, target_db: float, instant: bool, stop_after: bool) -> void:
	_kill_fade(voice)
	if instant or not voice.is_inside_tree() or not voice.playing:
		if stop_after: voice.stop()
		else: voice.volume_db = target_db
		return
	var tween := voice.create_tween()
	tween.tween_property(voice, "volume_db", target_db, MUSIC_FADE if stop_after else _music_fade)
	if stop_after: tween.tween_callback(voice.stop)
	voice.set_meta("fade", tween)

# --- Loops: moving mechanisms and place beds ---------------------------------

## The world's mechanism started (1 up or out, -1 down or in) or stopped (0).
## A start from still begins the move's time (SoundCues.MOTION max_seconds);
## a turn keeps it, so a move that flips back and forth is bounded too.
func _on_mechanism_moving(kind: String, id: String, direction: int) -> void:
	if direction == 0: _motions.erase(id)
	elif SoundCues.MOTION.has(kind):
		var since: int = _motions[id].since if _motions.has(id) else Time.get_ticks_msec()
		_motions[id] = {"kind": kind, "direction": direction, "since": since}
	_sync_loops()

## True once a move has sounded longer than its kind allows: a world that
## keeps reporting it (it stopped advancing, or never settles) goes quiet.
static func motion_spent(motion: Dictionary, now_msec: int) -> bool:
	var limit := float(SoundCues.MOTION[motion.kind].get("max_seconds", SoundCues.MOTION_MAX_SECONDS))
	return limit > 0.0 and now_msec - int(motion.since) > int(limit * 1000.0)

## The bed of the place on screen: the turn's chapter, else the idle place.
func place() -> String:
	return turn_chapter if in_turn() else idle_place

## Brings every loop and bed in line with what should sound now. Beds play
## while the world is on screen; mechanism loops only while it also moves.
func _sync_loops() -> void:
	if loop_voices.is_empty(): return
	var audible := (_sfx_on() or _ambience_on()) and not _hushed() and is_instance_valid(_world) and _world.is_visible_in_tree()
	# A world whose frames do not run (paused or disabled) moves nothing.
	var moving := audible and _world.is_processing() and _world.can_process()
	var wanted := {}
	var calls := ""
	if audible:
		for bed: String in SoundCues.beds(place()):
			if SoundCues.CALLS.has(bed): calls = bed
			else: wanted["bed:" + bed] = {"loop": bed, "pitch": 0.0, "bed": true}
	if moving:
		var now := Time.get_ticks_msec()
		for id: String in _motions:
			if motion_spent(_motions[id], now): continue
			var motion: Dictionary = SoundCues.MOTION[_motions[id].kind]
			wanted[id] = {"loop": motion.loop, "pitch": float(motion.pitch) + (float(motion.rise) if int(_motions[id].direction) > 0 else 0.0), "bed": false, "reach": motion.reach}
	var instant := not (_sfx_on() or _ambience_on()) or _hushed()
	_set_calls(calls, instant)
	for id: String in _sounding.keys():
		if not wanted.has(id): _release(_sounding[id], id, instant)
	for id: String in wanted:
		var spec: Dictionary = wanted[id]
		var voice: AudioStreamPlayer = _sounding.get(id)
		if voice == null:
			voice = _free_voice(bed_voices if spec.bed else loop_voices)
			if voice == null: continue
			_sounding[id] = voice
			voice.set_meta("sounding", id)
			voice.stream = _looped_clip(spec.loop)
			voice.volume_db = SILENT_DB
			voice.play()
		voice.pitch_scale = semitones_to_pitch(spec.pitch)
		var level := float(SoundCues.LOOPS[spec.loop].db)
		if not spec.bed:
			# A moving machine is heard from where it moves; half dB steps spare a new fade every check.
			var placed: Variant = _place("motion:" + id, str(spec.reach))
			voice.bus = str(placed.bus) if placed != null else AudioMix.SFX
			if placed != null: level += snappedf(float(placed.db), 0.5)
		_fade(voice, level)
	# Only a listened world with something to play needs watching.
	var watch := is_instance_valid(_world) and not instant and (not _motions.is_empty() or not SoundCues.beds(place()).is_empty())
	if is_instance_valid(_world_check) and _world_check.is_inside_tree():
		if watch and _world_check.is_stopped(): _world_check.start()
		elif not watch and not _world_check.is_stopped(): _world_check.stop()
	_sync_places()

# --- Calls: sparse one-shots over a bed (SoundCues.CALLS) ---------------------

## Starts or stops the place's calls. A new set waits its `first` span before
## singing; leaving fades a call that is still singing. A set whose timer has
## stopped (a call was due while its world hid) is armed again.
func _set_calls(key: String, instant: bool) -> void:
	if not is_instance_valid(_call_timer): return
	if key == calling and (key.is_empty() or not _call_timer.is_stopped()): return
	if key != calling:
		calling = key
		_call_timer.stop()
		if is_instance_valid(call_voice) and call_voice.playing: _release(call_voice, "", instant)
		_last_call = -1
		_call_pitch = NO_PITCH
	if key.is_empty() or not _call_timer.is_inside_tree(): return
	var first: Vector2 = SoundCues.CALLS[key].first
	_call_timer.start(variation.randf_range(first.x, first.y))

## Sings the next call and sets the timer for the one after it.
func _on_call_due() -> void:
	if calling.is_empty() or not _ambience_on() or _hushed() or not is_instance_valid(call_voice): return
	if not is_instance_valid(_world) or not _world.is_visible_in_tree(): return
	var spec: Dictionary = SoundCues.CALLS[calling]
	var pick := next_call(spec, variation, _last_call, _call_pitch)
	_last_call = pick.variant
	_call_pitch = pick.pitch
	var variant: Dictionary = spec.variants[pick.variant]
	_kill_fade(call_voice)
	call_voice.stream = variant.clip
	call_voice.pitch_scale = semitones_to_pitch(pick.pitch + float(variant.get("pitch", 0.0)))
	call_voice.volume_db = float(spec.db) + float(variant.get("db", 0.0)) + pick.gain + _call_lift()
	call_voice.play()
	_call_timer.start(variant.clip.get_length() / call_voice.pitch_scale + pick.gap)

## dB the world on screen adds to its calls (a property "call_lift_db"): a
## place whose far sounds grow stage by stage (Fog Marsh's hiss).
func _call_lift() -> float:
	var lift: Variant = _world.get("call_lift_db") if is_instance_valid(_world) else null
	return float(lift) if lift is float else 0.0

## The next call of a set: a variant other than `last`, a pitch at least
## min_move from `last_pitch`, a gain, and the quiet gap after it ends. Draws
## the same four numbers from `rng` every time.
static func next_call(spec: Dictionary, rng: RandomNumberGenerator, last: int, last_pitch: float) -> Dictionary:
	var count: int = spec.variants.size()
	var repeat_free := last >= 0 and last < count and count > 1
	var variant := rng.randi_range(0, count - (2 if repeat_free else 1))
	if repeat_free and variant >= last: variant += 1
	var pitch := spread_pitch(spec.pitch, last_pitch, float(spec.min_move), rng.randf())
	var gain := rng.randf_range(spec.gain.x, spec.gain.y)
	var gap := rng.randf_range(spec.gap.x, spec.gap.y)
	return {"variant": variant, "pitch": pitch, "gain": gain, "gap": gap}

func _free_voice(pool: Array[AudioStreamPlayer]) -> AudioStreamPlayer:
	for voice: AudioStreamPlayer in pool:
		if str(voice.get_meta("sounding", "")).is_empty(): return voice
	return null

func _looped_clip(loop: String) -> AudioStreamWAV:
	if not _looped.has(loop): _looped[loop] = _looping(SoundCues.LOOPS[loop].clip)
	return _looped[loop]

func _fade(voice: AudioStreamPlayer, target_db: float) -> void:
	if is_equal_approx(float(voice.get_meta("target_db", SILENT_DB)), target_db): return
	voice.set_meta("target_db", target_db)
	_kill_fade(voice)
	if not voice.is_inside_tree():
		voice.volume_db = target_db
		return
	var tween := voice.create_tween()
	tween.tween_property(voice, "volume_db", target_db, LOOP_FADE)
	voice.set_meta("fade", tween)

## Frees the voice; it fades out first unless sound just went off.
func _release(voice: AudioStreamPlayer, id: String, instant: bool) -> void:
	_sounding.erase(id)
	voice.set_meta("sounding", "")
	voice.set_meta("target_db", SILENT_DB)
	_kill_fade(voice)
	if instant or not voice.is_inside_tree() or not voice.playing:
		voice.stop()
		return
	var tween := voice.create_tween()
	tween.tween_property(voice, "volume_db", SILENT_DB, LOOP_FADE)
	# A voice taken again during the fade keeps playing.
	tween.tween_callback(func(): if str(voice.get_meta("sounding", "")).is_empty(): voice.stop())
	voice.set_meta("fade", tween)

func _kill_fade(voice: AudioStreamPlayer) -> void:
	if not voice.has_meta("fade"): return
	var tween: Variant = voice.get_meta("fade")
	if tween is Tween and (tween as Tween).is_valid(): (tween as Tween).kill()
