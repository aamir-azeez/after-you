extends SceneTree
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const Session = preload("res://services/relay_online_session.gd")
const Journey = preload("res://services/relay_journey.gd")
const Photo = preload("res://services/turn_photo_controller.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Golden = preload("res://tests/golden_support.gd")
const OldCoordinatorTests = preload("res://tests/test_relay_room_coordinator.gd")
const OldOnlineTests = preload("res://tests/test_relay_online.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const KnownCheckpoints = preload("res://core/physical/known_checkpoints.gd")
const WrongTypes = preload("res://tests/wrong_types.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const OTHER := "SSSSSSSSSSSSSSSSSSSSSS"
## Where this suite's test phones keep their open turns copies.
var checks := 0
var failures := 0
var fixtures: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

## A checkpoint fixture of `key`: 0 the initial one, 1 after its first stage, 2 the final one.
func _fixture(key: String, index: int) -> Dictionary:
	var names := Golden.fixture_prefixes(key)
	var first := str(Registry.definition(key).stages[0].id)
	return Golden.fixture([names.chapter + "initial-checkpoint", names.stages + first + "-checkpoint", names.chapter + "final-checkpoint"][index] + ".json")

## A recorded turn of `key`'s stage: role "a" the first, "b" the second, "c" the third.
func _record(stage_index: int, role: String = "a", key: String = Registry.FIRST_STEPS) -> Dictionary:
	return Golden.fixture(Golden.fixture_prefixes(key).stages + str(Registry.definition(key).stages[stage_index].id) + "-" + role + ".json")

## A coordinator whose phone keeps its open turns copies in `boundary`'s own folder.
func _coordinator(boundary: RefCounted) -> RefCounted:
	var coordinator := Coordinator.new(boundary.transport, boundary.load_store, boundary.save_store, boundary.owner, boundary.key)
	coordinator.turn_store_root = boundary.turn_root
	return coordinator

## Keeps on `boundary`'s phone, as the host's copies, the first `count` turns of stage `index`.
func _hold_turns(boundary: RefCounted, key: String, index: int, count: int) -> void:
	var store := OpenTurnStore.new(HOST, ROOM, boundary.turn_root)
	for turn in range(count):
		_check(store.keep_turn(index, _record(index, OpenTurns.LETTERS[turn], key)), "The phone keeps its copy of turn %d" % turn)

## A room view as the server sends it: stage `index` of `key` with the stage's
## first `turns` fixture turns played (index 2 is the finished room). A view
## carries its newest turn in full; the turns before it come from the phone's
## own copies (_hold_turns).
func _room(key: String, room_id: String = ROOM, index: int = 0, turns: int = 0, revision: int = 1) -> Dictionary:
	var level := Registry.definition(key)
	var finished: bool = index == level.stages.size()
	var checkpoint := _fixture(key, index)
	var played: Array = []
	if not finished:
		for turn in range(turns): played.append(_record(index, OpenTurns.LETTERS[turn], key))
	var stage: Dictionary = {} if finished else level.stages[index]
	var first_slot := "" if finished else OpenTurnStore.first_slot(stage, checkpoint)
	var turn := 0 if finished else played.size() + 1
	var cap := 0 if finished else OpenTurns.cap(stage)
	var first: Variant = HOST if first_slot == "p0" else GUEST
	var active: Variant = HOST if OpenTurns.slot(first_slot, turn) == "p0" else GUEST
	return {"schema_version":2,"api_version":2,"room_id":room_id,"revision":revision,"branch":0,
		"stage_index":index,"level_id":level.id,"level_version":level.version,"definition_hash":Canonical.digest(level),
		"host_id":HOST,"guest_id":GUEST,"checkpoint":checkpoint,"a_turn_id":"t0-%d-a"%index if not played.is_empty() else null,
		"completed_pair_ids":["p0-0","p0-1"].slice(0,index),"invite_code":"A1".repeat(10),
		"invite_expires_at":"2026-09-21T12:00:00Z","created_at":"2026-09-14T12:00:00Z","updated_at":"2026-09-14T12:00:00Z",
		"active_role":"complete" if finished else "b" if not played.is_empty() else "a","first_player_id":null if finished else first,
		"active_player_id":null if finished else active,"player_slot":"p0",
		"stage_id":"" if finished else stage.id,"recording_a":OpenTurnStore.strip(played[0]) if not played.is_empty() else null,
		"validation":"structural_client_replay_required","simulation_version":int(level.simulation_version),
		"open_turns":{"turn":turn,"cap":cap,"must_finish":not finished and turn >= cap,"pass_bytes":0 if finished else 262144,
			"turn_hashes":played.map(func(record: Dictionary) -> String: return record.recording_hash),
			"newest":played[-1] if not played.is_empty() else null,"closing":null}}

func _ok(data: Dictionary) -> Dictionary:
	return {"ok":true,"status":200,"data":data}

func _caps() -> Dictionary:
	var chapters: Array = []
	for key: String in Registry.keys():
		var d := Registry.descriptor(key)
		chapters.append({"level_id":d.level_id,"level_version":d.level_version,"definition_hash":d.definition_hash,
			"premium":d.premium,"recording_version":d.recording_version,"simulation_version":d.simulation_version})
	return OldOnlineTests.room_level_caps({"api_version":2,"recording_version":2,"simulation_version":2,"mutations_enabled":true,
		"validation":"structural_client_replay_required","chapters":chapters})

## Chapter scripts load on first use, from any thread, once: every thread gets
## the one Script the main thread gets, and prime_all() leaves none unloaded.
func _lazy_scripts() -> void:
	_check(Registry.script_paths("no-such-level@1").is_empty() and Registry.world_script("no-such-level@1") == null and Registry.simulation_script("no-such-level@1") == null, "An unknown chapter names no scripts and loads none")
	Registry.prime("no-such-level@1")
	var key: String = Registry.keys()[-1]
	var workers: Array[Thread] = []
	for i in 4:
		var worker := Thread.new()
		worker.start(func() -> Array:
			Registry.prime(key)
			return [Registry.world_script(key), Registry.simulation_script(key)])
		workers.append(worker)
	var main := [Registry.world_script(key), Registry.simulation_script(key)]
	for worker: Thread in workers:
		var got: Array = worker.wait_to_finish()
		_check(got[0] == main[0] and got[1] == main[1] and got[0] != null, "Workers and the main thread share one loaded chapter script")
	_check(main[0] == load(Registry.script_paths(key)[1]), "A chapter's world script is the one its descriptor names")
	_check(Registry.primed(key), "A primed chapter's scripts are all loaded")
	Registry.prime_all()
	for each: String in Registry.keys():
		_check(Registry.primed(each) and Registry.script_paths(each).size() >= 3, "prime_all loads every chapter's scripts: " + each)

func _run() -> void:
	_lazy_scripts()
	_resolution_compatibility()
	_descriptor_memo()
	# A level in the place of one that is gone is not at the end.
	var appended := Registry.keys().filter(func(key: String) -> bool: return Index.data(key).replaces.is_empty())
	_check(appended.slice(0, Golden.GOLDEN_KEYS.size()) == Array(Golden.GOLDEN_KEYS), "Published chapter order remains stable; new chapters are appended")
	for key: String in Registry.keys():
		var d := Registry.descriptor(key)
		_check(Registry.resolve(d) == key, "Only the exact bundled descriptor resolves")
		var tampered := d.duplicate(true)
		tampered.definition_hash = "f".repeat(64)
		_check(Registry.resolve(tampered).is_empty(), "Unrecognized hash does not fall back to a named chapter")
		_check(not Registry.initial_checkpoint(key).is_empty(), "Each trusted chapter has its own initial checkpoint")
	_check(Registry.descriptor(Registry.FIRST_STEPS).local_path != Registry.descriptor(Registry.RELAY).local_path, "Local chapters use separate files")
	var caps := _caps()
	_check(Registry.supported_capabilities(caps).chapters.size() == Registry.keys().size(), "Per-chapter supported versions enable all exact bundled choices")
	for variant: Dictionary in WrongTypes.variants(caps, 1):
		if variant.path in ["api_version", "simulation_version", "recording_version", "validation", "mutations_enabled", "chapters"]:
			_check(not Registry.supported_capabilities(variant.value).valid, "Capabilities with a wrongly typed field are refused: " + variant.path)
	for field: String in ["premium", "recording_version", "stage_count"]:
		for swap: Variant in ["1", [1], {"x": 1}, 1]:
			if WrongTypes.same_kind(swap, caps.chapters[0].get(field)): continue
			var changed: Dictionary = caps.duplicate(true)
			changed.chapters[0][field] = swap
			_check(not Registry.supported_capabilities(changed).valid, "A chapter with a wrongly typed %s is refused" % field)
	var well_key := "the-wishing-well@2"
	var house_key := "a-house-for-two@2"
	var rolling_key := "rolling-home@2"
	var high_key := "high-and-low@2"
	var well := Registry.descriptor(well_key)
	_check(not well.premium and well.simulation_version == Registry.definition(well_key).simulation_version and Registry.supported_rules(well_key) == OpenControls.played(int(Registry.definition(well_key).simulation_version)) and Registry.is_cooperative(well_key) and Registry.is_journey(well_key), "The Wishing Well is free and plays only the rules its definition names")
	_check(well.local_path == "user://the-wishing-well-journey-v2.json" and Registry.simulation_script(well_key) == Registry.simulation_script("conservatory@2") and Registry.world_script(well_key) != Registry.world_script("conservatory@2"), "The well reuses the journey engine with its own journal and world")
	var old_caps := _caps()
	old_caps.chapters[Registry.keys().find(well_key)].simulation_version = 8
	_check(Registry.supported_capabilities(old_caps).valid == false, "A server offering the well under any rules but its own is refused")
	for key: String in ["conservatory@2", "long-way-home@3"]:
		_check(Registry.descriptor(key).premium and Registry.descriptor(key).simulation_version == Registry.definition(key).simulation_version and Registry.supported_rules(key) == OpenControls.played(int(Registry.definition(key).simulation_version)), "Journey chapters play only the rules their definition names")
		_check(Registry.simulation_script(key) != Registry.simulation_script(house_key), "The journey engine is not the physical one")
	_check(Registry.descriptor(house_key).premium and Registry.world_script(house_key) != Registry.world_script(rolling_key), "House reuses paid-host policy with its own cutaway presentation")
	_check(Registry.simulation_script(house_key) == Registry.simulation_script(rolling_key) and Registry.descriptor(house_key).local_path != Registry.descriptor(rolling_key).local_path, "House reuses the physical engine while keeping a separate journal")
	_check(not Registry.descriptor(high_key).premium and Registry.descriptor(rolling_key).premium, "The free and Full Journey chapter policies are explicit")
	_check(Registry.descriptor(high_key).local_path != Registry.descriptor(rolling_key).local_path, "New chapter journals have separate durable paths")
	var legacy_caps := caps.duplicate(true)
	legacy_caps.chapters = [legacy_caps.chapters[1]]
	legacy_caps.chapters[0].erase("simulation_version")
	legacy_caps.chapters[0].erase("recording_version")
	var legacy := Registry.supported_capabilities(legacy_caps)
	_check(legacy.valid and legacy.chapters[0].key == Registry.RELAY and legacy.chapters[0].simulation_version == Registry.definition(Registry.RELAY).simulation_version, "A capability response without versions plays Relay under its definition's rules")
	_capability_default_compatibility(legacy_caps)
	var wrong := caps.duplicate(true)
	wrong.chapters[0].simulation_version = 2
	_check(not Registry.supported_capabilities(wrong).valid, "First Steps cannot borrow top-level Relay version")
	wrong = caps.duplicate(true)
	wrong.chapters.append(wrong.chapters[0])
	_check(not Registry.supported_capabilities(wrong).valid, "Conflicting duplicate chapter advertisement rejected")
	wrong = caps.duplicate(true)
	wrong.chapters[0].premium = true
	_check(not Registry.supported_capabilities(wrong).valid, "No invented premium policy")
	wrong = caps.duplicate(true)
	wrong.chapters[3].premium = false
	_check(not Registry.supported_capabilities(wrong).valid, "The service cannot silently remove the bundled paid-host policy")
	wrong = caps.duplicate(true)
	wrong.chapters[2].simulation_version = 5
	_check(not Registry.supported_capabilities(wrong).valid, "New physical chapters cannot borrow an older engine version")
	var blank := caps.duplicate(true)
	blank.chapters = []
	_check(Registry.supported_capabilities(blank).valid and Registry.supported_capabilities(blank).chapters.is_empty(), "Creation-disabled service can still permit retained room reads")
	await _switching()
	await _pending_and_photos()
	await _session_intent()
	_local_storage()
	_remove_tree(OldCoordinatorTests.TURN_ROOT)
	print("Trusted chapter client: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _capability_default_compatibility(legacy_caps: Dictionary) -> void:
	for field: String in ["simulation_version", "recording_version"]:
		var partial := legacy_caps.duplicate(true)
		partial.chapters[0][field] = 2
		_check(not Registry.supported_capabilities(partial).valid, "Partial legacy metadata cannot use the missing-field fallback")
	var modern := legacy_caps.duplicate(true)
	modern.chapters[0].simulation_version = float(Registry.definition(Registry.RELAY).simulation_version)
	modern.chapters[0].recording_version = Registry.descriptor(Registry.RELAY).recording_version
	var supplied := Registry.supported_capabilities(modern)
	_check(supplied.valid and supplied.chapters[0].simulation_version is float and supplied.chapters[0].simulation_version == modern.chapters[0].simulation_version, "Explicit integral versions retain their supplied numeric type")
	for invalid: Variant in [null, true, "2", 2.5, INF, -INF, NAN, 6]:
		var wrong := modern.duplicate(true)
		wrong.chapters[0].simulation_version = invalid
		_check(not Registry.supported_capabilities(wrong).valid, "Invalid supplied versions cannot fall back to legacy rules")
	var negotiated := legacy_caps.duplicate(true)
	negotiated.chapters[0].supported_simulation_versions = [8, Registry.definition(Registry.RELAY).simulation_version]
	_check(Registry.supported_capabilities(negotiated).chapters[0].simulation_version == Registry.definition(Registry.RELAY).simulation_version, "Legacy Relay negotiates the rules it plays through the advertised version list")
	negotiated.chapters[0].supported_simulation_versions = [2, 8]
	_check(not Registry.supported_capabilities(negotiated).valid, "An advertised version list without the chapter's rules is refused")

func _resolution_compatibility() -> void:
	for key: String in Registry.keys():
		var descriptor := Registry.descriptor(key)
		_check(key.get_slice("@", 0) == descriptor.level_id, "Bundled key prefix matches its canonical level ID")
		var wire: Dictionary = JSON.parse_string(JSON.stringify(descriptor))
		wire.level_version = float(wire.level_version)
		var before := Canonical.digest(wire)
		_check(Registry.resolve(wire) == key, "Integral JSON versions resolve to the exact bundled chapter")
		_check(Canonical.digest(wire) == before, "Resolution leaves the supplied descriptor unchanged")
		for rules: int in Registry.supported_rules(key):
			var retained := wire.duplicate(true)
			retained.simulation_version = rules
			_check(Registry.resolve(retained) == key, "Retained simulation versions do not change chapter identity")
	var exact := Registry.descriptor(Registry.RELAY)
	for version: Variant in [null, true, "3", 3.5, INF, -INF, NAN, 4, 4.0]:
		var wrong := exact.duplicate(true)
		wrong.level_version = version
		_check(Registry.resolve(wrong).is_empty(), "Malformed or mismatched versions never resolve by ID alone")
	for level_id: Variant in [null, 2, "", "relay-isles-other", Registry.RELAY, "RELAY-ISLES"]:
		var wrong := exact.duplicate(true)
		wrong.level_id = level_id
		_check(Registry.resolve(wrong).is_empty(), "Only an exact string level ID can select a bundled chapter")
	for invalid: Variant in [null, [], "relay-isles", {}, {"level_id":"relay-isles", "level_version":2, "definition_hash":null}]:
		_check(Registry.resolve(invalid).is_empty(), "Malformed descriptor shapes are rejected")
	var caps := _caps()
	var expected := Registry.supported_capabilities(caps)
	caps.chapters.reverse()
	_check(Canonical.same(Registry.supported_capabilities(caps), expected), "Capability input order cannot change bundled chapter order or negotiation")

func _switching() -> void:
	var boundary := OldCoordinatorTests.Boundary.new()
	var c := _coordinator(boundary)
	_check(c.bind_room(ROOM) and c.chapter_key().is_empty(), "Empty room bind has no leftover default engine")
	boundary.responses.append(_ok(_room(Registry.FIRST_STEPS)))
	_check(await c.refresh() and c.chapter_key()==Registry.FIRST_STEPS, "First Steps descriptor committed after actual replay validation")
	var live: RefCounted = c.create_live_simulation()
	_check(live != null and live.get_script()==Registry.simulation_script(Registry.FIRST_STEPS), "Authorized live producer uses exact First Steps engine")
	live.step({"move_x":1.0})
	_check(c.save_live_draft(live), "Actual active First Steps tick uses bounded live autosave")
	var first_state: Dictionary = c.snapshot()
	var different := _room(Registry.RELAY)
	different.revision = 2
	boundary.responses.append(_ok(different))
	_check(not await c.refresh() and Canonical.same(c.snapshot(),first_state), "Same room cannot change chapter under a newer revision")
	_check(c.bind_room(OTHER) and c.chapter_key().is_empty(), "New empty room clears First Steps dispatch before reading")
	boundary.responses.append(_ok(_room(Registry.RELAY,OTHER)))
	_check(await c.refresh() and c.chapter_key()==Registry.RELAY, "First Steps to Relay selects the exact engine")
	_check(c.bind_room(ROOM) and c.chapter_key()==Registry.FIRST_STEPS, "Relay to stored First Steps restores descriptor without migrating scope")
	_check(c.draft().recording_hash == live.export_recording().recording_hash, "Chapter switch preserves the actual First Steps draft")
	_check(c.bind_room(OTHER) and c.chapter_key()==Registry.RELAY, "Returning to saved Relay does not retain First Steps context")
	var scope := "relay-room-v2:"+HOST+":"+OTHER
	var preserved: Dictionary = boundary.disk[scope].duplicate(true)
	boundary.disk[scope].snapshot.definition_hash = "f".repeat(64)
	var before := Canonical.digest(boundary.disk[scope])
	# A known level under another definition (Registry.retired) binds as never kept, so it holds no other room.
	_check(c.bind_room(OTHER) and not c.read_only and c.chapter_key().is_empty() and c.snapshot().is_empty(), "A stored snapshot on an earlier definition binds empty without stale engine")
	_check(Canonical.digest(boundary.disk[scope])==before, "Its bytes are not overwritten")
	boundary.disk[scope].snapshot.level_id = "future-chapter"
	before = Canonical.digest(boundary.disk[scope])
	_check(not c.bind_room(OTHER) and c.read_only and c.chapter_key().is_empty(), "Unsupported stored snapshot holds without stale engine")
	_check(Canonical.digest(boundary.disk[scope])==before, "Unsupported bytes are not overwritten")
	boundary.disk[scope] = preserved
	_check(c.bind_room(OTHER), "Restoring test fixture allows a normal verified rebind")
	c.invalidate_identity()
	_check(c.chapter_key().is_empty() and c.snapshot().is_empty(), "Identity invalidation clears selected engine and room")

func _pending_and_photos() -> void:
	var b := OldCoordinatorTests.Boundary.new()
	var c := _coordinator(b)
	c.bind_room(ROOM)
	b.responses.append(_ok(_room(Registry.FIRST_STEPS)))
	_check(await c.refresh(), "New intro opens for durable submission test")
	_check(not await c.commit(_record(0)), "Lost response keeps an actual First Steps A request pending")
	var saved := Canonical.digest(c.pending())
	_check(c.bind_room(OTHER) and c.pending().is_empty(), "Another room opens while First Steps still waits to be sent, without its turn")
	var restarted := _coordinator(b)
	_check(restarted.bind_room(ROOM) and Canonical.digest(restarted.pending())==saved, "Pending new chapter request survives restart byte-for-byte logically")
	var req: Dictionary = restarted.pending()
	var response := _accepted(req.body, _room(Registry.FIRST_STEPS,ROOM,0,1,2))
	b.responses.append(_ok(response))
	_check(await restarted.reconcile() and restarted.pending().is_empty(), "Exact saved new chapter receipt reconciles")
	var photo := Photo.new(Callable(),Callable(),Callable(),b.owner,Callable())
	photo._owner = HOST
	var target: Dictionary = photo._accepted_target(response,ROOM,req.body.idempotency_key)
	_check(target.get("stage_id")=="a-little-lift" and target.get("recording_hash")==_record(0).recording_hash, "Photo target is grounded in accepted no-seed stage receipt")
	var bad := response.duplicate(true)
	bad.receipt.stage_id = "relay"
	_check(photo._accepted_target(bad,ROOM,req.body.idempotency_key).is_empty(), "Old chapter stage cannot be substituted into new photo receipt")
	bad = response.duplicate(true)
	bad.room.definition_hash = "f".repeat(64)
	_check(photo._accepted_target(bad,ROOM,req.body.idempotency_key).is_empty(), "Unknown photo chapter does not inherit permissions")
	# The finished room proves its checkpoints from the phone's own copies of the turns.
	_hold_turns(b, Registry.FIRST_STEPS, 0, 3)
	_hold_turns(b, Registry.FIRST_STEPS, 1, 3)
	b.responses.append(_ok(_room(Registry.FIRST_STEPS,ROOM,2,0,5)))
	_check(await restarted.refresh(), "Full new checkpoint proof verifies after original receipt")
	var pair := {"pair_id":"p0-0","branch":0,"stage_index":0,"a":OpenTurnStore.strip(_record(0)),"b":OpenTurnStore.strip(_record(0,"c")),"checkpoint":KnownCheckpoints.flat(_fixture(Registry.FIRST_STEPS,1))}
	b.responses.append(_ok(pair))
	_check(not (await restarted.fetch_pair("p0-0")).is_empty(), "New proof checkpoint key dispatches exact pair replay")

func _accepted(body: Dictionary, room: Dictionary) -> Dictionary:
	return {"room":room,"receipt":{"schema_version":2,"room_id":ROOM,"idempotency_key":body.idempotency_key,
		"request_hash":Coordinator._request_hash("turns", body),"operation":"turns","accepted_revision":body.base_revision+1,
		"branch":0,"stage_index":0,"stage_id":"a-little-lift","turn_id":OpenTurns.turn_id(0,0,1),"recording_hash":body.recording.recording_hash,
		"pair_id":null,"checkpoint_hash":body.recording.checkpoint_hash}}

func _session_intent() -> void:
	var api := OldOnlineTests.FakeApi.new()
	var disk := OldOnlineTests.MemoryStore.new()
	var identity := OldOnlineTests.Identity.new()
	var wrong_creation := [true]
	api.responder = func(call: Dictionary) -> Dictionary:
		if call.path=="/v2/capabilities": return _ok(_caps())
		if call.path=="/v2/rooms" and call.method==HTTPClient.METHOD_GET: return _ok({"rooms":[]})
		if call.path=="/v2/rooms" and call.method==HTTPClient.METHOD_POST:
			if wrong_creation[0]: return _ok(_room(Registry.RELAY))
		var created := _room(Registry.FIRST_STEPS)
		# A room on the definition's own rules names no other.
		created.erase("simulation_version")
		return _ok(created)
	root.add_child(api)
	var session := Session.new(api,identity.get_value,disk)
	_check(await session.load_lobby() and session.supports_creation(Registry.FIRST_STEPS), "Chooser uses verified per-chapter service capability")
	_check((await session.create_room(Registry.FIRST_STEPS)).is_empty(), "Mismatched create response is not accepted as new intro")
	var pending: Dictionary = session.pending_lobby()
	_check(Registry.resolve(pending.body)==Registry.FIRST_STEPS and not pending.body.has("simulation_version"), "Durable create intent includes exact definition identity and names no other rules")
	var digest := Canonical.digest(pending)
	_check((await session.create_room(Registry.RELAY)).is_empty() and Canonical.digest(session.pending_lobby())==digest, "Changing chooser cannot rewrite pending new chapter intent")
	wrong_creation[0] = false
	_check(await session.retry_lobby()==ROOM and session.chapter_key()==Registry.FIRST_STEPS, "Exact create retry opens the originally chosen chapter")
	_check(session.pending_lobby().is_empty(), "Confirmed exact create clears pending once")
	api.queue_free()
	await process_frame

func _local_storage() -> void:
	var path := "user://first-steps-registry-test-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	var journal := Journey.new(path,null,Registry.FIRST_STEPS)
	journal.load_data()
	_check(not journal.read_only and journal.stage_id()=="a-little-lift", "New local file starts its independently versioned engine")
	_check(journal.accept_recording(_record(0)), "Local First Steps accepts real no-seed source")
	var reopened := Journey.new(path,null,Registry.FIRST_STEPS)
	reopened.load_data()
	_check(not reopened.read_only and Canonical.same(reopened.prior_recording(),_record(0)), "Restart keeps accepted First Steps source exactly")
	var digest := FileAccess.get_sha256(path)
	var wrong := Journey.new(path,null,Registry.RELAY)
	wrong.load_data()
	_check(wrong.read_only and FileAccess.get_sha256(path)==digest, "Opening a First Steps file with Relay fails without changing bytes")
	var collision := Journey.new(str(Registry.descriptor(Registry.RELAY).local_path),null,Registry.FIRST_STEPS)
	collision.load_data()
	_check(collision.read_only, "First Steps refuses Relay's save path before reading it")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	raw.relay.schema_version = 5
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	digest = FileAccess.get_sha256(path)
	var future := Journey.new(path,null,Registry.FIRST_STEPS)
	future.load_data()
	_check(future.read_only and FileAccess.get_sha256(path)==digest, "Future First Steps journal is preserved even with readable older backup")
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)

func _remove_tree(path: String) -> void:
	for folder: String in DirAccess.get_directories_at(path): _remove_tree(path.path_join(folder))
	for file: String in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)

## descriptor() is worked out once per key (a journey load asked for every
## chapter's, digesting each whole definition). The remembered descriptor is
## exactly the one worked out fresh, and a caller's copy cannot change it.
func _descriptor_memo() -> void:
	for key: String in Registry.keys():
		var fresh := Registry._descriptor(key)
		_check(Canonical.same(Registry.descriptor(key), fresh) and Canonical.same(Registry.descriptor(key), fresh), "The remembered descriptor is the one worked out fresh: " + key)
		var copy := Registry.descriptor(key)
		copy.title = "changed"
		copy.erase("definition_hash")
		_check(Canonical.same(Registry.descriptor(key), fresh), "A caller changing its descriptor does not change the remembered one: " + key)
	var started := Time.get_ticks_usec()
	for round in range(20):
		for key: String in Registry.keys(): Registry.descriptor(key)
	print("Remembered descriptors: %d us for every key" % ((Time.get_ticks_usec() - started) / 20))
