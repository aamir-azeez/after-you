extends SceneTree
## The goal styles that make a noise (content/dressing/goal_styles.gd): each is
## a full row with its two cues, stands in as TEMP_<style> until its model
## lands, moves its parts (never a pip's footing), and sounds from the snapshot
## alone, so live play, a memory, a retry and a replay hear it on the same tick.
const Goal = preload("res://presentation/kit/pieces/goal.gd")
const GoalStyles = preload("res://content/dressing/goal_styles.gd")
const Styles = preload("res://content/dressing/prop_styles.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const ChapterSoundMap = preload("res://services/chapter_sound_map.gd")
const Soundscape = preload("res://services/soundscape.gd")
const Registry = preload("res://services/chapter_registry.gd")
## A level with an open, plated ring goal, and its bell dressing.
const KEY := "high-and-low@2"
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
	print("GOAL NOISES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _stand(p0: bool, p1: bool, goal: RefCounted) -> Dictionary:
	var players := {}
	for slot: String in Goal.PAD_SLOTS:
		var at: Vector3 = AT + Goal.pad_offset(slot, 0.6, goal.style) if (p0 if slot == "p0" else p1) else Vector3(9, 0, 9)
		players[slot] = {"x": roundi(at.x * 100.0), "z": roundi(at.z * 100.0), "height": 0}
	return {"players": players, "tick": 0}

func _poses(goal: RefCounted) -> Array:
	return goal.moving_parts().map(func(part: Node3D) -> Transform3D: return part.transform)

func _check_piece(holder: Node3D, style: String) -> void:
	var goal: RefCounted = Goal.build(style, AT, 0.6, holder)
	_check(goal.root.find_child("TEMP_" + style, false, false) != null or ResourceLoader.exists(str(GoalStyles.ROWS[style].model)), "%s shows its model or a shape named for it" % style)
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
	goal.advance(0.2)
	_check(goal.moving() and _poses(goal) != rest, "%s makes its big move with both" % style)
	_check(is_equal_approx(goal.footing(AT + Vector3(0, 0, 0.1)), feet), "%s's drawing never moves where a pip stands" % style)
	goal.advance(5.0)
	goal.present(_stand(false, false, goal), false, false)
	goal.advance(5.0)
	_check(not goal.moving(), "%s comes to rest" % style)
	goal.set_lit(false)
	goal.set_lit(true, true)
	_check(not goal.moving(), "%s lit at once stays still" % style)
	goal.root.free()
	goal.light.free()

## The bell rings as the goal lights in a level with no bell button, and one pip
## still gets the sparkle; a published bell button rings it once.
func _check_bell(_holder: Node3D) -> void:
	var stage: Dictionary = Registry.definition(KEY).stages[0]
	var start := {"stage_id": stage.id, "role": "b", "objective_done": false, "complete": false, "events": [], "players": {}}
	var seen := ChapterSoundMap.remember(start, KEY)
	var alone := ChapterSoundMap.cues(KEY, start.merged({"objective_done": true}, true), seen)
	_check(alone.cues == ["goal_lit"], "The live pip alone: the sparkle, no ring " + str(alone))
	var both := ChapterSoundMap.cues(KEY, start.merged({"objective_done": true, "complete": true}, true), seen)
	_check(both.cues == ["bell_rung"] and both.sources == ["goal:%s|ring" % stage.goal.id], "Both there: the bell rings " + str(both))
	_check(ChapterSoundMap.cues(KEY, start.merged({"objective_done": true, "complete": true}, true), seen).cues.is_empty(), "It rings once")
	seen = ChapterSoundMap.remember(start, KEY)
	var button := ChapterSoundMap.cues(KEY, start.merged({"objective_done": true, "events": ["bell"]}, true), seen)
	var after := ChapterSoundMap.cues(KEY, start.merged({"objective_done": true, "complete": true}, true), seen)
	_check(button.cues == ["bell_rung"] and after.cues.is_empty(), "A pressed bell rings once: %s %s" % [button, after])

## A noise style's cues, on a goal pinned to it, by snapshot: the same ticks
## and sources every time the turn is played.
func _check_sounds() -> void:
	var stage: Dictionary = Registry.definition(KEY).stages[0]
	var id := str(stage.goal.id)
	var half: Vector2i = Vector2i(stage.goal.plate_cm[0], stage.goal.plate_cm[1])
	var on := {"surface_id": stage.goal.surface_id, "x": int(stage.goal.position_cm[0]) - half.x / 2, "z": int(stage.goal.position_cm[1])}
	var off := {"surface_id": stage.goal.surface_id, "x": int(on.x) - 500, "z": on.z}
	var play := func() -> Array:
		var seen := {"goal": {"stage": stage.id, "id": id, "cue": "noise_loo", "one": "noise_loo_one", "surface": str(stage.goal.surface_id), "centre": Vector2i(stage.goal.position_cm[0], stage.goal.position_cm[1]), "half": half}}
		var found: Array = []
		for step: Array in [[0, off, false], [1, on, false], [2, on, false], [3, off, false], [4, on, false], [40, off, false], [41, on, false], [42, on, true], [43, on, true]]:
			var heard := ChapterSoundMap.cues(KEY, {"stage_id": stage.id, "tick": step[0], "role": "b", "players": {"p0": step[1]}, "objective_done": step[2], "complete": step[2], "events": []}, seen)
			if not heard.cues.is_empty(): found.append([step[0], heard.cues, heard.sources])
		return found
	var first: Array = play.call()
	var expected := [[1, ["noise_loo_one"], ["goal:%s|half:p0" % id]], [41, ["noise_loo_one"], ["goal:%s|half:p0" % id]], [42, ["noise_loo"], ["goal:%s|ring" % id]]]
	_check(first == expected, "One pip clunks (not again at once), both flush: " + str(first))
	_check(play.call() == first, "A replay hears the same")
	_check(Soundscape.source_anchor("goal:%s|ring" % id) == "goal:" + id, "A noise is heard from its goal")
