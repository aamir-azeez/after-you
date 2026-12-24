extends SceneTree
## A deletion whose answer never came, retried once the server has forgotten it (services/deleted_identity_ask.gd): the
## phone finishes its own cleanup, and since the account may as well live on another phone it never says it is deleted
## and leaves the Saved Games alone. A refusal without an earlier ask changes nothing. Fake server, storage and account.
const Fakes = preload("res://tests/test_deleted_identity_photo_cleanup.gd")
const Main = preload("res://main.gd")
const Save = preload("res://services/local_save.gd")
const Photos = preload("res://services/deleted_identity_photo_cleanup.gd")
const Ask = preload("res://services/deleted_identity_ask.gd")
const GamesProvider = preload("res://services/platform_games/games_provider.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

const OWNER := "AAAAAAAAAAAAAAAAAAAAAA"
const HERE := {"ok": true, "status": 200, "data": {"player_id": OWNER}}
const DELETED := {"ok": true, "status": 200, "data": {"deleted": true}}
const ACKED := {"ok": true, "status": 200, "data": {"schema_version": 1, "acknowledged": true}}
const REFUSED := {"ok": false, "status": 401, "code": "invalid_auth", "error": "Refused"}
const LOST := {"ok": false, "status": 0, "code": "connection_interrupted", "error": "No answer"}

class GamesProbe extends "res://services/platform_games/platform_games.gd":
	var erased: Array = []
	func erase_backups(owner: String) -> bool:
		erased.append(owner)
		return true

var checks := 0
var failures := 0
var paths: Array[String] = []
var app: Node
var games: GamesProbe
var storage: Fakes.SecretsProbe
var photos: Fakes.CleanupProbe

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	await _answer_lost_for_good()
	await _cleanup_resumed_after_a_restart()
	await _answer_comes_on_the_retry()
	await _no_earlier_ask()
	await _credential_replaced_here()
	await _not_the_servers_word()
	for path: String in paths:
		for file: String in [path, path + ".tmp", path + ".backup"]:
			if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	print("DELETED IDENTITY ASK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _open() -> void:
	var path := "user://delete-ask-%d.json" % Time.get_ticks_usec()
	paths.append_array([path, path.replace(".json", "-games.json"), path.replace(".json", "-games-boards.json")])
	games = GamesProbe.new()
	games.configure(GamesProvider.new(), path.replace(".json", "-games.json"))
	root.add_child(games)
	app = Main.new()
	app.platform_games_flow.service = games
	app.saves = Save.new(path)
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.soundscape.configure({"sound_volume": 0.0, "music_volume": 0.0, "ambience_volume": 0.0, "haptics": false})
	app.config["revenuecat_public_key"] = ""
	app.api = Fakes.FakeApi.new()
	app.add_child(app.api)
	storage = Fakes.SecretsProbe.new()
	app.add_child(storage)
	app.secrets = storage
	storage.completed.connect(app._secret_completed)
	storage.failed.connect(app._secret_failed)
	photos = Fakes.CleanupProbe.new()
	photos.success = true
	app.add_child(photos)
	app.account_flow.deletion_photo_cleanup = photos
	_sign_in("D")

func _sign_in(token: String) -> void:
	storage.identity = {"player_id": OWNER, "device_token": token.repeat(43), "recovery_code": "C".repeat(43)}
	app.identity_data = storage.identity.duplicate(true)
	app.identity_read_state = app.IdentityReadState.LOADED
	app.identity_restart_required = false
	app.deleted_identity_owner = ""
	app.api.player_id = OWNER
	app.api.device_token = storage.identity.device_token

func _close() -> void:
	app.queue_free()
	games.queue_free()
	await process_frame
	await process_frame

## The app starts again with what is on disk.
func _restart() -> void:
	var saves := Save.new(app.saves.path)
	saves.load_data()
	app.saves = saves
	app.account_flow.deletion_unreachable = false
	app.deleted_identity_owner = ""
	app.identity_restart_required = false
	app.identity_request = "restart-read"
	app._secret_completed("restart-read", "get", {"found": true, "value": JSON.stringify(storage.identity)})

## One tap on Delete with these answers; the requests it made.
func _delete(answers: Array) -> Array:
	app.api.calls.clear()
	app.api.responses = answers.duplicate(true)
	await app.account_flow.delete_identity()
	return _requests()

func _requests() -> Array:
	return app.api.calls.map(func(call: Dictionary) -> String: return ("GET " if call.method == HTTPClient.METHOD_GET else "DELETE " if call.method == HTTPClient.METHOD_DELETE else "POST ") + call.path)

func _says(text: String) -> bool:
	return app.overlay.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text == text)

func _says_deleted() -> bool:
	return app.overlay.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text.contains("is deleted") or label.text.to_lower().contains("server deletion") or label.text.contains("Deletion on the server"))

