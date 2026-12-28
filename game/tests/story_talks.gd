extends "res://tests/test_talk_level.gd"
## Every level with a story opens on its own screen with it, shows whoever stands in its first stage, and goes through every
## one of its talks. The words are the level's own where this copy of the game has them, else a line for each talk the story
## has a place or a picture for. tests/test_story_talks.gd starts it with the story on.
const Index = preload("res://content/chapters/index.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const FilmProps = preload("res://tests/test_film_props.gd")
## The talks that are had where the last stage ends, and how far either side of its goal the pips stand then (cm).
const AT_THE_GOAL := ["before_ending", "done"]
const GOAL_APART := 26

func _run() -> void:
	root.size = Vector2i(1600, 720)
	DirAccess.make_dir_recursive_absolute(directory)
	var levels := 0
	for key: String in Registry.keys():
		if Index.data(key).story.is_empty(): continue
		levels += 1
		await _told(key)
	_check(levels > 0, "The story is on")
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("STORY TALKS: %d levels, %d checks, %d failures" % [levels, checks, failures])
	quit(1 if failures else 0)

func _told(key: String) -> void:
	TalkScript.folder = TalkScript.FOLDER
	if Registry.talk(key).is_empty(): _stand_in(key)
	var ids: Array = TalkScript.read(Registry.talk(key)).scenes.map(func(scene: Dictionary) -> String: return scene.trigger)
	var screen: Node = Preview.new()
	screen.chapter_key = key
	screen.journey = Journey.new(directory.path_join(key.validate_filename() + ".json"), null, key)
	screen.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	screen.level_talk.run.seen.path = directory.path_join(key.validate_filename() + "-seen.json")
	screen.level_talk.notes.path = directory.path_join(key.validate_filename() + "-notes.json")
	screen.ending_flow.seen.path = directory.path_join(key.validate_filename() + "-films.json")
	root.add_child(screen)
	screen.set_physics_process(false)
	screen.set_process(false)
	for _frame in 600:
		if screen.mode != "loading": break
		await process_frame
		screen._poll_journal_load()
	var talk: RefCounted = screen.level_talk
	# An opening film comes first; skipped past, the level's talk still comes.
	# (a film inside the talk, behind its curtain, is not one: it has no player yet)
	var film: bool = screen.ending_flow.playing() and is_instance_valid(screen.ending_flow._player)
	if film: screen.ending_flow._player.skip()
	_same([screen.mode, talk.talking()], [LevelTalk.MODE, true], "%s opens with its talk" % key)
	_same(screen.ending_flow.opens(), film, "%s: left during that talk, its film comes again with it" % key)
	var stage: String = screen.definition.stages[0].id
	var here: Array = Dressing.for_key(key).get("talkers", {}).keys().filter(func(id: String) -> bool:
		var spots: Dictionary = Dressing.for_key(key).talkers[id]
		return spots.has(stage) or spots.has("*"))
	_check(here.all(func(id: String) -> bool: return ResourceLoader.exists(Talker.path(id)) and screen.world.talkers.has(id)), "%s: they all stand in its first stage: %s" % [key, here])
	await _run_until(screen, func() -> bool: return talk.view == null)
	_check(screen.mode in ["play", "watch"] and not screen.ending_flow.opens(), "%s goes straight on into its turn: %s" % [key, screen.mode])
	var shown := 0
	for id: String in ids:
		if id == "open": continue
		# Its films move who stands there, so it is told in its own stage.
		var stage_index := FilmProps.stage_of(id, Dressing.STORIES[key], screen.definition)
		if stage_index != shown: await screen.world.show_stage(screen.definition.stages[stage_index])
		shown = stage_index
		var lines: Array = talk.cues.talk(id)
		_check(not lines.is_empty(), "%s has its talk %s" % [key, id])
		if lines.is_empty(): continue
		if not lines[0].get("full", false):
			talk._say(lines[0])
			talk.bubbles.clear()
			continue
		if id in AT_THE_GOAL: _at_goal(screen.world, screen.definition.stages[stage_index].goal)
		var over := [false]
		talk.tell(id, func() -> void: over[0] = true)
		if id in AT_THE_GOAL and is_instance_valid(talk.shot): _same(talk.shot.covered(), [], "%s, %s: nothing stands in front of a face" % [key, id])
		await _run_until(screen, func() -> bool: return over[0])
	await _close(screen)

## Both pips where the last stage leaves them.
func _at_goal(world: Node3D, goal: Dictionary) -> void:
	for slot: String in ["p0", "p1"]:
		var away := -GOAL_APART if slot == "p0" else GOAL_APART
		world.actors[slot].global_position = world.to_global(world._floor_point([goal.position_cm[0] + away, goal.position_cm[1]], str(goal.surface_id)))

## Its pictures go on by the same hand: a film to its end, jump and all, and a window until it was seen.
func _camera(talk: RefCounted) -> void:
	super(talk)
	if is_instance_valid(talk._window): talk._window._process(0.1)
	var black: Control = talk.host.ending_flow._curtain
	if is_instance_valid(black) and black.is_processing(): black.advance(0.1)
	var film: Node = talk.host.ending_flow._player
	if not is_instance_valid(film) or not film.playing: return
	if film.holding(): film.answer()
	film.advance(0.1)

## One line for every talk the level's story knows of, in a folder of its own.
func _stand_in(key: String) -> void:
	var story: Dictionary = Dressing.STORIES[key]
	var ids: Array = ["open", "done"]
	for id: String in story.get("places", {}).keys() + story.get("pictures", {}).keys():
		if id not in ids: ids.append(id)
	TalkScript.folder = directory.path_join("")
	var file := FileAccess.open(TalkScript.path(key), FileAccess.WRITE)
	file.store_string(JSON.stringify({"scenes": ids.map(func(id: String) -> Dictionary: return {"trigger": id, "lines": [{"speaker": "elder", "mood": "normal", "place": "panel" if story.get("pictures", {}).has(id) or id in ["open", "done"] else "bubble", "text": ["Hello."]}]})}))
	file.close()
