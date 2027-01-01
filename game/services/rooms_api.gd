extends Node
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ClientIdentity = preload("res://services/client_identity.gd")
const RequestQueue = preload("res://services/request_queue.gd")
const Typed = preload("res://services/typed_values.gd")
const DisplayNames = preload("res://services/display_names.gd")
const Usernames = preload("res://services/usernames.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Items = preload("res://services/items.gd")
const TurnLooks = preload("res://services/turn_looks.gd")
const BlobCodec = preload("res://services/blob_codec.gd")
## One bounded request at a time, in the order asked (services/request_queue.gd).
## Callers retain draft/idempotency state.
const MAX_RESPONSE_BYTES := 4194304
## The completed replay-transfer download carries its whole archive inline: at
## most the server's MAX_REPLAY_ARCHIVE_BYTES (16 MiB) plus a manifest of about
## 42 KB at its widest. Every other response keeps the 4 MiB cap.
const MAX_REPLAY_TRANSFER_RESPONSE_BYTES := 16 * 1024 * 1024 + 65536
## One room attempt as the server sends it: an encoding byte and at most 4 MiB.
const MAX_HISTORY_RESPONSE_BYTES := 4 * 1024 * 1024 + 65536
## True once this phone has shown it can keep room attempts durably and byte for
## byte (the history store's startup check). Every /v2 request then says so, and
## only then may the server let a room's finished attempts leave it.
static var history_supported := false
const END_REACTIONS_HEADER := "X-AfterYou-End-Reactions: 1"
const PUBLIC_DUELS_SAFETY_HEADER := "X-AfterYou-Public-Duels: 1"
const RUN_REACTIONS_HEADER := "X-AfterYou-Run-Reactions: 1"
## Version 2: this build draws every face, the single faces too (backend
## src/v2/end-reactions.ts); a server answers the version it serves.
const FACE_PACKS_HEADER := "X-AfterYou-Face-Packs: 2"
## This build draws each player's look (backend src/pollen/looks-routes.ts).
const LOOKS_HEADER := "X-AfterYou-Looks: 1"
## Its value is the player's own (services/personality.gd), from `personality_source`.
const PERSONALITY_HEADER := "X-AfterYou-Personality"
## Compressed rooms (backend src/v2/turn-wire.ts): once the capabilities say
## compressed_rooms_version 1, turns go as the deflated blob of their JSON
## (blob_codec.gd) with its length and SHA-256, and room reads, turn replies,
## operation reads and pair reads come back the same way. Errors stay JSON. A
## server that refuses the blob (415 json_required, an older server) gets the
## very same turn again as JSON, and this build sends JSON from then on.
const COMPRESSED_HEADER := "X-AfterYou-Compressed: 1"
const ROOM_NEXT_HEADER := "x-afteryou-room-next"
const ROOM_PAGE_HEADER := "X-AfterYou-Room-Page"
const BODY_LENGTH_HEADER := "x-afteryou-body-length"
const BODY_DIGEST_HEADER := "x-afteryou-body-digest"
## This build draws a friend's saved picture (presentation/kit/outfit_picture.gd): friends rows carry
## each friend's worn look (`outfit`: {h, ids}) only when it asks (backend friends-routes.ts).
const OUTFITS_HEADER := "X-AfterYou-Outfits: 1"
const POLLEN_HEADER := "x-afteryou-pollen"
## The most JSON one compressed reply may hold once inflated.
const MAX_COMPRESSED_REPLY_BYTES := 32 * 1024 * 1024
static var compressed_supported := false
## Packed recordings (backend src/v2/packed-rooms.ts, core/v2/recording_codec.gd):
## this build reads them, so it says so to the capabilities and, once they say
## packed_recordings_version 1, to every room request. A room both members made
## or joined that way says `packed_recordings` beside its replies.
const PACKED_HEADER := "X-AfterYou-Packed-Recordings: 1"
static var packed_supported := false
## Quick chat (backend src/v2/chat-rooms.ts, core/physical/chat_lines.gd): this build reads and sends lines, so it says so to the
## capabilities and, once they say chat_version 1, to every room request and the room list. A room both members made or joined
## that way says `chat_room` beside its replies, and its list entries and room reads carry the friend's line.
const CHAT_HEADER := "X-AfterYou-Chat: 1"
static var chat_supported := false
## The second set of abilities (backend src/v2/ability-rooms.ts, services/ability_catalog.gd BACK_ITEMS): a build that plays
## them says so on every room request, whatever the server's flag says, so a room that already plays them keeps going when it
## turns off. A room both members made or joined that way says `ability_set` beside its replies; every other room, and every
## older server, says nothing and plays without them.
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const ABILITY_SET_HEADER := "X-AfterYou-Ability-Set: %d" % AbilityCatalog.BACK_ITEMS_SET
## Typed chat (backend src/typed-chat-routes.ts, services/typed_chat.gd): this build reads it, so it says so to the
## capabilities and, once they say typed_chat_version 1, sends the last message id it holds with each room read and
## turn, and hands the `typed_chat` beside the reply to TypedChat.
const TypedChat = preload("res://services/typed_chat.gd")
const TypedChatKeep = preload("res://services/typed_chat_keep.gd")
## The code of a reply that carries none of the server's own.
const NO_CODE := "connection_interrupted"
static var typed_chat_supported := false
var base_url := ""
var player_id := ""
var device_token := ""
var _queue := RequestQueue.new()
## Big downloads (a room attempt, a replay transfer) wait in their own lane, so a slow one never
## holds a tap or a refresh in the main queue. Writes and every other read stay in the main queue.
var _downloads := RequestQueue.new()
## What is sent to a room, and the lookup of whether it arrived, waits in that room's own lane (room id ->
## RequestQueue): neither holds a tap or another room's turn when slow.
var _rooms: Dictionary = {}
## Main's API tells the app whether the server is reached (services/connectivity.gd); others say nothing.
var connectivity: RefCounted = null
## A request came back 426 client_update_required (a route that refuses this build).
signal update_required
## A write came back 403 platform_required (backend platform-gate.ts): the platform service checks again.
signal platform_required

## () -> String: the player's own personality as it is now (Main); unset sends none.
var personality_source: Callable

func configured() -> bool:
	return base_url.begins_with("https://") or (OS.has_feature("debug") and base_url.begins_with("http://127.0.0.1:"))

## Every request takes its turn in the one queue. `still`, when given, is the
## caller's check of its own screen or state: a request whose turn comes after
## it fails is skipped with "request_cancelled".
func request_json(method: int, path: String, body: Dictionary={}, still: Callable = Callable()) -> Dictionary:
	return await _request_json(method,path,body,PackedStringArray(),still)

## One request with extra headers after the capability ones (the iOS registration's platform headers).
func request_json_with_headers(method: int, path: String, body: Dictionary, extra: PackedStringArray, still: Callable = Callable()) -> Dictionary:
	return await _request_json(method,path,body,extra,still)

## A room's read that no screen asked for (services/unsent_turns.gd): in a lane of its own, so a
## slow one holds neither a tap nor what the room itself sends.
func read_room_quietly(room_id: String, still: Callable = Callable()) -> Dictionary:
	return await _request_json(HTTPClient.METHOD_GET,"/v2/rooms/"+room_id,{},PackedStringArray(),still,_room_lane("read "+room_id))

func _request_json(method: int, path: String, body: Dictionary, extra: PackedStringArray, still: Callable, lane: RequestQueue = null) -> Dictionary:
	if not configured():
		return {"ok":false,"status":0,"error":PlayerCopy.ROOMS_API_12A6D5364AAB}
	var headers := capability_headers(method,path)
	headers.append_array(extra)
	_append_personality(headers,method,path)
	_append_credentials(headers)
	# Who asked, for what is kept under their name from the reply.
	var asker := player_id
	var payload := "" if method==HTTPClient.METHOD_GET else JSON.stringify(body)
	if compressed_supported and compressed_turn_path(method,path):
		return await _lane(method,path,false).run(func() -> Dictionary: return await _compressed_turn(path,headers,payload,asker),
			_refused.bind(method,path),_same_identity(still),"")
	if lane == null: lane = _lane(method,path,false)
	return await lane.run(func() -> Dictionary: return _result(await _send(method,path,headers,payload),method,path,asker),
		_refused.bind(method,path),_same_identity(still),_read_key(method,path,headers))

## A turn sent as the blob of its JSON. The idempotency key's request hash
## covers the JSON, so a resend as JSON is the same request.
func _compressed_turn(path: String, headers: PackedStringArray, payload: String, asker: String = "") -> Dictionary:
	var bytes := payload.to_utf8_buffer()
	var blob_headers := headers.duplicate()
	blob_headers[0] = "Content-Type: application/octet-stream"
	blob_headers.append("X-AfterYou-Body-Length: %d" % bytes.size())
	blob_headers.append("X-AfterYou-Body-Digest: " + BlobCodec.digest(bytes))
	var result := _result(await _send_raw(HTTPClient.METHOD_POST,path,blob_headers,BlobCodec.encode(bytes)),HTTPClient.METHOD_POST,path,asker)
	if int(result.get("status",0)) != 415 or result.get("code") != "json_required": return result
	compressed_supported = false
	var plain := headers.duplicate()
	plain.erase(COMPRESSED_HEADER)
	return _result(await _send(HTTPClient.METHOD_POST,path,plain,payload),HTTPClient.METHOD_POST,path,asker)

## One request whose body and reply are bytes (room attempts), never parsed as JSON
## when they succeed. Same headers, queue and error shape as the JSON path.
func request_raw(method: int, path: String, body: PackedByteArray = PackedByteArray(), still: Callable = Callable()) -> Dictionary:
	if not configured():
		return {"ok":false,"status":0,"error":PlayerCopy.ROOMS_API_12A6D5364AAB}
	var headers := capability_headers(method,path)
	if method != HTTPClient.METHOD_GET: headers[0] = "Content-Type: application/octet-stream"
	_append_credentials(headers)
	return await _lane(method,path,true).run(func() -> Dictionary: return _raw_result(method,path,await _send_raw(method,path,headers,body)),
		_refused.bind(method,path),_same_identity(still),_read_key(method,path,headers,"raw"))

## A screen that closed releases its waiting requests (RequestQueue.drop_unwanted).
func drop_unwanted_requests() -> void:
	_queue.drop_unwanted()
	_downloads.drop_unwanted()
	for lane: RequestQueue in _rooms.values(): lane.drop_unwanted()

## The lane a request waits in: reads of bytes and of a replay transfer take the download lane, a sent
## turn or fork and the read of its receipt their room's.
func _lane(method: int, path: String, raw: bool) -> RequestQueue:
	if method == HTTPClient.METHOD_GET and (raw or RegEx.create_from_string("^/v2/rooms/[A-Za-z0-9_-]{22}/replay-transfer$").search(path) != null): return _downloads
	return _room_lane(path.get_slice("/",3)) if _sent_to_room(method,path) or _looks_up_sent(method,path) else _queue

static func _sent_to_room(method: int, path: String) -> bool:
	return method == HTTPClient.METHOD_POST and RegEx.create_from_string("^/v2/rooms/[A-Za-z0-9_-]{22}/(turns|fork)$").search(path) != null

## The read of whether a turn or fork already sent arrived.
static func _looks_up_sent(method: int, path: String) -> bool:
	return method == HTTPClient.METHOD_GET and RegEx.create_from_string("^/v2/rooms/[A-Za-z0-9_-]{22}/operations/[A-Za-z0-9_-]{1,80}$").search(path) != null

func _room_lane(room_id: String) -> RequestQueue:
	# A lane with nothing out or waiting is dropped, so rooms already left keep none.
	for other: String in _rooms.keys():
		if other != room_id and not _rooms[other].busy(): _rooms.erase(other)
	if not _rooms.has(room_id): _rooms[room_id] = RequestQueue.new()
	return _rooms[room_id]

## Whether anything sent to a room is out or waiting. For tests and diagnostics only.
func rooms_busy() -> bool:
	return _rooms.values().any(func(lane: RequestQueue) -> bool: return lane.busy())

## The player's own personality rides the room requests the server keeps it from (create, join, a turn) and answers
## with the partner's (a room's read, a turn): backend member-personality.ts. Room reads, turns and the wallet read also
## keep it for the player's profile.
func _append_personality(headers: PackedStringArray, method: int, path: String) -> void:
	if personality_source.is_valid() and personality_path(method, path): headers.append(PERSONALITY_HEADER + ": " + str(personality_source.call()))

static func personality_path(method: int, path: String) -> bool:
	if path == "/v2/rooms" or path == "/v2/rooms/join": return method == HTTPClient.METHOD_POST
	# The duel lobby: the server keeps it for the duel partner, whose duel room names nobody until they join.
	if path in ["/v1/pollen", "/v1/duels"]: return method == HTTPClient.METHOD_GET
	return path.begins_with("/v2/rooms/") and end_reaction_path(method, path)

## Credentials are read when the request is asked for, never when its turn comes.
func _append_credentials(headers: PackedStringArray) -> void:
	if not device_token.is_empty():
		headers.append("Authorization: Bearer "+device_token)
		headers.append("X-Player-Id: "+player_id)

## A request asked for under one identity never goes out under another: a
## recovery, deletion or new identity while it waits skips it.
func _same_identity(still: Callable) -> Callable:
	var asked_player := player_id
	var asked_token := device_token
	return func() -> bool: return player_id == asked_player and device_token == asked_token and (still.is_null() or (still.is_valid() and still.call()))

## Reads that would send the very same request share one turn; writes never do.
static func _read_key(method: int, path: String, headers: PackedStringArray, kind: String = "json") -> String:
	if method != HTTPClient.METHOD_GET: return ""
	return kind+" "+path+"\n"+"\n".join(headers)

static func _refused(code: String, method: int = HTTPClient.METHOD_GET, path: String = "") -> Dictionary:
	var full := code == RequestQueue.FULL
	return {"ok":false,"status":0,"code":code,"cancelled":code == RequestQueue.CANCELLED,"retryable":true,"retry_helps":true,"retry_after_ms":0,
		"error":PlayerCopy.ROOMS_API_DA75E6F7A674 if full else for_route(PlayerCopy.ROOMS_API_7795AD99E31E,method,path)}

func _raw_result(method: int, path: String, response: Array) -> Dictionary:
	# A completed binary read is the bytes as they came: no text conversion, inflating or JSON parsing.
	if not response.is_empty() and method == HTTPClient.METHOD_GET and response[0]==HTTPRequest.RESULT_SUCCESS and int(response[1])>=200 and int(response[1])<300:
		if connectivity != null: connectivity.note_response(response)
		return {"ok":true,"status":int(response[1]),"data":{},"error":"","code":"","retry_after_ms":0,"retry_helps":false,"retryable":true,"bytes":response[3]}
	var result := _result(response,method,path)
	if not response.is_empty():
		var status := int(response[1])
		result["bytes"] = response[3] if response[0]==HTTPRequest.RESULT_SUCCESS and status >= 200 and status < 300 else PackedByteArray()
		if response[0]==HTTPRequest.RESULT_SUCCESS and status>=200 and status<300 and method == HTTPClient.METHOD_GET: result["ok"] = true
	return result

func _result(response: Array, method: int = HTTPClient.METHOD_GET, path: String = "", asker: String = "") -> Dictionary:
	if connectivity != null: connectivity.note_response(response)
	if response.is_empty():
		return {"ok":false,"status":0,"error":for_route(PlayerCopy.ROOMS_API_7795AD99E31E,method,path)}
	var parser := JSON.new()
	var parsed: Variant=parser.data if parser.parse(_reply_text(response))==OK else null
	var payload: Dictionary=parsed if parsed is Dictionary else {}
	var status := int(response[1])
	var pollen_line := header_value(response[2],POLLEN_HEADER)
	if not pollen_line.is_empty() and parsed is Dictionary and not payload.has("pollen"):
		var pollen: Variant = JSON.parse_string(pollen_line)
		if pollen is Dictionary: payload["pollen"] = pollen
	var server_error: Variant=payload.get("error",{})
	var said: Variant = server_error.get("code") if server_error is Dictionary else null
	var code: String = said if said is String and not said.is_empty() else NO_CODE
	# Only an answer carrying one of our codes is the server refusing. A 4xx page of a firewall's or proxy's own says
	# nothing about what was asked: it reads as no answer, so every caller tries again as after a lost connection.
	# A timeout and a rate limit keep their number: neither refuses for good, and callers back off on it.
	if code == NO_CODE and status >= 400 and status < 500 and status not in [408, 429]: status = 0
	# A route refusing this build as too old: the app asks /v1/app-status again.
	if status==426 and code=="client_update_required": update_required.emit()
	if status==403 and code=="platform_required": platform_required.emit()
	var wait_ms := retry_after_ms(response[2])
	var body_seconds: Variant = server_error.get("retry_after_seconds") if server_error is Dictionary else null
	if (body_seconds is int or body_seconds is float) and body_seconds > 0: wait_ms = clampi(int(body_seconds),1,86400)*1000
	var next_page := header_value(response[2],ROOM_NEXT_HEADER)
	var result := {"ok":response[0]==HTTPRequest.RESULT_SUCCESS and status>=200 and status<300 and parsed is Dictionary,"status":status,"data":payload,"error":error_message(code,method,path,status,wait_ms),"code":code,"retry_after_ms":wait_ms,"retry_helps":retry_helps(code,status),"retryable":bool(server_error.get("retryable",true)) if server_error is Dictionary else true}
	# The room inbox says where its next page starts, when one follows (backend room-index.ts).
	if next_page.is_valid_int() and int(next_page) > 0: result["room_next"] = int(next_page)
	# A room's end reactions ride beside its read or turn reply. They leave the
	# reply here, so the room that is checked and kept is exactly what it was.
	if payload.has("end_reactions"):
		result["end_reactions"] = payload["end_reactions"]
		payload.erase("end_reactions")
	# So do the friend's reactions made during a run (services/run_reaction_store.gd).
	if payload.has("run_reactions"):
		result["run_reactions"] = payload["run_reactions"]
		payload.erase("run_reactions")
	# So does the room partner's display name (services/display_names.gd).
	if payload.has("partner_name"):
		result["partner_name"] = payload["partner_name"]
		payload.erase("partner_name")
	# So does how the room partner's pip talks (services/personality.gd): one of its LIST, or null.
	if payload.has("partner_personality"):
		result["partner_personality"] = payload["partner_personality"]
		payload.erase("partner_personality")
	# So does a turn's Pollen credit (services/pollen_wallet.gd).
	if payload.has("pollen"):
		result["pollen"] = payload["pollen"]
		payload.erase("pollen")
	# So do looks: the partner's look for the room (the coordinator's looks sink),
	# and turns' own looks, kept here for every reply that carries them, room
	# reads, turn replies and replay transfers alike (services/turn_looks.gd).
	if payload.has("partner_look"):
		result["partner_look"] = payload["partner_look"]
		payload.erase("partner_look")
	if payload.has("turn_looks"):
		if result.ok: TurnLooks.shared().note_turns(payload["turn_looks"])
		payload.erase("turn_looks")
	# So does a packed room's word that both members read packed turns.
	if payload.has("packed_recordings"):
		result["packed_recordings"] = Typed.equal(payload["packed_recordings"], true)
		payload.erase("packed_recordings")
	# So does a chat room's word that both members read quick chat.
	if payload.has("chat_room"):
		result["chat_room"] = Typed.equal(payload["chat_room"], true)
		payload.erase("chat_room")
	# So does the set of abilities both members' apps play.
	if payload.has("ability_set"):
		result["ability_set"] = payload["ability_set"]
		payload.erase("ability_set")
	# So does typed chat, kept per room (services/typed_chat.gd).
	if payload.has("typed_chat"):
		if result.ok and typed_chat_path(method, path): TypedChat.absorb(path.get_slice("/", 3), payload["typed_chat"], asker)
		payload.erase("typed_chat")
	# Which turn each revision made, so a replay can place the kept lines.
	if typed_chat_supported and result.ok and typed_chat_path(method, path): TypedChatKeep.note_reply(asker, path.get_slice("/", 3), payload)
	# So does a poll's redo state (X-AfterYou-Poll-Redo); redo_client.gd checks it.
	if payload.has("redo") and payload.has("revision"):
		result["redo"] = payload["redo"]
		payload.erase("redo")
	return result

## A reply's JSON text: the body as it came, or, for a compressed reply, the
## JSON its blob holds when its length and SHA-256 match (else empty, which
## reads as a broken reply).
static func _reply_text(response: Array) -> String:
	var length := header_value(response[2],BODY_LENGTH_HEADER)
	if length.is_empty(): return response[3].get_string_from_utf8()
	if not length.is_valid_int(): return ""
	return BlobCodec.verified(response[3],int(length),header_value(response[2],BODY_DIGEST_HEADER),MAX_COMPRESSED_REPLY_BYTES).get_string_from_utf8()

static func header_value(headers: PackedStringArray, name: String) -> String:
	for header: String in headers:
		if header.get_slice(":",0).strip_edges().to_lower()==name: return header.substr(header.find(":")+1).strip_edges()
	return ""

## The turn post that goes compressed.
static func compressed_turn_path(method: int, path: String) -> bool:
	return method == HTTPClient.METHOD_POST and RegEx.create_from_string("^/v2/rooms/[A-Za-z0-9_-]{22}/turns$").search(path) != null

## The requests whose replies may come compressed: a room's read, its turns,
## and its operation and pair reads.
static func compressed_path(method: int, path: String) -> bool:
	if compressed_turn_path(method, path): return true
	return method == HTTPClient.METHOD_GET and RegEx.create_from_string("^/v2/rooms/[A-Za-z0-9_-]{22}(/operations/[A-Za-z0-9_-]{1,80}|/pairs/p[0-9]{1,2}-[0-9])?$").search(path) != null

## One HTTP exchange: [result, status, headers, body] as HTTPRequest reports
## it, or [] when the request could not start. Test transports override this.
func _send(method: int, path: String, headers: PackedStringArray, body: String) -> Array:
	var request := HTTPRequest.new()
	request.timeout=20.0
	request.body_size_limit=response_limit(method,path)
	_carry(request,method,path)
	if request.request(base_url.trim_suffix("/")+path,headers,method,body)!=OK:
		request.queue_free()
		return []
	var response: Array=await request.request_completed
	request.queue_free()
	return response

## What is sent to a room is carried by the root, so it still arrives when this screen goes
## for a solo level. Nobody hears its answer then; the turn's own room finds it again.
func _carry(request: HTTPRequest, method: int, path: String) -> void:
	if not is_inside_tree() or not _sent_to_room(method,path):
		add_child(request)
		return
	request.request_completed.connect(request.queue_free.unbind(4))
	get_tree().root.add_child(request)

## The same exchange with a byte body. Test transports override this too.
func _send_raw(method: int, path: String, headers: PackedStringArray, body: PackedByteArray) -> Array:
	var request := HTTPRequest.new()
	request.timeout=20.0
	request.body_size_limit=response_limit(method,path)
	_carry(request,method,path)
	if request.request_raw(base_url.trim_suffix("/")+path,headers,method,body)!=OK:
		request.queue_free()
		return []
	var response: Array=await request.request_completed
	request.queue_free()
	return response

## Server replies come from Godot's JSON parser, where every number is a float
## (2.0): `2.0 in [1,2]` is false, `2.0 is int` is false and str(4.0) is "4.0".
## The whole number a parsed JSON value holds, or `fallback` when it holds none.
static func json_int(value: Variant, fallback: int = -1) -> int:
	return Typed.as_int(value, fallback)

## The capability headers this build sends for one request (no credentials).
static func capability_headers(method: int, path: String) -> PackedStringArray:
	var headers := PackedStringArray(["Content-Type: application/json"])
	# Room level 2: this build plays chapters with more than two stages, so the
	# server may list them and accept a longer join list. Older servers ignore it.
	if path == "/v2/capabilities": headers.append("X-AfterYou-Room-Level: 2")
	# This build can hold the live socket (services/live_connection.gd), so the server may offer it.
	if path == "/v2/capabilities": headers.append("X-AfterYou-Live: 1")
	# This build sends and reads turn try counts (services/turn_tries.gd).
	if path == "/v2/capabilities": headers.append("X-AfterYou-Turn-Tries: 1")
	# This build sends and shows end-of-run reactions (services/end_reaction_store.gd):
	# the capability, a room's faces beside its reads and turn replies, and the
	# friend's face in the room list. rooms_api takes the faces out of the reply.
	if end_reaction_path(method, path): headers.append(END_REACTIONS_HEADER)
	# This build shows display names (services/display_names.gd): the capability,
	# a room partner's name beside the same room reads, turn replies and the room
	# list, and friends' names on the friends list. The partner's name leaves the
	# room reply here too.
	if end_reaction_path(method, path) or (method == HTTPClient.METHOD_GET and path == "/v1/friends"): headers.append(DisplayNames.HEADER)
	# This build sends and plays reactions made during a run (services/run_reaction_track.gd):
	# the capability, the friend's track beside a room's reads and turn replies,
	# and every track beside the end reactions list.
	if run_reaction_path(method, path): headers.append(RUN_REACTIONS_HEADER)
	# This build draws every face, pack and single (services/face_packs.gd): the
	# capability, and faces as sent wherever faces come back (older builds
	# get each one's everyday stand-in). A turn's own check then also reads the
	# packs the player owns, so a pack face it carries can be accepted.
	if end_reaction_path(method, path) or run_reaction_path(method, path): headers.append(FACE_PACKS_HEADER)
	# The wardrobe's read and equip too: only then does the server send the face
	# fields and a worn resting face (an older app's Wardrobe never sees one).
	if (method == HTTPClient.METHOD_GET and path == "/v1/pollen") or (method == HTTPClient.METHOD_POST and path == "/v1/pollen/equip"): headers.append(FACE_PACKS_HEADER)
	# The friends list's rows carry each friend's worn look, which the row's avatar and the profile page draw.
	if method == HTTPClient.METHOD_GET and path == "/v1/friends": headers.append(OUTFITS_HEADER)
	# This build shows leaderboards (presentation/leaderboard_screen.gd), so the server may say they are open.
	if path == "/v2/capabilities": headers.append("X-AfterYou-Leaderboards: 1")
	# This build plays duels (presentation/duels/), so the server may say they are open.
	if path == "/v2/capabilities": headers.append("X-AfterYou-Duels: 1")
	# This build draws the match queue (services/queue_client.gd), so the server may say it is open.
	if path == "/v2/capabilities": headers.append("X-AfterYou-Queue: 1")
	# This build can export a run (services/run_export.gd), so the server may say the owner may.
	if path == "/v2/capabilities": headers.append("X-AfterYou-Run-Export: 1")
	# This build fetches and plays the owner's run as Our run (services/race_ghost.gd), the only Our run it is
	# offered (backend leaderboards/our-run.ts). Builds before 0.8.2 still race the run they shipped.
	if path in ["/v1/duels/ghosts", "/v1/duels/ghost"]: headers.append("X-AfterYou-Our-Run: 1")
	# This build's board keys name a changed chapter's definition (services/leaderboard_runs.gd board_key), so
	# the race list names those boards (backend leaderboards/boards.ts boardsFor).
	if path == "/v1/duels/ghosts": headers.append("X-AfterYou-Definition-Boards: 1")
	# This build knows public duels' safety (services/safety_client.gd): their rules version and
	# `duel_blocks`. An older phone, which never sends it, keeps the old rules and the old blocks reply.
	if path.begins_with("/v1/safety/"): headers.append(PUBLIC_DUELS_SAFETY_HEADER)
	# This build plays hard rooms (services/hard_mode.gd): it may be told of them and join one.
	if path in ["/v2/capabilities", "/v2/rooms/join"]: headers.append("X-AfterYou-Hard-Mode: 1")
	# This build keeps Pollen (services/pollen_wallet.gd): the capability, and a turn's
	# credit beside its reply. rooms_api takes the credit out of the reply.
	if pollen_path(method, path): headers.append(PollenWallet.HEADER)
	# This build draws items (services/items.gd): their counts on the wallet read, buying and using them, and renaming for a name tag.
	if path.begins_with("/v1/pollen") or path.begins_with("/v1/profile/"): headers.append(Items.HEADER)
	# This build draws each player's look: the capability, the partner's look and
	# turns' looks beside a room's reads and turns, and every turn's look beside a
	# replay transfer. rooms_api takes the looks out of the reply.
	if looks_path(method, path): headers.append(LOOKS_HEADER)
	# The inbox then reports a room another member closed as "closed": a queue room that ended by itself marked
	# `expired`, one its other player left marked `match_left` (3).
	if path == "/v1/room-inbox": headers.append("X-AfterYou-Room-Inbox: 3")
	# A finished room the other member left then says so (partner_left), for Leave room's confirm step.
	if path == "/v1/room-inbox": headers.append("X-AfterYou-Room-Leave: 1")
	# A room in play with a current redo request then says so (redo), for Home's request card.
	if path == "/v1/room-inbox": headers.append("X-AfterYou-Room-Redo: 1")
	# An open turns room in play then carries its turn and cap (open_turns), for the room list's turn line.
	if path == "/v1/room-inbox": headers.append("X-AfterYou-Open-Turns: 1")
	# A Hard room then carries hard: true, for the room cards' Hard pill.
	if path == "/v1/room-inbox": headers.append("X-AfterYou-Room-Hard: 1")
	# A duel's room then carries duel: true, so a phone that never played it leaves it to Duels too.
	if path == "/v1/room-inbox": headers.append("X-AfterYou-Room-Duel: 1")
	# Its first page then lists the friends asking this player into their duel party (duel_invites), for Home's card.
	if path == "/v1/room-inbox": headers.append("X-AfterYou-Duel-Invites: 1")
	# Its first page then counts the friend requests waiting (friend_requests), for Home's Friends row.
	if path == "/v1/room-inbox": headers.append("X-AfterYou-Friend-Requests: 1")
	# A room poll that names its known revision also carries the redo state (redo), so the
	# room page needs no separate GET /redo; the capabilities read then says poll_redo_version 1.
	if method == HTTPClient.METHOD_GET and (path == "/v2/capabilities" or (path.begins_with("/v2/rooms/") and path.count("/") == 3)): headers.append("X-AfterYou-Poll-Redo: 1")
	# Redo version 2: start over requests (Home and the room) and Play my turn again (replace_open).
	# A server that reads it says redo_extras_version 1; an older one leaves every reply as before.
	if path == "/v1/room-inbox" or (method == HTTPClient.METHOD_GET and (path == "/v2/capabilities" or (path.begins_with("/v2/rooms/") and (path.count("/") == 3 or (path.count("/") == 4 and path.ends_with("/redo")))))): headers.append("X-AfterYou-Redo-Extras: 1")
	# A redo ask or agreement may then be refused as turn_not_replayable; an older server says room_history_full.
	if method == HTTPClient.METHOD_POST and path.begins_with("/v2/rooms/") and path.count("/") == 4 and (path.ends_with("/redo") or path.ends_with("/fork")): headers.append("X-AfterYou-Redo-Refusals: 1")
	# The friends list may then include the player's short name (friend_alias).
	if method == HTTPClient.METHOD_GET and path == "/v1/friends": headers.append("X-AfterYou-Friends: 2")
	# This build picks and shows usernames (services/usernames.gd): the capability, and every
	# friends row's username with the player's own.
	if method == HTTPClient.METHOD_GET and (path == "/v2/capabilities" or path == "/v1/friends"): headers.append(Usernames.HEADER)
	# A finished room whose replay moved to the phones reads as finished here.
	if method == HTTPClient.METHOD_GET and path.begins_with("/v2/rooms/") and path.count("/") == 3: headers.append("X-AfterYou-Finished-Room: 2")
	# Closing a room only ever ends one still in play, never one that just finished.
	if method == HTTPClient.METHOD_DELETE and path.begins_with("/v") and path.count("/") == 3 and path.contains("/rooms/"): headers.append("X-AfterYou-Close-If: in-play")
	# This build reads hosting events, so the server may list them and push them
	# to this phone. Builds up to 0.6.0 rejected them and never get them.
	if path in ["/v1/social/inbox","/v1/notifications/registration"]: headers.append("X-AfterYou-Friend-Events: 2")
	# This phone keeps room attempts durably, so a finished attempt may leave the server.
	if history_supported and path.begins_with("/v2/"): headers.append("X-AfterYou-History: 1")
	if path == "/v2/capabilities" or (packed_supported and path.begins_with("/v2/rooms")): headers.append(PACKED_HEADER)
	if path == "/v2/capabilities" or (chat_supported and (path.begins_with("/v2/rooms") or path == "/v1/room-inbox")): headers.append(CHAT_HEADER)
	if AbilityCatalog.BACK_ITEMS_READY and (path == "/v2/capabilities" or path.begins_with("/v2/rooms") or path.begins_with("/v1/queue/")): headers.append(ABILITY_SET_HEADER)
	if path == "/v2/capabilities": headers.append(TypedChat.HEADER + ": 0")
	elif typed_chat_supported and typed_chat_path(method, path): headers.append(TypedChat.HEADER + ": " + str(TypedChat.cursor(path.get_slice("/", 3))))
	# This build reads compressed rooms; the server says whether it serves them.
	if path == "/v2/capabilities" or (compressed_supported and compressed_path(method, path)): headers.append(COMPRESSED_HEADER)
	# This build's version and channel, so the server can ask an old build to update.
	var client := ClientIdentity.header_line()
	if not client.is_empty(): headers.append(client)
	return headers

## The requests that carry typed chat beside the room: a room's read, its turns and its replay list.
static func typed_chat_path(method: int, path: String) -> bool:
	if not path.begins_with("/v2/rooms/") or not TypedChat.valid_id(path.get_slice("/", 3)): return false
	return (method == HTTPClient.METHOD_GET and (path.count("/") == 3 or (path.count("/") == 4 and path.ends_with("/collection")))) or (method == HTTPClient.METHOD_POST and path.count("/") == 4 and path.ends_with("/turns"))

## The requests that ask for end reactions: the capability, a room's read, its
## turns and the room list.
static func end_reaction_path(method: int, path: String) -> bool:
	if path in ["/v2/capabilities", "/v1/room-inbox"]: return true
	if not path.begins_with("/v2/rooms/"): return false
	var parts := path.split("/")
	if parts.size() == 4: return method == HTTPClient.METHOD_GET and parts[3].length() == 22
	return parts.size() == 5 and method == HTTPClient.METHOD_POST and parts[3].length() == 22 and parts[4] == "turns"

## The requests that ask for run reactions: the capability, a room's read and
## turns (as end_reaction_path, without the room list) and its end reactions list.
static func run_reaction_path(method: int, path: String) -> bool:
	if path == "/v1/room-inbox": return false
	if end_reaction_path(method, path): return true
	var parts := path.split("/")
	return method == HTTPClient.METHOD_GET and path.begins_with("/v2/rooms/") and parts.size() == 5 and parts[3].length() == 22 and parts[4] == "end-reactions"

## The requests that ask for Pollen: the capability, a room's turns, and a room's
## read (which carries this player's stage receipts while the server pays per stage).
static func pollen_path(method: int, path: String) -> bool:
	if path == "/v2/capabilities": return method == HTTPClient.METHOD_GET
	var parts := path.split("/")
	if method == HTTPClient.METHOD_GET: return path.begins_with("/v2/rooms/") and parts.size() == 4 and parts[3].length() == 22
	return method == HTTPClient.METHOD_POST and path.begins_with("/v2/rooms/") and parts.size() == 5 and parts[3].length() == 22 and parts[4] == "turns"

## The requests that ask for looks: the capability, a room's read and turns (as
## end_reaction_path, without the room list) and a replay transfer's download.
static func looks_path(method: int, path: String) -> bool:
	if path == "/v1/room-inbox": return false
	if end_reaction_path(method, path): return true
	var parts := path.split("/")
	return method == HTTPClient.METHOD_GET and path.begins_with("/v2/rooms/") and parts.size() == 5 and parts[3].length() == 22 and parts[4] == "replay-transfer"

static func response_limit(method: int, path: String) -> int:
	if method == HTTPClient.METHOD_GET and RegEx.create_from_string("^/v2/rooms/[A-Za-z0-9_-]{22}/replay-transfer$").search(path) != null: return MAX_REPLAY_TRANSFER_RESPONSE_BYTES
	if method == HTTPClient.METHOD_GET and RegEx.create_from_string("^/v2/rooms/[A-Za-z0-9_-]{22}/history/[0-9]{1,2}$").search(path) != null: return MAX_HISTORY_RESPONSE_BYTES
	return MAX_RESPONSE_BYTES

static func retry_after_ms(headers: PackedStringArray) -> int:
	for header: String in headers:
		if header.get_slice(":",0).strip_edges().to_lower()=="retry-after":
			var value := header.substr(header.find(":")+1).strip_edges()
			if value.is_valid_int(): return clampi(int(value),0,86400)*1000
	return 0

## Why a write is refused for want of a platform account: the GitHub APK cannot sign in to Play Games; store builds sign in
## from the next tap's ask.
static func platform_required_line() -> String:
	return PlayerCopy.PLATFORM_GAMES_STORE_ONLINE if ClientIdentity.channel()==ClientIdentity.GITHUB else PlayerCopy.for_platform(PlayerCopy.PLATFORM_GAMES_REQUIRED,PlayerCopy.PLATFORM_GAMES_REQUIRED_IOS)

## The player's line for a refused or failed request: the one code-to-text map for every screen
## (PlayerCopy.ERR_LINES, with the older room lines below). `status` is the HTTP status when it is
## known (0: the request never got an answer) and `wait_ms` the server's wait for a 429. A code
## without a line gets the line for its status class: busy for a 429 or an outage page, the
## general line for the rest.
static func error_message(code: String, method: int = HTTPClient.METHOD_GET, path: String = "", status: int = -1, wait_ms: int = 0) -> String:
	if PlayerCopy.ERR_WAIT_PREFIX.has(code) or code.ends_with("_rate_limited"):
		return str(PlayerCopy.ERR_WAIT_PREFIX.get(code, PlayerCopy.ERR_SLOW_DOWN)) + " " + PlayerCopy.wait_line(wait_ms)
	var messages := {
		"stale_revision":PlayerCopy.ROOMS_API_D48EF12F6094,
		"wrong_turn":PlayerCopy.ROOMS_API_C28981B82853,
		"wrong_level":PlayerCopy.ROOMS_API_5835C935B81A,
		"source_recording_mismatch":PlayerCopy.ROOMS_API_EAFCF709F52F,
		"room_full":PlayerCopy.ROOMS_API_5CC5F70801E3,
		"room_limit_reached":PlayerCopy.ROOM_LIMIT_REACHED,
		"invite_expired":PlayerCopy.ROOMS_API_62C9BE05BAC1,
		"invite_not_found":PlayerCopy.ROOMS_API_D49E99BBEA43,
		"invalid_invite":PlayerCopy.ROOMS_API_57B8AA801916,
		"room_not_found":PlayerCopy.ROOMS_API_A7ACF38988EE,
		"room_deleted":PlayerCopy.ROOMS_API_1E67482A5FA2,
		"host_unlock_required":PlayerCopy.ROOMS_API_93CCDC2D04DB,
		"entitlement_unavailable":PlayerCopy.ROOMS_API_5E389F16D75A,
		"partner_required":PlayerCopy.ROOMS_API_0D1594F23669,
		"invalid_auth":PlayerCopy.ROOMS_API_EB1D2050F3FD,
		"invalid_recovery":PlayerCopy.ROOMS_API_E8B889FD37A2,
		"idempotency_key_reused":PlayerCopy.ROOMS_API_6B7E9BF8BFEB,
		"v2_mutations_disabled":PlayerCopy.ROOMS_API_B22D5D3F4AA1,
		"operation_not_found":PlayerCopy.ROOMS_API_238B348B3278,
		"room_history_full":PlayerCopy.ROOMS_API_C3BA080A81FF,
		"identity_unavailable":PlayerCopy.ROOMS_API_C35F1BDB3CB6,
		"not_found":PlayerCopy.ROOMS_API_B0F756999849,
		"client_update_required":PlayerCopy.UPDATE_REQUIRED_ERROR,
		"platform_required":platform_required_line(),
	}
	messages.merge(PlayerCopy.ERR_LINES)
	# Adding a friend by code: an unavailable answer means that code matches no one.
	if code == "friend_unavailable" and method == HTTPClient.METHOD_POST and path == "/v1/friends/request": return PlayerCopy.FRIEND_CODE_UNKNOWN
	if messages.has(code): return str(messages[code])
	if code.ends_with("_disabled"): return PlayerCopy.ERR_FEATURE_OFF
	if status == 429: return PlayerCopy.ERR_SLOW_DOWN + " " + PlayerCopy.wait_line(wait_ms)
	# No code at all: an outage page (non-JSON 5xx) is busy, no answer is unreached.
	if code == "connection_interrupted" and status >= 500: return for_route(PlayerCopy.ERR_SERVER_BUSY,method,path)
	if code == "connection_interrupted" and status <= 0: return for_route(PlayerCopy.ERR_UNREACHED,method,path)
	# A sign-in page from public Wi-Fi answers 200 or a redirect with a page, not the game's JSON.
	if code == "connection_interrupted" and status >= 200 and status < 400: return for_route(PlayerCopy.ERR_PUBLIC_WIFI,method,path)
	return for_route(PlayerCopy.ERR_UNKNOWN,method,path)

## Whether asking again can help: no answer, a wait, an outage, or a code that says so. A refusal
## (a full list, a gone room) and a switched-off feature never get better by retrying.
static func retry_helps(code: String, status: int) -> bool:
	if code in PlayerCopy.ERR_RETRY_HELPS: return true
	if code.ends_with("_disabled"): return false
	return status <= 0 or status == 408 or status == 429 or status >= 500

## The line and the retry flag of a failed result. A result from RoomsApi already carries both; a
## result a transport or test built from a bare code gets them made here.
static func result_line(result: Dictionary, method: int = HTTPClient.METHOD_GET, path: String = "") -> String:
	var line := str(result.get("error", ""))
	if not line.is_empty(): return line
	return error_message(str(result.get("code", "connection_interrupted")), method, path, int(result.get("status", 0)), int(result.get("retry_after_ms", 0)))

static func result_retry_helps(result: Dictionary) -> bool:
	if result.has("retry_helps"): return bool(result.retry_helps)
	return retry_helps(str(result.get("code", "")), int(result.get("status", 0)))

## Only a turn being sent has a rehearsal on this phone, so only its failures
## say the rehearsal is kept. Hub, lobby and other routes get the line alone.
static func for_route(line: String, method: int, path: String) -> String:
	return line + " " + PlayerCopy.ROOM_TURN_KEPT if method == HTTPClient.METHOD_POST and path.ends_with("/turns") else line

static func new_key() -> String:
	return Crypto.new().generate_random_bytes(18).hex_encode()
