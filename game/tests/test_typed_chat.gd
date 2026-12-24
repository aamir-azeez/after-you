extends SceneTree
## Typed chat on this phone (services/typed_chat.gd, the rooms_api.gd hooks): what a room's chat keeps, the calls'
## bodies and refusals, a second tap while one is on its way, the one age answer kept apart from the account, a report
## hiding at once, and the header and reply plumbing. The server side is backend/test/typed-chat.test.ts.
const TypedChat = preload("res://services/typed_chat.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const ROOM := "AbCdEfGhIjKlMnOpQrStUv"

var checks := 0
var failures := 0

class FakeApi extends RefCounted:
	signal release
	var hold := false
	var sent: Array = []
	var replies: Array = []
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		sent.append({"method": method, "path": path, "body": body.duplicate(true)})
		if hold: await release
		return replies.pop_front() if not replies.is_empty() else {"ok": false, "status": 0, "code": "no_reply"}

func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(message)

func _message(id: int, text: String, mine := false) -> Dictionary:
	return {"id": float(id), "mine": mine, "text": text, "at": 1.7e12}

func _view(messages: Array, tier: Variant = "friends", ready := true) -> Dictionary:
	return {"schema_version": 1.0, "tier": tier, "seat_ready": ready, "messages": messages}

func _run() -> void:
	TypedChat.store_path = "user://typed_chat_test_%d.cfg" % Time.get_ticks_usec()
	TypedChat.clear()
	_store()
	await _calls()
	await _age()
	_plumbing()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TypedChat.store_path))
	TypedChat.clear()
	RoomsApi.typed_chat_supported = false
	print("AFTER YOU TYPED CHAT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _store() -> void:
	_check(TypedChat.clean("  hi \n there ") == "hi there" and TypedChat.clean("   ").is_empty() and TypedChat.clean("x".repeat(121)).is_empty(), "Text is trimmed and capped as the server keeps it")
	_check(not TypedChat.absorb(ROOM, {"tier": "friends"}) and not TypedChat.absorb("short", _view([])) and not TypedChat.absorb(ROOM, _view([{"id": 1.0}])) and not TypedChat.absorb(ROOM, _view([], "family")), "A view that is not one keeps nothing")
	_check(TypedChat.cursor(ROOM) == 0 and TypedChat.messages(ROOM).is_empty() and TypedChat.room_tier(ROOM).is_empty(), "A room with nothing held reads empty")
	_check(TypedChat.absorb(ROOM, _view([_message(2, "two"), _message(1, "one", true)])), "A room read's view is kept")
	_check(TypedChat.absorb(ROOM, _view([_message(3, "three")], "strangers", false)) and TypedChat.cursor(ROOM) == 3, "A poll's newer messages join the rest, and the cursor is the newest id")
	var held := TypedChat.messages(ROOM)
	_check(held.map(func(m: Dictionary) -> String: return m.text) == ["one", "two", "three"] and held[0].mine and held[0].id is int, "Messages read oldest first, ids as whole numbers")
	_check(TypedChat.room_tier(ROOM) == "strangers" and not TypedChat.seat_ready(ROOM), "The room's tier and this seat's mark follow the newest view")
	var placed := _message(4, "bubble")
	placed["place"] = {"revision": 7.0, "tick": 90.0}
	_check(TypedChat.absorb(ROOM, _view([placed])) and TypedChat.messages(ROOM)[-1].place.tick == 90.0, "A message's place comes through for its bubble")
	var bad_place := _message(5, "bad")
	bad_place["place"] = {"tick": 3.0}
	_check(not TypedChat.absorb(ROOM, _view([bad_place])), "A place needs its revision")
	TypedChat.hide_local(ROOM, 2)
	_check(TypedChat.messages(ROOM).map(func(m: Dictionary) -> int: return m.id) == [1, 3, 4], "A reported message is hidden on this phone at once")
	var many: Array = []
	for index in range(TypedChat.KEEP + 5): many.append(_message(100 + index, "m%d" % index))
	TypedChat.absorb(ROOM, _view(many.slice(0, 40)))
	TypedChat.absorb(ROOM, _view(many.slice(40)))
	_check(TypedChat.messages(ROOM).size() == TypedChat.KEEP and TypedChat.messages(ROOM)[0].text == "m5", "A room keeps its newest 40")
	TypedChat.forget(ROOM)

func _calls() -> void:
	var api := FakeApi.new()
	var chat := TypedChat.new(api)
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "tier": "friends", "message": _message(9, "hi there", true)}}]
	var sent: Dictionary = await chat.send(ROOM, "  hi   there ")
	var body: Dictionary = api.sent[0].body
	_check(sent.ok and sent.tier == "friends" and api.sent[0].path == "/v2/rooms/%s/chat" % ROOM and body.text == "hi there" and body.client_id.length() == 36 and body.schema_version == 1 and not body.has("place"), "A send posts the cleaned text with a fresh client id")
	_check(TypedChat.messages(ROOM).size() == 1 and TypedChat.seat_ready(ROOM), "A sent message is kept, and the seat counts as a reader")
	# A second tap while the first is on its way is refused here; the first still lands once.
	api.hold = true
	api.replies = [{"ok": false, "status": 0, "code": "no_reply"}]
	chat.send(ROOM, "again")
	var second: Dictionary = await chat.send(ROOM, "again")
	_check(not second.ok and second.code == "request_busy" and api.sent.size() == 2, "A second tap while one is on its way sends nothing")
	api.hold = false
	api.release.emit()
	# A retry keeps its client id.
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "tier": "friends", "message": _message(10, "again", true)}}]
	var retried: Dictionary = await chat.send(ROOM, "again", api.sent[1].body.client_id)
	_check(retried.ok and api.sent[2].body.client_id == api.sent[1].body.client_id, "Sending again after no answer keeps the client id")
	# A refusal keeps its code and the restriction the server named.
	api.replies = [{"ok": false, "status": 403, "code": "chat_restricted", "data": {"error": {"code": "chat_restricted", "retryable": false, "restricted": {"until": 1.8e12, "reason": "filter"}}}}]
	var refused: Dictionary = await chat.send(ROOM, "hello", "", {"revision": 4})
	_check(not refused.ok and refused.code == "chat_restricted" and refused.restricted == {"until": int(1.8e12), "reason": "filter"} and chat.restricted.reason == "filter" and api.sent[-1].body.place == {"revision": 4}, "A refusal says why, with the restriction's reason and end")
	api.replies = [{"ok": false, "status": 403, "code": "chat_quick_only", "data": {"error": {"code": "chat_quick_only", "retryable": false}}}]
	var quick: Dictionary = await chat.send(ROOM, "hello")
	_check(quick.code == "chat_quick_only" and not quick.has("restricted") and chat.restricted.is_empty(), "A refusal with no restriction names none")
	_check((await chat.send("bad", "hi")).code == "invalid_chat_text" and (await chat.send(ROOM, "   ")).code == "invalid_chat_text", "Nothing is sent for a bad room or no text")
	# The friend's line landed just before a send: the send's own id never moves the cursor past it, and the next read brings it.
	TypedChat.forget(ROOM)
	TypedChat.absorb(ROOM, _view([_message(8, "before")]))
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "tier": "friends", "message": _message(10, "mine", true)}}]
	await chat.send(ROOM, "mine")
	_check(TypedChat.cursor(ROOM) == 8 and TypedChat.messages(ROOM).size() == 2, "A send leaves the read cursor where the last read put it")
	TypedChat.absorb(ROOM, _view([_message(9, "theirs"), _message(10, "mine", true)]))
	_check(TypedChat.cursor(ROOM) == 10 and TypedChat.messages(ROOM).map(func(m: Dictionary) -> int: return m.id) == [8, 9, 10], "The next read brings the line that crossed it, each once and in order")
	TypedChat.forget(ROOM)
	# A ready mark goes out once however often it is asked, and a failed one waits before it goes again.
	var asked := api.sent.size()
	api.hold = true
	api.replies = [{"ok": false, "status": 0, "code": "no_reply"}]
	for _i in 100: chat.ready(ROOM)
	_check(api.sent.size() == asked + 1, "A hundred asks while one is on its way send one ready mark")
	api.hold = false
	api.release.emit()
	for _i in 100: await chat.ready(ROOM)
	_check(api.sent.size() == asked + 1 and int(chat._ready_wait[ROOM].until) - Time.get_ticks_msec() > TypedChat.READY_RETRY_MS / 2, "After a failure nothing goes out until the wait is over")
	chat._ready_wait[ROOM].until = 0
	await chat.ready(ROOM)
	chat._ready_wait[ROOM].until = 0
	await chat.ready(ROOM)
	_check(api.sent.size() == asked + 3 and int(chat._ready_wait[ROOM].until) - Time.get_ticks_msec() > TypedChat.READY_RETRY_MS, "Each failure waits longer")
	chat._ready_wait[ROOM].until = 0
	# Ready answers the room's messages; a report hides at once and sends the server's id.
	api.replies = [{"ok": true, "status": 200, "data": _view([_message(11, "from them")], "strangers")}]
	_check((await chat.ready(ROOM)).ok and TypedChat.room_tier(ROOM) == "strangers" and api.sent[-1].path.ends_with("/chat/ready"), "Ready takes in the room's view")
	api.hold = true
	chat.report(ROOM, 11, "harassment")
	_check(TypedChat.messages(ROOM).all(func(m: Dictionary) -> bool: return m.id != 11) and api.sent[-1].body.message_id == 11 and api.sent[-1].body.reason == "harassment", "A report hides the message before the server answers")
	api.hold = false
	api.release.emit()
	_check((await chat.report(ROOM, 11, "bad_name")).code == "invalid_chat_request", "A chat report takes a chat reason")
	TypedChat.forget(ROOM)

