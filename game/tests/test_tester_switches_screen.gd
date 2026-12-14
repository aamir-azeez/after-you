extends SceneTree
## A tester's switches in Settings (presentation/store_flow.gd show_tester_switches): the row shows only
## for a player the server lists as a tester, the keepsake switches change this phone, and the Full Journey
## switch is set on the server first and follows its answer.
const Main = preload("res://tests/unlocked_main.gd")
const Storage = preload("res://services/local_save.gd")
const Switches = preload("res://services/tester_switches.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SERVER := "https://switches.test"
## Synthetic ids only.
const OWNER := "SSSSSSSSSSSSSSSSSSSSSS"

var checks := 0
var failures := 0
var paths: Array[String] = []

class App extends Main:
	func _relay_identity() -> Dictionary: return {"ready": true, "player_id": "S".repeat(22), "epoch": 1}

## The server's answer to the Full Journey switch, and what it was asked.
class FakeApi extends Node:
	var base_url := SERVER
	var player_id := OWNER
	var device_token := "D".repeat(43)
	var answer := {"ok": true, "status": 200, "data": {"schema_version": 1, "player_id": OWNER, "full_journey_off": true}}
	var asked: Array = []
	func configured() -> bool: return true
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		asked.append([method, path, body])
		return answer.duplicate(true)

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var dir := "user://tester-switches-screen-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(dir)
	var switches := Switches.new(dir.path_join("switches.json"))
	switches.scope_source = func() -> Dictionary: return {"server": SERVER, "owner": OWNER}
	Switches.use_shared(switches)
	var scene := App.new()
	var path := "user://test-tester-screen-%d.json" % Time.get_ticks_usec()
	paths.append(path)
	scene.saves = Storage.new(path)
	root.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	scene.world.set_process(false)
	var api := FakeApi.new()
	scene.api.queue_free()
	scene.api = api
	scene.add_child(api)

	scene.settings_flow.show_settings("account")
	await process_frame
	_check(_button(scene, "Tester switches") == null, "A player the server does not list as a tester sees no switches")
	switches.note_tester(SERVER, OWNER, true)
	scene.settings_flow.show_settings("account")
	await process_frame
	var row := _button(scene, "Tester switches")
	_check(row != null, "A listed tester sees the switches in Settings")
	if row != null: row.pressed.emit()
	await process_frame
	_check(scene.mode == "tester_switches" and _button(scene, "All keepsakes") != null and _button(scene, "Fresh Home") != null and _button(scene, "Full Journey off") != null, "The screen offers the three switches")

	_button(scene, "All keepsakes").pressed.emit()
	await process_frame
	_check(switches.keepsakes() == Switches.ALL and _label(scene, PlayerCopy.TESTER_KEEPSAKES_ALL), "All keepsakes shows every keepsake and says so")
	_button(scene, "All keepsakes").pressed.emit()
	await process_frame
	_check(switches.keepsakes().is_empty() and _label(scene, PlayerCopy.TESTER_KEEPSAKES_REAL), "The same switch again goes back to the real marks")
	_button(scene, "Fresh Home").pressed.emit()
	await process_frame
	_check(switches.keepsakes() == Switches.FRESH and _label(scene, PlayerCopy.TESTER_KEEPSAKES_FRESH), "Fresh Home starts a new player's Home")

	_button(scene, "Full Journey off").pressed.emit()
	for _i in range(3): await process_frame
	_check(api.asked == [[HTTPClient.METHOD_PUT, "/v1/tester/full-journey-off", {"schema_version": 1, "off": true}]], "Full Journey off is set on the server")
	_check(switches.full_journey_off() and _button(scene, "Full Journey on") != null and _label(scene, PlayerCopy.TESTER_JOURNEY_OFF), "and follows its answer here")
	api.answer = {"ok": false, "status": 0, "code": "network"}
	_button(scene, "Full Journey on").pressed.emit()
	for _i in range(3): await process_frame
	_check(switches.full_journey_off() and _label(scene, PlayerCopy.TESTER_SWITCH_FAILED), "A failed request changes nothing and says so")
	api.answer = {"ok": true, "status": 200, "data": {"schema_version": 1, "player_id": OWNER, "full_journey_off": false}}
	_button(scene, "Full Journey on").pressed.emit()
	for _i in range(3): await process_frame
	_check(not switches.full_journey_off() and _label(scene, PlayerCopy.TESTER_JOURNEY_ON), "The server's on answer turns it back on")

	Switches.use_shared(null)
	root.remove_child(scene)
	scene.queue_free()
	await process_frame
	for file: String in DirAccess.get_files_at(dir): DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	for saved: String in paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(saved + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(saved + suffix))
	print("AFTER YOU TESTER SWITCHES SCREEN: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _button(node: Node, value: String) -> Button:
	if node is Button and (node.text == value or (node.text.is_empty() and node.accessibility_name == value)) and node.is_visible_in_tree() and not node.is_queued_for_deletion(): return node
	for child: Node in node.get_children():
		var found := _button(child, value)
		if found != null: return found
	return null

func _label(node: Node, value: String) -> bool:
	if node is Label and node.text == value and not node.is_queued_for_deletion(): return true
	for child: Node in node.get_children():
		if _label(child, value): return true
	return false

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
