extends SceneTree
## Cloud save sync with a fake Saved Games slot and fake sources: debounce to quiet moments,
## offline and signed-out runs stay due, conflicts resolve to the join of every copy, a copy this
## build cannot read is never overwritten, nothing is written when the cloud already has it all,
## and nothing runs when nothing changed. Then the real sources: what applies, and what never does.
const Sync = preload("res://services/platform_games/cloud_save_sync.gd")
const Bundle = preload("res://services/platform_games/cloud_save_bundle.gd")
const State = preload("res://services/platform_games/platform_games_state.gd")
const Sources = preload("res://services/platform_games/cloud_save_sources.gd")
const LocalSave = preload("res://services/local_save.gd")
const HomeKeepsakes = preload("res://services/home_keepsakes.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RelayJourney = preload("res://services/relay_journey.gd")
const Retained = preload("res://tests/retained_chapter_fixture.gd")
const Unlocks = preload("res://services/chapter_unlocks.gd")
const Unlocked = preload("res://tests/unlock_fixture.gd")
## What 0.9.0 accepts in a copy (its cloud_save_bundle.gd validated()), as data.
const FIELDS_090 := ["schema_version", "settings", "completed", "replays", "removed_replays", "keepsakes", "journals", "hard"]
const ID_090 := "^[a-z0-9][a-z0-9_-]{0,63}$"
const ENTRIES_090 := 256
const HOUSE := "a-house-for-two@2"
const HardMode = preload("res://services/hard_mode.gd")
const AtomicFile = preload("res://services/atomic_file.gd")

class Slot extends "res://services/platform_games/games_provider.gd":
	var data := PackedByteArray()
	var conflicts: Array = []
	var offline := false
	var failure := ""
	## Called while the slot is open, as if the player finished something during the network wait.
	var during_open: Callable
	var opens := 0
	var commits := 0
	var discards := 0
	var resolves := 0
	func open_answer() -> Dictionary:
		var answer := {"ok": true, "handle": "0".repeat(32), "data": data}
		if not conflicts.is_empty(): answer.conflict = {"data": conflicts.pop_front()}
		return answer
	func snapshot_open(_name: String) -> Dictionary:
		opens += 1
		if offline: return {"ok": false, "code": "offline"}
		if not failure.is_empty(): return {"ok": false, "code": failure}
		if during_open.is_valid(): during_open.call()
		return open_answer()
	func snapshot_resolve(_handle: String, bytes: PackedByteArray) -> Dictionary:
		resolves += 1
		data = bytes
		return open_answer()
	func snapshot_commit(_handle: String, bytes: PackedByteArray, _description: String) -> Dictionary:
		commits += 1
		data = bytes
		return {"ok": true}
	func snapshot_discard(_handle: String) -> Dictionary:
		discards += 1
		return {"ok": true}

class FakeSources extends RefCounted:
	var bundle: Dictionary
	var applied: Array = []
	var is_ready := true
	var home := true
	var stamp_value := "s1"
	func ready() -> bool: return is_ready
	func at_home() -> bool: return home
	func stamp() -> String: return stamp_value
	func collect() -> Dictionary: return bundle.duplicate(true)
	func apply(merged: Dictionary) -> bool:
		applied.append(merged.duplicate(true))
		bundle = Bundle.merge(bundle, merged)
		return true

var checks := 0
var failures := 0
var now := 1000

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _bundle(completed: Array, keepsakes: Dictionary = {}, stamp: int = 0, sound: bool = true) -> Dictionary:
	var marks := {}
	for id: String in completed: marks[id] = true
	return Bundle.collect({"settings": {"left_handed": sound}, "completed": marks, "replays": {}}, stamp, keepsakes, {})

func _sync(slot: RefCounted, sources: RefCounted, state: RefCounted) -> RefCounted:
	var sync: RefCounted = Sync.new(slot, sources, state)
	sync.clock_ms = func() -> int: return now
	return sync

func _run() -> void:
	var dir := "user://platform-games-cloud-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(dir)
	var state: RefCounted = State.new(dir.path_join("state.json"))

	# The server's answer: "off" is asked again within a quarter of an hour, "on" after a day.
	var t0 := 1_800_000_000_000
	state.remember_capability({"play_games": false, "game_center": false}, t0)
	_check(not state.capability(t0 + 60_000).is_empty(), "An off answer holds for a minute")
	_check(state.capability(t0 + State.OFF_CAPABILITY_TTL_MS + 1).is_empty(), "An off answer is asked again after a quarter of an hour, so a switch turned on reaches the next launch")
	state.remember_capability({"play_games": true, "web_client_id": "665737720520-abcdefgh.apps.googleusercontent.com"}, t0)
	_check(not state.capability(t0 + State.OFF_CAPABILITY_TTL_MS + 1).is_empty(), "An on answer holds past a quarter of an hour")
	_check(state.capability(t0 + State.CAPABILITY_TTL_MS + 1).is_empty(), "An on answer is asked again after a day")
	state.forget_capability()

	# Debounce: a note waits for a quiet moment; flush runs at once.
	var slot := Slot.new()
	var sources := FakeSources.new()
	sources.bundle = _bundle(["first-light"])
	var sync := _sync(slot, sources, state)
	sync.note()
	_check(not sync.due(), "A progress note does not sync at once")
	now += Sync.DEBOUNCE_MS - 1
	_check(not sync.due(), "Nor just before the quiet moment ends")
	now += 1
	_check(sync.due(), "It is due once things settle")
	sync.note()
	_check(not sync.due(), "Another note moves the moment on, so a burst of taps is one sync")
	sync.flush()
	_check(sync.due(), "Flush runs at once")
	var first: Dictionary = await sync.run()
	_check(first.ok and first.wrote and slot.commits == 1 and Bundle.decode(slot.data).completed.has("first-light"), "The first run writes this phone's progress to an empty slot")
	# Nothing changed: no slot is even opened.
	var opens := slot.opens
	sync.flush()
	var idle: Dictionary = await sync.run()
	_check(idle.ok and not idle.wrote and slot.opens == opens, "No change since the last sync: no work at all")
	# A pull still reads the slot when asked (another phone may have played).
	sync.flush(true)
	var pulled: Dictionary = await sync.run()
	_check(pulled.ok and slot.opens == opens + 1 and not pulled.wrote and slot.discards == 1, "A pull reads, finds nothing new and writes nothing")

	# Another phone's progress arrives: applied here, and the cloud keeps the union.
	slot.data = Bundle.encode(Bundle.merge(Bundle.decode(slot.data), _bundle(["long-way-home"], {"relay/x": {"solo": true, "friend": false}})))
	sync.flush(true)
	var joined: Dictionary = await sync.run()
	_check(joined.ok and joined.applied and sources.bundle.completed.has("long-way-home") and sources.bundle.keepsakes.has("relay/x"), "Cloud progress is applied to this phone")
	_check(not joined.wrote, "Nothing is written back when the cloud already holds everything")

	# Offline: the run fails and stays due, with the pull kept.
	slot.offline = true
	sources.stamp_value = "s2"
	sync.flush(true)
	var offline: Dictionary = await sync.run()
	_check(not offline.ok and offline.code == "offline" and not sync.due(), "Offline fails quietly and backs off")
	now += Sync.DEBOUNCE_MS * 3
	_check(sync.due(), "and tries again later")
	slot.offline = false
	sources.bundle = Bundle.merge(sources.bundle, _bundle(["rising-together"]))
	var back: Dictionary = await sync.run()
	_check(back.ok and back.wrote and Bundle.decode(slot.data).completed.has("rising-together"), "Back online, the queued progress is written")

	# Not ready (a chapter is open, or a save is held): nothing is read or written, and it stays due.
	sources.is_ready = false
	sync.flush()
	opens = slot.opens
	var held: Dictionary = await sync.run()
	_check(not held.ok and slot.opens == opens, "Held sources stop the run before the slot")
	now += Sync.DEBOUNCE_MS
	_check(sync.due(), "and the run is due again later")
	sources.is_ready = true
	# Away from Home (a chapter open in Main's place, or a room): no run at all.
	sources.home = false
	sync.flush(true)
	opens = slot.opens
	var away: Dictionary = await sync.run()
	_check(not away.ok and slot.opens == opens, "Nothing runs away from Home")
	sources.home = true
	now += Sync.DEBOUNCE_MS
	await sync.run()
	# Progress made while the slot was open is not marked synced: the run is due again.
	sources.bundle = Bundle.merge(sources.bundle, _bundle(["two-beats"]))
	sources.stamp_value = "s3"
	slot.during_open = func() -> void: sources.stamp_value = "s4"
	sync.flush()
	var moving: Dictionary = await sync.run()
	_check(not moving.ok and moving.code == "changed" and state.cloud("dirty") == true and Bundle.decode(slot.data).completed.has("two-beats"), "A change during the run keeps it due, and what was collected is still written")
	slot.during_open = Callable()
	now += Sync.DEBOUNCE_MS
	_check(sync.due(), "so it runs again after a quiet moment")
	var caught_up: Dictionary = await sync.run()
	_check(caught_up.ok and state.cloud("dirty") == false, "and then settles")
	# Saved Games off in the console (or no iCloud): no retry loop until the next sign-in.
	slot.failure = "not_configured"
	sync.flush(true)
	var off: Dictionary = await sync.run()
	now += Sync.BACKOFF_CAP_MS
	_check(not off.ok and not sync.due(), "A setup problem waits for the next sign-in")
	slot.failure = ""
	sync.flush(true)
	_check(sync.due(), "and a sign-in tries again")
	await sync.run()
	# Repeated failures back off, capped.
	slot.offline = true
	var waits: Array = []
	for attempt in range(8):
		sources.stamp_value = "backoff-%d" % attempt
		sync.flush()
		var before_ms := now
		await sync.run()
		var wait := 0
		while not sync.due() and wait < Sync.BACKOFF_CAP_MS * 2:
			now += 1000
			wait += 1000
		waits.append(now - before_ms)
	slot.offline = false
	_check(waits[1] > waits[0] and waits[-1] <= Sync.BACKOFF_CAP_MS + 1000, "Failures back off and the wait is capped")
	sync.flush(true)
	await sync.run()

	# A conflict: this phone, the cloud and the other copy all join; nothing is lost.
	var slot2 := Slot.new()
	slot2.data = Bundle.encode(_bundle(["first-light"], {}, 10, false))
	slot2.conflicts = [Bundle.encode(_bundle(["patient-garden"], {"relay/y": {"solo": false, "friend": true}}, 20, true))]
	var sources2 := FakeSources.new()
	sources2.bundle = _bundle(["across-the-blue"], {}, 5, true)
	var state2: RefCounted = State.new(dir.path_join("state2.json"))
	var sync2 := _sync(slot2, sources2, state2)
	sync2.flush()
	var resolved: Dictionary = await sync2.run()
	var cloud := Bundle.decode(slot2.data)
	_check(resolved.ok and slot2.resolves == 1 and slot2.commits == 1, "A conflict is resolved, then the join is committed")
	_check(cloud.completed.keys().size() == 3 and cloud.keepsakes.has("relay/y"), "The resolved copy keeps every copy's progress")
	_check(cloud.settings.stamp == 20 and cloud.settings.values.left_handed == true, "The newest settings win the conflict")
	_check(sources2.bundle.completed.has("first-light") and sources2.bundle.completed.has("patient-garden"), "This phone gets the other copies' progress")
	# A conflict that keeps coming back is given up, not looped.
	var slot3 := Slot.new()
	slot3.data = Bundle.encode(_bundle(["first-light"]))
	for index in range(Sync.MAX_RESOLVE_ROUNDS + 2): slot3.conflicts.append(Bundle.encode(_bundle(["first-light"])))
	var sync3 := _sync(slot3, sources2, State.new(dir.path_join("state3.json")))
	var looping: Dictionary = await sync3.run()
	_check(not looping.ok and looping.code == "conflict_unresolved" and slot3.discards == 1, "Endless conflicts stop after a few rounds")

	# A copy this build cannot read (a newer app) is never overwritten.
	var slot4 := Slot.new()
	var future := _bundle(["first-light"])
	future.schema_version = 2
	slot4.data = Bundle.encode(future)
	var before := slot4.data.duplicate()
	var sync4 := _sync(slot4, sources2, State.new(dir.path_join("state4.json")))
	var unreadable: Dictionary = await sync4.run()
	_check(not unreadable.ok and unreadable.code == "cloud_unreadable" and slot4.data == before and slot4.commits == 0, "An unreadable cloud copy is left exactly as it was")
	var slot5 := Slot.new()
	slot5.data = Bundle.encode(_bundle(["first-light"]))
	slot5.conflicts = ["junk".to_utf8_buffer()]
	var sync5 := _sync(slot5, sources2, State.new(dir.path_join("state5.json")))
	var junk: Dictionary = await sync5.run()
	_check(not junk.ok and slot5.resolves == 0 and slot5.commits == 0, "Never resolve a conflict over a copy this build cannot read")

	await _sources_apply(dir)
	await _kept_record(dir)

	for name: String in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
	print("PLATFORM GAMES CLOUD: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _fixture(folder: String, name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(("res://tests/fixtures/" + folder).path_join(name + ".json")))

class FakeMain extends Node:
	var saves: RefCounted
	var home_keepsakes: RefCounted
	var mode := "home"
	var applied_settings := 0
	func _apply_settings() -> void: applied_settings += 1

## A phone on this build: its own keepsake ledger, record and cloud sources.
func _phone(dir: String, name: String) -> Dictionary:
	var host := FakeMain.new()
	root.add_child(host)
	host.saves = LocalSave.new(dir.path_join(name + "-journey.json"))
	host.saves.load_data()
	host.home_keepsakes = HomeKeepsakes.new(dir.path_join(name + "-keepsakes.json"))
	host.home_keepsakes.load_data()
	var sources: RefCounted = Sources.new(host, State.new(dir.path_join(name + "-state.json")))
	sources.journal_paths = {}
	sources.hard_path = dir.path_join(name + "-hard.json")
	sources.kept_path = dir.path_join(name + "-kept.json")
	return {"host": host, "sources": sources}

func _clear(phone: Dictionary, levels: Array) -> void:
	var marks := {}
	for key: String in Unlocks.chain():
		if key.get_slice("@", 0) in levels:
			for place: Dictionary in Unlocked.cleared(key): marks[place.id] = {"solo": true}
	_check(phone.host.home_keepsakes.adopt_earned(marks), "Clears are kept")

## What the chapter lists would show on the phone now.
func _levels_open(phone: Dictionary) -> Array:
	var progress := Unlocks.progress(phone.host.home_keepsakes.earned_descriptors(), {}, {}, true)
	var state := Unlocks.keep(progress, "", true, phone.sources.kept_path)
	return Unlocks.chain().filter(func(key: String) -> bool: return Unlocks.reached(key, state))

## A copy as it comes back from the slot.
func _through_slot(bundle: Dictionary) -> Dictionary:
	return Bundle.decode(Bundle.encode(bundle))

## A copy from `from`, applied on a phone with nothing on it.
func _restored(dir: String, name: String, from: Dictionary) -> Dictionary:
	var phone := _phone(dir, name)
	var copy := _through_slot(await from.sources.collect())
	_check(await phone.sources.apply(Bundle.merge(await phone.sources.collect(), copy)), "%s: the copy applies" % name)
	return phone

## The copy as 0.9.0 reads it, checked against its own rules: only the fields and ids it accepts, so it keeps them
## when it joins copies.
func _read_by_090(bytes: PackedByteArray) -> Dictionary:
	var raw: Dictionary = JSON.parse_string(bytes.slice(8).decompress(bytes.decode_u32(4), FileAccess.COMPRESSION_ZSTD).get_string_from_utf8())
	var id := RegEx.create_from_string(ID_090)
	_check(raw.size() == 7 + int(raw.has("hard")) and raw.keys().all(func(field: String) -> bool: return field in FIELDS_090), "No field 0.9.0 does not know: %s" % [raw.keys()])
	_check(raw.completed.size() <= ENTRIES_090 and raw.completed.keys().all(func(key: String) -> bool: return id.search(key) != null and raw.completed[key] == true), "0.9.0 accepts the entries: %s" % [raw.completed])
	return raw

## The record of what the old chapter order had open travels with cloud save.
func _kept_record(dir: String) -> void:
	var kept_level := Unlocks.chain_key("turn-of-the-tide")
	# A new player: an empty record, made at the first clear, then on past Rolling Home.
	var newcomer := _phone(dir, "new")
	_clear(newcomer, ["first-steps"])
	_levels_open(newcomer)
	_clear(newcomer, ["relay-isles", "high-and-low", "the-falls", "rolling-home"])
	var had := _levels_open(newcomer)
	_check(not kept_level in had and newcomer.sources.stamp().contains("new-kept.json"), "A new player has nothing beyond their clears, and the record alone changes the sources' stamp")
	var copy: Dictionary = await newcomer.sources.collect()
	_check(Bundle.kept_record(copy) == [], "An empty record is carried too")
	var restored: Dictionary = await _restored(dir, "new-restored", newcomer)
	_check(Unlocks.record(restored.sources.kept_path) == [] and _levels_open(restored) == had, "Restored, a new player has exactly the levels they had: %s" % [_levels_open(restored)])
	# A player whose record holds one of the old order's levels: that one and no others after later clears.
	var updated := _phone(dir, "updated")
	_clear(updated, ["first-steps", "relay-isles", "high-and-low", "the-falls", "the-wishing-well", "fog-marsh"])
	Unlocks.add_record(["turn-of-the-tide"], updated.sources.kept_path)
	_levels_open(updated)
	_clear(updated, ["rolling-home"])
	had = _levels_open(updated)
	_check(kept_level in had, "An updated player keeps what the old order had open")
	var moved: Dictionary = await _restored(dir, "updated-restored", updated)
	_check(_levels_open(moved) == had, "Restored, an updated player has exactly the levels they had: %s" % [_levels_open(moved)])
	var raw := _read_by_090(Bundle.encode(await updated.sources.collect()))
	_check(raw.completed.has(Bundle.KEPT) and raw.completed.has(Bundle.KEPT_PREFIX + "turn-of-the-tide"), "0.9.0 keeps the record's entries: %s" % [raw.completed])
	# Every level finished, recorded and stamped at once still fits what 0.9.0 reads, and comes back whole.
	var levels: Array = Registry.offered_keys().map(func(key: String) -> String: return key.get_slice("@", 0))
	var cleared := {}
	var stamped := {}
	for level: String in levels:
		cleared[level] = true
		stamped[level] = true
	stamped[levels[0]] = false
	var full := Bundle.encode(Bundle.collect({"completed": cleared}, 0, {}, {}, {}, levels, stamped))
	_read_by_090(full)
	_check(Bundle.stamp_marks(Bundle.decode(full)) == stamped, "Every stamp comes back, landed or still to land")
	_check(moved.host.saves.data.completed.is_empty(), "The record is never taken as anything finished")
	# A copy without the record (an older build's) is judged from its clears, as before.
	var older := _phone(dir, "older")
	_clear(older, ["first-steps", "relay-isles", "high-and-low", "the-falls", "the-wishing-well", "fog-marsh"])
	var bare: Dictionary = await older.sources.collect()
	_check(Bundle.kept_record(bare) == null, "A phone with no record says nothing about one")
	var from_older: Dictionary = await _restored(dir, "older-restored", older)
	_check(Unlocks.record(from_older.sources.kept_path) == null and _levels_open(from_older) == _levels_open(older), "An older copy restores as before")
	# Both phones have a record: the union, in the joined copy and on the phone.
	var one := _phone(dir, "one")
	var two := _phone(dir, "two")
	_check(Unlocks.add_record(["turn-of-the-tide"], one.sources.kept_path) and Unlocks.add_record(["rolling-home"], two.sources.kept_path), "Two records")
	var both := Bundle.merge(_through_slot(await one.sources.collect()), await two.sources.collect())
	var joined: Array = Bundle.kept_record(both)
	joined.sort()
	_check(joined == ["rolling-home", "turn-of-the-tide"], "The joined copy holds both")
	_check(await two.sources.apply(both), "It applies")
	var on_phone: Array = Unlocks.record(two.sources.kept_path)
	on_phone.sort()
	_check(on_phone == joined, "And the phone keeps both")
	for phone: Dictionary in [newcomer, restored, updated, moved, older, from_older, one, two]: phone.host.free()

## The real sources against temp files: what applies through the owners, and what never does.
func _sources_apply(dir: String) -> void:
	var host := FakeMain.new()
	root.add_child(host)
	host.saves = LocalSave.new(dir.path_join("journey.json"))
	host.saves.load_data()
	host.saves.update_values({"completed": {"first-light": true}})
	host.home_keepsakes = HomeKeepsakes.new(dir.path_join("keepsakes.json"))
	host.home_keepsakes.load_data()
	var state: RefCounted = State.new(dir.path_join("sources-state.json"))
	var sources: RefCounted = Sources.new(host, state)
	sources.journal_paths = {}
	sources.staging = dir.path_join("staging")
	sources.hard_path = dir.path_join("hard.json")
	_check(sources.stamp().contains("hard.json"), "A Hard mark alone changes the sources' stamp, so it is synced")
	_check(HardMode.new(sources.hard_path).record(Registry.FIRST_STEPS, HardMode.SOLO), "A local Hard mark")
	var local: Dictionary = await sources.collect()
	_check(local.hard == {Registry.FIRST_STEPS: {"solo": true, "together": false}}, "This phone's Hard marks are collected")
	_check(local.completed.has("first-light") and local.settings.stamp == 0, "An earlier island finished on this phone still goes to the cloud for older builds, and untouched default settings collect with stamp 0")
	var place: String = Catalog.all()[0].id
	var remote := Bundle.empty()
	remote.completed = {"long-way-home": true, "not-a-level": true}
	remote.replays = {"long-way-home": {"a": {"x": 1}, "b": {}, "draft": {}}}
	remote.keepsakes = {place: {"solo": true, "friend": false}, "nowhere/at-all": {"solo": true, "friend": false}}
	remote.settings = {"values": {"left_handed": false, "haptics": false}, "stamp": 50}
	remote.hard = {Registry.FIRST_STEPS: {"solo": false, "together": true}, "turn-of-the-tide@1": {"solo": true, "together": false}, "earlier@1": {"solo": true, "together": true}}
	var merged := Bundle.merge(local, remote)
	host.mode = "play"
	_check(not await sources.apply(merged), "Nothing applies away from Home")
	host.mode = "home"
	_check(await sources.apply(merged), "At Home the merged copy applies")
	_check(host.saves.data.completed == {"first-light": true} and host.saves.data.replays.is_empty(), "The earlier islands' progress from the cloud is not applied: they are no longer in the game")
	_check(host.saves.data.settings.haptics == false and host.applied_settings == 1, "Newer settings apply and take effect")
	_check(host.saves.data.settings.graphics_quality == LocalSave.defaults().settings.graphics_quality, "Device settings are untouched")
	_check(host.home_keepsakes.earned_marks().has(place) and not host.home_keepsakes.earned_marks().has("nowhere/at-all"), "Keepsakes go through the catalog")
	var hard_now := HardMode.new(sources.hard_path).marks()
	_check(hard_now.get(Registry.FIRST_STEPS) == {"solo": true, "together": true} and hard_now.get("turn-of-the-tide@3", {}).get("solo") == true and hard_now.size() == 2, "Hard marks from the cloud only add, under the offered chapter, and only for chapters with Hard")
	# A damaged Hard file is kept aside, never lost, before cloud marks are written.
	for candidate: String in [sources.hard_path, sources.hard_path + ".backup"]: FileAccess.open(candidate, FileAccess.WRITE).store_string("{damaged")
	_check(await sources.apply(merged), "Cloud marks apply over a damaged Hard file")
	var aside := Array(DirAccess.get_files_at(dir)).filter(func(name: String) -> bool: return name.begins_with("hard.json") and name.contains(".unreadable-"))
	_check(aside.size() == 2 and aside.all(func(name: String) -> bool: return FileAccess.get_file_as_string(dir.path_join(name)) == "{damaged"), "Each damaged copy is kept aside by its digest: %s" % [aside])
	_check(HardMode.new(sources.hard_path).marks().get(Registry.FIRST_STEPS) == {"solo": true, "together": true}, "and the cloud's marks are back on the phone")
	var again: Dictionary = await sources.collect()
	_check(again.settings.stamp == 50, "Applied settings keep the cloud's stamp, so they do not look new")
	# Older settings never replace newer ones.
	var older := merged.duplicate(true)
	older.settings = {"values": {"haptics": true}, "stamp": 10}
	await sources.apply(older)
	_check(host.saves.data.settings.haptics == false, "An older settings copy does not apply")
	# A held save is never touched.
	host.saves.read_only = true
	_check(not sources.ready() and (await sources.collect()).is_empty() and not await sources.apply(merged), "A held save is neither read nor written")
	host.saves.read_only = false
	# Journals: a real cloud journal for a chapter never started here is adopted and loads clean.
	var source_path := dir.path_join("source-house.json")
	_check(Retained.seed(source_path, HOUSE), "An empty house journal")
	var source := RelayJourney.new(source_path, null, HOUSE)
	source.load_data()
	var finished := true
	for turn: String in ["a", "b", "c"]: finished = source.accept_recording(_fixture("cooperative", "a-house-for-two-v2-open-the-house-" + turn)) and finished
	_check(finished, "A real house journal with one finished stage")
	var house_name := str(Registry.descriptor(HOUSE).local_path).get_file()
	var envelope: Variant = JSON.parse_string(FileAccess.get_file_as_string(source_path))
	var cloud_copy := Bundle.decode(Bundle.encode(Bundle.collect({"settings": {}}, 0, {}, {house_name: envelope})))
	_check(cloud_copy.journals.has(house_name) and int(cloud_copy.journals[house_name].stages) == 1, "The journal survives the slot's encoding")
	var house_target := dir.path_join("adopted").path_join(house_name)
	DirAccess.make_dir_recursive_absolute(dir.path_join("adopted"))
	sources.journal_paths = {house_name: {"chapter": HOUSE, "path": house_target}}
	var started := Time.get_ticks_usec()
	_check(await sources.apply(Bundle.merge(await sources.collect(), cloud_copy)), "Applying the cloud journal finishes in one run")
	var elapsed_ms := (Time.get_ticks_usec() - started) / 1000
	print("PLATFORM GAMES CLOUD: adopting a one-stage house journal took %d ms" % elapsed_ms)
	var adopted := RelayJourney.new(house_target, null, HOUSE)
	adopted.load_data()
	_check(FileAccess.file_exists(house_target) and not adopted.read_only and adopted.pairs().size() == 1, "The adopted journal loads with its finished stage")
	adopted = null
	_check(state.cloud("journals_known", []) == [house_name], "Once every cloud journal is through, the local journals count as reconciled")
	# 0.9.0 refuses a journal whose settings name anything it does not know, so none go up.
	sources.journal_paths = {house_name: {"chapter": HOUSE, "path": source_path}}
	var sent: Dictionary = (await sources.collect()).journals.get(house_name, {})
	_check(envelope.has("settings") and sent.get("envelope", {}).has("relay") and not sent.envelope.has("settings"), "A journal goes up without the settings it never reads")
	# A write that fails (a full phone) is no fault of the copy: it is tried again, also over a record an earlier build left.
	var full_path := dir.path_join("full").path_join(house_name)
	DirAccess.make_dir_recursive_absolute(full_path + AtomicFile.TMP)
	sources.journal_paths = {house_name: {"chapter": HOUSE, "path": full_path}}
	state.set_cloud({"journals_known": [], "rejected_journals": [JSON.stringify(cloud_copy.journals[house_name].envelope).sha256_text()]})
	_check(not await sources.apply(cloud_copy) and sources.failed == 1 and not FileAccess.file_exists(full_path), "A journal that cannot be written keeps the restore pending")
	_check(state.cloud("journals_known", []).is_empty(), "and the chapter does not count as reconciled")
	DirAccess.remove_absolute(full_path + AtomicFile.TMP)
	_check(await sources.apply(cloud_copy) and sources.failed == 0 and FileAccess.file_exists(full_path), "With room again it is restored")
	DirAccess.remove_absolute(full_path)
	DirAccess.remove_absolute(dir.path_join("full"))
	sources.journal_paths = {house_name: {"chapter": HOUSE, "path": house_target}}
	state.set_cloud({"journals_known": [house_name], "rejected_journals": []})
	# Newest wins per chapter: a day-old journal a phone backup restored (not reconciled on this
	# install yet) gives way to the cloud's later copy; a reconciled one never does.
	var stale_path := dir.path_join("adopted").path_join("stale-" + house_name)
	_check(Retained.seed(stale_path, HOUSE), "A restored house journal with no finished stage")
	var stale_text := FileAccess.get_file_as_string(stale_path)
	_check(Sources.newer_journal(envelope, JSON.parse_string(stale_text)) and not Sources.newer_journal(JSON.parse_string(stale_text), envelope), "More finished stages at a later revision is newer, never the other way round")
	DirAccess.remove_absolute(house_target)
	AtomicFile.write_text(house_target, stale_text)
	state.set_cloud({"journals_known": []})
	_check(await sources.apply(Bundle.merge(await sources.collect(), cloud_copy)), "The newer cloud journal applies in one run")
	var replaced := RelayJourney.new(house_target, null, HOUSE)
	replaced.load_data()
	_check(not replaced.read_only and replaced.pairs().size() == 1 and FileAccess.get_file_as_string(house_target + ".backup") == stale_text, "The restored journal is replaced by the newer one and kept as its backup")
	replaced = null
	DirAccess.remove_absolute(house_target)
	DirAccess.remove_absolute(house_target + ".backup")
	AtomicFile.write_text(house_target, stale_text)
	_check(await sources.apply(Bundle.merge(await sources.collect(), cloud_copy)) and FileAccess.get_file_as_string(house_target) == stale_text, "A reconciled journal with local progress is never replaced")
	var defaults_state: RefCounted = State.new(dir.path_join("never-synced-state.json"))
	var restored_settings: RefCounted = Sources.new(host, defaults_state)
	_check(restored_settings.settings_stamp({"left_handed": false, "haptics": false}) == 0, "Settings a phone backup restored, never synced here, have stamp 0, so a newer choice elsewhere wins")
	_check(restored_settings.settings_stamp({"left_handed": true, "haptics": false}) > 0, "A change after that is stamped now")
	source = null
	for folder: String in [dir.path_join("adopted")]:
		for name: String in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
		DirAccess.remove_absolute(folder)
	# Journals: a bad cloud journal never reaches the chapter, and local progress is never replaced.
	var journal_path := dir.path_join("relay-journey-v2.json")
	sources.journal_paths = {"relay-journey-v2.json": {"chapter": Registry.RELAY, "path": journal_path}}
	var bad := Bundle.empty()
	bad.journals = {"relay-journey-v2.json": {"stages": 1, "envelope": {"version": 1, "generation": 1, "relay": {"pairs": [{"a": {}, "b": {}}], "a": {}, "draft": {}}}}}
	await sources.apply(bad)
	_check(not FileAccess.file_exists(journal_path), "A journal that does not load cleanly is never written")
	_check(DirAccess.get_files_at(dir.path_join("staging")).is_empty(), "Its staging copy is removed")
	_check(state.cloud("rejected_journals", []).size() == 1, "and it is remembered, so it is not checked again")
	FileAccess.open(journal_path, FileAccess.WRITE).store_string("{\"local\":true}")
	await sources.apply(bad)
	_check(FileAccess.get_file_as_string(journal_path) == "{\"local\":true}", "A chapter started here is never replaced from the cloud")
	DirAccess.remove_absolute(journal_path)
	for name: String in DirAccess.get_files_at(dir.path_join("staging")): DirAccess.remove_absolute(dir.path_join("staging").path_join(name))
	DirAccess.remove_absolute(dir.path_join("staging"))
	host.queue_free()
