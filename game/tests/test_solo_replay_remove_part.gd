extends SceneTree
## Removing a replay from Your replays: the trash icon asks first, Cancel and
## Android Back go back where they came from, and the whole run goes.
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Journey = preload("res://services/relay_journey.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const ChapterChain = preload("res://tests/chapter_chain.gd")
const Solo = preload("res://services/solo_replay_collection.gd")
const Index = preload("res://services/solo_replay_index.gd")
const Visibility = preload("res://services/solo_replay_visibility.gd")
const FakeApi = preload("res://tests/fake_rooms_api.gd")
const ReplaysFlow = preload("res://presentation/replays_flow.gd")

## Records a chapter open instead of changing the scene.
class SpyMain extends Main:
	var opened: Array = []
	func _open_chapter_preview(scene: String, replay_context: Dictionary = {}, hard: Dictionary = {}) -> void:
		opened.append({"scene": scene, "context": replay_context.duplicate(true)})

var checks := 0
var failures := 0
var directory := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	directory = "user://solo-replay-remove-part-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(directory)
	var paths := _seed()
	await _wide(paths)
	print("SOLO REPLAY REMOVE PART: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _wide(paths: Dictionary) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var app := await _app(viewport, paths, "wide")
	_check(app.replays_flow._solo_preview_box != null, "The wide list shows the selected attempt's preview")
	var remove := _delete_icon(app.overlay)
	_check(remove != null and not remove.disabled, "The preview offers a Remove icon for the run")
	if remove == null:
		viewport.queue_free()
		return
	remove.pressed.emit()
	_check(app.mode == ReplaysFlow.MODE_CONFIRM_DELETE and _has_text(app.overlay, "Remove this replay?"), "Tapping it asks to remove the run: " + str(app.mode))
	var cancel := _button(app.overlay, "Cancel")
	if cancel != null: cancel.pressed.emit()
	_check(app.mode == ReplaysFlow.MODE_COLLECTION and _parts(app) == 2, "Cancel goes back to the list with both stages")
	_delete_icon(app.overlay).pressed.emit()
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(app.mode == ReplaysFlow.MODE_COLLECTION and _parts(app) == 2, "Android Back cancels too")
	_delete_icon(app.overlay).pressed.emit()
	var confirm := _button(app.overlay, "Remove")
	if confirm != null: confirm.pressed.emit()
	_check(app.mode == ReplaysFlow.MODE_COLLECTION and app.replays_flow._solo_collection_entries().is_empty(), "Remove takes the whole run")
	_check(app.toast.text == "Replay removed", "The toast says so: " + app.toast.text)
	# Retrying from stage 2's checkpoint keeps the whole attempt as an archive,
	# another copy of the deleted run: it stays deleted.
	var journey := Journey.new(str(paths[Registry.RELAY]), null, Registry.RELAY)
	journey.load_data()
	_check(journey.fork_from_stage(1), "A retry from stage 2 keeps the attempt as an archive")
	await _rescan(app, paths)
	_check(app.replays_flow._solo_collection_entries().is_empty(), "The deleted run is not listed again after the retry (%d)" % app.replays_flow._solo_collection_entries().size())
	viewport.queue_free()
	await process_frame

func _app(viewport: SubViewport, paths: Dictionary, name: String) -> Node:
	var app := SpyMain.new()
	app.saves = Storage.new(directory + "/save-%s.json" % name)
	app.saves.data.settings.haptics = false
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.world.set_process(false)
	app.api.queue_free()
	var api := FakeApi.new()
	app.add_child(api)
	app.api = api
	app.application_backgrounded = false
	app.replays_flow.solo_replay_index = Index.new(directory + "/index-%s.json" % name)
	app.replays_flow.solo_replay_visibility = Visibility.new(directory + "/visibility-%s.json" % name)
	await process_frame
	await _rescan(app, paths)
	return app

func _rescan(app: Node, paths: Dictionary) -> void:
	app.replays_flow.solo_replays = Solo.new(paths, "")
	app.replays_flow._solo_collection_started = false
	app.replays_flow.show_collection()
	var guard := 0
	while (app.replays_flow.solo_replays.scan_pending() or app.replays_flow._solo_collection_dirty) and guard < 6000:
		app.replays_flow._solo_collection_redraw_at = 0
		app.replays_flow.service_solo_collection()
		guard += 1
		await process_frame
	app.replays_flow.show_collection()
	await _frames(2)

func _parts(app: Node) -> int:
	return app.replays_flow._selected_solo_attempt.get("rows", []).size()

## One completed two-stage Relay journal; every other chapter is missing.
func _seed() -> Dictionary:
	var paths := {}
	for chapter: String in Registry.keys(): paths[chapter] = directory + "/" + chapter.validate_filename() + ".json"
	var level := Registry.definition(Registry.RELAY)
	var validator := Journey.new(str(paths[Registry.RELAY]), null, Registry.RELAY)
	var complete := {}
	for rules: Variant in Registry.supported_rules(Registry.RELAY):
		var pairs: Array = []
		for recorded: Dictionary in ChapterChain.read(Registry.RELAY).pairs:
			var pair := {"a": recorded.a, "b": recorded.b}
			if recorded.turns.size() > 2: pair["passes"] = recorded.turns.slice(1, recorded.turns.size() - 1)
			pairs.append(pair)
		var state := {"schema_version": level.schema_version, "simulation_version": int(rules), "level_id": level.id, "level_version": level.version, "definition_hash": Canonical.digest(level), "pairs": pairs, "a": {}, "draft": {}}
		if validator._validate_state(state).get("valid", false):
			complete = state
			break
	_check(complete.get("pairs", []).size() == 2, "Published fixtures form a complete two-stage Relay journal")
	var envelope := Storage.defaults()
	envelope.generation = 1
	envelope["relay"] = complete
	var file := FileAccess.open(str(paths[Registry.RELAY]), FileAccess.WRITE)
	file.store_string(JSON.stringify(envelope))
	file.close()
	return paths

func _delete_icon(node: Node) -> Button:
	for button: Button in _buttons(node):
		if button.tooltip_text.begins_with("Delete replay:") and button.is_visible_in_tree(): return button
	return null

func _buttons(node: Node) -> Array:
	var result: Array = []
	for child: Node in node.find_children("*", "Button", true, false): result.append(child)
	return result

func _button(node: Node, text: String) -> Button:
	for button: Button in _buttons(node):
		if button.text == text and button.is_visible_in_tree(): return button
	return null

func _has_text(node: Node, fragment: String) -> bool:
	if node is Label and fragment in node.text and node.is_visible_in_tree(): return true
	for child: Node in node.get_children():
		if _has_text(child, fragment): return true
	return false

func _frames(count: int) -> void:
	for frame in range(count): await process_frame

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)
