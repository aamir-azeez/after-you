extends SceneTree
## Too many new players at one address (identity_rate_limited): an online tap says so and makes no
## more requests, the wait is saved, and the friend code is then made with no tap, also after the
## app was closed (presentation/identity_wait.gd). The clock is the test's own, so nothing sleeps.
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const IdentityWait = preload("res://presentation/identity_wait.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const NEW_PLAYER := "NNNNNNNNNNNNNNNNNNNNNN"

## Answers in order; anything unanswered reads as offline.
class Api extends "res://tests/fake_rooms_api.gd":
	var answers: Array = []
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		calls.append({"method": method, "path": path, "body": body.duplicate(true)})
		await Engine.get_main_loop().process_frame
		if path == "/v1/identity" and not answers.is_empty(): return answers.pop_front()
		return {"ok": false, "status": 0, "code": "connection_interrupted", "error": "offline"}
	func posts() -> int:
		return calls.filter(func(call: Dictionary) -> bool: return call.path == "/v1/identity" and call.method == HTTPClient.METHOD_POST).size()

class Secrets extends Node:
	signal completed(id: String, operation: String, payload: Dictionary)
	signal failed(id: String, operation: String, code: String)
	var values: Dictionary = {}
	var count := 0
	func is_available() -> bool: return true
	func get_secret(name: String) -> String:
		return _answer("get", {"found": values.has(name), "value": values.get(name)})
	func put_secret(name: String, value: String) -> String:
		values[name] = value
		return _answer("put", {"stored": true})
	func remove_secret(name: String) -> String:
		values.erase(name)
		return _answer("remove", {"removed": true})
	func _answer(operation: String, payload: Dictionary) -> String:
		count += 1
		var id := "s-%d" % count
		_emit.call_deferred(id, operation, payload)
		return id
	func _emit(id: String, operation: String, payload: Dictionary) -> void: completed.emit(id, operation, payload)

var checks := 0
var failures := 0
var _dir := ""
var _time := 1000000.0

func _initialize() -> void: _run.call_deferred()

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)

func _refused() -> Dictionary:
	return {"ok": false, "status": 429, "code": IdentityWait.CODE, "retry_after_ms": 60000, "error": "old line"}
func _made() -> Dictionary: return {"ok": true, "status": 201, "data": {"player_id": NEW_PLAYER, "device_token": "synthetic-device-token", "recovery_code": "synthetic-recovery-code"}}

## The app as it opens: its save from disk, no friend code in secure storage.
func _open(secrets_values: Dictionary = {}) -> Node:
	var app := Main.new()
	app.saves = Storage.new(_dir.path_join("journey.json"))
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.config["revenuecat_public_key"] = ""
	app.identity_wait.now = func() -> float: return _time
	var api := Api.new()
	app.add_child(api)
	app.api = api
	var secrets := Secrets.new()
	secrets.values = secrets_values
	app.add_child(secrets)
	app.secrets = secrets
	secrets.completed.connect(app._secret_completed)
	await process_frame
	app.identity_loading = false
	app.identity_read_state = Main.IdentityReadState.UNCHECKED
	api.player_id = ""
	api.device_token = ""
	app._load_saved_identity()
	while app.identity_loading: await process_frame
	api.calls.clear()
	return app

func _close(app: Node) -> void:
	app.queue_free()
	await process_frame

func _tap(app: Node, reports: Array) -> bool:
	return await app._ensure_identity(func(text: String) -> void: reports.append(text))

## Main's frame, then every frame a try it started needs.
func _serve(app: Node) -> void:
	app.identity_wait.service()
	for _frame in range(600):
		if not app.identity_wait._trying: return
		await process_frame

func _run() -> void:
	_dir = "user://identity-wait-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_dir)
	_check(RoomsApi.error_message(IdentityWait.CODE, HTTPClient.METHOD_POST, "/v1/identity", 429, 60000) == PlayerCopy.ERR_SLOW_DOWN + " " + PlayerCopy.wait_line(60000), "An app with no line of its own for the code reads it as any wait")

	var app: Node = await _open()
	var reports: Array = []
	app.api.answers = [_refused()]
	_check(not await _tap(app, reports) and reports == [PlayerCopy.IDENTITY_TOO_MANY_NEW] and app.api.posts() == 1, "The refused tap says why")
	_check(app.saves.data.get(IdentityWait.KEY) == _time + 60, "and the wait is saved")
	for _tap_again in range(3): await _tap(app, reports)
	_check(reports.size() == 4 and reports.count(PlayerCopy.IDENTITY_TOO_MANY_NEW) == 4 and app.api.posts() == 1, "More taps say it again and ask nothing")
	_time += 59
	await _serve(app)
	_check(app.api.posts() == 1, "Nothing is asked before the wait ends")
	await _close(app)

	app = await _open()
	reports = []
	_check(not await _tap(app, reports) and reports == [PlayerCopy.IDENTITY_TOO_MANY_NEW] and app.api.posts() == 0, "The wait outlives closing the app")
	_time += 1
	app.application_backgrounded = true
	await _serve(app)
	app.application_backgrounded = false
	var playing := Node3D.new()
	app.relay_child = playing
	await _serve(app)
	app.relay_child = null
	playing.free()
	_check(app.api.posts() == 0, "No try while the app is away or something is being played")
	app.api.answers = [_refused()]
	await _serve(app)
	_check(app.api.posts() == 1 and app.identity_wait.holding() and app.toast.text.is_empty(), "A try refused again waits again, with no line on a screen that did not ask")
	_time += 60
	await _serve(app)
	_check(app.api.posts() == 2 and app.identity_wait.holding(), "A try with no connection waits again")
	_time += 60
	app.api.answers = [_made()]
	await _serve(app)
	_check(app.api.posts() == 3 and app.api.player_id == NEW_PLAYER and app.secrets.values.has("player_identity"), "The friend code is then made with no tap")
	_check(not app.saves.data.has(IdentityWait.KEY) and app.toast.text.is_empty(), "and the wait is gone")
	await _serve(app)
	_check(await _tap(app, reports) and app.api.posts() == 3, "The next tap goes on with it")
	var kept: Dictionary = app.secrets.values.duplicate()
	await _close(app)

	app = await _open(kept)
	app.identity_wait.start(60000)
	await _serve(app)
	_check(not app.saves.data.has(IdentityWait.KEY) and app.api.posts() == 0, "A friend code that is here already ends the wait")
	await _close(app)

	app = await _open()
	app.identity_wait.start(60000)
	_time += 60
	app.api.answers = [{"ok": false, "status": 400, "code": "invalid_object", "retry_helps": false, "error": "no"}]
	await _serve(app)
	_check(app.api.posts() == 1 and not app.saves.data.has(IdentityWait.KEY), "A refusal that asking again cannot help ends the tries")
	app.identity_wait.start(60000)
	_time -= 3600
	_check(not app.identity_wait.holding(), "A clock moved back does not hold the player for hours")
	await _close(app)

	for name: String in DirAccess.get_files_at(_dir): DirAccess.remove_absolute(_dir.path_join(name))
	DirAccess.remove_absolute(_dir)
	print("IDENTITY WAIT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
