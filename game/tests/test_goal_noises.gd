extends SceneTree
## The goal styles that make a noise (content/dressing/goal_styles.gd): each is
## a full row with its two cues and its model, moves its parts (never a pip's
## footing), sends both pips at it as it lights, and sounds from the snapshot
## alone, so live play, a memory, a retry and a replay hear it on the same tick.
## The stage's flourish follows a noise; a bell level sounds the sparkle as ever.
const Goal = preload("res://presentation/kit/pieces/goal.gd")
const GoalStyles = preload("res://content/dressing/goal_styles.gd")
const Styles = preload("res://content/dressing/prop_styles.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const ChapterSoundMap = preload("res://services/chapter_sound_map.gd")
const Soundscape = preload("res://services/soundscape.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const Index = preload("res://content/chapters/index.gd")
const PieceStyles = preload("res://content/dressing/piece_styles.gd")
const TalkActions = preload("res://services/talk_actions.gd")
const Models = preload("res://presentation/kit/models.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const GoesRound = preload("res://presentation/kit/goes_round.gd")
const Way = preload("res://services/ending_way.gd")
const Props = preload("res://presentation/kit/props.gd")
## A level with an open, plated ring goal, and its bell.
const KEY := "first-steps@2"
const AT := Vector3(1, 0, 2)
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var names: Array = GoalStyles.ROWS.keys()
	names.sort()
	var offered: Array = Styles.SLOTS.goal.keys()
	offered.sort()
	_check(names == offered, "Every goal style is one row and every row is offered: %s %s" % [names, offered])
	var noises := GoalStyles.ROWS.keys().filter(func(style: String) -> bool: return GoalStyles.ROWS[style].has("one"))
	_check(noises.size() == 7, "Seven noises: %s" % [noises])
	var heard := {}
	for style: String in noises:
		var row: Dictionary = GoalStyles.ROWS[style]
		for cue: String in [row.cue, row.one]:
			_check(SoundCues.CUES.has(cue) and SoundCues.clip(SoundCues.CUES[cue]) is AudioStreamWAV and not SoundCues.CUES[cue].get("clear", false), "%s's cue %s plays a clip from its place" % [style, cue])
			_check(not heard.has(SoundCues.CUES[cue].clip), "%s sounds like no other" % cue)
			heard[SoundCues.CUES[cue].clip] = true
		_check_piece(holder, style)
	_check_bell(holder)
	_check_sounds()
	_check_flourish()
	_check_pips(holder)
	_check_picks()
	print("GOAL NOISES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _stand(p0: bool, p1: bool, goal: RefCounted) -> Dictionary:
	var players := {}
	for slot: String in Goal.PAD_SLOTS:
		var at: Vector3 = AT + Goal.pad_offset(slot, 0.6, goal.style) if (p0 if slot == "p0" else p1) else Vector3(9, 0, 9)
		players[slot] = {"x": roundi(at.x * 100.0), "z": roundi(at.z * 100.0), "height": 0}
	for slot: String in players: players[slot]["surface_id"] = _stage().goal.surface_id
	return {"players": players, "tick": 0}

## The level's first stage, its goal moved to AT for the drawn piece.
func _stage() -> Dictionary:
	var stage: Dictionary = Registry.definition(KEY).stages[0].duplicate(true)
	stage.goal.position_cm = [roundi(AT.x * 100.0), roundi(AT.z * 100.0)]
	stage.goal.radius_cm = 60
	stage.goal.erase("plate_cm")
	return stage

func _poses(goal: RefCounted) -> Array:
	return goal.moving_parts().map(func(part: Node3D) -> Transform3D: return part.transform)

func _check_piece(holder: Node3D, style: String) -> void:
	var goal: RefCounted = Goal.build(style, AT, 0.6, holder)
	goal.add_needs({"goal": _stage().goal}, func(_id: String) -> String: return "")
	var row: Dictionary = GoalStyles.ROWS[style]
	var drawn := Models.parts(row.model)
	_check(not drawn.is_empty() and goal._thing.find_children("*", "MeshInstance3D", true, false).size() >= drawn.size(), "%s shows every part of its model" % style)
	for part: String in row.parts: _check(part == "plate" or part in drawn, "%s moves a part it has: %s" % [style, part])
	var rest := _poses(goal)
	var feet: float = goal.footing(AT + Vector3(0, 0, 0.1))
	goal.present(_stand(false, false, goal), true, false)
	goal.present(_stand(true, false, goal), false, false)
	_check(goal.moving(), "%s answers one pip" % style)
	goal.advance(0.1)
	_check(_poses(goal) != rest, "%s moves for one pip" % style)
	goal.advance(3.0)
	_check(goal.moving() and _poses(goal) != rest, "%s holds a ready pose while one pip waits" % style)
	goal.present(_stand(true, false, goal), true, true)
	_check(not goal.moving() and _poses(goal) != rest, "%s's ready pose is still under Reduce motion" % style)
	goal.present(_stand(true, false, goal), false, false)
	goal.set_lit(true)
	goal.present(_stand(true, true, goal), false, false)
	goal.advance(Goal.lands(row) + 0.1)
	_check(goal.moving() and _poses(goal) != rest, "%s makes its big move with both" % style)
	_check(is_equal_approx(goal.footing(AT + Vector3(0, 0, 0.1)), feet), "%s's drawing never moves where a pip stands" % style)
	goal.advance(5.0)
	goal.present(_stand(false, false, goal), false, false)
	goal.advance(5.0)
	_check(not goal.moving(), "%s comes to rest" % style)
	goal.set_lit(false)
	goal.set_lit(true, true)
	_check(not goal.moving(), "%s lit at once stays still" % style)
	# The one move keeps the sound's rule: not again within REARM ticks.
	goal.present(_stand(false, false, goal), true, false)
	goal.present(_stand(true, false, goal).merged({"tick": 1}, true), false, false)
	goal.advance(3.0)
	goal.present(_stand(false, false, goal).merged({"tick": 2}, true), false, false)
	goal.present(_stand(true, false, goal).merged({"tick": 3}, true), false, false)
	_check(goal._playing == "", "%s does not answer a quick step back on" % style)
	goal.root.free()
	goal.light.free()

## A bell level sounds as it did before the noises: the sparkle as the goal
## lights, the flourish as the stage closes, a pressed bell button's own ring.
func _check_bell(_holder: Node3D) -> void:
	var stage: Dictionary = Registry.definition(KEY).stages[0]
	var start := {"stage_id": stage.id, "role": "b", "objective_done": false, "complete": false, "events": [], "players": {}}
	var seen := ChapterSoundMap.remember(start, KEY)
	_check(seen.goal == {"stage": stage.id}, "A bell has no cues of its own " + str(seen.goal))
	var alone := ChapterSoundMap.cues(KEY, start.merged({"objective_done": true}, true), seen)
	_check(alone.cues == ["goal_lit"], "The live pip alone: the sparkle " + str(alone))
	var both := ChapterSoundMap.cues(KEY, start.merged({"objective_done": true, "complete": true, "events": ["stage_complete"]}, true), seen)
	_check(both.cues == ["flourish_stage"], "Then both: the flourish alone " + str(both))
	seen = ChapterSoundMap.remember(start, KEY)
	var button := ChapterSoundMap.cues(KEY, start.merged({"objective_done": true, "events": ["bell"]}, true), seen)
	_check(button.cues == ["bell_rung"], "A pressed bell rings: %s" % [button])

## The stage's first goal pinned to `style`, as a level would pick it.
func _pinned(style: String) -> Dictionary:
	var stage: Dictionary = Registry.definition(KEY).stages[0]
	return ChapterSoundMap.goal_of(stage, {"piece_styles": {str(stage.goal.id): style}}, {})

## A noise style's cues, on a goal pinned to it, by snapshot: the same ticks
## and sources every time the turn is played.
func _check_sounds() -> void:
	var stage: Dictionary = Registry.definition(KEY).stages[0]
	var id := str(stage.goal.id)
	var pinned := _pinned("loo")
	_check(pinned.get("cue") == "noise_loo" and pinned.get("one") == "noise_loo_one" and pinned.id == id, "A pinned goal takes its style's cues " + str(pinned))
	_check(ChapterSoundMap.goal_of(stage, {}, {"goal": "bike_horn"}).get("cue") == "noise_bike_horn", "So does a dressing's goal")
	var on := {"surface_id": stage.goal.surface_id, "x": int(pinned.centre.x) - int(pinned.half.x) / 2, "z": int(pinned.centre.y)}
	var off := {"surface_id": stage.goal.surface_id, "x": int(on.x) - 500, "z": on.z}
	var play := func() -> Array:
		var seen := {"goal": _pinned("loo")}
		var found: Array = []
		for step: Array in [[0, off, false], [1, on, false], [2, on, false], [3, off, false], [4, on, false], [5, off, false], [41, on, false], [42, on, true], [43, on, true]]:
			var heard := ChapterSoundMap.cues(KEY, {"stage_id": stage.id, "tick": step[0], "role": "b", "players": {"p0": step[1]}, "objective_done": step[2], "complete": step[2], "events": []}, seen)
			if not heard.cues.is_empty(): found.append([step[0], heard.cues, heard.sources])
		return found
	var first: Array = play.call()
	var expected := [[1, ["noise_loo_one"], ["goal:%s|half:p0" % id]], [41, ["noise_loo_one"], ["goal:%s|half:p0" % id]], [42, ["noise_loo"], ["goal:%s|ring" % id]]]
	_check(first == expected, "One pip clunks (not again at once), both flush: " + str(first))
	_check(play.call() == first, "A replay hears the same")
	# A published level's bell button, pressed while the other pip is still on its way: the small sound, never silence.
	var pressing := {"goal": _pinned("loo")}
	var turn := {"stage_id": stage.id, "tick": 0, "role": "b", "players": {"p0": on}, "objective_done": false, "complete": false, "events": []}
	ChapterSoundMap.cues(KEY, turn, pressing)
	var pressed := ChapterSoundMap.cues(KEY, turn.merged({"tick": 1, "objective_done": true, "events": ["bell"]}, true), pressing)
	_check(pressed.cues == ["noise_loo_one"], "A press alone clunks: " + str(pressed))
	pressed = ChapterSoundMap.cues(KEY, turn.merged({"tick": 2, "objective_done": true, "complete": true}, true), pressing)
	_check(pressed.cues == ["noise_loo"], "and both there flush: " + str(pressed))
	_check(Soundscape.source_anchor("goal:%s|ring" % id) == "goal:" + id, "A noise is heard from its goal")

## The tick that lights a noise goal and closes the stage: the whole noise, then
## the whole flourish, live or released after a wait; leaving the stage drops it.
func _check_flourish() -> void:
	var sound: Node = Soundscape.new()
	root.add_child(sound)
	var stage: Dictionary = Registry.definition(KEY).stages[0]
	var noises := GoalStyles.ROWS.keys().filter(func(style: String) -> bool: return GoalStyles.ROWS[style].has("cue"))
	for style: String in noises:
		var seen := {"goal": _pinned(style), "rang": false}
		var tick := ChapterSoundMap.cues(KEY, {"stage_id": stage.id, "role": "b", "objective_done": true, "complete": true, "events": ["stage_complete"], "players": {}}, seen)
		for held: bool in [false, true]:
			sound.begin_turn(KEY, str(stage.id))
			sound.max_cues_per_frame = 100
			sound.consume_turn_events(tick.cues, tick.sources, true, PackedInt32Array([0, 1]) if held else PackedInt32Array())
			if held: sound.release_held_cues()
			var noise := SoundCues.clip(SoundCues.CUES[GoalStyles.ROWS[style].cue])
			var voice: AudioStreamPlayer = sound.long_voice
			_check(voice.stream == noise, "%s's noise sounds first" % style)
			var wait: Tween = voice.get_meta("fade") if voice.has_meta("fade") else null
			if wait == null or not wait.is_valid():
				_check(false, "%s's flourish waits for it (held %s): %s" % [style, held, tick.cues])
				continue
			wait.custom_step(noise.get_length() / voice.pitch_scale - 0.05)
			_check(voice.stream == noise, "%s's noise is heard whole" % style)
			wait.custom_step(0.1)
			_check(voice.stream == SoundCues.FLOURISH_STAGE and voice.playing, "Then the flourish follows %s" % style)
			# The level's end card, coming while it plays, waits for it too.
			sound.play_fixed_cue("flourish_chapter", noises.find(style) * 2 + int(held))
			_check(voice.stream == SoundCues.FLOURISH_STAGE, "%s's flourish is heard whole before the level's" % style)
			(voice.get_meta("fade") as Tween).custom_step(SoundCues.FLOURISH_STAGE.get_length() / voice.pitch_scale + 0.1)
			_check(voice.stream == SoundCues.FLOURISH_CHAPTER, "Then the level's follows")
		sound.begin_turn(KEY, str(stage.id))
		sound.consume_turn_events(tick.cues, tick.sources, true)
		var pending: Variant = sound.long_voice.get_meta("fade")
		sound.begin_turn(KEY, str(stage.id))
		_check(not (pending as Tween).is_valid(), "Leaving the stage drops %s's waiting flourish" % style)
	sound.free()

## Both pips go at the thing as it lights, each to its own spot, and come down
## on it as its noise starts; nobody's real place moves. Walking by, a pip goes
## round the thing and ends up where it was going.
func _check_pips(holder: Node3D) -> void:
	for style: String in GoalStyles.ROWS:
		var row: Dictionary = GoalStyles.ROWS[style]
		if not row.has("pips"): continue
		for slot: String in row.pips:
			var does: Dictionary = TalkActions.row(TalkActions.PIP, row.pips[slot].do)
			_check(does.get("through", false) and is_equal_approx(float(does.get("hit", [0.0])[0]), Goal.lands(row)), "%s: %s comes down with the other" % [style, slot])
		var sounds := _first_sound("res://assets/audio/%s.wav" % str(row.cue).replace("_", "-"))
		_check(absf(sounds - Goal.lands(row)) < 0.05, "%s sounds as they come down: %.2f" % [style, sounds])
		for side: String in ["", "left"]:
			var goal: RefCounted = Goal.build(style, AT, 0.6, holder, side)
			var pips := {}
			for slot: String in Goal.PAD_SLOTS:
				pips[slot] = Spirit.new()
				holder.add_child(pips[slot])
				pips[slot].position = AT + Goal.pad_offset(slot, 0.6, style)
			goal.set_lit(true, true, pips)
			_check(pips.values().all(func(pip: Node3D) -> bool: return not pip.acting()), "%s placed lit sends nobody" % style)
			goal.set_lit(false)
			goal.set_lit(true, false, pips)
			_check(pips.values().all(func(pip: Node3D) -> bool: return pip.acting()), "%s sends both" % style)
			for slot: String in pips: _check(pips[slot].position.is_equal_approx(AT + Goal.pad_offset(slot, 0.6, style)), "%s: %s's own place stays" % [style, slot])
			for post: Array in goal.posts(): _check_walk(style + side, post, goal)
			var at := Goal.lands(row) + 0.1
			pips.p0.pace = 4.0
			goal.advance(at * 4.0)
			_check(is_equal_approx(goal._at, 0.1), "%s keeps the pips' time in a fast-forward: %.2f" % [style, goal._at])
			for off: Array in [[false, false], [true, true]]:
				goal.set_lit(off[0], off[1], pips)
				_check(goal._playing == "" and goal._parts.values().all(func(found: Array) -> bool: return found.all(func(each: Array) -> bool: return each[0].transform.is_equal_approx(each[1]))), "%s stops where it was built, lit %s" % [style, off[0]])
				_check(pips.values().all(func(pip: Node3D) -> bool: return not pip.acting()), "and its pips with it")
				goal.set_lit(false)
				goal.set_lit(true, false, pips)
				goal.advance(at * 4.0)
			for slot: String in pips: pips[slot].free()
			goal.root.free()
			goal.light.free()

## The second a made clip (scripts/generate_cues.py: 16 bit, one channel, 22050 a second, after its 44 bytes) first sounds.
func _first_sound(path: String) -> float:
	var clip := FileAccess.get_file_as_bytes(path)
	for at in range(44, clip.size() - 1, 2):
		if absi(clip.decode_s16(at)) > 300: return (at - 44) * 0.5 / 22050.0
	return INF

func _check_walk(named: String, post: Array, goal: RefCounted) -> void:
	var middle: Vector3 = post[0]
	var wide: Vector2 = post[4]
	var room := (float(post[1]) + Way.PIP) * wide
	var floored := func(_spot: Vector3) -> bool: return true
	for way: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3(0.7, 0, 0.7)]:
		# Its real place goes straight on; the drawn one follows it, and round.
		var place := middle - way * 1.7
		var at := place
		var nearest := INF
		for tick: int in 500:
			place = place.move_toward(middle + way * 1.7, 0.03)
			at = GoesRound.past(at, at.move_toward(place, 0.08), place, [post], 1.0 / 60.0, floored)
			nearest = minf(nearest, (Vector2(at.x - middle.x, at.z - middle.z) / room).length())
		_check(nearest > 0.97, "%s: nobody walks through it (%.2f)" % [named, nearest])
		_check(at.distance_to(middle + way * 1.7) < 0.05, "%s: and gets past: %s" % [named, at - middle])
	for slot: String in Goal.PAD_SLOTS:
		for edge: float in [-1.0, 0.0, 1.0]:
			var on: Vector3 = AT + Goal.pad_offset(slot, 0.6, goal.style) + Vector3(0, 0, edge * Goal.plate_half(0.6, goal.style))
			_check(GoesRound.past(on, on, on, [post], 1.0 / 60.0, floored).is_equal_approx(on), "%s: never pushes a pip off the plate" % named)

## Every level's own pick: a noise wherever its dressing says so, each with the
## floor it stands on and nothing of the level's in it; no level falls back on
## a default.
func _check_picks() -> void:
	for key: String in Registry.keys():
		var descriptor: Dictionary = Index.data(key)
		var picks: Dictionary = Dressing.for_key(key)
		var level: Dictionary = Registry.definition(key)
		for stage: Dictionary in level.get("stages", []):
			var ball_home: bool = str(stage.get("goal_policy", {}).get("kind", "")) == "ball_home"
			var goal: Variant = stage.get("bell") if ball_home else stage.get("goal")
			if not goal is Dictionary: continue
			var style := PieceStyles.style("goal", str(goal.id), descriptor, picks)
			if not GoalStyles.ROWS.get(style, {}).has("pips"): continue
			_check_room(key, level, stage, goal, style, str(descriptor.get("goal_sides", {}).get(str(goal.id), "")), picks)

## Each corner of what stands behind the plate, and each pip's spot, on a floor at the goal's height; no control, item or prop in it.
func _check_room(key: String, level: Dictionary, stage: Dictionary, goal: Dictionary, style: String, side: String, picks: Dictionary) -> void:
	var turned := Goal.side_of(side, float(goal.radius_cm) / 100.0, style)
	var at := Vector2(goal.position_cm[0], goal.position_cm[1])
	var floors: Array = level.get("islands", level.get("surfaces", stage.get("surfaces", stage.get("islands", []))))
	for rect: Rect2 in GoalStyles.ROWS[style].get("stands", []):
		var box := turned * AABB(Vector3(rect.position.x, 0, rect.position.y), Vector3(rect.size.x, 0, rect.size.y))
		var stands := Rect2(at + Vector2(box.position.x, box.position.z) * 100.0, Vector2(box.size.x, box.size.z) * 100.0)
		var named := "%s %s %s" % [key, stage.id, style]
		for corner: Vector2 in [stands.position, stands.end, Vector2(stands.position.x, stands.end.y), Vector2(stands.end.x, stands.position.y)]:
			_check(floors.any(func(surface: Dictionary) -> bool:
				var r: Array = surface.rect_cm
				return Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]).grow(0.5).has_point(corner)), "%s stands on floor: %s" % [named, corner - at])
		for list: String in stage:
			if not stage[list] is Array: continue
			for thing: Variant in stage[list]:
				if not thing is Dictionary or not thing.has("position_cm") or str(thing.get("surface_id", goal.surface_id)) != str(goal.surface_id): continue
				var spot := Vector2(thing.position_cm[0], thing.position_cm[1])
				_check(not stands.grow(float(thing.get("radius_cm", 20)) * 0.5).has_point(spot), "%s is clear of %s %s: %s" % [named, list, thing.get("id", ""), spot - at])
		for spec: Dictionary in Props.expand(Dressing.stage_props(picks, stage.id)):
			if str(spec.get("surface", "")) != str(goal.surface_id) or spec.get("wall", false): continue
			if spec.has("at"): _check(not stands.grow(12.0).has_point(Vector2(spec.at[0], spec.at[1])), "%s is clear of the %s: %s" % [named, spec.kind, Vector2(spec.at[0], spec.at[1]) - at])
			if spec.has("rect"): _check(not stands.intersects(Rect2(spec.rect[0], spec.rect[1], spec.rect[2] - spec.rect[0], spec.rect[3] - spec.rect[1])), "%s is clear of the %s" % [named, spec.kind])