func _age() -> void:
	var api := FakeApi.new()
	var chat := TypedChat.new(api)
	_check(TypedChat.local_age() == -1, "No answer on this phone yet")
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "age_set": true, "strangers": false}}]
	var status: Dictionary = await chat.answer_age(2016)
	_check(status.ok and status.age_set and not status.strangers and api.sent[0].body == {"schema_version": 1, "birth_year": 2016} and TypedChat.local_age() == 1, "The answer's side of 13 is kept on this phone")
	var file := FileAccess.get_file_as_string(TypedChat.store_path)
	_check(not file.contains("2016"), "The year is never kept")
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "age_set": true, "strangers": true}}]
	await chat.answer_age(1990)
	_check(TypedChat.local_age() == 1, "A later answer never changes the one kept")
	# A new identity on this phone gets the kept answer, on the same side of 13, with no question.
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "age_set": false, "strangers": false}}, {"ok": true, "status": 200, "data": {"schema_version": 1.0, "age_set": true, "strangers": false}}]
	var restored: Dictionary = await chat.refresh_status()
	var year: int = Time.get_date_dict_from_system(true).year
	_check(restored.ok and restored.age_set and api.sent[-1].path == "/v1/chat/age" and int(api.sent[-1].body.birth_year) > year - 13, "The kept answer goes to an identity with none")
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "age_set": true, "strangers": false, "restricted": {"until": 1.9e12, "reason": "reports"}}}]
	var limited: Dictionary = await chat.refresh_status()
	_check(limited.restricted == {"until": int(1.9e12), "reason": "reports"}, "The status names a restriction's reason and end")
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "age_set": true}}]
	_check((await chat.refresh_status()).code == "unsupported_typed_chat_response", "A status that is not one is refused")
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "age_set": false, "strangers": false, "age_reset": true}}]
	var asked := api.sent.size()
	var reset: Dictionary = await chat.refresh_status()
	_check(reset.ok and not reset.age_set and api.sent.size() == asked + 1 and TypedChat.local_age() == -1, "A support reset drops the kept answer and sends none, so the question is asked again")
	api.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "age_set": true, "strangers": false, "age_reset": true}}]
	_check((await chat.refresh_status()).code == "unsupported_typed_chat_response", "A reset status with an answer is refused")

