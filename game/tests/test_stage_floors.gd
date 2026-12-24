extends SceneTree
## A stage with its own "floors" (core/stage_floors.gd) is played, kept as a draft and saved like any other, alone and in a
## room, on the main thread and on the draft writer's. The first space level stands in for one: it gets a far floor none of
## its stages has, so the level a turn is played on is never the whole one.
const StageFloors = preload("res://core/stage_floors.gd")
const Space = preload("res://content/space/levels.gd")
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Journey = preload("res://services/relay_journey.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Server = preload("res://tests/open_turns_server.gd")
const Play = preload("res://tests/space/play.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const ROOT := "user://stage-floors-turns"
const FAR := {"id": "far-floor", "rect_cm": [9000, 0, 9400, 400], "height_cm": 0}
var checks := 0
var failures := 0
var key := ""
var turns: Array = []

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Registry.new_runs_bonk = true # A level of now, not a recorded one (tests/recorded_rules.gd).
	_rules()
	_level()
	_alone()
	await _in_a_room()
	print("STAGE FLOORS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _rules() -> void:
	var level := {"islands": [{"id": "a"}, {"id": "b"}, {"id": "c"}], "bridges": [{"from_surface": "a", "to_surface": "b"}, {"from_surface": "b", "to_surface": "c"}]}
	_check(is_same(StageFloors.of(level, {}), level), "A stage without the field has the whole level")
	var kept := StageFloors.of(level, {"floors": ["a", "b"]})
	_check(kept.islands.size() == 2 and kept.bridges.size() == 1 and kept.stairs.is_empty(), "A stage has its own floors and the crossings between them")
	_check(level.islands.size() == 3 and level.bridges.size() == 2, "The level itself keeps them all")

func _level() -> void:
	key = Space.keys()[0]
	var level := Space.definition(key)
	for stage: Dictionary in level.stages:
		if not stage.has("floors"): stage["floors"] = level.islands.map(func(island: Dictionary) -> String: return str(island.id))
	level.islands.append(FAR.duplicate(true))
	Space._definitions[key] = level
	# A room names its level by the list, which has no space level until they are released.
	var listed := Index.keys()
	if key not in listed: listed.append(key)
	Index._keys = listed
	turns = Space.route(key)[str(level.stages[0].id)].turns
	_check(Registry.definition(key).islands.has(FAR), "The level has a floor its stages do not")

func _alone() -> void:
	var path := "user://stage-floors-solo.json"
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	var journal := Journey.new(path, null, key)
	journal.load_data()
	for index in range(turns.size()):
		var live: RefCounted = journal.create_live_simulation()
		if not _check(live != null, "Alone, turn %d starts (%s)" % [index + 1, journal.last_error]): return
		if not _kept(live, index, "Alone", journal): return
		if not _check(journal.accept_recording(live.export_recording()), "Alone, turn %d is saved (%s)" % [index + 1, journal.last_error]): return
	_check(journal.pairs().size() == 1, "Alone, the stage is finished")

func _in_a_room() -> void:
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player, ROOT)
	var server := Server.new(key, ROOM, HOST, GUEST)
	var phones := [Phone.new(HOST, server), Phone.new(GUEST, server)]
	for index in range(turns.size()):
		var room: RefCounted = phones[index % 2].room
		if not _check(room.bind_room(ROOM) and await room.refresh() and room.my_turn(), "In a room, turn %d opens (%s %s)" % [index + 1, room.last_code, room.last_error]): return
		var live: RefCounted = room.create_live_simulation()
		if not _check(live != null, "In a room, turn %d starts (%s)" % [index + 1, room.last_error]): return
		if not _kept(live, index, "In a room", room): return
		if not _check(await room.commit(live.export_recording()), "In a room, turn %d is sent (%s %s)" % [index + 1, room.last_code, room.last_error]): return
	_check(server.stage_index == 1, "In a room, the stage is finished")

## Plays turn `index` of the route on `live`, with a draft kept by `saver` part way, the two ways a turn keeps one.
func _kept(live: RefCounted, index: int, where: String, saver: RefCounted) -> bool:
	_check(live.level.islands.all(func(island: Dictionary) -> bool: return island.id != FAR.id), "%s, turn %d stands on its stage's floors only" % [where, index + 1])
	var steps: Array = turns[index]
	var problem := Play.steps(live, steps.slice(0, 2))
	_check(saver.save_live_draft(live), "%s, turn %d keeps its draft (%s)" % [where, index + 1, saver.last_error])
	live.step({})
	_check(saver.save_live_draft(live, true) and saver.finish_live_draft_save(), "%s, turn %d keeps its draft while it plays (%s)" % [where, index + 1, saver.last_error])
	if problem.is_empty(): problem = Play.steps(live, steps.slice(2))
	# A first turn ends where its steps do; a later one waits for its friend, to finish the stage or to pass.
	var last := index == turns.size() - 1
	for _tick in range(int(live.duration_limit())):
		if live.role == "a" or live.finished or (not last and live.can_pass()): break
		live.step({})
	if live.role == "b" and not live.finished: live.pass_turn()
	return _check(problem.is_empty() and (live.complete if last else live.passed or live.can_commit()), "%s, turn %d is played (%s%s)" % [where, index + 1, problem, live.commit_reason()])

class Phone:
	extends RefCounted
	var player := ""
	var disk: Dictionary = {}
	var room: RefCounted
	var keys := 0
	func _init(id: String, server: RefCounted) -> void:
		player = id
		room = Coordinator.new(server.transport, load_store, save_store, identity, key)
		room.turn_store_root = ROOT
	func identity() -> Dictionary: return {"ready": true, "player_id": player, "epoch": 1}
	func load_store(scope: String) -> Dictionary: return {"ok": true, "found": disk.has(scope), "value": disk.get(scope, {}).duplicate(true)}
	func save_store(scope: String, value: Dictionary) -> Dictionary:
		disk[scope] = JSON.parse_string(JSON.stringify(value))
		return {"ok": true}
	func key() -> String:
		keys += 1
		return "%s-operation-%04d" % [player.left(4), keys]

func _check(okay: bool, label: String) -> bool:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
	return okay
