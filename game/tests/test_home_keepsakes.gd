extends SceneTree
const Keepsakes = preload("res://services/home_keepsakes.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const Save = preload("res://services/local_save.gd")
const ReplayDisk = preload("res://services/shared_replay_store.gd")
const Journey = preload("res://services/relay_journey.gd")
const Collection = preload("res://services/shared_replay_collection.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RoomChapterTitle = preload("res://services/room_chapter_title.gd")
const Index = preload("res://content/chapters/index.gd")
const SevenCatalog = preload("res://core/journey/stage_catalog.gd")
const Server = preload("res://tests/open_turns_server.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Golden = preload("res://tests/golden_support.gd")
const Retained = preload("res://tests/retained_chapter_fixture.gd")
const HIGH_AND_LOW := "high-and-low@2"
const WISHING_WELL := "the-wishing-well@2"
const HOUSE := "a-house-for-two@2"
const CONSERVATORY := "conservatory@2"
const LONG_WAY_HOME := "long-way-home@3"
const TURN_OF_THE_TIDE := "turn-of-the-tide@3"
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const BAD := "BBBBBBBBBBBBBBBBBBBBBB"
const GOOD := "RRRRRRRRRRRRRRRRRRRRRR"
var count := 0
var failures := 0
var prefix := "user://keepsake-check-" + str(Time.get_ticks_usec())
var source_paths: Dictionary = {}
var current_player := HOST
var identity_epoch := 1

class FailingSave extends Save:
	var fail := false
	func update_values(changes: Dictionary, erase_keys: Array = []) -> bool:
		return false if fail else super.update_values(changes, erase_keys)

class Cache extends RefCounted:
	var values: Dictionary = {}
	var bad_scope := ""
	var calls: Array[String] = []
	func load_scope(scope: String) -> Dictionary:
		calls.append(scope)
		if scope == bad_scope: return {"ok": false}
		return {"ok": true, "found": values.has(scope), "value": values.get(scope, {}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> bool:
		values[scope] = value.duplicate(true)
		return true
	func save_room(scope: String, value: Dictionary) -> Dictionary:
		return {"ok": save_scope(scope, value)}

func _initialize() -> void: _run.call_deferred()
func _fixture(folder: String, name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(("res://tests/fixtures/" + folder).path_join(name + ".json")))
func _write(path: String, value: Variant) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(value if value is String else JSON.stringify(value))
	file.close()
func _check(okay: bool, message: String) -> void:
	count += 1
	if not okay:
		failures += 1
		push_error(message)
func _identity() -> Dictionary: return {"ready": true, "player_id": current_player, "epoch": identity_epoch}
func _offline(_request: Dictionary) -> Dictionary: return {"ok": false, "status": 0, "code": "offline"}
func _mark(service: RefCounted, id: String, variant: String) -> bool:
	for row: Dictionary in service.earned_descriptors():
		if row.id == id: return row[variant]
	return false

## A stage's turns from the chapter's fixtures, in order: its first turn, its
## passes, its closing turn.
func _turns(chapter: String, stage_id: String) -> Array:
	var level := Registry.definition(chapter)
	var folder := "journey" if Registry.is_journey(chapter) else "cooperative"
	var result: Array = []
	for letter: String in "abcdefghijklmnopqrst":
		var name := "%s-v%d-%s-%s" % [level.id, int(level.version), stage_id, letter]
		if not FileAccess.file_exists("res://tests/fixtures/%s/%s.json" % [folder, name]): break
		result.append(_fixture(folder, name))
	return result

## The chapter's last checkpoint, which nests every stage's turns.
func _final_checkpoint(chapter: String) -> Dictionary:
	var level := Registry.definition(chapter)
	return _fixture("journey" if Registry.is_journey(chapter) else "cooperative", "%s-v%d-final-checkpoint" % [level.id, int(level.version)])

## A pair as a shared replay holds it: the stage's first and closing turns, and the checkpoint nesting them all.
func _pair(chapter: String, stage_id: String, stage_index: int) -> Dictionary:
	var turns := _turns(chapter, stage_id)
	return {"pair_id": "p0-%d" % stage_index, "branch": 0, "stage_index": stage_index, "a": turns[0], "b": turns[-1], "checkpoint": _final_checkpoint(chapter)}

## Every turn of a stage taken in order: nothing is earned before the closing turn.
func _accept_stage(journey: RefCounted, ledger: RefCounted, chapter: String, stage_id: String, place: String) -> bool:
	var turns := _turns(chapter, stage_id)
	for index in range(turns.size() - 1):
		if not journey.accept_recording(turns[index]) or _mark(ledger, place, "solo"): return false
	return journey.accept_recording(turns[-1]) and _mark(ledger, place, "solo")

## A gameplay journal file holding the first `stage_count` stages of a chapter as accepted pairs.
func _journal_file(chapter: String, stage_count: int) -> Dictionary:
	var level := Registry.definition(chapter)
	var pairs: Array = []
	for index in range(stage_count):
		var turns := _turns(chapter, level.stages[index].id)
		var pair := {"a": turns[0], "b": turns[-1]}
		if turns.size() > 2: pair["passes"] = turns.slice(1, turns.size() - 1)
		pairs.append(pair)
	var value := Save.defaults()
	value["relay"] = {"schema_version": level.schema_version, "simulation_version": level.simulation_version, "level_id": level.id, "level_version": level.version,
		"definition_hash": Canonical.digest(level), "pairs": pairs, "a": {}, "draft": {}}
	return value

## Places keep the id saves use, "<level id>/<stage id>".
func _descriptor_places_listed_once() -> bool:
	var ids: Array = []
	for item: Dictionary in Catalog.all(): ids.append(item.id)
	for id: Variant in ids:
		if ids.count(id) != 1: return false
	for key: String in Registry.keys():
		# An unreleased chapter is not on Home yet (home_keepsake_catalog.gd).
		if not Index.data(key).released: continue
		for place: Dictionary in Index.data(key).keepsakes:
			if key.get_slice("@", 0) + "/" + str(place.stage_id) not in ids: return false
	return true

func _keepsakes(path: String, storage: RefCounted = null) -> RefCounted:
	return Keepsakes.new(path, storage, source_paths)

func _run() -> void:
	for chapter: String in Catalog.CHAPTERS: source_paths[chapter] = prefix + "-source-" + chapter.replace("@", "-") + ".json"
	Keepsakes._unclaimed.clear()
	_check(_descriptor_places_listed_once(), "Every place a chapter descriptor names is one Home place, and no place is listed twice")
	var ledger := _keepsakes(prefix + ".json")
	ledger.load_data()
	ledger.activate()
	_check(ledger.earned_descriptors().is_empty() and not ledger.read_only, "Fresh ledger has no earned items")
	_check(Retained.seed(prefix+"-journey.json",Registry.RELAY),"Retained Relay keepsake evidence begins with its pinned journal")
	var journey := Journey.new(prefix + "-journey.json", null, Registry.RELAY)
	journey.load_data()
	var turns := _turns(Registry.RELAY, "relay")
	_check(journey.save_draft(turns[0]) and ledger.earned_descriptors().is_empty(), "Viable first rehearsal earns nothing")
	_check(journey.accept_recording(turns[0]) and ledger.earned_descriptors().is_empty(), "Durable first turn earns nothing")
	for index in range(1, turns.size() - 1): _check(journey.accept_recording(turns[index]) and ledger.earned_descriptors().is_empty(), "A durable pass earns nothing")
	_check(journey.save_draft(turns[-1]) and ledger.earned_descriptors().is_empty(), "Successful closing rehearsal earns nothing")
	_check(journey.accept_recording(turns[-1]) and _mark(ledger, "relay-isles/relay", "solo"), "Only the durable accepted closing turn earns solo place")
	var generation: int = ledger._storage.data.generation
	Keepsakes.record_solo_prefix(Registry.RELAY, 1)
	_check(ledger._storage.data.generation == generation, "Repeated completion does not write a duplicate generation")
	Keepsakes.record_friend_prefix(Registry.RELAY, 1)
	_check(_mark(ledger, "relay-isles/relay", "solo") and _mark(ledger, "relay-isles/relay", "friend"), "Solo and friend variants coexist")
	_check(journey.fork_from_stage(0) and _mark(ledger, "relay-isles/relay", "solo"), "Fork cannot revoke keepsake")
	var reopened := _keepsakes(prefix + ".json")
	reopened.load_data()
	_check(reopened.earned_descriptors() == ledger.earned_descriptors(), "Variants survive actual disk reload")
	Keepsakes.record_friend_prefix(Registry.LIGHTHOUSE, 6)
	var earned_places := 7
	_check(ledger.earned_descriptors().size() == earned_places, "Lighthouse friend variants cover its six stages")
	var private_fields := FileAccess.get_file_as_string(prefix + ".json")
	_check(not private_fields.contains(HOST) and not private_fields.contains("room_id") and not private_fields.contains("recording"), "Ledger persists no private identity or replay fields")
	ledger.deactivate()
	var store := FailingSave.new(prefix + "-retry.json")
	var retry := _keepsakes(prefix + "-retry.json", store)
	retry.load_data()
	retry.activate()
	store.fail = true
	Keepsakes.record_solo_prefix(Registry.FIRST_STEPS, 1)
	_check(retry.earned_descriptors().is_empty() and not retry.last_error.is_empty(), "Cosmetic I/O failure does not claim persisted unlock")
	store.fail = false
	_check(retry.advance_backfill() and _mark(retry, "first-steps/a-little-lift", "solo"), "Next reconciliation retries failed cosmetic award")
	retry.deactivate()
	var future := Save.defaults()
	future.home_keepsakes = {"schema_version": 2, "earned": {}}
	_write(prefix + "-future.json", future)
	var future_hash := FileAccess.get_sha256(prefix + "-future.json")
	var held := _keepsakes(prefix + "-future.json")
	held.load_data()
	_check(held.read_only and not held._award(["first-steps/a-place-to-grow"], "solo") and future_hash == FileAccess.get_sha256(prefix + "-future.json"), "Future save preserved byte-for-byte")
	_write(prefix + "-corrupt.json", "{broken")
	var corrupt := _keepsakes(prefix + "-corrupt.json")
	corrupt.load_data()
	# With no copy that parses the ledger starts over (its places are earned
	# again from their sources) and keeps the bytes aside, as the main save does.
	var aside := prefix + "-corrupt.json" + Save.UNREADABLE + "{broken".sha256_text() + ".json"
	_check(not corrupt.read_only and not FileAccess.file_exists(prefix + "-corrupt.json") and FileAccess.get_file_as_string(aside) == "{broken", "An unreadable ledger with no other copy starts over and keeps its bytes aside")
	_check(corrupt._award(["first-steps/a-place-to-grow"], "solo") and _mark(_keepsakes(prefix + "-corrupt.json"), "first-steps/a-place-to-grow", "solo"), "...and earns places again")
	# The earlier islands left the game: a ledger that earned their places still loads,
	# keeps them as saved and never shows them.
	var retired := Save.defaults()
	retired.home_keepsakes = {"schema_version": 1, "earned": {"earlier/first-light": {"solo": true, "friend": true}, "first-steps/a-place-to-grow": {"solo": true, "friend": false}}}
	_write(prefix + "-retired.json", retired)
	var kept := _keepsakes(prefix + "-retired.json")
	kept.load_data()
	_check(not kept.read_only and kept.earned_descriptors().size() == 1 and kept.earned_marks().has("earlier/first-light") and kept._award(["first-steps/a-little-lift"], "solo") and _keepsakes(prefix + "-retired.json").earned_marks().has("earlier/first-light"), "A ledger with an earlier island's place loads, shows only chapter places and keeps the old place on its next write")
	# The unlock observer (the keepsake flourish) hears a place once, when it is first earned and saved.
	var unlocked: Array = []
	Keepsakes.unlock_observer = func(ids: Array) -> void: unlocked.append(ids)
	var unlock := _keepsakes(prefix + "-unlock.json")
	unlock.load_data()
	_check(unlock._award(["first-steps/a-little-lift"], "solo") and unlock._award(["first-steps/a-little-lift"], "friend") and unlock._award(["first-steps/a-little-lift"], "solo") and unlocked == [["first-steps/a-little-lift"]], "A keepsake unlock is announced once, not for later marks of the same place: " + str(unlocked))
	Keepsakes.unlock_observer = Callable()
	var recovery_path := prefix + "-recover.json"
	DirAccess.copy_absolute(prefix + ".json", recovery_path + ".backup")
	_write(recovery_path, "{interrupted")
	var recovery := _keepsakes(recovery_path)
	recovery.load_data()
	_check(not recovery.read_only and recovery.earned_descriptors().size() == earned_places, "Valid backup recovers interrupted primary")
	_check(FileAccess.file_exists(recovery_path + ".unreadable-" + "{interrupted".sha256_text()), "Interrupted bytes preserved before later writes")
	var cache := Cache.new()
	var bad_room := {"family": "chapter", "room_id": BAD, "host_id": HOST, "guest_id": GUEST, "chapter_key": Registry.FIRST_STEPS, "title": "First Steps"}
	var good_room := bad_room.duplicate(true)
	good_room.room_id = GOOD
	var rooms := {"chapter:" + BAD: bad_room, "chapter:" + GOOD: good_room}
	cache.values["shared-replays:" + HOST + ":index"] = {"schema_version": 1, "owner": HOST, "rooms": rooms}
	cache.bad_scope = "shared-replays:" + HOST + ":chapter:" + BAD
	var pair := _pair(Registry.FIRST_STEPS, "a-place-to-grow", 1)
	var entry := {"schema_version": 1, "room": good_room, "pair": pair}
	cache.values["shared-replays:" + HOST + ":chapter:" + GOOD] = {"schema_version": 1, "owner": HOST, "entries": {"p0-1": entry}}
	var collection := Collection.new(null, _identity, cache)
	_check(Collection.verify_entry(entry, HOST) and not Collection.verify_entry(entry, BAD), "Native cache proof is participant-bound")
	var friends := _keepsakes(prefix + "-friends.json")
	friends.load_data()
	_check(not friends.reconcile_friend(collection) and friends.backfill_pending(), "Bad first cache does not erase pending later room")
	friends.advance_backfill()
	while friends.backfill_pending():
		friends.advance_backfill()
		await process_frame
	_check(not friends.backfill_pending() and _mark(friends, "first-steps/a-place-to-grow", "friend") and _mark(friends, "first-steps/a-little-lift", "friend"), "Later valid room recovers complete native-verified prefix despite bad first room")
	_check(cache.calls.count(cache.bad_scope) == 1, "Bad cache is not re-read repeatedly within same pass")
	var native_path := str(source_paths[HIGH_AND_LOW])
	if not FileAccess.file_exists(native_path): _check(Retained.seed(native_path,HIGH_AND_LOW),"Missing physical history fixture retains its pin")
	var native := Journey.new(native_path, null, HIGH_AND_LOW)
	native.load_data()
	if native.pairs().is_empty():
		for stage_id: String in ["upper-path", "down-and-around"]:
			var native_turns := _turns(HIGH_AND_LOW, stage_id)
			_check(native_turns.all(func(turn: Dictionary) -> bool: return native.accept_recording(turn)), "Prepare accepted current journal: " + stage_id)
	if native.pairs().size() == 2: _check(native.fork_from_stage(0), "Archive completed source before fork")
	Keepsakes._unclaimed.clear()
	var lighthouse_source := _journal_file(Registry.LIGHTHOUSE, 6)
	_write(str(source_paths[Registry.LIGHTHOUSE]), lighthouse_source)
	var historical := _keepsakes(prefix + "-historical.json")
	historical.load_data()
	var started := Time.get_ticks_usec()
	historical.reconcile_solo()
	var enqueue_us := Time.get_ticks_usec() - started
	var longest_us := 0
	while historical.backfill_pending():
		started = Time.get_ticks_usec()
		historical.advance_backfill()
		longest_us = maxi(longest_us, Time.get_ticks_usec() - started)
		await process_frame
	_check(_mark(historical, "high-and-low/upper-path", "solo") and _mark(historical, "high-and-low/down-and-around", "solo"), "Retroactive archived accepted stages survive restart/fork")
	_check(_mark(historical, "sleeping-lighthouse/a-welcome-left-on", "solo"), "Complete six-stage Lighthouse history backfills through validation")
	var cancelled := _keepsakes(prefix + "-cancelled.json")
	cancelled.load_data()
	cancelled.reconcile_solo()
	_check(cancelled._worker != null, "Historical native verification starts on a worker")
	cancelled.cancel_backfill()
	while cancelled.backfill_pending():
		cancelled.advance_backfill()
		await process_frame
	_check(cancelled.earned_descriptors().is_empty(), "Cancelled generation cannot apply a late worker award")
	var changed_owner := Collection.new(null, _identity, cache)
	cache.bad_scope = ""
	cache.values["shared-replays:" + HOST + ":chapter:" + BAD] = {"schema_version": 1, "owner": HOST, "entries": {}}
	var owner_ledger := _keepsakes(prefix + "-owner.json")
	owner_ledger.load_data()
	owner_ledger.reconcile_friend(changed_owner)
	current_player = BAD
	identity_epoch += 1
	while owner_ledger.backfill_pending():
		owner_ledger.advance_backfill()
		await process_frame
	_check(owner_ledger.earned_descriptors().is_empty(), "Identity replacement discards prior participant worker result")
	current_player = HOST
	identity_epoch += 1
	var lighthouse_path := str(source_paths[Registry.LIGHTHOUSE])
	_write(lighthouse_path + ".backup", lighthouse_source)
	_write(lighthouse_path, "{interrupted-history")
	var untouched := FileAccess.get_sha256(lighthouse_path)
	var readonly_backfill := _keepsakes(prefix + "-readonly-backfill.json")
	readonly_backfill.load_data()
	readonly_backfill.reconcile_solo()
	while readonly_backfill.backfill_pending():
		readonly_backfill.advance_backfill()
		await process_frame
	_check(_mark(readonly_backfill, "sleeping-lighthouse/a-welcome-left-on", "solo") and FileAccess.get_sha256(lighthouse_path) == untouched and not FileAccess.file_exists(lighthouse_path + ".unreadable-" + untouched), "Worker can validate retained backup without repairing or writing the gameplay journal")
	await _late_receipt_cache()
	await _raw_friend_cache()
	await _house_awards()
	await _journey_awards()
	print("Keepsake checks: %d, failures: %d, enqueue_us: %d, longest_job_us: %d" % [count, failures, enqueue_us, longest_us])
	quit(1 if failures > 0 else 0)

func _journey_awards() -> void:
	_check(Catalog.local_path(WISHING_WELL) == Registry.descriptor(WISHING_WELL).local_path and Catalog.chapter_places(WISHING_WELL) == ["the-wishing-well/go-on-ahead", "the-wishing-well/back-for-you"], "The Wishing Well's two places back-fill from its own journal, in stage order")
	_check(Catalog.local_path(TURN_OF_THE_TIDE) == Registry.descriptor(TURN_OF_THE_TIDE).local_path and Catalog.chapter_places(TURN_OF_THE_TIDE) == ["turn-of-the-tide/set-the-tide", "turn-of-the-tide/slack-water"], "Turn of the Tide's two places back-fill from its own journal, in stage order")
	# Rules 9 pairs earn the well's places through the real journal and proof checks.
	Keepsakes._unclaimed.clear()
	var well_level := Registry.definition(WISHING_WELL)
	var well_ledger := _keepsakes(prefix + "-" + well_level.id + ".json")
	well_ledger.load_data()
	well_ledger.activate()
	var well := Journey.new(prefix + "-" + well_level.id + "-journey.json", null, WISHING_WELL)
	well.load_data()
	for stage: Dictionary in well_level.stages:
		var place := Catalog.chapter_place(WISHING_WELL, stage.id)
		_check(_accept_stage(well, well_ledger, WISHING_WELL, stage.id, place) and not _mark(well_ledger, place, "friend"), "An accepted well stage earns its solo keepsake only with its closing turn: " + stage.id)
	well_ledger.deactivate()
	var well_last: Dictionary = well_level.stages[1]
	var well_room := {"family":"chapter","room_id":GOOD,"host_id":HOST,"guest_id":GUEST,"chapter_key":WISHING_WELL,"title":RoomChapterTitle.title(WISHING_WELL)}
	var well_pair := _pair(WISHING_WELL, well_last.id, 1)
	_check(Collection.verify_entry({"schema_version":1,"room":well_room,"pair":well_pair},HOST), "A shared well pair verifies natively under rules 9 for its Together keepsake")
	for chapter: String in [CONSERVATORY, LONG_WAY_HOME]:
		Keepsakes._unclaimed.clear()
		var definition := Registry.definition(chapter)
		_check(Catalog.local_path(chapter) == Registry.descriptor(chapter).local_path, "Later keepsake backfill uses the canonical gameplay journal")
		var path: String = prefix + "-" + definition.id + ".json"
		var ledger := _keepsakes(path)
		ledger.load_data()
		ledger.activate()
		_check(Retained.seed(prefix+"-"+definition.id+"-journey.json",chapter),"Later keepsake inputs retain their original7 journal")
		var journey := Journey.new(prefix + "-" + definition.id + "-journey.json", null, chapter)
		journey.load_data()
		for index in range(2):
			var stage: Dictionary = definition.stages[index]
			var id := Catalog.chapter_place(chapter,stage.id)
			_check(journey.save_draft(_turns(chapter,stage.id)[0]) and not _mark(ledger,id,"solo"), "Later chapter rehearsals earn no object")
			_check(_accept_stage(journey,ledger,chapter,stage.id,id) and not _mark(ledger,id,"friend"), "Only a later stage's closing turn earns its solo item, and not the friend one")
		var generation: int = ledger._storage.data.generation
		_check(journey.fork_from_stage(0) and ledger._storage.data.generation == generation, "Revisiting a later chapter preserves its earned objects")
		ledger.deactivate()
		var room := {"family":"chapter","room_id":GOOD,"host_id":HOST,"guest_id":GUEST,"chapter_key":chapter,"title":RoomChapterTitle.title(chapter)}
		var last: Dictionary = definition.stages[1]
		var pair := _pair(chapter,last.id,1)
		var entry := {"schema_version":1,"room":room,"pair":pair}
		var tampered := entry.duplicate(true)
		tampered.pair.checkpoint.players.p0.x += 20
		tampered.pair.checkpoint.checkpoint_hash = SevenCatalog.checkpoint_hash(tampered.pair.checkpoint)
		_check(not Collection.verify_entry(tampered,HOST) and not Collection.verify_entry(entry,BAD), "Rehashed changed poses and unrelated players cannot earn later friend items")
		var cache := Cache.new()
		cache.values["shared-replays:"+HOST+":index"] = {"schema_version":1,"owner":HOST,"rooms":{"chapter:"+GOOD:room}}
		cache.values["shared-replays:"+HOST+":chapter:"+GOOD] = {"schema_version":1,"owner":HOST,"entries":{"p0-1":entry}}
		var collection := Collection.new(null,_identity,cache)
		var restored := _keepsakes(path)
		restored.load_data()
		restored.reconcile_friend(collection)
		while restored.backfill_pending():
			restored.advance_backfill()
			await process_frame
		for stage: Dictionary in definition.stages:
			var id := Catalog.chapter_place(chapter,stage.id)
			_check(_mark(restored,id,"solo") and _mark(restored,id,"friend"), "Verified later friend history adds its variant beside the retained solo object")
		var reopened := _keepsakes(path)
		reopened.load_data()
		_check(reopened.earned_descriptors() == restored.earned_descriptors(), "Both later variants survive ledger reload")

func _house_awards() -> void:
	Keepsakes._unclaimed.clear()
	var ledger := _keepsakes(prefix + "-house.json")
	ledger.load_data()
	ledger.activate()
	_check(Retained.seed(prefix+"-house-journey.json",HOUSE),"Retained House keepsake evidence begins with its pinned journal")
	var journey := Journey.new(prefix + "-house-journey.json", null, HOUSE)
	journey.load_data()
	var house_first := _turns(HOUSE, "open-the-house")
	_check(journey.accept_recording(house_first[0]) and ledger.earned_descriptors().is_empty(), "Accepted House source earns no premature keepsake")
	for index in range(1, house_first.size()): _check(journey.accept_recording(house_first[index]), "The rest of the first House stage is accepted")
	_check(_mark(ledger, "a-house-for-two/open-the-house", "solo") and not _mark(ledger, "a-house-for-two/the-room-below", "solo"), "First durable House stage earns only its own key")
	_check(_accept_stage(journey, ledger, HOUSE, "the-room-below", "a-house-for-two/the-room-below"), "Second durable House stage earns its separate window")
	var generation: int = ledger._storage.data.generation
	_check(journey.fork_from_stage(1) and ledger._storage.data.generation == generation, "House retry retains both earned items without a duplicate ledger write")
	ledger.deactivate()
	var room := {"family": "chapter", "room_id": GOOD, "host_id": HOST, "guest_id": GUEST, "chapter_key": HOUSE, "title": "A House for Two"}
	var pair := _pair(HOUSE, "the-room-below", 1)
	var entry := {"schema_version": 1, "room": room, "pair": pair}
	var cache := Cache.new()
	cache.values["shared-replays:" + HOST + ":index"] = {"schema_version": 1, "owner": HOST, "rooms": {"chapter:" + GOOD: room}}
	cache.values["shared-replays:" + HOST + ":chapter:" + GOOD] = {"schema_version": 1, "owner": HOST, "entries": {"p0-1": entry}}
	var collection := Collection.new(null, _identity, cache)
	var restored := _keepsakes(prefix + "-house.json")
	restored.load_data()
	restored.reconcile_friend(collection)
	while restored.backfill_pending():
		restored.advance_backfill()
		await process_frame
	_check(_mark(restored, "a-house-for-two/open-the-house", "solo") and _mark(restored, "a-house-for-two/open-the-house", "friend") and _mark(restored, "a-house-for-two/the-room-below", "solo") and _mark(restored, "a-house-for-two/the-room-below", "friend"), "Native participant proof backfills both distinct friend variants beside saved solo items")

## A room played through the open turns server double (tests/open_turns_server.gd) by two real coordinators.
class Phone:
	extends RefCounted
	var player := ""
	var disk: Dictionary = {}
	var keys := 0
	var room: RefCounted
	func _init(player_id: String, server: RefCounted, root: String) -> void:
		player = player_id
		room = Coordinator.new(Callable(server, "transport"), load_store, save_store, identity, key)
		room.turn_store_root = root
	func identity() -> Dictionary:
		return {"ready": true, "player_id": player, "epoch": 1}
	func load_store(scope: String) -> Dictionary:
		return {"ok": true, "found": disk.has(scope), "value": disk.get(scope, {}).duplicate(true)}
	func save_store(scope: String, value: Dictionary) -> Dictionary:
		disk[scope] = JSON.parse_string(JSON.stringify(value))
		return {"ok": true}
	func key() -> String:
		keys += 1
		return "%s-operation-%04d" % [player.left(4), keys]

func _late_receipt_cache() -> void:
	var room_id := "SSSSSSSSSSSSSSSSSSSSSS"
	var root := prefix + "-turn-store"
	var server := Server.new(Registry.RELAY, room_id, HOST, GUEST)
	var host := Phone.new(HOST, server, root)
	var guest := Phone.new(GUEST, server, root)
	var replay_store := Cache.new()
	var replays := Collection.new(null, _identity, replay_store)
	host.room.accepted_pair_cache = replays.cache_accepted_receipt
	var turns := _turns(Registry.RELAY, "relay")
	_check(host.room.bind_room(room_id) and await host.room.refresh() and host.room.my_turn() and await host.room.commit(turns[0]), "The host's first turn is sent")
	_check(guest.room.bind_room(room_id) and await guest.room.refresh() and guest.room.my_turn() and await guest.room.commit(turns[1]), "The friend's turn is sent as a pass")
	_check(await host.room.refresh() and host.room.my_turn(), "The closing turn is the host's")
	Keepsakes._unclaimed.clear()
	var store := FailingSave.new(prefix + "-late.json")
	var failed_ledger := _keepsakes(prefix + "-late.json", store)
	failed_ledger.load_data()
	failed_ledger.activate()
	store.fail = true
	_check(await host.room.commit(turns[-1]) and host.room.pending().is_empty(), "Cosmetic failure never rolls back the accepted closing turn")
	_check(failed_ledger.earned_descriptors().is_empty() and int(host.room.snapshot().get("stage_index", -1)) == 1, "The room moves on and the failed ledger claims nothing")
	# The coordinator hands a receipt that outlived its branch to the cache (relay_room_coordinator.gd _accept_receipt); here the same evidence goes in directly, from the stage's own fixtures.
	var closed := Golden.fixture(Golden.fixture_prefixes(Registry.RELAY).stages + "relay-checkpoint.json")
	var evidence := {"owner": HOST, "epoch": identity_epoch, "origin": host.room.snapshot().duplicate(true),
		"receipt": {"operation": "turns", "room_id": room_id, "pair_id": "p0-0", "branch": 0, "stage_index": 0, "recording_hash": turns[-1].recording_hash, "checkpoint_hash": closed.checkpoint_hash},
		"pair": {"pair_id": "p0-0", "branch": 0, "stage_index": 0, "a": turns[0], "b": turns[-1], "checkpoint": closed}}
	_check(replays.cache_accepted_receipt(evidence) and not replays.memories("chapter:" + room_id).is_empty(), "The accepted proof is preserved in the participant replay cache")
	failed_ledger.deactivate()
	Keepsakes._unclaimed.clear()
	var reopened := Collection.new(null, _identity, replay_store)
	var recovered := _keepsakes(prefix + "-late-recovered.json")
	recovered.load_data()
	recovered.reconcile_friend(reopened)
	while recovered.backfill_pending():
		recovered.advance_backfill()
		await process_frame
	_check(_mark(recovered, "relay-isles/relay", "friend"), "Restart restores the accepted stage from the saved replay cache despite the failed ledger write")
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player, root)

func _cache_envelope(scope: String, value: Dictionary, generation: int = 1) -> Dictionary:
	var result := Save.defaults()
	result.merge({"generation": generation, "shared_replay_scope": scope, "shared_replay_value": value}, true)
	return result

func _raw_friend_cache() -> void:
	for label: String in ["absent", "index-only"]:
		var empty_directory := prefix + "-" + label
		var empty_disk := ReplayDisk.new(empty_directory)
		if label == "index-only":
			DirAccess.make_dir_recursive_absolute(empty_directory)
			var scope := "shared-replays:" + HOST + ":index"
			_write(empty_directory.path_join(scope.sha256_text() + ".json"), _cache_envelope(scope, {"schema_version": 1, "owner": HOST, "rooms": {}}))
		var empty_collection := Collection.new(null, _identity, empty_disk)
		var empty_service := _keepsakes(prefix + "-empty-" + label + ".json")
		empty_service.load_data()
		empty_service.reconcile_friend(empty_collection)
		while empty_service.backfill_pending():
			empty_service.advance_backfill()
			await process_frame
		_check(empty_collection._index_loaded and empty_service.earned_descriptors().is_empty() and empty_collection.last_error.is_empty(), "Raw %s cache completes without inventing rooms or awards" % label)
	var directory := prefix + "-raw-cache"
	DirAccess.make_dir_recursive_absolute(directory)
	var disk := ReplayDisk.new(directory)
	var room := {"family": "legacy", "room_id": GOOD, "host_id": HOST, "guest_id": GUEST, "chapter_key": "", "title": "Earlier islands"}
	var bad_room := room.duplicate(true)
	bad_room.room_id = BAD
	var rooms := {"legacy:" + BAD: bad_room, "legacy:" + GOOD: room}
	var index_scope := "shared-replays:" + HOST + ":index"
	var good_scope := "shared-replays:" + HOST + ":legacy:" + GOOD
	var bad_scope := "shared-replays:" + HOST + ":legacy:" + BAD
	_write(directory.path_join(index_scope.sha256_text() + ".json"), _cache_envelope(index_scope, {"schema_version": 1, "owner": HOST, "rooms": rooms}))
	var entries: Dictionary = {}
	var a := _fixture("", "first-light-a")
	var b := _fixture("", "first-light-b")
	for attempt in range(65):
		entries["a%d" % attempt] = {"schema_version": 1, "room": room, "pair": {"attempt": attempt, "level_id": "first-light", "first_player_id": HOST, "a": a, "b": b}}
	var good_path := directory.path_join(good_scope.sha256_text() + ".json")
	var envelope := _cache_envelope(good_scope, {"schema_version": 1, "owner": HOST, "entries": entries}, 2)
	_write(good_path, "{interrupted-cache")
	_write(good_path + ".backup", envelope)
	var future := _cache_envelope(bad_scope, {"schema_version": 2, "owner": HOST, "entries": {}})
	_write(directory.path_join(bad_scope.sha256_text() + ".json"), future)
	var collection := Collection.new(null, _identity, disk)
	var service := _keepsakes(prefix + "-raw-friends.json")
	service.load_data()
	var started := Time.get_ticks_usec()
	_check(service.reconcile_friend(collection), "Disk-backed friend backfill schedules an index worker")
	var enqueue_us := Time.get_ticks_usec() - started
	_check(not collection._index_loaded and collection._rooms.is_empty() and service._worker_job.snapshot.target == "index" and service._worker_job.snapshot.raw_scope.raw[0] is PackedByteArray, "Cold capture contains raw bytes, never decoded index or proof dictionaries")
	var longest_us := 0
	while service.backfill_pending():
		started = Time.get_ticks_usec()
		service.advance_backfill()
		longest_us = maxi(longest_us, Time.get_ticks_usec() - started)
		await process_frame
	_check(service.earned_descriptors().is_empty() and collection._index_loaded and collection._rooms.is_empty() and collection._keepsake_failed_rooms.is_empty(), "Rooms of the earlier islands in an older index are read and left out: no award and no failure")
	_check(FileAccess.get_file_as_string(good_path) == "{interrupted-cache" and FileAccess.get_file_as_string(directory.path_join(bad_scope.sha256_text() + ".json")) == JSON.stringify(future), "Backfill never repairs corrupt cache or rewrites readable future data")
	var decoded: Dictionary = await _decode_cache_worker(disk.capture_scope(good_scope))
	_check(decoded.get("ok", false) and decoded.value.entries.size() == 65, "Read-only decoder selects retained valid generation after malformed primary")
	var captured := disk.capture_scope(good_scope)
	_write(good_path + ".backup", "{changed-after-capture")
	decoded = await _decode_cache_worker(captured)
	_check(decoded.get("ok", false) and decoded.value.entries.size() == 65, "Captured bytes remain immutable when source file changes during worker lifetime")
	var changed_identity := Collection.new(null, _identity, disk)
	var abandoned := _keepsakes(prefix + "-raw-owner.json")
	abandoned.load_data()
	abandoned.reconcile_friend(changed_identity)
	current_player = BAD
	identity_epoch += 1
	while abandoned.backfill_pending():
		abandoned.advance_backfill()
		await process_frame
	_check(abandoned.earned_descriptors().is_empty(), "Identity replacement discards raw index worker before room evidence can be scheduled")
	current_player = HOST
	identity_epoch += 1
	# An exact-limit whitespace-padded valid cache isolates the bounded I/O and
	# JSON costs without fabricating a recording or running65 extra replays.
	var serialized := JSON.stringify(envelope)
	var padded := " ".repeat(ReplayDisk.MAX_BYTES - serialized.to_utf8_buffer().size()) + serialized
	var capacity_directory := prefix + "-capacity-cache"
	DirAccess.make_dir_recursive_absolute(capacity_directory)
	var capacity_disk := ReplayDisk.new(capacity_directory)
	var capacity_path := capacity_directory.path_join(good_scope.sha256_text() + ".json")
	_write(capacity_path, padded)
	started = Time.get_ticks_usec()
	var maximum_snapshot := capacity_disk.capture_scope(good_scope)
	var maximum_capture_us := Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	decoded = await _decode_cache_worker(maximum_snapshot)
	var maximum_decode_us := Time.get_ticks_usec() - started
	_check(decoded.get("ok", false) and decoded.value.entries.size() == 65 and maximum_snapshot.raw[0].size() == ReplayDisk.MAX_BYTES, "Exact16MiB cache decodes off-thread within the existing byte bound")
	var foreign := envelope.duplicate(true)
	foreign.shared_replay_scope = bad_scope
	var invalid := {"ok": true, "scope": good_scope, "raw": [JSON.stringify(envelope).to_utf8_buffer(), JSON.stringify(foreign).to_utf8_buffer()]}
	decoded = await _decode_cache_worker(invalid)
	_check(not decoded.get("ok", false), "Readable wrong-scope backup holds the scope rather than silently selecting another candidate")
	print("Friend raw cache timing: entries=65, source_bytes=%d, enqueue_us=%d, longest_main_poll_us=%d, max16MiB_capture_us=%d, max16MiB_worker_decode_us=%d" % [serialized.to_utf8_buffer().size(), enqueue_us, longest_us, maximum_capture_us, maximum_decode_us])

func _decode_cache_worker(snapshot: Dictionary) -> Dictionary:
	var worker := Thread.new()
	if worker.start(Callable(ReplayDisk, "decode_scope").bind(snapshot)) != OK:
		_check(false, "Read-only cache decoder worker starts")
		return {"ok": false}
	while worker.is_alive(): await process_frame
	return worker.wait_to_finish()
