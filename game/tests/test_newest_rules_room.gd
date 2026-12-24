extends SceneTree
## A friend room at every newest rules number (core/physical/open_controls.gd), through the real
## online session and coordinator, the server doubled (tests/open_turns_server.gd): the host makes
## it, the friend joins it, both play its first stage, and each phone opens it again after a
## restart. A number added there that some level plays but the app refuses in a room fails here, and
## so does one no level plays. A duel's room, whose rules the server picks
## (backend/src/v2/matched-rules.ts), opens under them too, though the app asked for none.
const Online = preload("res://tests/test_relay_online.gd")
const Session = preload("res://services/relay_online_session.gd")
const Registry = preload("res://services/chapter_registry.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Witness = preload("res://tests/chapter_witness.gd")
const Routes = preload("res://tests/pip_bonk_routes.gd")
const HOST := Online.HOST
const GUEST := Online.GUEST
const ROOM := Online.ROOM
const INVITE := "A1A1A1A1A1A1A1A1A1A1"
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Registry.new_runs_bonk = true # chapter_witness.gd keeps the recorded fixtures' rules (recorded_rules.gd).
	var levels := _levels()
	var numbers := (OpenControls as Script).get_script_constant_map()
	var newest := 0
	for named: String in numbers:
		if named.ends_with("_RULES_VERSION"): newest = maxi(newest, int(numbers[named]))
	_check(levels.has(newest), "A level on offer plays the newest rules number, %d (%s)" % [newest, levels])
	for rules: int in OpenControls.BONK_RULES: _check(levels.has(rules), "A level on offer plays %d" % rules)
	for rules: int in levels: await _room(levels[rules], rules)
	await _room(levels[newest], newest, true)
	print("NEWEST RULES ROOM: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## {the rules a new run takes: a level that plays them}, over every level on offer.
static func _levels() -> Dictionary:
	var found: Dictionary = {}
	for key: String in Registry.offered_keys():
		var rules := Registry.preferred_rules(key)
		if not found.has(rules): found[rules] = key
	return found

func _room(key: String, rules: int, duel: bool = false) -> void:
	var name := "%s under %d%s" % [key, rules, " in a duel" if duel else ""]
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	var api := Online.FakeApi.new()
	api.server = Online.RoomServer.new(key, ROOM, HOST, GUEST)
	api.responder = _answer.bind(api, key, rules, duel)
	root.add_child(api)
	var stores := {HOST: Online.MemoryStore.new(), GUEST: Online.MemoryStore.new()}
	var identities := {}
	for player: String in stores:
		identities[player] = Online.Identity.new()
		identities[player].player = player
	var sessions := {}
	for player: String in stores:
		api.player_id = player
		sessions[player] = Session.new(api, identities[player].get_value, stores[player])
		_check(await sessions[player].load_lobby(), "%s: the lobby loads (%s)" % [name, sessions[player].last_error])
		var entered: String
		if player == GUEST: entered = await sessions[player].join_room(INVITE)
		elif duel: entered = await sessions[player].create_duel_room(key, "d".repeat(32), key)
		else: entered = await sessions[player].create_room(key)
		_check(entered == ROOM and sessions[player].pending_lobby().is_empty(), "%s: %s opens it and nothing is left waiting (%s)" % [name, "the friend" if player == GUEST else "the host", sessions[player].last_error])
		if entered != ROOM:
			api.queue_free()
			return
		_check(int(sessions[player].coordinator.snapshot().get("simulation_version", 0)) == rules, "%s: the room is under its rules" % name)
	var level := Registry.definition(key)
	var stage_id := str(level.stages[0].id)
	var played: Dictionary = Witness._stage(key, level, stage_id, Registry.initial_checkpoint(key), Routes.of(key).get(stage_id))
	_check(played.error.is_empty() and played.turns.all(func(turn: Dictionary) -> bool: return int(turn.simulation_version) == rules), "%s: its first stage plays through (%s)" % [name, played.error])
	for turn: Dictionary in played.turns:
		var player: String = HOST if turn.player_slot == "p0" else GUEST
		api.player_id = player
		var room: RefCounted = sessions[player].coordinator
		_check(await room.refresh() and room.my_turn() and await room.commit(Witness._json(turn)) and room.pending().is_empty(), "%s: a %s turn is taken (%s)" % [name, turn.role, room.last_code])
	for player: String in stores:
		api.player_id = player
		var again: RefCounted = Session.new(api, identities[player].get_value, stores[player])
		_check(await again.load_lobby() and await again.open_room(ROOM), "%s: it opens again after a restart (%s)" % [name, again.last_error])
		var seen: Dictionary = again.coordinator.snapshot() if again.coordinator != null else {}
		_check(int(seen.get("stage_index", -1)) == 1 and int(seen.get("simulation_version", 0)) == rules, "%s: on its next stage, under the same rules" % name)
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	api.queue_free()
	await process_frame

## The room as `owner` reads it: no guest before the join.
func _view(api: Node, owner: String, rules: int, duel: bool) -> Dictionary:
	var value: Dictionary = api.server.view(owner)
	value["simulation_version"] = rules
	if duel: value["duel"] = true
	if not api.joined:
		value.guest_id = null
		if value.active_player_id == GUEST: value.active_player_id = null
	return value

func _answer(request: Dictionary, api: Node, key: String, rules: int, duel: bool) -> Dictionary:
	var path: String = request.path
	var owner: String = request.owner
	var known := Registry.descriptor(key)
	if path == "/v2/capabilities":
		return _ok({"api_version": 2, "recording_version": 2, "simulation_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required", "room_level": 2, "max_join_versions": 16, "max_stages": 8, "duels_version": 1,
			"chapters": [{"level_id": known.level_id, "level_version": known.level_version, "definition_hash": known.definition_hash, "premium": known.premium, "stage_count": known.stage_count,
				"simulation_version": known.simulation_version, "supported_simulation_versions": Registry.supported_rules(key), "recording_version": known.recording_version}]})
	if path == "/v2/rooms" and request.method == HTTPClient.METHOD_GET:
		return _ok({"rooms": [_view(api, owner, rules, duel)] if api.exists and (owner == HOST or api.joined) else []})
	if path == "/v2/rooms":
		# A friend's room is asked for under its rules; a duel's asks for none.
		_check(not request.body.has("simulation_version") if duel else int(request.body.get("simulation_version", 0)) == rules, "The create asks for the right rules (%s)" % [request.body])
		api.exists = true
		return _ok(_view(api, owner, rules, duel))
	if path == "/v2/rooms/join":
		# Backend open-turns.ts joinNeeds.
		_check(22 in request.body.supported_simulation_versions.map(func(version: Variant) -> int: return int(version)), "The join says this app plays them")
		if not api.joined: api.server.revision += 1
		api.joined = true
		return _ok(_view(api, owner, rules, duel))
	var answer: Dictionary = api.server.transport({"method": request.method, "path": path, "body": request.body, "headers": request.headers, "owner_player_id": owner})
	if answer.get("ok", false) and answer.data is Dictionary:
		if answer.data.has("room"): answer.data.room = _view(api, owner, rules, duel)
		elif path == "/v2/rooms/" + ROOM: answer.data = _view(api, owner, rules, duel)
	return answer

func _ok(data: Dictionary) -> Dictionary:
	return {"ok": true, "status": 200, "data": data}

func _check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
	print("FAIL: " + message)
