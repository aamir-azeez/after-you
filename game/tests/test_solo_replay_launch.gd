extends SceneTree
## End-to-end proof that a discovered solo replay actually plays.
## Seeds a real accepted journal pair, discovers it, builds the launch context
## with the production code path, then confirms the preview scene consumes that
## context and begins replay playback without altering the saved journal.

const Collection = preload("res://services/solo_replay_collection.gd")
const Journey = preload("res://services/relay_journey.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Main = preload("res://main.gd")
const Preview = preload("res://relay_preview.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const ChapterChain = preload("res://tests/chapter_chain.gd")
const ReplaysFlow = preload("res://presentation/replays_flow.gd")

const CONTEXT_PATH := "user://solo-replay-playback.json"

var checks := 0
var failures := 0
var path := "user://solo-replay-launch-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# A real accepted relay pair, written exactly as live play would store it.
	var journey := Journey.new(path, null, Registry.RELAY)
	journey.load_data()
	var accepted := true
	for turn: Dictionary in ChapterChain.read(Registry.RELAY).pairs[0].turns: accepted = accepted and journey.accept_recording(turn)
	_check(accepted, "A valid accepted pair is written to the solo journal")
	var journal_before := FileAccess.get_file_as_bytes(path)

	# Discover it through the read-only collection the library uses.
	var service := Collection.new({Registry.RELAY: path})
	_check(service.begin_scan(), "Read-only solo discovery starts")
	var deadline := Time.get_ticks_msec() + 15000
	while service.scan_pending() and Time.get_ticks_msec() < deadline:
		service.advance_scan()
		await process_frame
	var rows: Array = service.items().filter(func(row: Dictionary) -> bool: return row.get("chapter_key") == Registry.RELAY)
	_check(rows.size() == 1 and int(rows[0].get("stage_index", -1)) == 0, "The accepted relay turn is discovered as a playable part")

	# Build the launch context with the production builder and reject bad input.
	var selected: Dictionary = rows[0]
	var context: Dictionary = ReplaysFlow._solo_replay_context_from_rows(Registry.RELAY, rows, selected)
	_check(context.get("schema_version") == 1 and context.get("chapter_key") == Registry.RELAY and context.get("selected_stage_index") == 0 and context.get("accepted_pairs", []).size() == 1, "The builder produces the accepted prefix for the selected part")
	var mismatched: Dictionary = selected.duplicate(true)
	mismatched["id"] = "not-the-real-id"
	_check(ReplaysFlow._solo_replay_context_from_rows(Registry.RELAY, rows, mismatched).is_empty(), "A row whose identity does not match the selection is refused")

	# Write the context the preview will read, exactly as the launch does.
	_check(Main._write_solo_replay_context(context) and FileAccess.file_exists(CONTEXT_PATH), "The launch writes the replay context file for the chapter scene")

	# The preview scene must consume the context and start replay playback.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var preview := Preview.new()
	preview.journey = Journey.new(path, null, Registry.RELAY)
	preview.settings = {"sound": false, "haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	viewport.add_child(preview)
	preview.set_physics_process(false)
	preview.set_process(false)
	await process_frame
	await process_frame
	_check(preview._solo_replay_only and not FileAccess.file_exists(CONTEXT_PATH), "Opening the chapter consumes the replay context exactly once")
	_check(preview.mode == "replay" and preview.running and preview.replay_pair_index == 0, "Solo replay playback actually starts in the chapter scene")
	_check(preview._pairs().size() == 1, "Playback draws only the injected accepted pair, never the live journal")
	_check(FileAccess.get_file_as_bytes(path) == journal_before, "Starting solo playback leaves the saved journal bytes unchanged")

	viewport.queue_free()
	await process_frame
	await _leftover_context(context)
	_cleanup()
	print("Solo replay launch: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A context file left by an open that never reached its chapter (Back on the
## access check, a crash) must never block any other chapter or room.
func _leftover_context(context: Dictionary) -> void:
	var Launch: GDScript = load("res://services/solo_replay_launch.gd")
	# A stale file with no replay open behind it.
	_write_raw(JSON.stringify({"schema_version": 1, "chapter_key": "some-other-chapter@1"}))
	var preview := await _open_relay()
	_check(not preview._solo_replay_context_error and not preview._solo_replay_only and preview.mode != "error", "A leftover replay file does not stop an ordinary chapter from opening")
	_check(not FileAccess.file_exists(CONTEXT_PATH), "The ordinary open removes the leftover file")
	preview.get_parent().queue_free()
	await process_frame
	# A replay open whose context is refused still removes the file.
	var wrong: Dictionary = context.duplicate(true)
	wrong.selected_stage_index = 3
	_check(Main._write_solo_replay_context(wrong), "A replay open writes a context its chapter will refuse")
	preview = await _open_relay()
	_check(preview._solo_replay_context_error and not FileAccess.file_exists(CONTEXT_PATH), "A refused context is reported once and its file is removed")
	preview.get_parent().queue_free()
	await process_frame
	preview = await _open_relay()
	_check(not preview._solo_replay_context_error and preview.mode != "error", "The next open after a refused replay is an ordinary chapter")
	preview.get_parent().queue_free()
	await process_frame
	# An online screen never reads a solo replay, even right after a replay open.
	_check(Main._write_solo_replay_context(context), "A replay context is written")
	_check(not Launch.claim(true) and not FileAccess.file_exists(CONTEXT_PATH), "An online screen never claims a solo replay and removes its file")
	_check(not Launch.claim(false), "A request is claimed at most once")
	# Home removes whatever an interrupted open left behind.
	_write_raw(JSON.stringify(context))
	_write_raw(JSON.stringify(context), CONTEXT_PATH + ".tmp")
	var viewport := SubViewport.new()
	root.add_child(viewport)
	var app: Node = Main.new()
	app.saves = preload("res://services/local_save.gd").new(path + ".home.json")
	app.saves.data.settings.sound = false
	app.saves.flush()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	_check(not FileAccess.file_exists(CONTEXT_PATH) and not FileAccess.file_exists(CONTEXT_PATH + ".tmp"), "Home removes a leftover replay context when it opens")
	viewport.queue_free()
	await process_frame
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + ".home.json" + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".home.json" + suffix))

func _open_relay() -> Node:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var preview := Preview.new()
	preview.journey = Journey.new(path, null, Registry.RELAY)
	preview.settings = {"sound": false, "haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	viewport.add_child(preview)
	preview.set_physics_process(false)
	preview.set_process(false)
	await process_frame
	await process_frame
	return preview

func _write_raw(text: String, target: String = CONTEXT_PATH) -> void:
	var file := FileAccess.open(target, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _cleanup() -> void:
	for candidate: String in [path, path + ".tmp", path + ".backup", CONTEXT_PATH, CONTEXT_PATH + ".tmp"]:
		if FileAccess.file_exists(candidate): DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))

func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(message)
