extends SceneTree
## Replays loading feedback on the real Main screens: Solo shows a progress bar
## (never "nothing saved") while its read-only scan runs, fills in by itself,
## and draws the last finished list at once from a
## display-only snapshot whose rows stay unplayable until checked. Together
## shows its bar on every local loading path. A Watch tap disables the control
## and shows a wait before any scene load.
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Journey = preload("res://services/relay_journey.gd")
const Archive = preload("res://services/attempt_archive.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const Solo = preload("res://services/solo_replay_collection.gd")
const Index = preload("res://services/solo_replay_index.gd")
const ReplayBar = preload("res://presentation/replay_loading_bar.gd")
const Visibility = preload("res://services/solo_replay_visibility.gd")
const Shared = preload("res://services/shared_replay_collection.gd")
const FakeApi = preload("res://tests/fake_rooms_api.gd")
const Retained = preload("res://tests/retained_chapter_fixture.gd")
const ChapterChain = preload("res://tests/chapter_chain.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const ReplaysFlow = preload("res://presentation/replays_flow.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const OTHER := "SSSSSSSSSSSSSSSSSSSSSS"

## A Relay check that waits at a gate, so the verifier is still checking while a launch goes ahead.
class HeldJourney extends Journey:
	var gate: Semaphore
	func _validate_state(value: Variant, trusted: Dictionary = {}) -> Dictionary:
		gate.wait()
		return super(value, trusted)

## A scan whose Relay sources are checked only once the gate opens (First Steps settles first).
class HeldSolo extends "res://services/solo_replay_collection.gd":
	var gate := Semaphore.new()
	func _validator(job: Dictionary) -> RefCounted:
		if str(job.chapter) != Registry.RELAY: return super(job)
		var held := HeldJourney.new(str(job.path), null, str(job.chapter))
		held.gate = gate
		return held

class Memory extends RefCounted:
	var values: Dictionary = {}
	func load_scope(scope: String) -> Dictionary:
		return {"ok": true, "found": values.has(scope), "value": values.get(scope, {}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> bool:
		values[scope] = value.duplicate(true)
		return true

class OnlineMemory extends Memory:
	func save_game(scope: String, value: Dictionary) -> Dictionary:
		save_scope(scope, value)
		return {"ok": true}

var checks := 0
var failures := 0
var directory := ""
var api: Node
var journal_names: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	directory = "user://replay-loading-feedback-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(directory)
	var paths := _seed_solo()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var app := Main.new()
	app.saves = Storage.new(directory + "/save.json")
	app.saves.data.settings.haptics = false
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.world.set_process(false)
	app.api.queue_free()
	api = FakeApi.new()
	app.add_child(api)
	app.api = api
	app.application_backgrounded = false
	app.replays_flow.solo_replay_index = Index.new(directory + "/index.json")
	app.replays_flow.solo_replay_visibility = Visibility.new(directory + "/visibility.json")
	for value: Variant in paths.values(): journal_names.append(str(value).get_file())
	await process_frame
	await _solo_scan(app, paths)
	await _solo_finished_empty(app, paths)
	await _watch_wait(app, paths)
	await _snapshot(app, paths)
	await _reopen_after_leaving(app, paths)
	_check(api.calls.is_empty(), "Loading feedback and snapshot rows send no network request")
	await _together(app)
	_check(api.calls.all(func(call: Dictionary) -> bool: return call.method == HTTPClient.METHOD_GET), "Together's local checks change nothing on the server")
	await _leave_mid_scan(viewport, app, paths)
	viewport.queue_free()
	await process_frame
	print("REPLAY LOADING FEEDBACK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Completed First Steps and Relay journals plus a Lighthouse archive, in a private
## directory. Every other chapter path is left missing.
func _seed_solo() -> Dictionary:
	var paths := {}
	for chapter: String in Registry.keys(): paths[chapter] = directory + "/" + chapter.validate_filename() + ".json"
	for chapter: String in [Registry.FIRST_STEPS, Registry.RELAY]:
		var level := Registry.definition(chapter)
		var validator := Journey.new(str(paths[chapter]), null, chapter)
		var complete := {}
		for rules: Variant in Registry.supported_rules(chapter):
			var pairs: Array = []
			for recorded: Dictionary in ChapterChain.read(chapter).pairs:
				var pair := {"a": recorded.a, "b": recorded.b}
				if recorded.turns.size() > 2: pair["passes"] = recorded.turns.slice(1, recorded.turns.size() - 1)
				pairs.append(pair)
			var state := {"schema_version": level.schema_version, "simulation_version": int(rules), "level_id": level.id, "level_version": level.version, "definition_hash": Canonical.digest(level), "pairs": pairs, "a": {}, "draft": {}}
			if validator._validate_state(state).get("valid", false):
				complete = state
				break
		_check(not complete.is_empty(), "Published fixtures form a complete accepted journal: " + chapter)
		var envelope := Storage.defaults()
		envelope.generation = 1
		envelope["relay"] = complete
		_write(str(paths[chapter]), envelope)
	var lighthouse := Registry.definition(Registry.LIGHTHOUSE)
	var first: Dictionary = ChapterChain.read(Registry.LIGHTHOUSE).pairs[0]
	var kept := {"a": first.a, "b": first.b}
	if first.turns.size() > 2: kept["passes"] = first.turns.slice(1, first.turns.size() - 1)
	var stopped := {"schema_version": lighthouse.schema_version, "simulation_version": int(first.a.simulation_version), "level_id": lighthouse.id, "level_version": lighthouse.version, "definition_hash": Canonical.digest(lighthouse), "pairs": [kept], "a": {}, "draft": {}}
	_check(Archive.save(str(paths[Registry.LIGHTHOUSE]), "relay", stopped, Journey.MAX_SAVE_BYTES, Journey.MAX_ARCHIVED_ATTEMPTS).is_empty(), "An earlier Lighthouse attempt is kept")
	return paths

func _solo_scan(app: Node, paths: Dictionary) -> void:
	Solo._verified.clear()
	var held_scan := HeldSolo.new(paths, "")   # the Relay check waits at the gate until the partial state has been seen
	app.replays_flow.solo_replays = held_scan
	app.replays_flow._solo_collection_started = false
	app.replays_flow.show_collection()
	var bar: Control = app.replays_flow._solo_scan_bar
	_check(app.replays_flow.solo_replays.scan_pending() and is_instance_valid(bar) and bar.is_inside_tree(), "Opening Solo shows the loading bar in the same frame the screen is built")
	_check(not _has_text(app.overlay, ReplaysFlow.EMPTY_SOLO_COLLECTION), "While scanning, the empty message is never shown")
	_check(bar.status.text.ends_with("0 / 3") and bar.status.text.begins_with("Loading saved replays"), "The bar counts real sources (0 of 3) with the general loading text while nothing is listed yet")
	_check(_rows(app).is_empty(), "No row is listed before any chapter is checked")
	# Zero chapter rows found yet: the bar stays and the empty text stays away.
	var guard := 0
	var redraws := 0
	var previous: Control = app.replays_flow._solo_scan_bar
	var partial_seen := false
	var progress_moved := false
	while app.replays_flow.solo_replays.scan_pending() and guard < 6000:
		# Desktop checks are fast; let the first settled chapter draw without
		# waiting out the reveal interval so the partial state is observable.
		if not partial_seen and int(app.replays_flow.solo_replays.scan_progress().settled) > 0: app.replays_flow._solo_collection_redraw_at = 0
		app.replays_flow.service_solo_collection()
		if app.replays_flow._solo_scan_bar != previous:
			redraws += 1
			previous = app.replays_flow._solo_scan_bar
		if is_instance_valid(app.replays_flow._solo_scan_bar) and app.replays_flow._solo_scan_bar.bar.value > ReplayBar.MIN_FILL and not app.replays_flow._solo_scan_bar.bar.indeterminate: progress_moved = true
		if app.replays_flow.solo_replays.scan_pending() and not _chapter_rows(app).is_empty():
			if not partial_seen:
				partial_seen = true
				await _frames(2)
				_check(is_instance_valid(app.replays_flow._solo_scan_bar) and app.replays_flow._solo_scan_bar.is_visible_in_tree(), "Partial results keep the loading bar beside the rows")
				_check(_chapter_rows(app).all(func(button: Button) -> bool: return button.text.begins_with("First Steps")), "Only fully checked chapters are listed while others are still checked")
				for _source in range(8): held_scan.gate.post()
		_check(app.mode == "collection" and not _has_text(app.overlay, ReplaysFlow.EMPTY_SOLO_COLLECTION), "No empty state appears at any point of the scan")
		guard += 1
		await process_frame
	for _source in range(8): held_scan.gate.post()
	_check(partial_seen and progress_moved, "Some found: rows appear with a moving determinate bar before the scan ends (%s, %s)" % [partial_seen, progress_moved])
	_check(redraws <= 4, "Arrivals redraw a bounded number of times (%d)" % redraws)
	# Finished: the open screen fills in by itself, without navigation.
	app.replays_flow.service_solo_collection()
	await _frames(2)
	_check(app.mode == "collection" and not is_instance_valid(app.replays_flow._solo_scan_bar) and app.replays_flow._solo_scan_bar == null, "The bar goes away when the scan finishes")
	var titles: Array = _chapter_rows(app).map(func(button: Button) -> String: return button.text)
	_check(titles.size() == 3 and [Registry.FIRST_STEPS, Registry.RELAY, Registry.LIGHTHOUSE].all(func(key: String) -> bool: return titles.has(str(Registry.descriptor(key).title) + " · Attempt 1")), "Finished results appear on the open screen without leaving it: " + str(titles))
	_check(not _has_text(app.overlay, ReplaysFlow.EMPTY_SOLO_COLLECTION), "A populated finished scan never shows the empty message")
	var settled: int = app.replays_flow._solo_collection_entries().size()
	app.replays_flow.service_solo_collection()
	await _frames(2)
	_check(app.replays_flow._solo_collection_entries().size() == settled and not app.replays_flow._solo_collection_dirty, "A finished scan stops redrawing")

func _solo_finished_empty(app: Node, paths: Dictionary) -> void:
	# A journal with no accepted pair: scanning shows the bar, and only the
	# finished scan shows the empty message.
	var empty_paths := paths.duplicate()
	for chapter: String in empty_paths: empty_paths[chapter] = directory + "/none-" + chapter.validate_filename() + ".json"
	_check(Retained.seed(str(empty_paths[Registry.RELAY]), Registry.RELAY), "An unfinished Relay journal has no accepted pair")
	app.replays_flow.solo_replays = Solo.new(empty_paths, "")
	app.replays_flow.solo_replay_index = Index.new(directory + "/index-none.json")
	app.replays_flow._solo_collection_started = false
	app.replays_flow.show_collection()
	_check(app.replays_flow.solo_replays.scan_pending() and is_instance_valid(app.replays_flow._solo_scan_bar) and not _has_text(app.overlay, ReplaysFlow.EMPTY_SOLO_COLLECTION), "Zero found while scanning: bar, not the empty message")
	_check(app.replays_flow._solo_scan_bar.status.text.begins_with("Loading saved replays") and not app.replays_flow._solo_scan_bar.bar.indeterminate and is_equal_approx(app.replays_flow._solo_scan_bar.bar.value, ReplayBar.MIN_FILL), "Nothing found yet uses the general loading text and a determinate sliver of its known total")
	var guard := 0
	while (app.replays_flow.solo_replays.scan_pending() or app.replays_flow._solo_collection_dirty) and guard < 3000:
		app.replays_flow.service_solo_collection()
		guard += 1
		await process_frame
	_check(_has_text(app.overlay, ReplaysFlow.EMPTY_SOLO_COLLECTION) and app.replays_flow._solo_scan_bar == null, "The empty message appears only after the scan has finished with nothing")
	var missing := paths.duplicate()
	for chapter: String in missing: missing[chapter] = directory + "/missing/" + chapter.validate_filename() + ".json"
	app.replays_flow.solo_replays = Solo.new(missing, "")
	app.replays_flow._solo_collection_started = false
	app.replays_flow.show_collection()
	_check(not app.replays_flow.solo_replays.scan_pending() and _has_text(app.overlay, ReplaysFlow.EMPTY_SOLO_COLLECTION) and app.replays_flow._solo_scan_bar == null, "With no saved source at all the finished empty state shows at once")

func _watch_wait(app: Node, paths: Dictionary) -> void:
	app.replays_flow.solo_replay_index = Index.new(directory + "/index.json")
	app.replays_flow.solo_replays = Solo.new(paths, "")
	app.replays_flow._solo_collection_started = false
	app.replays_flow.show_collection()
	var guard := 0
	while (app.replays_flow.solo_replays.scan_pending() or app.replays_flow._solo_collection_dirty) and guard < 3000:
		app.replays_flow.service_solo_collection()
		guard += 1
		await process_frame
	var free := _chapter_rows(app).filter(func(button: Button) -> bool: return button.text.begins_with("First Steps"))
	free[0].pressed.emit()
	var watch := _button(app.overlay, "Watch replay")
	_check(watch != null and watch.has_meta("replay_launch") and not watch.disabled, "A chapter attempt offers a Watch replay launch")
	if watch == null: return
	var context_path := "user://solo-replay-playback.json"
	if FileAccess.file_exists(context_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(context_path))
	watch.pressed.emit()
	var waits: Array[Node] = app.overlay.find_children("ReplayLaunchWait", "", true, false)
	_check(watch.disabled and waits.size() == 1 and (waits[0] as Control).is_visible_in_tree(), "Tapping Watch replay disables it and shows the wait at once")
	_check(waits.size() == 1 and waits[0].status.text == "Preparing replay…", "The wait reuses the existing preparing copy")
	_check(_buttons(app.overlay).filter(func(button: Button) -> bool: return button.has_meta("replay_launch")).all(func(button: Button) -> bool: return button.disabled), "Every Watch and Play control waits with it")
	watch.pressed.emit()
	(_button(app.overlay, "Play") as Button).pressed.emit()
	_check(app.overlay.find_children("ReplayLaunchWait", "", true, false).size() == 1, "A second tap cannot start a second launch")
	app.replays_flow._solo_collection_dirty = true
	app.replays_flow.service_solo_collection()
	_check(app.overlay.find_children("ReplayLaunchWait", "", true, false).size() == 1 and watch.disabled, "List redraws hold off while the launch is waiting")
	# The launch is refused (the account is busy): the same screen gets its controls back.
	app.identity_busy = true
	await _frames(4)
	app.identity_busy = false
	_check(is_instance_valid(watch) and not watch.disabled and app.overlay.find_children("ReplayLaunchWait", "", true, false).is_empty() and app.replays_flow._replay_launch_view == -1, "A refused launch restores the controls on the same screen")
	_check(app.mode == "collection" and not FileAccess.file_exists(context_path), "A refused launch writes no playback context")
	app.replays_flow._solo_collection_dirty = false

func _snapshot(app: Node, paths: Dictionary) -> void:
	var index_path := directory + "/index.json"
	var stored := Index.new(index_path).rows()
	_check(stored.size() == 5 and not FileAccess.get_file_as_string(index_path).contains("\"pair\""), "A finished scan leaves a display snapshot with no recording payloads")
	var before := _hashes()
	# A cold launch: nothing remembered in this process, no recorded checks.
	await _cold_open(app, paths, index_path)
	var entries: Array = app.replays_flow._solo_collection_entries()
	_check(_chapter_rows(app).size() == 3 and entries.all(func(entry: Dictionary) -> bool: return entry.get("checking", false)), "Rows from the snapshot are listed at once, before any check")
	_check(is_instance_valid(app.replays_flow._solo_scan_bar) and not _has_text(app.overlay, ReplaysFlow.EMPTY_SOLO_COLLECTION), "Snapshot rows show with the loading bar and no empty message")
	_check(app.replays_flow._solo_scan_bar.status.text.begins_with("Loading saved replays"), "While every listed row is still being checked the bar keeps the general loading text")
	var plays: Array = _buttons(app.overlay).filter(func(button: Button) -> bool: return button.text in ["Play", "Watch replay", "Watch all parts"])
	_check(not plays.is_empty() and plays.all(func(button: Button) -> bool: return not button.disabled), "Every Play and Watch control of an unchecked row can be tapped (test_home_replays plays one)")
	app.replays_flow._launch_modern_solo_replay(entries[0].rows[0])
	_check(app.mode == "collection" and not FileAccess.file_exists("user://solo-replay-playback.json"), "An unchecked row can never start playback")
	await _finish_scan(app)
	_check(app.replays_flow._solo_collection_entries().all(func(entry: Dictionary) -> bool: return not entry.get("checking", false)) and _chapter_rows(app).size() == 3, "Checked rows become playable on the same screen")
	_check(_buttons(app.overlay).filter(func(button: Button) -> bool: return button.text == "Play").all(func(button: Button) -> bool: return not button.disabled), "Play is enabled once the row is verified")
	# A removed part stays removed even while only the snapshot knows it.
	var single: Dictionary = stored.filter(func(row: Dictionary) -> bool: return row.archived)[0]
	_check(app.replays_flow.solo_replay_visibility.hide(single), "One snapshot part can be removed on this device")
	await _cold_open(app, paths, index_path)
	_check(_chapter_rows(app).size() == 2, "Visibility removals apply to snapshot rows")
	await _finish_scan(app)
	_check(_chapter_rows(app).size() == 2, "Visibility removals apply to the verified rows too")
	app.replays_flow.solo_replay_visibility = Visibility.new(directory + "/visibility-reset.json")
	# A source that disappeared has nothing left to check, so it is not listed again.
	var archive := ""
	for name: String in DirAccess.get_files_at(directory):
		if ".attempt-" in name: archive = directory + "/" + name
	var archive_bytes := FileAccess.get_file_as_bytes(archive)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(archive))
	await _cold_open(app, paths, index_path)
	_check(_chapter_rows(app).size() == 2, "A vanished attempt is not listed while the others are checked")
	await _finish_scan(app)
	_check(_chapter_rows(app).size() == 2 and Index.new(index_path).rows().size() == 4, "A vanished attempt leaves the snapshot after the scan")
	var restored := FileAccess.open(archive, FileAccess.WRITE)
	restored.store_buffer(archive_bytes)
	restored.close()
	# A damaged snapshot is ignored: bar only, never the empty message mid-scan.
	var damaged := FileAccess.open(directory + "/index-damaged.json", FileAccess.WRITE)
	damaged.store_string("{\"schema_version\":1,\"rows\":[{\"id\":\"forged\"}]}")
	damaged.close()
	await _cold_open(app, paths, directory + "/index-damaged.json")
	_check(_chapter_rows(app).is_empty() and is_instance_valid(app.replays_flow._solo_scan_bar) and not _has_text(app.overlay, ReplaysFlow.EMPTY_SOLO_COLLECTION), "A damaged snapshot is ignored and the scan shows only its bar")
	await _finish_scan(app)
	_check(_chapter_rows(app).size() == 3, "The scan still lists every verified attempt")
	_check(_hashes() == before, "Snapshot reads and writes never touch a journal or archive")

## The owner's sequence: open Solo with nothing recorded, leave before the
## slow first check finishes, relaunch. What was checked is listed at once;
## after one full scan every relaunch lists every row at once, and with the
## recorded checks warm they turn playable in place, on one verifier.
func _reopen_after_leaving(app: Node, paths: Dictionary) -> void:
	var index_path := directory + "/index-reopen.json"
	var verified := directory + "/verified-reopen.json"
	Solo._verified.clear()
	app._show_home()
	app.replays_flow.solo_replay_index = Index.new(index_path)
	var leaving_scan := HeldSolo.new(paths, verified)   # Relay waits at the gate, so leaving while it is still checked is exact, not a race
	app.replays_flow.solo_replays = leaving_scan
	app.replays_flow._solo_collection_started = false
	app.replays_flow._selected_solo_attempt = {}
	app.replays_flow.show_collection()
	var guard := 0
	while app.replays_flow.solo_replays.scan_pending() and int(app.replays_flow.solo_replays.scan_progress().settled) == 0 and guard < 4000:
		app.replays_flow.service_solo_collection()
		guard += 1
		await process_frame
	_check(app.replays_flow.solo_replays.scan_pending(), "The first chapter settles while others are still being checked")
	var settled: Array = app.replays_flow.solo_replays.settled_items()
	app._show_home()
	for _source in range(8): leaving_scan.gate.post()   # the released verifier finishes and is joined
	var kept := Index.new(index_path).rows()
	_check(not settled.is_empty() and kept.size() == settled.size() and FileAccess.file_exists(verified), "Leaving mid-scan keeps the checked chapters in the snapshot as well as their recorded checks")
	# Relaunch: the kept chapters are listed in the first frame.
	Solo._verified.clear()
	app.replays_flow.solo_replay_index = Index.new(index_path)
	app.replays_flow.solo_replays = Solo.new(paths, verified)
	app.replays_flow._solo_collection_started = false
	app.replays_flow.show_collection()
	_check(_chapter_rows(app).size() == app.replays_flow._solo_collection_entries().filter(func(entry: Dictionary) -> bool: return entry.family == "chapter").size() and not _chapter_rows(app).is_empty(), "A relaunch after leaving early lists the checked chapters at once")
	await _finish_scan(app)
	var all := _chapter_rows(app).size()
	_check(all == 3 and Index.new(index_path).rows().size() == 5, "Finishing the scan keeps every row in the snapshot")
	# Warm relaunch: every row in the first frame, then playable in place.
	Solo._verified.clear()
	app._show_home()
	app.replays_flow.solo_replay_index = Index.new(index_path)
	app.replays_flow.solo_replays = Solo.new(paths, verified)
	app.replays_flow._solo_collection_started = false
	app.replays_flow._selected_solo_attempt = {}
	app.replays_flow.show_collection()
	var first: Array = _chapter_rows(app)
	var scroll: ScrollContainer = app._bounded_card_scroll
	_check(first.size() == all and app.replays_flow._solo_collection_entries().all(func(entry: Dictionary) -> bool: return entry.family != "chapter" or entry.checking), "Every row is listed in the first frame, checking")
	var threads := {}
	guard = 0
	while (app.replays_flow.solo_replays.scan_pending() or app.replays_flow._solo_collection_dirty) and guard < 4000:
		app.replays_flow.service_solo_collection()
		if app.replays_flow.solo_replays._worker != null: threads[app.replays_flow.solo_replays._worker.get_instance_id()] = true
		guard += 1
		await process_frame
	_check(threads.size() <= 1, "Sources with recorded checks share one verifier (%d started)" % threads.size())
	_check(guard <= 12, "Rows with recorded checks turn playable within a few frames (%d)" % guard)
	var same: bool = app._bounded_card_scroll == scroll and first.all(func(button: Variant) -> bool: return is_instance_valid(button)) and _chapter_rows(app) == first
	_check(same, "Rows turn playable in place: the same list and row controls stay on screen")
	if not same: return
	var plays: Array = _buttons(app.overlay).filter(func(button: Button) -> bool: return button.text == "Play")
	_check(not plays.is_empty() and plays.all(func(button: Button) -> bool: return not button.disabled), "Every Play is enabled once checked")
	_check(not _button(app.overlay, "Watch replay").disabled, "The preview card's Watch replay is enabled once its row is checked")
	# A row drawn as checking selects its checked entry.
	var target: Button = first[first.size() - 1]
	target.pressed.emit()
	_check(not app.replays_flow._selected_solo_attempt.get("checking", true) and app.replays_flow._selected_solo_attempt.get("rows", []).all(func(row: Dictionary) -> bool: return row.has("pair")), "Selecting a row drawn while checking picks up its checked attempt")
	# Launching while a cold check still runs: the chapter opens once the wait
	# is drawn, without waiting for the verifier, while the same chapter rules
	# run on the main thread; a refused launch leaves the scan going.
	Solo._verified.clear()
	app._show_home()
	var held_scan := HeldSolo.new(paths, "")
	app.replays_flow.solo_replays = held_scan
	app.replays_flow._solo_collection_started = false
	app.replays_flow.show_collection()
	guard = 0
	while app.replays_flow.solo_replays.scan_pending() and (int(app.replays_flow.solo_replays.scan_progress().settled) == 0 or app.replays_flow.solo_replays._worker == null) and guard < 4000:
		app.replays_flow.service_solo_collection()
		guard += 1
		await process_frame
	var worker: Thread = app.replays_flow.solo_replays._worker
	var running: bool = worker != null and worker.is_alive()
	var launcher: Button = _buttons(app.overlay).filter(func(button: Button) -> bool: return button.has_meta("replay_launch") and not button.disabled).front()
	var seen := {}
	var pressed_at := Engine.get_process_frames()
	var pressed_usec := Time.get_ticks_usec()
	if launcher != null:
		await app.replays_flow._begin_replay_launch(launcher, func():
			seen.frames = Engine.get_process_frames() - pressed_at
			seen.msec = (Time.get_ticks_usec() - pressed_usec) / 1000
			seen.alive = worker.is_alive() and app.replays_flow.solo_replays._worker == worker
			seen.played = _replay_relay_on_main(paths))
	_check(running and launcher != null and seen.get("alive", false) and int(seen.get("frames", 99)) <= 2, "A chapter launch goes ahead after the wait's two frames while the scan's verifier is still checking: " + str(seen))
	_check(seen.get("played", false), "The chapter's rules replay on the main thread while the verifier checks")
	_check(app.mode == "collection" and app.replays_flow.solo_replays.scan_pending() and app.replays_flow.solo_replays._worker == worker, "A refused launch on the same screen leaves the scan and its verifier going")
	for _source in range(8): held_scan.gate.post()
	await _finish_scan(app)
	_check(_chapter_rows(app).size() == 3 and not worker.is_started(), "The scan still lists every attempt and joins its verifier")
	# One stale row (a chapter this build does not list) drops alone.
	var mixed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(index_path))
	var stale: Dictionary = mixed.rows[0].duplicate(true)
	stale.chapter_key = "retired-chapter@1"
	mixed.rows.append(stale)
	_write(index_path, mixed)
	_check(Index.new(index_path).rows().size() == 5, "A row from an unknown chapter is skipped without dropping the rest of the snapshot")

## The Relay chapter's saved pairs replayed from the start on this thread, as
## opening that chapter does. Pure: nothing is written.
func _replay_relay_on_main(paths: Dictionary) -> bool:
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(paths[Registry.RELAY])))
	if not saved is Dictionary or not saved.get("relay") is Dictionary: return false
	var checked: Dictionary = Journey.new(str(paths[Registry.RELAY]), null, Registry.RELAY)._validate_state(saved.relay)
	return checked.get("valid", false) and not saved.relay.pairs.is_empty()

## Leaving Main while a cold check runs (as a chapter launch does when it
## changes scene): the frame that frees it does not wait for the verifier,
## which the shared reaper joins once it ends.
func _leave_mid_scan(viewport: SubViewport, app: Node, paths: Dictionary) -> void:
	Solo._verified.clear()
	app._show_home()
	var held_scan := HeldSolo.new(paths, "")   # the verifier waits at the gate, so "still running" is exact, not a race
	app.replays_flow.solo_replays = held_scan
	app.replays_flow._solo_collection_started = false
	app.replays_flow.show_collection()
	var guard := 0
	while app.replays_flow.solo_replays.scan_pending() and app.replays_flow.solo_replays._worker == null and guard < 4000:
		app.replays_flow.service_solo_collection()
		guard += 1
		await process_frame
	var worker: Thread = app.replays_flow.solo_replays._worker
	var service: RefCounted = app.replays_flow.solo_replays
	var running: bool = worker != null and worker.is_alive()
	var started := Time.get_ticks_usec()
	viewport.remove_child(app)
	app.free()
	var freed_msec := (Time.get_ticks_usec() - started) / 1000.0
	_check(running and service._worker == null and service._retired == null, "Leaving mid-scan hands the running verifier over")
	# Still started: the freeing frame did not join it; the reaper holds it.
	_check(worker.is_started() and Reaper.holds(worker), "Freeing Main mid-scan does not wait for the verifier in that frame")
	print("Leaving Main mid-scan took %.1f ms" % freed_msec)
	for _source in range(8): held_scan.gate.post()
	guard = 0
	var deadline := Time.get_ticks_msec() + 30000
	while worker.is_started() and Time.get_ticks_msec() < deadline:
		guard += 1
		await process_frame
	_check(not worker.is_started() and not Reaper.holds(worker), "The reaper joins the verifier after it ends (%d frames)" % guard)

func _cold_open(app: Node, paths: Dictionary, index_path: String) -> void:
	Solo._verified.clear()
	app._show_home()
	app.replays_flow.solo_replay_index = Index.new(index_path)
	app.replays_flow.solo_replays = Solo.new(paths, "")
	app.replays_flow._solo_collection_started = false
	app.replays_flow._selected_solo_attempt = {}
	app.replays_flow.show_collection()
	await process_frame

func _finish_scan(app: Node) -> void:
	var guard := 0
	while (app.replays_flow.solo_replays.scan_pending() or app.replays_flow._solo_collection_dirty) and guard < 4000:
		app.replays_flow.service_solo_collection()
		guard += 1
		await process_frame

func _together(app: Node) -> void:
	app.shared_replays = null
	app.identity_read_state = Main.IdentityReadState.LOADING
	app.identity_loading = true
	app.replays_flow._shared_identity_wait_until = -1
	app.replays_flow.show_shared_replays()
	_check(app.mode == "shared_replays" and is_instance_valid(app.replays_flow._shared_replay_loading_bar) and not _has_text(app.overlay, PlayerCopy.MAIN_1E12325B0B49), "Cold start: Together shows its bar while the saved account is read")
	app.identity_loading = false
	app.identity_read_state = Main.IdentityReadState.LOADED
	app.identity_data = {"player_id": HOST, "device_token": "synthetic-token"}
	api.player_id = HOST
	api.device_token = "synthetic-token"
	# Two saved finished First Steps rooms, each with two verified parts.
	var cache := Memory.new()
	var online := OnlineMemory.new()
	for room_id: String in [ROOM, OTHER]:
		var journal := Coordinator.new(_offline, online.load_scope, online.save_game, app._relay_identity)
		_check(journal.bind_room(room_id) and journal._accept_snapshot(_finished_room(room_id)), "A finished First Steps room is saved on this device")
	online.values["relay-lobby-v2:" + HOST] = {"schema_version": 1, "owner_player_id": HOST, "room_ids": [ROOM, OTHER], "last_room": OTHER, "pending": {}}
	var seed := Shared.new(api, app._relay_identity, cache, online)
	_check(seed.load_saved() and seed.rooms().size() == 2, "Two shared rooms are saved on this device")
	# First open of a cold process: nothing is checked yet.
	app.shared_replays = Shared.new(api, app._relay_identity, cache, online)
	app.replays_flow.service_shared_replays()
	_check(app.replays_flow._shared_identity_wait_until == -1, "The account wait ends once the account is read")
	app.replays_flow.show_shared_replays()
	_check(app.shared_replays.local_loading() and is_instance_valid(app.replays_flow._shared_replay_loading_bar) and app.replays_flow._shared_replay_loading_bar.is_inside_tree(), "First open shows the Together bar in its first frame")
	_check(not _has_text(app.overlay, PlayerCopy.EMPTY_TOGETHER_TEXT) and not _has_text(app.overlay, PlayerCopy.MAIN_DE8FFD26387B), "No nothing-saved text before the local check finishes")
	var guard := 0
	while app.shared_replays.local_loading() and guard < 4000:
		app.replays_flow.service_shared_replays()
		if app.shared_replays.local_loading(): _check(is_instance_valid(app.replays_flow._shared_replay_loading_bar) and not _has_text(app.overlay, PlayerCopy.EMPTY_TOGETHER_TEXT) and not _has_text(app.overlay, PlayerCopy.MAIN_DE8FFD26387B), "Every loading frame keeps the bar and no empty text")
		guard += 1
		await process_frame
	_check(app.mode == "shared_memories" and app.replays_flow._listed_shared_rooms().size() == 2 and app.replays_flow._shared_replay_loading_bar == null, "Finished local check opens a room, with the bar gone")
	# Reopen while the active room is re-checked, then switch rooms meanwhile.
	app.replays_flow.show_shared_replays()
	_check(app.shared_replays.local_loading() and app.mode == "shared_memories" and is_instance_valid(app.replays_flow._shared_replay_loading_bar) and _rows(app).size() == 2, "Reopening shows the saved rows together with the bar")
	var selector: OptionButton = app.overlay.find_children("*", "OptionButton", true, false)[0]
	var target := 1 - selector.selected
	selector.select(target)
	selector.item_selected.emit(target)
	_check(app.replays_flow.shared_replay_room == str(selector.get_item_metadata(target)) and app.shared_replays.local_loading() and is_instance_valid(app.replays_flow._shared_replay_loading_bar) and not _has_text(app.overlay, PlayerCopy.MAIN_DE8FFD26387B), "Choosing another room during the check keeps the bar and no empty text")
	guard = 0
	while app.shared_replays.local_loading() and guard < 4000:
		app.replays_flow.service_shared_replays()
		guard += 1
		await process_frame
	_check(app.mode == "shared_memories" and app.replays_flow._shared_replay_loading_bar == null and _rows(app).size() == 2, "The switched room finishes without the bar")

func _chapter_rows(app: Node) -> Array:
	return _rows(app).filter(func(button: Button) -> bool: return " · Attempt " in button.text)

func _rows(app: Node) -> Array:
	return _buttons(app.overlay).filter(func(button: Button) -> bool: return button.has_meta("replay_row"))

func _buttons(node: Node) -> Array:
	var result: Array = []
	for child: Node in node.find_children("*", "Button", true, false): result.append(child)
	return result

func _button(node: Node, text: String) -> Button:
	for button: Button in _buttons(node):
		if button.text == text: return button
	return null

func _has_text(node: Node, fragment: String) -> bool:
	if node is Label and fragment in node.text and node.is_visible_in_tree(): return true
	for child: Node in node.get_children():
		if _has_text(child, fragment): return true
	return false

func _hashes() -> Dictionary:
	# Every seeded journal and archive (cache files are not replay sources).
	var result := {}
	for name: String in DirAccess.get_files_at(directory):
		for journal: String in journal_names:
			if name.begins_with(journal): result[name] = FileAccess.get_sha256(directory + "/" + name)
	return result

func _frames(count: int) -> void:
	for frame in range(count): await process_frame

func _offline(_request: Dictionary) -> Dictionary: return {"ok": false, "status": 0, "code": "offline"}

## A finished two-stage First Steps room as the server sends it, for this phone's journal.
func _finished_room(room_id: String) -> Dictionary:
	var level := Registry.definition(Registry.FIRST_STEPS)
	return {"schema_version": 2, "api_version": 2, "room_id": room_id, "revision": 5, "branch": 0, "stage_index": 2, "level_id": level.id, "level_version": level.version, "definition_hash": Canonical.digest(level), "host_id": HOST, "guest_id": GUEST, "checkpoint": ChapterChain.read(Registry.FIRST_STEPS).checkpoints[-1], "a_turn_id": null, "completed_pair_ids": ["p0-0", "p0-1"], "invite_code": "A1".repeat(10), "invite_expires_at": "2026-09-21T12:00:00Z", "created_at": "2026-09-14T12:00:00Z", "updated_at": "2026-09-14T12:00:00Z", "active_role": "complete", "first_player_id": null, "active_player_id": null, "player_slot": "p0", "stage_id": "", "recording_a": null, "validation": "structural_client_replay_required", "open_turns": {"turn": 0, "cap": 0, "must_finish": false, "pass_bytes": 0, "turn_hashes": [], "newest": null, "closing": null}}

func _write(path: String, value: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(message)
