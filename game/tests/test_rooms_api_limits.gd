extends SceneTree
## Response and pair size caps. The room API keeps 4 MiB for every response but
## the completed replay-transfer download, checked over a local HTTP fixture.
const Api = preload("res://services/rooms_api.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const Transfer = preload("res://services/replay_transfer.gd")
const Registry = preload("res://services/chapter_registry.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const TRANSFER := "/v2/rooms/" + ROOM + "/replay-transfer"
const WHEN := "2026-10-13T00:00:00.000Z"
## backend/src/v2/replay-transfer.ts MAX_REPLAY_ARCHIVE_BYTES and snapshot.ts MAX_ROW_BYTES.
const SERVER_ARCHIVE_BYTES := 16777216
const SERVER_ROW_BYTES := 1572864
var checks := 0
var failures := 0
var api = null

## Records each request's headers instead of sending it.
class HeaderCapture extends "res://services/rooms_api.gd":
	var sent: Array[PackedStringArray] = []
	func _send(_method: int, _path: String, headers: PackedStringArray, _body: String) -> Array:
		sent.append(headers)
		return [HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"registered": true}).to_utf8_buffer()]

## Replies to each request in turn, writing large bodies a slice a frame so the
## client on the same thread keeps reading.
class Server:
	extends Node
	var server := TCPServer.new()
	var port := 0
	var peers: Array = []
	var replies: Array = []
	var paths: Array = []
	func start(low: int) -> bool:
		for candidate in range(low, low + 16):
			if server.listen(candidate, "127.0.0.1") == OK:
				port = candidate
				return true
		return false
	func reply(body: PackedByteArray, extra: String = "") -> void:
		var head := "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\n%sConnection: close\r\n\r\n" % [body.size(), extra]
		replies.append(head.to_utf8_buffer() + body)
	func _process(_delta: float) -> void:
		while server.is_connection_available():
			peers.append({"stream": server.take_connection(), "request": PackedByteArray(), "out": PackedByteArray(), "sent": 0, "ready": false})
		for index in range(peers.size() - 1, -1, -1):
			var peer: Dictionary = peers[index]
			var stream: StreamPeerTCP = peer.stream
			stream.poll()
			if stream.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				peers.remove_at(index)
				continue
			if not peer.ready:
				var size := stream.get_available_bytes()
				if size > 0:
					var received: Array = stream.get_data(size)
					if received[0] == OK: peer.request.append_array(received[1])
				var text: String = peer.request.get_string_from_utf8()
				if text.find("\r\n\r\n") < 0: continue
				paths.append(text.get_slice(" ", 1))
				peer.out = replies.pop_front() if not replies.is_empty() else "HTTP/1.1 500 Internal Server Error\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".to_utf8_buffer()
				peer.ready = true
			while peer.sent < peer.out.size():
				var sent: Array = stream.put_partial_data(peer.out.slice(peer.sent, peer.sent + 262144))
				if sent[0] != OK or sent[1] == 0: break
				peer.sent += sent[1]
	func stop() -> void:
		for peer: Dictionary in peers: peer.stream.disconnect_from_host()
		peers.clear()
		server.stop()

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_json_numbers()
	_foreign_refusals()
	_redo_refusals()
	await _extra_headers()
	_route_caps()
	_pair_caps()
	var server := Server.new()
	root.add_child(server)
	api = Api.new()
	root.add_child(api)
	if server.start(24251):
		api.base_url = "http://127.0.0.1:%d" % server.port
		api.player_id = HOST
		api.device_token = "synthetic-limit-test-only"
		await _http_caps(server)
		await _turn_outlives_its_screen(server)
	else:
		_check(false, "A local-only HTTP fixture can bind a test port")
	await process_frame
	server.stop()
	api.free()
	server.free()
	print("ROOMS API LIMITS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Only an answer with one of the server's codes is a refusal: a firewall's 4xx page reads as no answer at all.
func _foreign_refusals() -> void:
	var client := Api.new()
	for body: String in ["<html><body>Blocked</body></html>", "{\"error\":{\"code\":403}}", "{\"message\":\"denied\"}", ""]:
		var answer: Dictionary = client._result([HTTPRequest.RESULT_SUCCESS, 403, PackedStringArray(), body.to_utf8_buffer()], HTTPClient.METHOD_POST, "/v2/rooms/" + ROOM + "/turns")
		_check(answer.status == 0 and answer.code == Api.NO_CODE and answer.retry_helps and not answer.ok, "A foreign 403 is no refusal: %s (status %d)" % [body, answer.status])
		_check(not Coordinator.refused_for_good(answer.status, answer.code), "Its turn goes again")
	for status: int in [408, 429]:
		var busy: Dictionary = client._result([HTTPRequest.RESULT_SUCCESS, status, PackedStringArray(["Retry-After: 60"]), "<html></html>".to_utf8_buffer()], HTTPClient.METHOD_POST, "/v2/rooms/" + ROOM + "/turns")
		_check(busy.status == status and busy.retry_helps and not Coordinator.refused_for_good(busy.status, busy.code), "A page's %d keeps its number for back-off (%d)" % [status, busy.status])
	var refused: Dictionary = client._result([HTTPRequest.RESULT_SUCCESS, 403, PackedStringArray(), "{\"error\":{\"code\":\"player_blocked\",\"retryable\":false}}".to_utf8_buffer()])
	_check(refused.status == 403 and refused.code == "player_blocked", "The server's own refusal stands")
	client.free()

## Every number in a parsed reply is a float; json_int reads whole ones back.
func _json_numbers() -> void:
	var parsed: Variant = JSON.parse_string('{"v":2,"e":4,"half":2.5,"big":1e300,"s":"2"}')
	_check(parsed.v is float and not (parsed.v in [1,2]),"Godot parses JSON numbers as floats")
	_check(Api.json_int(parsed.v) == 2 and Api.json_int(parsed.v) in [1,2] and str(Api.json_int(parsed.e)) == "4","json_int reads a parsed whole number as an int")
	_check(Api.json_int(parsed.half) == -1 and Api.json_int(parsed.big) == -1 and Api.json_int(parsed.s) == -1 and Api.json_int(null, 0) == 0,"json_int refuses fractions, huge values, strings and null")
	_check(Api.json_int(7) == 7,"json_int keeps a real int")
	# Only this build's hosting-event reads and push registrations say it reads hosting events.
	for path: String in ["/v1/social/inbox","/v1/notifications/registration"]:
		_check(Api.capability_headers(HTTPClient.METHOD_GET if path.ends_with("inbox") else HTTPClient.METHOD_POST,path).has("X-AfterYou-Friend-Events: 2"),"The client advertises hosting events on "+path)
	var inbox_headers := Api.capability_headers(HTTPClient.METHOD_GET,"/v1/room-inbox")
	_check(inbox_headers.has("X-AfterYou-Room-Inbox: 3") and inbox_headers.has("X-AfterYou-Room-Leave: 1") and inbox_headers.has("X-AfterYou-Room-Redo: 1") and inbox_headers.has("X-AfterYou-Duel-Invites: 1") and inbox_headers.has("X-AfterYou-Friend-Requests: 1") and inbox_headers.has("X-AfterYou-Redo-Extras: 1") and inbox_headers.has("X-AfterYou-Open-Turns: 1") and inbox_headers.has("X-AfterYou-Room-Hard: 1") and inbox_headers.has("X-AfterYou-Room-Duel: 1"),"The inbox asks for closed rooms, finished rooms a friend left, redo and start over requests, duel party invites, the friend request count, open turns, Hard rooms and duel rooms")
	_check(not Api.capability_headers(HTTPClient.METHOD_GET,"/v1/friends").has("X-AfterYou-Friend-Events: 2") and Api.capability_headers(HTTPClient.METHOD_GET,"/v1/friends").has("X-AfterYou-Friends: 2"),"Other requests keep their own headers")
	_check(Api.capability_headers(HTTPClient.METHOD_GET,"/v2/capabilities") == PackedStringArray(["Content-Type: application/json","X-AfterYou-Room-Level: 2","X-AfterYou-Live: 1","X-AfterYou-Turn-Tries: 1","X-AfterYou-End-Reactions: 1","X-AfterYou-Display-Names: 1","X-AfterYou-Run-Reactions: 1","X-AfterYou-Face-Packs: 2","X-AfterYou-Leaderboards: 1","X-AfterYou-Duels: 1","X-AfterYou-Queue: 1","X-AfterYou-Run-Export: 1","X-AfterYou-Hard-Mode: 1","X-AfterYou-Pollen: 1","X-AfterYou-Looks: 1","X-AfterYou-Poll-Redo: 1","X-AfterYou-Redo-Extras: 1","X-AfterYou-Usernames: 1","X-AfterYou-Packed-Recordings: 1","X-AfterYou-Chat: 1","X-AfterYou-Ability-Set: 2","X-AfterYou-Typed-Chat: 0","X-AfterYou-Compressed: 1","X-AfterYou-Client: "+ProjectSettings.get_setting("application/config/version")+" dev"]),"Room-level, live, try-count, reaction, display name, run reaction, face pack, leaderboard, duels, run export, hard mode, Pollen, looks, poll redo, redo extras, usernames, packed recordings, chat, ability set, typed chat and compressed rooms headers are as sent, and the build names itself last")

## Only a redo ask or agreement says this build reads turn_not_replayable, and the code has its own line.
func _redo_refusals() -> void:
	var header := "X-AfterYou-Redo-Refusals: 1"
	for path: String in ["/v2/rooms/a/redo","/v2/rooms/a/fork"]:
		_check(Api.capability_headers(HTTPClient.METHOD_POST,path).has(header),"The redo refusals are named on "+path)
	_check(not Api.capability_headers(HTTPClient.METHOD_GET,"/v2/rooms/a/redo").has(header) and not Api.capability_headers(HTTPClient.METHOD_POST,"/v2/rooms/a/turns").has(header),"No other request names them")
	_check(Api.error_message("turn_not_replayable",HTTPClient.METHOD_POST,"/v2/rooms/a/redo",409) == "That turn can't be played again.","A turn that cannot be played again says so")

## The iOS registration adds its headers after the capability ones; every other request is unchanged.
func _extra_headers() -> void:
	var capture := HeaderCapture.new()
	root.add_child(capture)
	capture.base_url = "https://headers.synthetic.invalid"
	var path := "/v1/notifications/registration"
	var extra := PackedStringArray(["X-AfterYou-Platform: ios","X-AfterYou-Push-Categories: turns"])
	await capture.request_json(HTTPClient.METHOD_POST,path,{})
	await capture.request_json_with_headers(HTTPClient.METHOD_POST,path,{},extra)
	var base := Api.capability_headers(HTTPClient.METHOD_POST,path)
	_check(capture.sent.size() == 2 and capture.sent[0] == base,"A plain request sends only the capability headers")
	_check(capture.sent[1] == base + extra,"Extra headers follow the capability headers unchanged")
	capture.free()

func _route_caps() -> void:
	_check(Api.MAX_RESPONSE_BYTES == 4194304, "Room API responses keep their 4 MiB cap")
	_check(Transfer.MAX_ARCHIVE_BYTES == SERVER_ARCHIVE_BYTES and Api.MAX_REPLAY_TRANSFER_RESPONSE_BYTES == SERVER_ARCHIVE_BYTES + 65536, "The replay-transfer download may carry the server's whole 16 MiB archive and 64 KiB more")
	var envelope := _widest_envelope()
	_check(envelope * 3 <= 65536 * 2, "...and the widest manifest around it takes under two thirds of that 64 KiB: %d bytes" % envelope)
	_check(Api.response_limit(HTTPClient.METHOD_GET, TRANSFER) == Api.MAX_REPLAY_TRANSFER_RESPONSE_BYTES, "Only the completed replay-transfer download reads past 4 MiB")
	var others := [[HTTPClient.METHOD_GET, TRANSFER + "/manifest"], [HTTPClient.METHOD_GET, TRANSFER + "/operations/" + "k".repeat(32)], [HTTPClient.METHOD_POST, TRANSFER + "/ack"],
		[HTTPClient.METHOD_POST, TRANSFER + "/restore"], [HTTPClient.METHOD_POST, TRANSFER], [HTTPClient.METHOD_DELETE, TRANSFER], [HTTPClient.METHOD_GET, "/v2/rooms/" + ROOM],
		[HTTPClient.METHOD_GET, "/v2/rooms/" + ROOM + "/pairs/p6-1"], [HTTPClient.METHOD_GET, "/v2/rooms/" + ROOM.left(21) + "/replay-transfer"], [HTTPClient.METHOD_GET, TRANSFER + "/"],
		[HTTPClient.METHOD_GET, TRANSFER + "?archive=1"], [HTTPClient.METHOD_GET, "/v2/campaigns/" + ROOM + TRANSFER], [HTTPClient.METHOD_GET, "/v1/rooms/" + ROOM + "/replay-transfer"]]
	for item: Array in others:
		_check(Api.response_limit(item[0], item[1]) == Api.MAX_RESPONSE_BYTES, "Every other call keeps 4 MiB: %d %s" % item)

func _pair_caps() -> void:
	_check(Coordinator.MAX_PAIR_BYTES == 2097152 and Coordinator.MAX_PAIR_NODES == 220000, "A fetched pair is capped at 2 MiB and 220k values")
	_check(Coordinator.MAX_PAIR_BYTES >= SERVER_ROW_BYTES, "A fetched pair fits anything one server pairs row can hold")
	var heavy := _sized(Coordinator.MAX_PAIR_BYTES)
	_check(JSON.stringify(heavy).to_utf8_buffer().size() == Coordinator.MAX_PAIR_BYTES and Coordinator._pair_bounded(heavy), "A pair of exactly 2 MiB fits")
	heavy.padding[-1] += "x"
	_check(not Coordinator._pair_bounded(heavy), "One byte more is refused")
	var wide: Array = []
	wide.resize(Coordinator.MAX_PAIR_NODES - 1)
	_check(Coordinator._pair_bounded(wide), "A pair of exactly 220k values fits")
	wide.append(null)
	_check(not Coordinator._pair_bounded(wide), "One value more is refused")

func _http_caps(server: Server) -> void:
	var ordinary := "/v2/rooms/" + ROOM
	await _settle()
	server.reply(_body(Api.MAX_RESPONSE_BYTES))
	var at_cap: Dictionary = await api.request_json(HTTPClient.METHOD_GET, ordinary)
	_check(at_cap.ok and str(at_cap.data.get("p", "")).length() == Api.MAX_RESPONSE_BYTES - 8, "An ordinary response of exactly 4 MiB is read")
	server.reply(_body(Api.MAX_RESPONSE_BYTES + 1))
	var over: Dictionary = await api.request_json(HTTPClient.METHOD_GET, ordinary)
	_check(not over.ok and over.data.is_empty() and not api._queue.busy(), "An ordinary response one byte over 4 MiB is still refused")
	# The server's responses may be compressed; the cap counts the body inflated.
	server.reply(_body(Api.MAX_RESPONSE_BYTES).compress(FileAccess.COMPRESSION_GZIP), "Content-Encoding: gzip\r\n")
	var zipped: Dictionary = await api.request_json(HTTPClient.METHOD_GET, ordinary)
	_check(zipped.ok and str(zipped.data.get("p", "")).length() == Api.MAX_RESPONSE_BYTES - 8, "A compressed response that inflates to exactly 4 MiB is read")
	var packed := _body(Api.MAX_RESPONSE_BYTES + 1).compress(FileAccess.COMPRESSION_GZIP)
	server.reply(packed, "Content-Encoding: gzip\r\n")
	var zipped_over: Dictionary = await api.request_json(HTTPClient.METHOD_GET, ordinary)
	_check(packed.size() < 65536 and not zipped_over.ok and zipped_over.data.is_empty(), "...and one inflating to a byte more is refused, though only %d bytes travel" % packed.size())
	server.reply(_body(Api.MAX_REPLAY_TRANSFER_RESPONSE_BYTES))
	var transfer_cap: Dictionary = await api.request_json(HTTPClient.METHOD_GET, TRANSFER)
	_check(transfer_cap.ok and str(transfer_cap.data.get("p", "")).length() == Api.MAX_REPLAY_TRANSFER_RESPONSE_BYTES - 8, "The replay-transfer download reads exactly its own cap")
	server.reply(_body(Api.MAX_REPLAY_TRANSFER_RESPONSE_BYTES + 1))
	var transfer_over: Dictionary = await api.request_json(HTTPClient.METHOD_GET, TRANSFER)
	_check(not transfer_over.ok and transfer_over.data.is_empty() and not api._queue.busy(), "...and refuses one byte more")
	server.reply(_body(Api.MAX_RESPONSE_BYTES + 1))
	var manifest: Dictionary = await api.request_json(HTTPClient.METHOD_GET, TRANSFER + "/manifest")
	_check(not manifest.ok and server.paths.size() == 7 and server.paths[-1] == TRANSFER + "/manifest", "The manifest read beside it keeps 4 MiB")

## A solo level replaces the whole screen: a turn already on its way still arrives, a read goes with the screen.
func _turn_outlives_its_screen(server: Server) -> void:
	var before := server.paths.size()
	var leaving := Api.new()
	root.add_child(leaving)
	leaving.base_url = api.base_url
	leaving.request_json(HTTPClient.METHOD_POST, "/v2/rooms/" + ROOM + "/turns", {"idempotency_key": "synthetic"})
	leaving.request_json(HTTPClient.METHOD_GET, "/v2/capabilities")
	leaving.free()
	var carried := func() -> bool: return root.get_children().any(func(node: Node) -> bool: return node is HTTPRequest)
	_check(carried.call(), "The turn goes on without its screen")
	server.reply(_body(16))
	var deadline := Time.get_ticks_msec() + 15000
	while carried.call() and Time.get_ticks_msec() < deadline: await process_frame
	_check(server.paths.slice(before) == ["/v2/rooms/" + ROOM + "/turns"] and not carried.call(), "It arrives, alone, and leaves nothing behind (%s)" % [server.paths.slice(before)])

## A request timer started at the end of a long frame would see that frame's
## whole time at once; let two short frames pass first.
func _settle() -> void:
	await process_frame
	await process_frame

## The widest manifest the server can send, with its transfer fields and no archive.
func _widest_envelope() -> int:
	var hash := "f".repeat(64)
	var largest := 9007199254740991
	var turns: Array = []
	for index in range(128): turns.append({"turn_id": "t31-1-b", "player_id": HOST, "accepted_revision": largest, "recording_hash": hash})
	var pairs: Array = []
	for index in range(64): pairs.append({"pair_id": "p31-1", "branch": 31, "stage_index": 1, "a_hash": hash, "b_hash": hash, "checkpoint_hash": hash})
	var level := Registry.descriptor("turn-of-the-tide@3")
	var room := {"schema_version": 2, "room_id": ROOM, "revision": largest, "branch": 31, "stage_index": 2, "level_id": level.level_id, "level_version": level.level_version, "definition_hash": hash,
		"host_id": HOST, "guest_id": GUEST, "checkpoint_hash": hash, "a_turn_id": null, "completed_pair_ids": ["p31-0", "p31-1"], "invite_expires_at": WHEN, "created_at": WHEN, "updated_at": WHEN, "simulation_version": largest}
	var manifest := {"schema_version": 1, "epoch": largest, "archive_hash": hash, "room": room, "turns": turns, "pairs": pairs}
	return JSON.stringify({"schema_version": 1, "manifest": manifest, "acked_player_ids": [HOST, GUEST], "transferred": true, "archive": null}).to_utf8_buffer().size()

## {"p":"xx…"}, exactly `size` bytes.
static func _body(size: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(size)
	bytes.fill(120)
	var head := "{\"p\":\"".to_utf8_buffer()
	for index in range(head.size()): bytes[index] = head[index]
	bytes[size - 2] = 34
	bytes[size - 1] = 125
	return bytes

## {"padding":["xx…",…]}, exactly `size` bytes, every string short of the 512 limit.
static func _sized(size: int) -> Dictionary:
	var strings: Array = []
	# 14 bytes around the array; each string adds its length, two quotes and a comma (one fewer comma overall).
	var left := size - 14 + 1
	while left > 0:
		var length := 500
		if left <= 503: length = left - 3
		elif left - 503 < 3: length = 495
		strings.append("x".repeat(length))
		left -= length + 3
	return {"padding": strings}

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
