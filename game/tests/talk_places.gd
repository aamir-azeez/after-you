extends "res://tests/story_talks.gd"
## Where the pips stand in the talks a stage ends with, in every level with a story: as its routes under a new run's rules
## (tests/routes/bonk) leave them, and both on one spot, as an older run may. Nobody is in the other's body or in anything that is
## drawn there, no face is behind something, and every pip, whether it has a line or not, shows its face.
## tests/test_story_talk_places.gd and its _more start it with the story on, each for every other level (PART_ENV, 0 or 1): all of
## them played through take one run longer than CI gives a suite.
const ChapterWitness = preload("res://tests/chapter_witness.gd")
const ROUTES := "res://tests/routes/bonk/%s.json"
## Closer than this (m) one stands in the other, and an older run's two are so far (cm) from each other.
const CLOSE := 0.6
const ONE_SPOT := 12
const LEFT := "side by side"
const PART_ENV := "AY_TALK_PLACES_PART"
var _levels := 0

func _told(key: String) -> void:
	# A version an open one took the place of has no such routes.
	if not FileAccess.file_exists(ROUTES % key): return
	_levels += 1
	var part := OS.get_environment(PART_ENV)
	if not part.is_empty() and _levels % 2 != int(part): return
	TalkScript.folder = TalkScript.FOLDER
	if Registry.talk(key).is_empty(): StandInWords.write(key, directory.path_join(""))
	Registry.new_runs_bonk = true
	var chain: Dictionary = ChapterWitness.play(key, JSON.parse_string(FileAccess.get_file_as_string(ROUTES % key)))
	_check(str(chain.error).is_empty(), "%s plays through: %s" % [key, chain.error])
	if not str(chain.error).is_empty(): return
	var screen := await _opened(key)
	if screen.ending_flow.playing() and is_instance_valid(screen.ending_flow._player): screen.ending_flow._player.skip()
	var talk: RefCounted = screen.level_talk
	talk.abandon()
	for index in chain.pairs.size():
		var stage: Dictionary = chain.definition.stages[index]
		var sim: RefCounted = Registry.simulation_script(key).new()
		var turns: Array = chain.pairs[index].turns
		Registry.reset_simulation(sim, key, chain.definition, str(stage.id), chain.checkpoints[index], turns[-2], "b", turns[-1], turns.slice(0, -2))
		sim.catch_assistance = bool(turns[-1].get("catch_assistance", true))
		for input: Dictionary in Registry.simulation_script(key).expand_recording_inputs(turns[-1]): sim.step(input)
		screen.sim = sim
		screen.mode = "review"
		if index > 0: await screen.world.show_stage(stage)
		talk._live = str(sim.active_slot)
		var left: Dictionary = sim.snapshot()
		var met := left.duplicate(true)
		met.players.p1.merge({"x": int(met.players.p0.x) + ONE_SPOT, "z": met.players.p0.z, "height": met.players.p0.get("height", 0)}, true)
		for each: Array in [[LEFT, left], ["on one spot", met]]:
			await _over(screen, talk, "%s, %s, %s" % [key, stage.id, each[0]], each[1], func(then: Callable) -> void: talk.stage_over(str(stage.id), then))
			if index == chain.pairs.size() - 1:
				await _over(screen, talk, "%s, before the ending, %s" % [key, each[0]], each[1], talk.before_ending)
				await _over(screen, talk, "%s, closing, %s" % [key, each[0]], each[1], talk.closing)
	await _close(screen)

## One of those talks up to its first line, with the pips as `snapshot` has them.
func _over(screen: Node, talk: RefCounted, label: String, snapshot: Dictionary, begin: Callable) -> void:
	screen.world.present(snapshot, true)
	for pip: Node3D in screen.world.actors.values(): pip.reset_motion()
	begin.call(func() -> void: pass)
	var shot: Node = talk.shot
	# A film that opens it has its own places.
	if not is_instance_valid(shot) or talk._in_scene():
		talk.abandon()
		return
	for _step in 100:
		if shot.there() and shot._walks.is_empty(): break
		shot._process(0.1)
	for slot: String in screen.world.actors: screen.world.actors[slot].global_position = screen.world.actor_targets[slot]
	shot._process(0.1)
	var at: Dictionary = screen.world.actor_targets
	_check(Vector2(at.p0.x - at.p1.x, at.p0.z - at.p1.z).length() > CLOSE, "%s: nobody is in the other (%.2v, %.2v)" % [label, at.p0, at.p1])
	for slot: String in ["p0", "p1"]:
		var pip: Node3D = screen.world.actors[slot]
		# (an older run's other pip is parted first, and may take the only free spot)
		_check(not label.ends_with(LEFT) or talk.stock.clear(at[slot]), "%s: %s stands in nothing (%.2v)" % [label, slot, at[slot]])
		_check(absf(wrapf(pip.facing_target - shot._ahead, -PI, PI)) <= TalkShot.TURN + 0.01, "%s: %s shows its face (%d)" % [label, slot, roundi(rad_to_deg(wrapf(pip.facing_target - shot._ahead, -PI, PI)))])
	_same(shot.covered(), [], "%s: nothing stands in front of a face" % label)
	talk.abandon()
