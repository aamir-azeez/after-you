extends SceneTree
## Photos follow the server's switches and the player's own Photos switch (services/relay_online_session.gd photos_on), and a reported photo is hidden at once.
const RelayOnline = preload("res://services/relay_online_session.gd")
const SafetyStore = preload("res://services/safety_store.gd")
const LocalSave = preload("res://services/local_save.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _session(capabilities: Dictionary, setting: Variant) -> RefCounted:
	var session: RefCounted = RelayOnline.new(null, func() -> Dictionary: return {}, RefCounted.new())
	session.capabilities = capabilities
	if setting != null: session.photos_setting = func() -> bool: return setting
	return session

func _run() -> void:
	_check(LocalSave.defaults().settings.get("photos") == false, "The Photos switch is off by default")
	var on := {"photo_uploads_enabled": true, "photos_setting_version": 1}
	_check(_session(on, true).photos_on(), "Server on and switch on: photos are on")
	_check(not _session(on, false).photos_on(), "The player's switch off: no photos")
	_check(not _session({"photo_uploads_enabled": false, "photos_setting_version": 1}, true).photos_on(), "The server's switch off: no photos, whatever the player's switch")
	_check(not _session({}, true).photos_available() and not _session({}, true).photo_transfer_available(), "Before the server has answered nothing photo shows")
	_check(not _session({"photo_uploads_enabled": true, "photo_transfer_enabled": false}, true).photo_transfer_available() and _session({"photo_uploads_enabled": true, "photo_transfer_enabled": true}, true).photo_transfer_available(), "Photo transfer follows its own server switch")
	var Copy: Script = load("res://presentation/player_copy.gd")
	var words: RefCounted = _session(on, true)
	words.publish_photo_words()
	_check(Copy.photo_words("with", "without") == "with" and Copy.photo_words(Copy.SETTINGS_PLAY_SUMMARY, Copy.SETTINGS_PLAY_SUMMARY_NO_PHOTOS).contains("photos"), "Photos on: the photo wording shows")
	words = _session(on, false)
	words.publish_photo_words()
	_check(Copy.photo_words("with", "without") == "without", "The player's switch off: the photo-free wording shows")
	words = _session({"photo_uploads_enabled": false}, true)
	words.publish_photo_words()
	_check(Copy.photo_words(Copy.ROOM_LEAVE_BODY, Copy.ROOM_LEAVE_BODY_NO_PHOTOS) == Copy.ROOM_LEAVE_BODY_NO_PHOTOS, "The server's switch off: the photo-free wording shows")
	_check(not _session(on, true).photo_gate_known("r".repeat(22)), "A room that never answered the gate shows no photo row")
	_check(not await _session({"photo_uploads_enabled": true, "photos_setting_version": 1}, false).photo_gate_allowed("r".repeat(22)), "No gate question while the player's switch is off")
	_check(_session(on, true).replay_photo_turns(0, {}).is_empty() and _session({"photo_uploads_enabled": false}, true).replay_photo_turns(0, {}).is_empty(), "A replay lists no photos without a room")
	# A reported photo is hidden at once, on this phone.
	var room := "r".repeat(22)
	_check(not SafetyStore.photo_hidden(room, "t0-0-a"), "A photo nobody reported shows")
	SafetyStore.hide_photo(room, "t0-0-a")
	var session := _session(on, true)
	_check(SafetyStore.photo_hidden(room, "t0-0-a") and not SafetyStore.photo_hidden(room, "t0-1-a"), "A reported photo is hidden, its neighbour is not")
	_check(not session.partner_photos_allowed({"room_id": room, "turn_id": "t0-0-a", "owner_player_id": "p".repeat(22), "own": false}), "The session refuses a reported partner photo")
	SafetyStore.hidden_photos.clear()
	print("After You photo gate: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