func _untouched() -> bool:
	return not storage.identity.is_empty() and photos.calls.is_empty() and games.erased.is_empty() and not app.saves.data.has(Photos.MARKER_KEY) and not app.identity_data.is_empty()

func _cleaned() -> bool:
	return storage.identity.is_empty() and photos.calls.back() == OWNER and app.identity_data.is_empty() and app.api.device_token.is_empty() and app.deleted_identity_owner.is_empty() \
		and not app.saves.data.has(Photos.MARKER_KEY) and not app.saves.data.has(Ask.KEY)

## The account was deleted and forgotten, or a recovery on another phone replaced this credential: the same refusal.
func _answer_lost_for_good() -> void:
	_open()
	_check(app.saves.update_values({"completed": {"first_light": true}}), "Solo progress")
	var sent: Array = await _delete([HERE, LOST])
	_check(sent == ["GET /v1/identity", "DELETE /v1/identity"] and _untouched() and _says("No answer"), "A lost answer changes nothing on this phone")
	_check(not JSON.stringify(app.saves.data).contains("D".repeat(43)), "The credential itself is never in the save")
	_restart()
	sent = await _delete([REFUSED])
	_check(sent == ["DELETE /v1/identity"], "The retry asks for the deletion only, and a refused credential acknowledges nothing: %s" % [sent])
	_check(_cleaned(), "The refused retry finishes this phone's cleanup")
	_check(games.erased.is_empty(), "The Saved Games stay: the account may live on another phone")
	_check(not _says_deleted() and _says(PlayerCopy.ROOMS_API_EB1D2050F3FD), "It never says the account is deleted")
	_check(app.saves.data.completed.get("first_light") == true, "Solo progress stays")
	await _close()

func _cleanup_resumed_after_a_restart() -> void:
	_open()
	await _delete([HERE, LOST])
	photos.success = false
	await _delete([REFUSED])
	_check(app.saves.data.has(Photos.MARKER_KEY) and not storage.identity.is_empty() and not _says_deleted(), "A cleanup that stops halfway says only that this phone is not done")
	_restart()
	_check(app.deleted_identity_owner == OWNER, "The cleanup waits after a restart")
	photos.success = true
	app.api.calls.clear()
	await app.account_flow.clear_deleted_identity()
	_check(_cleaned() and _requests().is_empty() and games.erased.is_empty() and not _says_deleted(), "It ends the same way it began")
	await _close()

func _answer_comes_on_the_retry() -> void:
	_open()
	await _delete([HERE, LOST])
	var sent: Array = await _delete([DELETED, ACKED])
	_check(sent == ["DELETE /v1/identity", "POST /v1/identity/deletion-ack"] and _cleaned(), "A retry the server confirms cleans up as a first answer does")
	_check(games.erased == [OWNER] and _says(PlayerCopy.MAIN_5367370EB8BE), "Then the Saved Games go too, and it says the account is deleted")
	await _close()

func _no_earlier_ask() -> void:
	_open()
	for _tap: int in 2:
		var sent: Array = await _delete([REFUSED, REFUSED])
		_check(sent == ["GET /v1/identity", "DELETE /v1/identity"] and _untouched() and _says("Refused"), "A credential refused from the start clears nothing, however often it is tried")
	# A deletion an older version began still answers its own credential.
	await _delete([REFUSED, DELETED, ACKED])
	_check(_cleaned() and games.erased == [OWNER], "An unfinished deletion without a note still ends")
	await _close()

func _credential_replaced_here() -> void:
	_open()
	await _delete([HERE, LOST])
	_sign_in("E")
	var sent: Array = await _delete([REFUSED, REFUSED])
	_check(sent.size() == 2 and _untouched(), "An ask made with an older credential says nothing about this one")
	await _close()

func _not_the_servers_word() -> void:
	_open()
	await _delete([HERE, LOST])
	await _delete([{"ok": false, "status": 401, "code": "connection_interrupted", "error": "A page"}])
	_check(_untouched() and _says("A page"), "A 401 that is not the server's own answer clears nothing")
	await _close()
	_open()
	var sent: Array = await _delete([LOST])
	_check(sent == ["GET /v1/identity"] and _untouched() and not app.saves.data.has(Ask.KEY), "Offline, no deletion is sent and none is noted")
	await _close()
