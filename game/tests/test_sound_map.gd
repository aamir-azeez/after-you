extends SceneTree
## Event to sound: what each chapter's real controller passes to the soundscape
## for every simulation event, through the production advance_input path
## (relay_preview.gd). The simulation, world, HUD and soundscape are stubs, so only
## the controller's mapping runs. "audible" says whether the soundscape has a
## clip for the cue; anything else is silent. Moving the mapping into data
## must leave tests/fixtures/golden/sound_map.json unchanged.
## See tests/golden_support.gd to regenerate after an intended change.
const Golden = preload("res://tests/golden_support.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RelayPreview = preload("res://relay_preview.gd")
const Soundscape = preload("res://services/soundscape.gd")
const ReplayGolden = preload("res://tests/test_replay_golden.gd")
const ChapterSoundMap = preload("res://services/chapter_sound_map.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const PropStyles = preload("res://content/dressing/prop_styles.gd")
const Index = preload("res://content/chapters/index.gd")
const LeverPiece = preload("res://presentation/kit/pieces/lever.gd")
const GOLDEN := "sound_map.json"
## Every event name the engines under game/core append, with probes for the
## prefixed forms, plus an unknown name. Events seen in the replay golden are
## added at run time, so a real event can never be missing from the table.
const EVENTS := ["bell", "bridge_opened", "bridge_opened:probe-route", "drop", "handoff_claim", "handoff_offer", "item_caught:probe-item",
	"item_given:probe-item", "item_landed:probe-item", "item_lost:probe-item", "ability:sleep:p0", "swapped", "lifesaved:p0", "item_put:probe-item", "item_taken:probe-item", "item_thrown:probe-item", "knocked:probe-swing", "rode:probe-platform", "sank:probe-stone", "stepped_back:p0", "tipping:probe-wheel", "lever", "selector:probe-selector", "stage_complete", "turn_finished", "unknown-probe-event"]
## Places whose world shows water, and the beds that sound like it.
const WATER_PLACES := ["turn-of-the-tide@3", "sleeping-lighthouse@3", "the-wishing-well@2"]
const WATER_BEDS := ["water_near", "water_far", "shore", "well_drips"]
var checks := 0
var failures := 0

class SoundRecorder extends Node:
	var calls: Array = []
	func consume_events(events: Array, live_play: bool) -> void:
		calls.append({"events": events.duplicate(), "live": live_play, "sources": []})
	## Controllers name who caused each cue so its pitch follows the event.
	func consume_turn_events(events: Array, sources: Array, live_play: bool) -> void:
		consume_events(events, live_play)
		calls[-1].sources = sources.duplicate()

class EventSim extends RefCounted:
	var events: Array = []
	var error := ""
	var tick := 1
	var finished := false
	func step(_input: Dictionary = {}) -> Dictionary:
		return snapshot()
	func snapshot() -> Dictionary:
		return {"tick": 1, "role": "a", "events": events.duplicate(), "finished": false, "complete": false, "can_commit": false,
			"duration_ticks": 900, "message": "", "context_action": {"id": "none", "label": "Action", "enabled": false, "target_id": ""}}
	func context_action() -> Dictionary:
		return {"id": "none", "label": "Action", "enabled": false, "target_id": ""}

class WorldStub extends Node3D:
	var presented := 0
	func present(_state: Dictionary, _immediate: bool = false) -> void:
		presented += 1

class ControlsStub extends CanvasLayer:
	var updates := 0
	func update_state(_title: String, _remaining: float, _state: Dictionary, _live: bool) -> void:
		updates += 1
	func show_tries(_tries: int) -> void: pass
	func show_penalty(_seconds: int) -> void: pass
	func card_picture(_action: Callable) -> Button: return null
	func show_elder(_available: bool, _have: int, _heard: int, _total: int, _ask: Callable) -> void: pass

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	var events := _events()
	var table: Dictionary = {}
	for key: String in Golden.GOLDEN_KEYS:
		table[key] = _chapter(key, events)
	_check_known_fields()
	_check_look_cues()
	_check_look_identity()
	_check_world_moments()
	_check_item_foley()
	_check_fixed_cues(events)
	_check_water_beds()
	var result := Golden.check(GOLDEN, {"events": events, "chapters": table, "audible_cues": Soundscape.CLIPS.keys()})
	for message: String in result.messages:
		push_error(message)
	_check(result.ok, "Event to sound mapping matches golden " + GOLDEN)
	print("SOUND MAP: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Cues only keepsakes and screens play (soundscape play_fixed_cue) share no
## name with any engine event, so no chapter starts sounding one by accident.
func _check_fixed_cues(events: Array) -> void:
	var fixed := SoundCues.CUES.keys().filter(func(key: String) -> bool: return SoundCues.is_fixed(key))
	_check(fixed.has("drip") and fixed.has("slosh") and fixed.has("ui_pollen"), "Keepsake water and screen confirmations are fixed cues: %s" % [fixed])
	for key: String in fixed:
		_check(not events.has(key), "No engine event is named like the fixed cue " + key)

## Every place whose world shows water has water under it: a wash, the shore or
## drops down a well, from services/sound_cues.gd LOOPS and CALLS.
func _check_water_beds() -> void:
	for place: String in WATER_PLACES:
		var beds := SoundCues.beds(place)
		_check(beds.any(func(bed: String) -> bool: return bed in WATER_BEDS), "%s has a water bed: %s" % [place, beds])
		_check(SoundCues.bed_problems(beds).is_empty(), "%s's beds are loops or one set of calls" % place)

## remember() tracks every field a snapshot has, but only some chapter
## families diff each one. A chapter that does not diff a field (here a
## physical chapter whose snapshot also carries controls) still plays the
## events for it, so a future snapshot field cannot silence its switches.
func _check_known_fields() -> void:
	var start := {"role": "a", "controls": {"probe": "up"}, "events": []}
	var seen := ChapterSoundMap.remember(start)
	var sounds := ChapterSoundMap.cues("high-and-low@2", {"role": "a", "controls": {"probe": "down"}, "events": ["selector:probe"]}, seen)
	_check(sounds.cues == ["switch_set"] and sounds.sources == ["selector:probe|selector:probe"], "A switch in a chapter that does not diff controls still sounds: " + str(sounds))

## A control drawn as a machine (a piece style pinned in "piece_styles") plays its style's
## cue in every chapter that names one, from the change (a selector from its
## event too), under the control's own identity; one with no look keeps the
## shared lever and switch cues.
func _check_look_cues() -> void:
	var kinds: Array = LeverPiece.MACHINES + ["valve", "ribbon_reel"]
	_check(kinds.size() == SoundCues.LOOK_CUES.size() and kinds.all(func(kind): return SoundCues.LOOK_CUES.has(kind)), "Every lever look has its own cues and no cue names a look that does not exist")
	var looked := 0
	for key: String in Golden.GOLDEN_KEYS:
		var chapter := Index.data(key)
		var looks: Dictionary = chapter.get("piece_styles", {})
		if looks.is_empty() or not Registry.is_cooperative(key): continue
		for id: String in looks:
			var kind := str(looks[id])
			if not SoundCues.LOOK_CUES.has(kind): continue
			var pair: Array = SoundCues.LOOK_CUES[kind]
			looked += 1
			if kind in LeverPiece.MACHINES:
				var seen := ChapterSoundMap.remember({"role": "a", "levers": {id: false}, "events": []})
				var pulled := ChapterSoundMap.cues(key, {"role": "a", "levers": {id: true}, "events": ["lever"]}, seen)
				var let_go := ChapterSoundMap.cues(key, {"role": "b", "levers": {id: false}, "events": []}, seen)
				var source := "lever:%s|lever:%s" % [id, id]
				_check(pulled.cues == [pair[0]] and pulled.sources == [source], "A %s pulled plays its own cue under its own name: %s %s %s" % [kind, key, id, pulled])
				_check(let_go.cues == [pair[1]] and let_go.sources == [source], "A %s let go (here the memory's) plays its let-go cue: %s %s %s" % [kind, key, id, let_go])
			else:
				var water: Dictionary = chapter.get("water_levels", {})
				var levels: Array = water.get(id, ["one", "two"])
				var seen := ChapterSoundMap.remember({"role": "a", "controls": {id: levels[0]}, "events": []})
				var turned := ChapterSoundMap.cues(key, {"role": "a", "controls": {id: levels[1]}, "events": ["selector:" + id]}, seen)
				var expected: Array = [pair[0], "water_rise"] if water.has(id) else [pair[0]]
				_check(turned.cues == expected and turned.sources[0] == "selector:%s|selector:%s" % [id, id], "A %s turned plays its own cue, and its water still moves: %s %s %s" % [kind, key, id, turned])
				var event_only := ChapterSoundMap.cues(key, {"role": "b", "events": ["selector:" + id]})
				_check(event_only.cues == [pair[0]] and event_only.sources == turned.sources.slice(0, 1), "A %s heard from its event alone plays the same cue and identity: %s %s" % [kind, key, id])
	_check(looked > 0, "Some pinned chapter draws a control as a machine")
	# Turn of the Tide's boom pin lever and slipway winch have no look.
	var plain_seen := ChapterSoundMap.remember({"role": "a", "levers": {"boom-pin": false}, "controls": {"winch": "stowed"}, "events": []})
	var plain := ChapterSoundMap.cues("turn-of-the-tide@3", {"role": "a", "levers": {"boom-pin": true}, "controls": {"winch": "slip"}, "events": []}, plain_seen)
	_check(plain.cues == ["lever_pulled", "switch_set"], "A control with no look keeps the shared lever and switch cues: " + str(plain))

## The world moments that had no sound (a pressure pad, an item taken, put down,
## set on a pedestal or handed over, the goal lit, a platform ride, a stone going
## under, a knock, a teeter) each give their cue exactly once, from the change
## or the event, and nothing on a tick where nothing changed. One shared path,
## so any chapter hears them: the key only picks a journey chapter.
func _check_world_moments() -> void:
	var key := "turn-of-the-tide@3"
	var seen := ChapterSoundMap.remember({"role": "a", "hold_pads": {"plate": false}, "objective_done": false, "events": []})
	var pressed := ChapterSoundMap.cues(key, {"role": "a", "hold_pads": {"plate": true}, "objective_done": false, "events": []}, seen)
	_check(pressed.cues == ["pad_pressed"] and pressed.sources == ["pad:plate|pad:plate"], "A pad pressed sounds once, named by the pad: " + str(pressed))
	var held := ChapterSoundMap.cues(key, {"role": "a", "hold_pads": {"plate": true}, "objective_done": false, "events": []}, seen)
	_check(held.cues.is_empty(), "A pad held down is silent: " + str(held))
	var released := ChapterSoundMap.cues(key, {"role": "a", "hold_pads": {"plate": false}, "objective_done": false, "events": []}, seen)
	_check(released.cues == ["pad_released"], "A pad let go sounds once: " + str(released))
	var lit := ChapterSoundMap.cues(key, {"role": "a", "hold_pads": {"plate": false}, "objective_done": true, "events": []}, seen)
	_check(lit.cues == ["goal_lit"], "The goal lighting sounds once: " + str(lit))
	var again := ChapterSoundMap.cues(key, {"role": "a", "hold_pads": {"plate": false}, "objective_done": true, "events": []}, seen)
	_check(again.cues.is_empty(), "A goal that stays lit is silent: " + str(again))
	var relit := ChapterSoundMap.cues(key, {"role": "a", "hold_pads": {"plate": false}, "objective_done": false, "events": []}, seen)
	var back := ChapterSoundMap.cues(key, {"role": "a", "hold_pads": {"plate": false}, "objective_done": true, "events": []}, seen)
	_check(relit.cues.is_empty() and back.cues.is_empty(), "A pip leaving the goal and returning does not light it twice")
	var rung := ChapterSoundMap.cues(key, {"role": "b", "objective_done": true, "events": ["bell"]}, ChapterSoundMap.remember({"role": "b", "objective_done": false, "events": []}))
	_check(rung.cues == ["bell_rung"], "A bell rung on the tick the goal lights is the one sound: " + str(rung))
	var items := {"key": {"holder": "", "spot": "", "x": 0, "z": 0, "height": 0, "surface_id": "shore"}}
	var moments := {"item_given:key": "item_given", "rode:lift": "platform_rode", "sank:stone": "stone_sank",
		"knocked:swing": "spirit_knocked", "tipping:wheel": "spirit_teeter", "stepped_back:p0": "spirit_teeter",
		"ability:sleep:p0": "ability_sleep", "swapped": "swap_sparkle", "lifesaved:p0": "lifesaver_pop", "item_lost:key": "item_lost", "boosted:p0": "swap_sparkle"}
	for event: String in moments:
		var heard := ChapterSoundMap.cues(key, {"role": "a", "mechanisms": {"items": items}, "events": [event]})
		_check(heard.cues == [moments[event]] and heard.sources.size() == 1, "%s sounds %s once: %s" % [event, moments[event], heard])
		_check(Soundscape.CLIPS.has(moments[event]), moments[event] + " has a clip")
	items["key"].spot = "bell-pedestal"
	var placed := ChapterSoundMap.cues(key, {"role": "a", "mechanisms": {"items": items}, "events": ["item_put:key"]})
	_check(placed.cues == ["item_placed"], "An item put on a goal's pedestal is placed: " + str(placed))
	var quiet := ChapterSoundMap.cues(key, {"role": "a", "mechanisms": {"items": items}, "events": []})
	_check(quiet.cues.is_empty(), "A tick with no event and no change is silent")
	for cue: String in ["pad_pressed", "pad_released", "item_placed", "item_given", "goal_lit", "platform_rode", "stone_sank", "spirit_knocked"]:
		_check(int(SoundCues.CUES[cue].get("db", 0.0)) <= 0 and not SoundCues.is_fixed(cue), cue + " is no louder than the lever's click")
	# The abilities' sounds are named by what moved, so live, replay and memory share one pitch.
	for event: String in ["ability:sleep:p0", "swapped", "lifesaved:p0", "item_lost:key"]:
		for role: String in ["a", "b"]:
			var named := ChapterSoundMap.cues(key, {"role": role, "events": [event]})
			_check(named.sources == [event + "|" + event], "%s is named by the event alone for role %s: %s" % [event, role, named.sources])
	for cue: String in ["throw_charge", "throw_aim", "ui_ability_equip", "ui_ability_up_2", "ui_ability_up_3", "ui_level_up"]:
		_check(SoundCues.is_fixed(cue) and SoundCues.CUES[cue].range.x == SoundCues.CUES[cue].range.y, cue + " is a fixed cue at one pitch")
	_check(SoundCues.is_fixed("spirit_woke") and SoundCues.CUES.spirit_woke.db <= -8.0, "A pip's wake is a quiet fixed cue")

## An item taken or put down sounds by its style's material: every style resolves to a pick-up and a
## put-down cue that exists with a clip, an untagged one gets the default, the takes rotate in the order
## heard and start over in a fresh memory (live, replay and retry agree), and a pedestal still places.
func _check_item_foley() -> void:
	for sound: String in SoundCues.ITEM_SOUNDS:
		for up: bool in [true, false]:
			for take in range(SoundCues.ITEM_TAKES):
				var cue := SoundCues.item_cue(sound, up, take)
				_check(SoundCues.CUES.has(cue) and Soundscape.CLIPS.has(cue), "%s is a cue with a clip" % cue)
				_check(int(SoundCues.CUES[cue].get("db", 0.0)) <= 0, cue + " is no louder than the lever's click")
	for style: String in PropStyles.SLOTS.carried_item:
		var spec := PropStyles.style("carried_item", style)
		var sound := str(spec.get("sound", spec.get("material", "")))
		_check(sound.is_empty() or SoundCues.ITEM_SOUNDS.has(sound), "Item style %s names a known sound: %s" % [style, sound])
		_check(SoundCues.CUES.has(SoundCues.item_cue(sound, true, 0)) and SoundCues.CUES.has(SoundCues.item_cue(sound, false, 0)), "Item style %s has a pick-up and a put-down cue" % style)
	_check(SoundCues.item_cue("", true, 0) == SoundCues.item_cue(SoundCues.ITEM_DEFAULT_SOUND, true, 0), "An item with no material sounds as the default")
	_check(SoundCues.item_cue("no-such-material", false, 1) == SoundCues.item_cue(SoundCues.ITEM_DEFAULT_SOUND, false, 1), "An unknown material sounds as the default")
	var key := "turn-of-the-tide@3"
	var items := {"key": {"holder": "", "spot": "", "x": 0, "z": 0, "height": 0, "surface_id": "shore"}}
	var state := {"role": "a", "mechanisms": {"items": items}, "events": ["item_taken:key", "item_put:key", "item_taken:key"]}
	var first := ChapterSoundMap.cues(key, state, {})
	var again := ChapterSoundMap.cues(key, state, {})
	_check(first.cues == ["item_up_paper_1", "item_down_paper_1", "item_up_paper_2"], "A parcel sounds as paper, its takes in turn: " + str(first.cues))
	_check(again == first, "A fresh memory repeats the same takes")
	items.key.spot = "bell-pedestal"
	var placed := ChapterSoundMap.cues(key, {"role": "a", "mechanisms": {"items": items}, "events": ["item_put:key"]}, {})
	_check(placed.cues == ["item_placed"], "A pedestal still places: " + str(placed.cues))

## The same look cue under the same identity sounds the same stream, pitch and
## gain in two fresh soundscapes: live, as the memory, on a retry, in a replay.
func _check_look_identity() -> void:
	var names: Array = []
	for kind: String in SoundCues.LOOK_CUES:
		for cue: String in SoundCues.LOOK_CUES[kind]:
			if cue not in names: names.append(cue)
	var heard: Array = []
	for run in range(2):
		var sound: Node = Soundscape.new()
		root.add_child(sound)
		sound.configure({"haptics": false})
		sound.max_cues_per_frame = 0
		sound.variation.seed = 1 + run * 99
		sound.begin_turn("turn-of-the-tide@3", "slack-water")
		var trace: Array = []
		for cue: String in names:
			for ordinal in range(2):
				sound.consume_turn_events([cue], ["lever:probe|lever:probe"], run == 0)
				var voice: AudioStreamPlayer = sound.voices[(sound.next_voice + sound.voices.size() - 1) % sound.voices.size()]
				trace.append([cue, voice.stream, snappedf(voice.pitch_scale, 0.00001), snappedf(voice.volume_db, 0.0001)])
		heard.append(trace)
		sound.free()
	var own_clips := true
	for item: Array in heard[0]: own_clips = own_clips and item[1] == SoundCues.CUES[item[0]].clip and item[1] != SoundCues.CATCH
	_check(own_clips, "Each look cue plays its own clip, not the shared lever click")
	_check(heard[0] == heard[1], "The same look cue and identity give the same stream, pitch and gain in a fresh soundscape")
	_check(heard[0][0][2] != heard[0][1][2], "A look's next pull under the same name moves its pitch")

func _events() -> Array:
	var names: Dictionary = {}
	for event: String in EVENTS: names[event] = true
	for suite: String in ReplayGolden.SUITES:
		var path: String = Golden.GOLDEN_DIR + suite + ".json"
		var replay: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if not _check(replay is Dictionary and replay.get("chapters") is Dictionary, "Replay golden lists the events real fixtures emit: " + path): continue
		for chapter: Variant in replay.chapters.values():
			for event: Variant in chapter.get("events", []):
				names[str(event)] = true
	var result := names.keys()
	result.sort()
	return result

func _chapter(key: String, events: Array) -> Dictionary:
	var preview := RelayPreview.new()
	var parts := _stubs(preview)
	preview.chapter_key = key
	preview.chapter = Registry.descriptor(key)
	preview.definition = Registry.definition(key)
	preview.checkpoint = Registry.initial_checkpoint(key)
	preview.role = "a"
	preview.mode = "play"
	preview.running = true
	preview.settings = {"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false}
	var result := _map(preview, parts, events, key)
	_free(preview, parts)
	return result

func _stubs(preview: Node) -> Dictionary:
	var parts := {"sim": EventSim.new(), "sound": SoundRecorder.new(), "world": WorldStub.new(), "controls": ControlsStub.new()}
	preview.sim = parts.sim
	preview.soundscape = parts.sound
	preview.world = parts.world
	preview.controls = parts.controls
	return parts

## One tick per event, then every event in a single tick to pin order.
func _map(preview: Node, parts: Dictionary, events: Array, label: String) -> Dictionary:
	var single: Dictionary = {}
	for event: String in events:
		parts.sim.events = [event]
		var before: int = parts.sound.calls.size()
		preview.advance_input({})
		if not _check(parts.sound.calls.size() == before + 1, "Controller hands the soundscape one batch per tick: %s %s" % [label, event]): continue
		var call: Dictionary = parts.sound.calls[-1]
		_check(call.live, "Live play marks the batch as live: %s %s" % [label, event])
		_check(call.sources.size() == call.events.size(), "Every cue names the event that caused it: %s %s" % [label, event])
		single[event] = {"cues": call.events, "audible": _audible(call.events)}
	parts.sim.events = events.duplicate()
	var before_all: int = parts.sound.calls.size()
	preview.advance_input({})
	var together: Array = parts.sound.calls[-1].events if parts.sound.calls.size() == before_all + 1 else []
	_check(parts.world.presented == events.size() + 1, "Every tick still reaches the world: " + label)
	_check(parts.controls.updates == events.size() + 1, "Every tick still reaches the HUD: " + label)
	var expected_together: Array = []
	for event: String in events: expected_together.append_array(single.get(event, {}).get("cues", []))
	# An item's takes rotate in the order heard, so two items of one material in a tick differ only by take.
	_check(_untaken(together) == _untaken(expected_together), "A tick's events keep their order and map one by one: " + label)
	return {"single": single, "together": together}

## The cues with an item's take number cut off (item_up_paper_2 -> item_up_paper).
func _untaken(cues: Array) -> Array:
	var names: Array = []
	for cue: String in cues: names.append(cue.rstrip("0123456789") if cue.begins_with("item_up_") or cue.begins_with("item_down_") else cue)
	return names

func _audible(cues: Array) -> Array:
	var result: Array = []
	for cue: Variant in cues: result.append(Soundscape.CLIPS.has(str(cue)))
	return result

func _free(preview: Node, parts: Dictionary) -> void:
	for name: String in ["sound", "world", "controls"]:
		if is_instance_valid(parts[name]): parts[name].free()
	preview.free()