func _plumbing() -> void:
	var path := "/v2/rooms/" + ROOM
	_check(RoomsApi.capability_headers(HTTPClient.METHOD_GET, "/v2/capabilities").has("X-AfterYou-Typed-Chat: 0"), "The capabilities read says this build reads typed chat")
	RoomsApi.typed_chat_supported = false
	_check(not Array(RoomsApi.capability_headers(HTTPClient.METHOD_GET, path)).any(func(h: String) -> bool: return h.begins_with("X-AfterYou-Typed-Chat")), "No room read asks before the server says so")
	RoomsApi.typed_chat_supported = true
	TypedChat.absorb(ROOM, _view([_message(41, "x")]))
	_check(RoomsApi.capability_headers(HTTPClient.METHOD_GET, path).has("X-AfterYou-Typed-Chat: 41") and RoomsApi.capability_headers(HTTPClient.METHOD_POST, path + "/turns").has("X-AfterYou-Typed-Chat: 41"), "Room reads and turns send the last id held")
	_check(RoomsApi.typed_chat_path(HTTPClient.METHOD_GET, path + "/collection") and not RoomsApi.typed_chat_path(HTTPClient.METHOD_GET, path + "/pairs/p0-0") and not RoomsApi.typed_chat_path(HTTPClient.METHOD_POST, path + "/chat") and not RoomsApi.typed_chat_path(HTTPClient.METHOD_GET, "/v2/rooms/short"), "Only reads, turns and the replay list carry it")
	var api := RoomsApi.new()
	var reply := {"schema_version": 1, "room_id": ROOM, "revision": 3, "typed_chat": _view([_message(42, "new one")])}
	var result: Dictionary = api._result([HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(reply).to_utf8_buffer()], HTTPClient.METHOD_GET, path)
	_check(result.ok and not result.data.has("typed_chat") and TypedChat.cursor(ROOM) == 42, "A reply's typed chat leaves the room and is kept for the room")
	api.free()
	TypedChat.forget(ROOM)
