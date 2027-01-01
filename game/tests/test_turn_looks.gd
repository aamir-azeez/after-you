extends SceneTree
## Looks kept per turn and per room member (services/turn_looks.gd), what each
## slot of a room's world wears (presentation/slot_looks.gd), and the looks a
## reply carries leaving the room it came with (services/rooms_api.gd):
## - only valid hashes, player ids and looks are kept; the newest stay past the
##   bound; a damaged file reads as empty;
## - live: the viewer wears their own look, the partner theirs, and a recording
##   that plays in the turn its own turn's look;
## - replay: each slot in its recording's own look, whatever anyone wears now;
## - a hard run record never carries a look (its fields are counted exactly).
const TurnLooks = preload("res://services/turn_looks.gd")
const SlotLooks = preload("res://presentation/slot_looks.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const OwnLook = preload("res://services/own_look.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const HardMode = preload("res://services/hard_mode.gd")
const AtomicFile = preload("res://services/atomic_file.gd")

# Synthetic ids only.
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const FRIEND := "bbbbbbbbbbbbbbbbbbbbbb"
const SERVER := "https://looks.example.test"

var checks := 0
var failures := 0
var _paths: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _store() -> RefCounted:
	var path := "user://test-turn-looks-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()
	_paths.append(path)
	return TurnLooks.new(path)

static func _hash(n: int) -> String:
	return ("%x" % n).lpad(64, "0")

func _run() -> void:
	_store_rules()
	_slots()
	_reply_looks()
	_hard_runs()
	for path: String in _paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("AFTER YOU TURN LOOKS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _store_rules() -> void:
	var store := _store()
	_check(store.note_turns({_hash(1): {"hat": "daisy"}, _hash(2): {}, "nope": {"hat": "daisy"}, _hash(3): "x"}) == 2, "Valid turns are kept, the rest dropped")
	_check(store.look(_hash(1)) == {"hat": "daisy"} and store.has(_hash(2)) and store.look(_hash(2)).is_empty() and not store.has(_hash(3)), "A default look is kept as known; a broken one is not kept")
	_check(store.note_turns({_hash(1): {"hat": "daisy"}}) == 0, "The same look again changes nothing")
	_check(store.note_turn(_hash(4), {"made_up_slot": "made_up_thing", "hat": "daisy"}) and store.look(_hash(4)) == {"hat": "daisy"}, "A retired or unknown piece is skipped, the rest of the turn's look kept")
	_check(store.note_member(FRIEND, {"body": "tide"}) and not store.note_member("short", {"body": "tide"}) and store.member(FRIEND) == {"body": "tide"}, "A member's look is kept by player id")
	var again: RefCounted = TurnLooks.new(store.path)
	_check(again.look(_hash(1)) == {"hat": "daisy"} and again.member(FRIEND) == {"body": "tide"}, "Looks survive a restart")
	var many := {}
	for n in range(TurnLooks.MAX_TURNS + 10): many[_hash(1000 + n)] = {"hat": "seashell"}
	_check(store.note_turns(many) == 0, "A reply with more turns than the bound is refused whole")
	for n in range(TurnLooks.MAX_TURNS + 10): store.note_turn(_hash(5000 + n), {"hat": "seashell"})
	_check(not store.has(_hash(1)) and store.has(_hash(5000 + TurnLooks.MAX_TURNS + 9)), "Past the bound the oldest go first")
	AtomicFile.remove(store.path)
	var file := FileAccess.open(store.path, FileAccess.WRITE)
	file.store_string("{\"schema_version\": 1, \"turns\": {")
	file.close()
	var damaged: RefCounted = TurnLooks.new(store.path)
	_check(damaged.look(_hash(5000 + TurnLooks.MAX_TURNS + 9)).is_empty() and damaged.note_turn(_hash(7), {"hat": "daisy"}), "A damaged file reads as empty, and fills again")

func _slots() -> void:
	var store := _store()
	var wardrobe: RefCounted = Wardrobe.new("user://test-turn-looks-wardrobe-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode())
	_paths.append(wardrobe.path)
	Wardrobe.use_shared(wardrobe)
	wardrobe.scope_source = func() -> Dictionary: return {"server": SERVER, "owner": ME}
	wardrobe.set_enabled(SERVER, ME, true)
	wardrobe.note_view(SERVER, ME, {"name_price": 0.0, "wardrobe": {"items": ["straw_hat"], "packs": [], "look": {"hat": "straw_hat"}, "look_revision": 1.0,
		"offered": ["daisy", "seashell", "straw_hat", "tide"], "offered_packs": [], "sets": {}, "unlocked": []}})
	store.note_member(FRIEND, {"body": "tide"})
	store.note_turn(_hash(10), {"hat": "daisy"})
	store.note_turn(_hash(11), {"hat": "seashell"})
	var room := {"player_slot": "p1", "host_id": FRIEND, "guest_id": ME}
	_check(SlotLooks.live(room, [], store) == {"p1": {"hat": "straw_hat"}, "p0": {"body": "tide"}}, "Live: the viewer wears their own look, the partner theirs")
	var ghost := {"player_slot": "p0", "recording_hash": _hash(10)}
	_check(SlotLooks.live(room, [ghost], store) == {"p1": {"hat": "straw_hat"}, "p0": {"hat": "daisy"}}, "The partner's first turn, played back, wears its own turn's look")
	var mine := {"player_slot": "p1", "recording_hash": _hash(11)}
	_check(SlotLooks.replay([ghost, mine], store) == {"p0": {"hat": "daisy"}, "p1": {"hat": "seashell"}}, "A replay dresses each slot in its recording's look, not today's")
	_check(SlotLooks.replay([{"player_slot": "p0", "recording_hash": _hash(99)}], store) == {"p0": {}}, "A turn this phone never heard a look for plays in the default")
	_check(SlotLooks.live({}, [], store).is_empty(), "A room this phone cannot read yet dresses nothing from it")
	_check(SlotLooks.solo() == {"p0": {"hat": "straw_hat"}, "p1": {"hat": "straw_hat"}}, "Solo play: both pips are the player's, in their look")
	# The ability back item is no wardrobe slot: it rides in the recording's ability header.
	var header := {"code": AbilityCatalog.code(AbilityCatalog.SWAP), "level": 2, "uses": ""}
	var swapper := {"player_slot": "p0", "recording_hash": _hash(10), "ability": header}
	_check(SlotLooks.replay([swapper], store) == {"p0": {"hat": "daisy", "back": "swap:2"}}, "A recorded turn with the swap ability at level 2 draws its pip with back swap:2")
	_check(SlotLooks.live(room, [swapper], store).p0 == {"hat": "daisy", "back": "swap:2"} and SlotLooks.replay([ghost], store) == {"p0": {"hat": "daisy"}}, "Live beside you the same, and a turn with no ability header wears none")
	AbilityEquip.use_source(func() -> Dictionary: return {"id": "sleep", "level": 2})
	_check(OwnLook.outfit() == {"hat": "straw_hat", "back": "sleep:2"} and OwnLook.wardrobe() == {"hat": "straw_hat"}, "The own pip wears the equipped ability, the wardrobe look never holds it")
	_check(store.note_turn(_hash(12), OwnLook.wardrobe()) and store.look(_hash(12)) == {"hat": "straw_hat"}, "With an ability equipped the own turn's look is still stored")
	AbilityEquip.use_source(Callable())
	# A solo chapter is its own scene: Main, the scope source's object, is freed
	# while it runs, and the player is still signed in and still wears their look.
	var stand_in_script := GDScript.new()
	stand_in_script.source_code = "extends Node\nvar server := \"\"\nvar owner_id := \"\"\nfunc names_scope() -> Dictionary:\n\treturn {\"server\": server, \"owner\": owner_id}\n"
	stand_in_script.reload()
	var main_stand_in: Node = stand_in_script.new()
	main_stand_in.set("server", SERVER)
	main_stand_in.set("owner_id", ME)
	wardrobe.scope_source = Callable(main_stand_in, "names_scope")
	_check(wardrobe.active_look() == {"hat": "straw_hat"}, "The look follows a scope source on an object")
	# Another player signs in on this phone (a recovery) and Main leaves at once:
	# Main's _exit_tree follows first, so the kept player is the one signed in now.
	wardrobe.set_enabled(SERVER, FRIEND, true)
	wardrobe.note_view(SERVER, FRIEND, {"name_price": 0.0, "wardrobe": {"items": ["seashell"], "packs": [], "look": {"hat": "seashell"}, "look_revision": 1.0,
		"offered": ["seashell"], "offered_packs": [], "sets": {}, "unlocked": []}})
	main_stand_in.set("owner_id", FRIEND)
	wardrobe.follow()
	main_stand_in.free()
	_check(not wardrobe.scope_source.is_valid() and not wardrobe.scope_source.is_null(), "The freed object leaves a dead source behind")
	_check(wardrobe.active_look() == {"hat": "seashell"} and SlotLooks.solo().p0 == {"hat": "seashell"}, "With Main freed, the player signed in as it left still wears their look")
	_check(preload("res://services/cosmetic_catalog.gd").released("seashell") and not preload("res://services/cosmetic_catalog.gd").released("straw_hat"), "With Main freed, the catalogue releases that player's items only")
	wardrobe.scope_source = Callable()
	_check(wardrobe.active_look().is_empty(), "No scope source at all reads as nobody signed in")
	Wardrobe.use_shared(null)
	preload("res://services/cosmetic_catalog.gd").set_offered([])

func _reply_looks() -> void:
	var shared := _store()
	TurnLooks.use_shared(shared)
	var api: Node = RoomsApi.new()
	var body := JSON.stringify({"room_id": "x", "partner_look": {"hat": "daisy"}, "partner_personality": "calm", "turn_looks": {_hash(20): {"hat": "daisy"}}})
	var result: Dictionary = api._result([HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), body.to_utf8_buffer()], HTTPClient.METHOD_GET, "/v2/rooms/RRRRRRRRRRRRRRRRRRRRRR")
	_check(not result.data.has("partner_look") and not result.data.has("turn_looks") and result.data.room_id == "x", "Looks leave the room reply, so the room kept is exactly what it was")
	_check(result.partner_look == {"hat": "daisy"} and shared.look(_hash(20)) == {"hat": "daisy"}, "The partner's look goes to the coordinator and turns' looks are kept")
	_check(not result.data.has("partner_personality"), "Nor does how the partner's pip talks stay in the room kept")
	var room := Coordinator.new(Callable(), Callable(), Callable(), Callable())
	_check(room.partner_personality == null, "A server that doesn't send it says nothing")
	room._note_packed(result)
	room._note_packed({})
	_check(room.partner_personality == "calm", "It is kept from the last reply that had it")
	room.invalidate_identity()
	_check(room.partner_personality == null, "and goes with the room")
	_personality_kept()
	_personality_sent(api)
	var refused: Dictionary = api._result([HTTPRequest.RESULT_SUCCESS, 404, PackedStringArray(), JSON.stringify({"turn_looks": {_hash(21): {"hat": "daisy"}}}).to_utf8_buffer()], HTTPClient.METHOD_GET, "/v2/rooms/RRRRRRRRRRRRRRRRRRRRRR")
	_check(not refused.ok and not shared.has(_hash(21)), "A refused reply keeps no looks")
	for row: Array in [[HTTPClient.METHOD_GET, "/v2/rooms/RRRRRRRRRRRRRRRRRRRRRR", true], [HTTPClient.METHOD_POST, "/v2/rooms/RRRRRRRRRRRRRRRRRRRRRR/turns", true],
			[HTTPClient.METHOD_GET, "/v2/rooms/RRRRRRRRRRRRRRRRRRRRRR/replay-transfer", true], [HTTPClient.METHOD_GET, "/v1/room-inbox", false], [HTTPClient.METHOD_GET, "/v1/friends", false]]:
		_check(RoomsApi.capability_headers(row[0], row[1]).has(RoomsApi.LOOKS_HEADER) == row[2], "Looks are asked for on %s: %s" % [row[1], row[2]])
	api.free()
	TurnLooks.use_shared(null)

## A poll of an unchanged room says nothing of the partner, so the word is kept with the saved room.
func _personality_kept() -> void:
	var disk := {}
	var none := func(_request: Dictionary) -> Dictionary: return {}
	var read := func(scope: String) -> Dictionary: return {"ok": true, "found": disk.has(scope), "value": disk.get(scope)}
	var write := func(scope: String, value: Dictionary) -> Dictionary:
		disk[scope] = value.duplicate(true)
		return {"ok": true}
	var owner := func() -> Dictionary: return {"ready": true, "player_id": "P".repeat(22), "epoch": 1}
	var first := Coordinator.new(none, read, write, owner)
	_check(first.bind_room("R".repeat(22)), "A new room binds")
	first.note_first_read({"ok": true, "partner_personality": "grumbly"})
	first.note_first_read({"ok": true, "partner_personality": "sleepy"})
	_check(first.partner_personality == "grumbly", "Anything but a listed one is ignored")
	var restarted := Coordinator.new(none, read, write, owner)
	_check(restarted.bind_room("R".repeat(22)) and restarted.partner_personality == "grumbly", "A restart still knows it")
	_check(restarted.bind_room("S".repeat(22)) and restarted.partner_personality == null, "Another room starts without one")
	var saved: Dictionary = disk.values()[0]
	_check(Coordinator.state_shaped(saved), "The saved room is still a saved room")
	saved.partner_personality = "sleepy"
	_check(not Coordinator.state_shaped(saved), "but not with a word that is no personality")

## The player's own rides the requests the server keeps it from and answers on, and nothing else.
func _personality_sent(api: Node) -> void:
	var room := "/v2/rooms/RRRRRRRRRRRRRRRRRRRRRR"
	var own := ["calm"]
	var silent := PackedStringArray()
	api._append_personality(silent, HTTPClient.METHOD_GET, room)
	_check(silent.is_empty(), "With no source nothing is said")
	api.personality_source = func() -> String: return own[0]
	for row: Array in [[HTTPClient.METHOD_POST, "/v2/rooms", true], [HTTPClient.METHOD_POST, "/v2/rooms/join", true], [HTTPClient.METHOD_GET, room, true],
			[HTTPClient.METHOD_POST, room + "/turns", true], [HTTPClient.METHOD_GET, "/v2/rooms", false], [HTTPClient.METHOD_DELETE, room, false],
			[HTTPClient.METHOD_GET, room + "/replay-transfer", false], [HTTPClient.METHOD_GET, "/v1/room-inbox", false],
			[HTTPClient.METHOD_GET, "/v1/pollen", true], [HTTPClient.METHOD_GET, "/v1/pollen/history", false], [HTTPClient.METHOD_POST, "/v1/pollen/equip", false], [HTTPClient.METHOD_GET, "/v1/duels", true], [HTTPClient.METHOD_POST, "/v1/duels/challenge", false]]:
		var headers := PackedStringArray()
		api._append_personality(headers, row[0], row[1])
		_check(headers == (PackedStringArray(["X-AfterYou-Personality: calm"]) if row[2] else PackedStringArray()), "The personality on %s: %s" % [row[1], row[2]])
	own[0] = "curious"
	var changed := PackedStringArray()
	api._append_personality(changed, HTTPClient.METHOD_POST, room + "/turns")
	_check(changed == PackedStringArray(["X-AfterYou-Personality: curious"]), "A change is said from the next request")
	api.personality_source = Callable()

func _hard_runs() -> void:
	var run := HardMode.run_record("first-steps@2", "hard", "finished", "", "you", 0, "a", [], {}, "", "RRRRRRRRRRRRRRRRRRRRRR")
	run.id = "x"
	var valid := HardMode.valid_run(run)
	var dressed := run.duplicate(true)
	dressed["look"] = {"hat": "daisy"}
	_check(not HardMode.valid_run(dressed) or not valid, "A hard run with a look field is not a valid run, so looks live in services/turn_looks.gd")
	_check(not run.has("look"), "A hard run record carries no look")
