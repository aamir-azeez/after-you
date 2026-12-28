extends SceneTree
## One chapter opened through its own solo scene with a real journal: every
## stage and role builds the descriptor's world, plays its witness's recorded
## inputs through the chapter controls, stays committable and leaves the
## definition unchanged; the last turn completes the chapter. On open turns
## (core/physical/open_turns.gd) the solo journal (services/relay_journey.gd)
## takes no passes yet, so only the first stage's first turn plays here; the
## chapter suite plays every turn.
##
## A chapter's world suite (tests/test_<chapter>_world.gd) extends this file and
## declares Witness, its witness script (chapter_witness.gd).
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const Journey = preload("res://services/relay_journey.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
var checks := 0
var failures := 0
var key := ""
var directory := ""

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var witness: RefCounted = get_script().get_script_constant_map().Witness.new()
	key = witness.key()
	directory = "user://chapter-world-%s-%s" % [key.replace("@", "-"), Crypto.new().generate_random_bytes(8).hex_encode()]
	DirAccess.make_dir_recursive_absolute(directory)
	var evidence: Dictionary = witness.chapter()
	_check(evidence.error.is_empty(), "Every stage plays through with real inputs: " + str(evidence.error))
	if evidence.error.is_empty():
		var level: Dictionary = evidence.definition
		var open := OpenTurns.pinned(level)
		for index in range(1 if open else level.stages.size()):
			for role: String in (["a"] if open else ["a", "b"]):
				await _turn(level, evidence, index, role)
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	_check(preload("res://presentation/kit/primitives.gd").changed_shared_looks().is_empty(), "Every kit look shared between meshes is as it was made; code that changes a mesh's material takes its own copy (Primitives.own_material): %s" % [preload("res://presentation/kit/primitives.gd").changed_shared_looks()])
	print("%s WORLD: %d checks, %d failures" % [key.to_upper(), checks, failures])
	quit(1 if failures else 0)

func _turn(level: Dictionary, evidence: Dictionary, index: int, role: String) -> void:
	var id: String = level.stages[index].id
	var journal := Journey.new(directory.path_join("%s-%s.json" % [id, role]), null, key)
	journal.load_data()
	for earlier in range(index):
		for earlier_role: String in ["a", "b"]:
			_check(journal.accept_recording(evidence.pairs[earlier][earlier_role]), "Earlier recordings are accepted: " + journal.last_error)
	if role == "b": _check(journal.accept_recording(evidence.pairs[index].a), "The source turn is accepted before its receiver: " + journal.last_error)
	var screen: Node = load(Index.data(key).scene).instantiate()
	screen.journey = journal
	screen.settings = {"haptics": false, "reduced_motion": true, "assistance": true}
	root.add_child(screen)
	screen.set_physics_process(false)
	screen.set_process(false)
	# A chapter of more than two stages loads its journal on a worker behind
	# a card (relay_preview.gd _loads_threaded), joined from its _process,
	# which this suite holds still: join it here as that would.
	for _frame in range(600):
		if screen.mode != "loading": break
		await process_frame
		screen._poll_journal_load()
	# A level that opens with a scene or a talk goes from it to the ready card, or straight into the turn.
	if screen.ending_flow.playing(): screen.ending_flow._player.skip()
	for _frame in 600:
		if screen.mode in ["ready", "play"]: break
		screen.level_talk.skip()
		await process_frame
	_check(screen.chapter_key == key and screen.mode in ["ready", "play"], "The solo scene opens %s ready to play: %s/%s" % [key, id, role])
	_check(is_instance_valid(screen.world) and screen.world.get_script() == Registry.world_script(key), "The scene builds the descriptor's world")
	if is_instance_valid(screen.world): screen.world.set_process(false)
	if screen.mode == "ready": screen._begin()
	_check(screen.mode == "play", "The chapter controls start the turn: %s/%s" % [id, role])
	var definition_hash := Canonical.digest(level)
	for frame: Dictionary in Registry.simulation_script(key).expand_recording_inputs(evidence.pairs[index][role]):
		screen.advance_input(frame)
	_check(screen.sim.can_commit(), "The recorded inputs stay committable through the controls: %s/%s" % [id, role])
	_turn_played(screen, level.stages[index], role)
	_check(Canonical.digest(screen.sim.level) == definition_hash, "Presentation never changes the definition")
	if role == "b" and index == level.stages.size() - 1: _check(screen.sim.complete, "The last turn completes the chapter")
	root.remove_child(screen)
	screen.free()
	await process_frame

## A chapter's own checks once a turn's recorded inputs have played through
## `screen` (its world and sim as the turn left them). None by default.
func _turn_played(_screen: Node, _stage: Dictionary, _role: String) -> void:
	pass

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
