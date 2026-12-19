extends SceneTree
## Saved Games restore: a failed write is never marked restored and retries; a populated restore
## is spread over frames; ten slots share one scan of the collection.
const Bundle = preload("res://services/platform_games/cloud_replay_bundle.gd")
const Sources = preload("res://services/platform_games/cloud_replay_sources.gd")
const State = preload("res://services/platform_games/platform_games_state.gd")
const SharedReplayStore = preload("res://services/shared_replay_store.gd")
const OTHER := "QQQQQQQQQQQQQQQQQQQQQQ"
const OWNER := "PPPPPPPPPPPPPPPPPPPPPP"
const SERVER := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

var checks := 0
var failures := 0
var _frame_gap_us := 0

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	var dir := "user://cloud-restore-test-%d" % Time.get_ticks_usec()
	await _failed_write_retries(dir.path_join("a03"))
	await _restore_yields_and_cancels(dir.path_join("d03"))
	await _one_scan_for_ten_slots(dir.path_join("d02"))
	await _bench(dir.path_join("bench"), int(OS.get_environment("AY_BENCH_N")) if OS.get_environment("AY_BENCH_N") != "" else 1000)
	OS.move_to_trash(ProjectSettings.globalize_path(dir))
	print("Cloud restore: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## {"key", "item", "name"}: a shared replay of OWNER that belongs to `slot`, built by the real store.
func _shared(slot: int, scratch: String, tag: String) -> Dictionary:
	for index: int in 5000:
		var scope := "shared-replays:%s:legacy:%022d" % [OWNER, index + (hash(tag) & 0xffff) * 10000]
		var name := scope.sha256_text() + ".json"
		if Bundle.slot_of("shared/" + name) != slot: continue
		_check(SharedReplayStore.new(scratch).save_scope(scope, {"schema_version": 1, "rooms": [tag, index]}), "A shared file is made")
		var text := FileAccess.get_file_as_string(scratch.path_join(name))
		return {"scope": scope, "key": "shared/" + name, "name": name, "item": {"kind": "shared", "owner": OWNER, "rev": 0, "at": 1, "digest": text.sha256_text(), "data": text, "meta": {}}}
	return {}

func _sources(root: String, slot: int, state: RefCounted) -> Sources:
	var sources := Sources.new(null, slot, state)
	sources.root = root
	sources.owner_override = OWNER
	sources.limit_path = root.path_join("limit.json")
	return sources

## A03: a write that fails keeps the restore pending, a later write for the same slot still counts
## alone, a refused (tampered) item does not hold the restore back, and a retry finishes it.
func _failed_write_retries(dir: String) -> void:
	var made := dir.path_join("made")
	var first := _shared(0, made, "one")
	var second := _shared(0, made, "two")
	var bad := _shared(0, made, "bad")
	bad.item.digest = "0".repeat(64)
	var merged := {"items": {first.key: first.item, second.key: second.item, bad.key: bad.item}}
	var phone := dir.path_join("phone")
	DirAccess.make_dir_recursive_absolute(phone.path_join("shared-replays").path_join(first.name))
	var state := State.new(dir.path_join("state.json"))
	var sources := _sources(phone, 0, state)
	var marker := "r1_restored_for"
	_check(not await sources.apply(merged), "A restore with one failed write is not done")
	_check(state.cloud(marker) != OWNER and sources.failed == 1, "and is not marked restored")
	_check(FileAccess.file_exists(phone.path_join("shared-replays").path_join(second.name)), "The other file was written")
	var written := FileAccess.get_modified_time(phone.path_join("shared-replays").path_join(second.name))
	DirAccess.remove_absolute(phone.path_join("shared-replays").path_join(first.name))
	_check(await sources.apply(merged), "A later run finishes it")
	_check(state.cloud(marker) == OWNER and sources.failed == 0, "and then marks it restored")
	_check(SharedReplayStore.new(phone.path_join("shared-replays")).load_scope(first.scope).get("found", false), "The failed file is back and loads")
	_check(FileAccess.get_modified_time(phone.path_join("shared-replays").path_join(second.name)) == written, "and the finished one was not written again")
	_check(not FileAccess.file_exists(phone.path_join("shared-replays").path_join(bad.name)), "A refused item is never written")
	# After a completed restore, what the player deleted stays deleted.
	DirAccess.remove_absolute(phone.path_join("shared-replays").path_join(second.name))
	_check(await sources.apply(merged) and not FileAccess.file_exists(phone.path_join("shared-replays").path_join(second.name)), "A completed restore never brings a deleted file back")

func _go(sources: Sources, merged: Dictionary, out: Array) -> void:
	out.append(await sources.apply(merged))

## D03: the restore hands the frame back between items, and stops when the account changes.
func _restore_yields_and_cancels(dir: String) -> void:
	var made := dir.path_join("made")
	var merged := {"items": {}}
	for index: int in 24:
		var one := _shared(0, made, "n%d" % index)
		merged.items[one.key] = one.item
	var state := State.new(dir.path_join("state.json"))
	var sources := _sources(dir.path_join("phone"), 0, state)
	sources.budget_us = 1
	_check(await sources.apply(merged) and sources.yields >= 20, "A restore of 24 files hands back the frame between items (%d)" % sources.yields)
	_check(DirAccess.get_files_at(dir.path_join("phone").path_join("shared-replays")).size() == 24, "and writes all of them")
	var other_state := State.new(dir.path_join("state2.json"))
	var cancelled := _sources(dir.path_join("phone2"), 0, other_state)
	cancelled.budget_us = 1
	var out := []
	_go(cancelled, merged, out)
	cancelled.owner_override = OTHER
	while out.is_empty(): await process_frame
	_check(out[0] == false and other_state.cloud("r1_restored_for") != OWNER, "An account change mid restore stops it unmarked")
	_check(DirAccess.get_files_at(dir.path_join("phone2").path_join("shared-replays")).size() <= 2, "and writes no more")

## D02: ten slots, one scan; each slot's stamp is what its own files give.
func _one_scan_for_ten_slots(dir: String) -> void:
	var phone := dir.path_join("phone")
	var scratch := dir.path_join("scratch")
	for slot: int in 3: _shared(slot, phone.path_join("shared-replays"), "s")
	var state := State.new(dir.path_join("state.json"))
	var all: Array = []
	for slot: int in Bundle.SLOTS: all.append(_sources(phone, slot, state))
	all[0].invalidate()
	Sources.inventory_scans = 0
	var stamps: Array = []
	for item in all: stamps.append(await item.stamp())
	_check(Sources.inventory_scans == 1, "Ten slots' stamps scan the collection once (%d)" % Sources.inventory_scans)
	for slot: int in Bundle.SLOTS:
		var parts := PackedStringArray([OWNER])
		for entry: Array in Sources.listing(phone, OWNER):
			if Bundle.slot_of(entry[0]) == slot: parts.append("%s:%d:%d" % [entry[0], FileAccess.get_modified_time(entry[1]), Sources._size(entry[1])])
		_check(stamps[slot] == "|".join(parts).sha256_text(), "Slot %d's stamp is unchanged from its own files" % slot)
	var extra := _shared(1, scratch, "late")
	DirAccess.copy_absolute(scratch.path_join(extra.name), phone.path_join("shared-replays").path_join(extra.name))
	all[0].invalidate()
	var changed: Array = []
	for item in all: changed.append(await item.stamp())
	_check(Sources.inventory_scans == 2, "After a change it scans once more")
	for slot: int in Bundle.SLOTS: _check((changed[slot] != stamps[slot]) == (slot == 1), "Only the changed slot's stamp moves (slot %d)" % slot)

## N candidate files over rooms; ten slot stamps back to back, timed, with the worst gap between frames.
func _bench(base: String, count: int) -> void:
	var history := base.path_join("history").path_join(SERVER.left(16)).path_join(OWNER)
	for index: int in count:
		var room := "R%021d" % (index / 5)
		var folder := history.path_join(room)
		if index % 5 == 0: DirAccess.make_dir_recursive_absolute(folder)
		var file := FileAccess.open(folder.path_join("%d-%s.bin" % [index % 5, "f".repeat(16)]), FileAccess.WRITE)
		file.store_8(1)
		file.close()
	var sources: Array = []
	for slot: int in Bundle.SLOTS: sources.append(_sources(base, slot, null))
	sources[0].invalidate()
	_frame_gap_us = 0
	var ticking := [true]
	_ticker(ticking)
	var started := Time.get_ticks_usec()
	var worst := 0
	for item in sources:
		var begun := Time.get_ticks_usec()
		await item.stamp()
		worst = maxi(worst, Time.get_ticks_usec() - begun)
	var total := Time.get_ticks_usec() - started
	ticking[0] = false
	await process_frame
	print("BENCH n=%d ten stamps total %.1f ms, worst frame gap %.1f ms (slowest single stamp %.1f ms)" % [count, total / 1000.0, _frame_gap_us / 1000.0, worst / 1000.0])

func _ticker(live: Array) -> void:
	var last := Time.get_ticks_usec()
	while live[0]:
		await process_frame
		var now := Time.get_ticks_usec()
		_frame_gap_us = maxi(_frame_gap_us, now - last)
		last = now
