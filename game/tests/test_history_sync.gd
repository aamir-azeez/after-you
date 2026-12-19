extends SceneTree
## Room history sync against a scripted server: download, check, durable save and
## ACK; nothing is confirmed while work is pending or offload is off; a friend's
## request sends the exact bytes back; a finished room's last attempt is restored
## before a fork; parts play from this phone's copy.

const Sync = preload("res://services/history_sync.gd")
const Store = preload("res://services/history_store.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Registry = preload("res://services/chapter_registry.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const WrongTypes = preload("res://tests/wrong_types.gd")

const SERVER := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const OWNER := "HHHHHHHHHHHHHHHHHHHHHH"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const CHAPTER := Registry.RELAY

class Server:
	var view: Dictionary = {}
	var blobs: Dictionary = {}
	var calls: Array = []
	var uploads: Array = []
	var fail_get := ""
	## Open turns: what the room's turn send-back answers a want with, and whether its acknowledgement fails.
	var copies_answer: Array = []
	var fail_turn_ack := false
	## The number (1 is the first sent) of the one turn acknowledgement that fails, and the size of each one sent.
	var fail_ack_number := 0
	var ack_sizes: Array = []
	func call_api(method: int, path: String, body: Variant, raw: bool) -> Dictionary:
		calls.append("%s %s" % ["GET" if method == HTTPClient.METHOD_GET else "POST", path])
		if fail_get == path: return {"ok": false, "status": 503, "code": "unavailable"}
		if path.ends_with("/turn-copies/want"): return {"ok": true, "status": 200, "data": {"schema_version": 1, "copies": copies_answer.duplicate(true), "more": false}}
		if path.ends_with("/turn-copies/ack"):
			ack_sizes.append((body as Dictionary).recording_hashes.size())
			var failed := fail_turn_ack or ack_sizes.size() == fail_ack_number
			return {"ok": false, "status": 503, "code": "unavailable"} if failed else {"ok": true, "status": 200, "data": {}}
		if path.ends_with("/history"): return {"ok": true, "status": 200, "data": view.duplicate(true)}
		var position := int(path.get_slice("/history/", 1).get_slice("/", 0))
		if path.ends_with("/ack"):
			view.attempts[position].acked_by_you = true
			return {"ok": true, "status": 200, "data": view}
		if path.ends_with("/want"): return {"ok": true, "status": 200, "data": view}
		if raw and method == HTTPClient.METHOD_POST:
			uploads.append(body)
			view.attempts[position].state = "held"
			return {"ok": true, "status": 200, "data": view}
		if view.attempts[position].state == "offloaded": return {"ok": false, "status": 410, "code": "history_offloaded"}
		return {"ok": true, "status": 200, "bytes": blobs[position]}

class Scope:
	var value := {"ok": true, "owner": OWNER, "server_key": SERVER, "offload_enabled": true, "gameplay_pending": false, "photo_pending": false, "redo_pending": false, "standalone": true}
	func read(_room_id: String) -> Dictionary: return value.duplicate()

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _fixture(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-" + name + ".json"))

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _attempt(vectors: Dictionary, position: int, state: String) -> Dictionary:
	return {"position": position, "branch": position, "digest": vectors.digest, "link": vectors.links[0], "byte_length": vectors.byte_length, "last_stage": 2,
		"state": state, "acked_by_you": false, "partner_acked": false, "wanted_by_partner": false, "pair_ids": ["p0-0", "p0-1"]}

func _run() -> void:
	var descriptor: Dictionary = Registry.descriptor(CHAPTER)
	var room_facts := {"room_id": ROOM, "level_id": descriptor.level_id, "level_version": descriptor.level_version, "definition_hash": descriptor.definition_hash}
	var canonical := JSON.stringify(room_facts.merged({"format": "after-you.attempt", "format_version": 2, "position": 0, "checkpoint": _fixture("final-checkpoint")})).to_utf8_buffer()
	var tagged := PackedByteArray([Store.ENCODING_DEFLATE]) + canonical.compress(FileAccess.COMPRESSION_DEFLATE)
	var vectors := {"room": room_facts, "digest": Store.digest(canonical), "byte_length": canonical.size()}
	vectors.links = [Store.link(room_facts, 0, Store.ZERO_LINK, vectors.digest, canonical.size())]
	var root := "user://history-sync-test-%d" % Time.get_ticks_usec()
	var store := Store.new(root)
	var server := Server.new()
	var scope := Scope.new()
	var sync := Sync.new(server.call_api, scope.read, store)
	server.blobs[0] = tagged
	var facts := {"room_id": ROOM, "level_id": vectors.room.level_id, "level_version": vectors.room.level_version, "definition_hash": vectors.room.definition_hash, "host_id": OWNER, "guest_id": "GGGGGGGGGGGGGGGGGGGGGG"}
	server.view = {"schema_version": 1, "mode": "attempts", "head": vectors.links[0], "room": facts, "partner_supports": true, "attempts": [_attempt(vectors, 0, "held")]}
	_check(Sync.valid_view(server.view), "The server's list shape is accepted")
	for variant: Dictionary in WrongTypes.variants(server.view):
		_check(not Sync.valid_view(variant.value), "A list with a wrongly typed field is refused: " + variant.path)
	var broken: Dictionary = server.view.duplicate(true)
	broken.head = "c".repeat(64)
	_check(not Sync.valid_view(broken), "A head that is not the last link is refused")

	# Pending gameplay: download and keep, but do not confirm.
	scope.value.gameplay_pending = true
	var result: Dictionary = await sync.sync_room(ROOM)
	_check(result.get("ok", false) and result.acknowledged.is_empty() and store.has(SERVER, OWNER, ROOM, 0, vectors.links[0]), "With a turn pending the attempt is saved but not confirmed")
	_check(not server.calls.has("POST /v2/rooms/%s/history/0/ack" % ROOM), "No ACK is sent while gameplay is pending")
	scope.value.gameplay_pending = false
	scope.value.offload_enabled = false
	server.calls.clear()
	result = await sync.sync_room(ROOM)
	_check(result.get("ok", false) and result.mode == "v1" and server.calls == ["GET /v2/rooms/%s/history" % ROOM], "With offload off and nothing offloaded the room stays with replay transfer v1")
	scope.value.offload_enabled = true
	server.view.partner_supports = false
	result = await sync.sync_room(ROOM)
	_check(result.get("ok", false) and result.mode == "v1", "A friend on an older build keeps the room with replay transfer v1")
	server.view.partner_supports = true
	result = await sync.sync_room(ROOM)
	_check(result.get("ok", false) and result.acknowledged == [0], "Once quiet and enabled, the saved attempt is confirmed")

	# A bad download is never saved or confirmed.
	var other := Store.new(root + "-b")
	var fresh := Sync.new(server.call_api, scope.read, other)
	server.view.attempts[0].acked_by_you = false
	var cut := tagged.slice(0, tagged.size() - 7)
	server.blobs[0] = cut
	result = await fresh.sync_room(ROOM)
	_check(not result.get("ok", false) and result.code == "history_mismatch" and not other.has(SERVER, OWNER, ROOM, 0, vectors.links[0]), "A cut-off download is refused and nothing is saved")
	server.blobs[0] = tagged
	var wrong_room := Sync.new(server.call_api, scope.read, other)
	result = await wrong_room.sync_room("SSSSSSSSSSSSSSSSSSSSSS")
	_check(not result.get("ok", false) and result.code == "history_mismatch", "An attempt from another room is refused")
	server.fail_get = "/v2/rooms/%s/history/0" % ROOM
	result = await fresh.sync_room(ROOM)
	_check(not result.get("ok", false) and result.status == 503, "A failed download stops the pass for a later retry")
	server.fail_get = ""

	# A file damaged after its verified save is never confirmed: it is downloaded again while held.
	var damaged := Store.new(root + "-e")
	var guard := Sync.new(server.call_api, scope.read, damaged)
	server.view.attempts[0].state = "held"
	server.view.attempts[0].acked_by_you = false
	server.view.attempts[0].wanted_by_partner = false
	server.blobs[0] = tagged
	scope.value.gameplay_pending = true
	result = await guard.sync_room(ROOM)
	_check(result.get("ok", false) and damaged.has_verified(SERVER, OWNER, ROOM, 0, vectors.links[0]), "The saved attempt reads back whole")
	var damaged_path: String = damaged.room_directory(SERVER, OWNER, ROOM).path_join(damaged.index(SERVER, OWNER, ROOM)[0].file)
	var rotten := tagged.duplicate()
	rotten[rotten.size() - 3] ^= 0x55
	var handle := FileAccess.open(damaged_path, FileAccess.WRITE)
	handle.store_buffer(rotten)
	handle.close()
	_check(damaged.has(SERVER, OWNER, ROOM, 0, vectors.links[0]) and not damaged.has_verified(SERVER, OWNER, ROOM, 0, vectors.links[0]), "A damaged file still has its index entry but does not verify")
	scope.value.gameplay_pending = false
	server.calls.clear()
	server.blobs[0] = cut
	result = await guard.sync_room(ROOM)
	_check(not server.calls.has("POST /v2/rooms/%s/history/0/ack" % ROOM) and not server.view.attempts[0].acked_by_you, "A damaged copy that cannot be downloaded again is not confirmed")
	server.blobs[0] = tagged
	server.calls.clear()
	result = await guard.sync_room(ROOM)
	_check(result.get("ok", false) and result.acknowledged == [0] and server.calls.has("GET /v2/rooms/%s/history/0" % ROOM) and damaged.has_verified(SERVER, OWNER, ROOM, 0, vectors.links[0]), "A damaged copy is downloaded again, then confirmed")
	# Offloaded and damaged: the friend's phone is asked, nothing damaged is sent back.
	handle = FileAccess.open(damaged_path, FileAccess.WRITE)
	handle.store_buffer(rotten)
	handle.close()
	server.uploads.clear()
	server.view.attempts[0].state = "offloaded"
	server.view.attempts[0].wanted_by_partner = true
	result = await guard.sync_room(ROOM)
	_check(result.get("ok", false) and server.uploads.is_empty() and result.missing == [0], "A damaged copy is never sent back; the attempt is asked for again")
	damaged.erase_owner(OWNER)
	DirAccess.remove_absolute(root + "-e/" + SERVER.left(16))
	DirAccess.remove_absolute(root + "-e")
	server.view.attempts[0].state = "held"
	server.view.attempts[0].acked_by_you = true
	server.view.attempts[0].wanted_by_partner = false
	scope.value.gameplay_pending = false

	# Offloaded: the friend's phone asks; this phone sends its exact bytes.
	server.view.attempts[0].state = "offloaded"
	server.view.attempts[0].wanted_by_partner = true
	result = await sync.sync_room(ROOM)
	_check(result.get("ok", false) and server.uploads.size() == 1 and server.uploads[0] == tagged, "A wanted attempt goes back as the exact bytes received")
	server.view.attempts[0].state = "offloaded"
	server.view.attempts[0].wanted_by_partner = false
	result = await fresh.sync_room(ROOM)
	_check(result.get("ok", false) and result.missing == [0] and server.calls.back() == "POST /v2/rooms/%s/history/0/want" % ROOM, "An offloaded attempt this phone lacks is reported and asked for")
	_check((await fresh.want(ROOM, 0)).get("ok", false) and server.calls.back() == "POST /v2/rooms/%s/history/0/want" % ROOM, "Asking for it posts to want")

	# Restore before a fork on a finished room.
	server.uploads.clear()
	result = await sync.restore_final(ROOM)
	_check(result.get("ok", false) and result.get("restored", false) and server.uploads.size() == 1, "The last attempt is sent back before a fork")
	server.view.attempts[0].state = "offloaded"
	result = await fresh.restore_final(ROOM)
	_check(not result.get("ok", false) and result.code == "history_missing", "A phone without the last attempt says so")
	server.view = {"schema_version": 1, "mode": "v1_transferred", "head": Store.ZERO_LINK, "room": facts, "partner_supports": true, "attempts": []}
	_check((await sync.restore_final(ROOM)).get("mode") == "v1_transferred", "A v1 room is left to replay transfer")

	# Parts play from the saved copy: an attempt whose last checkpoint nests every stage.
	var a1: Dictionary = _fixture("relay-a")
	var b1: Dictionary = _fixture("relay-c")
	var b2: Dictionary = _fixture("garden-c")
	var middle: Dictionary = _fixture("relay-checkpoint")
	var last: Dictionary = _fixture("final-checkpoint")
	var attempt_bytes := JSON.stringify({"format_version": 1, "room_id": ROOM, "checkpoint": last}).to_utf8_buffer()
	var kept := Store.new(root + "-c")
	var held := Sync.new(server.call_api, scope.read, kept)
	var kept_digest := Store.digest(attempt_bytes)
	var kept_record := {"position": 0, "digest": kept_digest, "byte_length": attempt_bytes.size(), "link": Store.link({"room_id": ROOM, "level_id": vectors.room.level_id, "level_version": vectors.room.level_version, "definition_hash": vectors.room.definition_hash}, 0, Store.ZERO_LINK, kept_digest, attempt_bytes.size())}
	_check(kept.save(SERVER, OWNER, ROOM, kept_record, PackedByteArray([Store.ENCODING_RAW]) + attempt_bytes), "The attempt with its nested last checkpoint is kept")
	var first := held.local_pair(SERVER, OWNER, ROOM, CHAPTER, "p0-0")
	var second := held.local_pair(SERVER, OWNER, ROOM, CHAPTER, "p0-1")
	_check(Canonical.same(first.get("a"), a1) and Canonical.same(first.get("b"), b1) and Canonical.same(first.get("checkpoint"), middle) and first.get("stage_index") == 0, "The first part rebuilds from the nested checkpoint")
	_check(Canonical.same(second.get("b"), b2) and Canonical.same(second.get("checkpoint"), last) and second.get("checkpoint", {}).get("stage_index") == 2.0, "The last part is the attempt's own checkpoint")
	_check(held.local_pair(SERVER, OWNER, ROOM, CHAPTER, "p1-0").is_empty() and fresh.local_pair(SERVER, OWNER, ROOM, CHAPTER, "p0-0").is_empty(), "A part this phone lacks is empty")
	# Open turns attempt on a phone that lost its turns: asked for, bounded, and its acknowledgement retried.
	var flat_a := {"stage_index": 1, "turn_hashes": [a1.recording_hash, b1.recording_hash]}
	var open_blob := JSON.stringify({"format": "after-you.attempt", "format_version": 2, "room_id": ROOM, "position": 0, "checkpoint": flat_a, "checkpoints": [flat_a], "turns": []}).to_utf8_buffer()
	var open_store := Store.new(root + "-d")
	var open_sync := Sync.new(server.call_api, scope.read, open_store)
	var open_record := {"position": 0, "digest": Store.digest(open_blob), "byte_length": open_blob.size(), "link": Store.link({"room_id": ROOM, "level_id": vectors.room.level_id, "level_version": vectors.room.level_version, "definition_hash": vectors.room.definition_hash}, 0, Store.ZERO_LINK, Store.digest(open_blob), open_blob.size())}
	_check(open_store.save(SERVER, OWNER, ROOM, open_record, PackedByteArray([Store.ENCODING_RAW]) + open_blob), "A format 2 attempt is kept without its turns")
	server.view = {"schema_version": 1, "mode": "attempts", "head": open_record.link, "room": facts, "partner_supports": true, "attempts": [_attempt({"digest": open_record.digest, "byte_length": open_record.byte_length, "links": [open_record.link]}, 0, "held")]}
	server.blobs[0] = PackedByteArray([Store.ENCODING_RAW]) + open_blob
	server.calls.clear()
	for pass_number in range(1, OpenTurnStore.GIVE_UP_ASKS):
		result = await open_sync.sync_room(ROOM)
		_check(result.get("ok", false) and result.acknowledged.is_empty() and result.lacking_turns == 2, "Pass %d: the missing turns are asked for and the attempt is not confirmed yet" % pass_number)
	_check(not server.calls.any(func(call: String) -> bool: return call.ends_with("/history/0/ack")), "No history confirmation is sent while turns may still arrive")
	result = await open_sync.sync_room(ROOM)
	_check(result.get("ok", false) and result.acknowledged == [0] and result.lacking_turns == 2, "After %d fruitless asks the attempt is confirmed anyway" % OpenTurnStore.GIVE_UP_ASKS)
	# Turns that do come back are kept and confirmed; a lost confirmation goes again on the next pass.
	server.view.attempts[0].acked_by_you = false
	server.copies_answer = [a1, b1]
	server.fail_turn_ack = true
	server.calls.clear()
	result = await open_sync.sync_room(ROOM)
	_check(result.get("ok", false) and result.lacking_turns == 0 and OpenTurnStore.new(OWNER, ROOM).has_turn(0, a1.recording_hash) and OpenTurnStore.new(OWNER, ROOM).fruitless_asks() == 0, "Turns that come back are kept and the count starts over")
	_check(OpenTurnStore.new(OWNER, ROOM).unacked().size() == 2, "A turn acknowledgement that failed is remembered")
	server.fail_turn_ack = false
	server.calls.clear()
	result = await open_sync.sync_room(ROOM)
	_check(server.calls.filter(func(call: String) -> bool: return call.ends_with("/turn-copies/ack")).size() == 1 and OpenTurnStore.new(OWNER, ROOM).unacked().is_empty(), "The next pass sends the lost acknowledgement again")
	server.calls.clear()
	result = await open_sync.sync_room(ROOM)
	_check(not server.calls.any(func(call: String) -> bool: return call.ends_with("/turn-copies/ack") or call.ends_with("/turn-copies/want")), "Nothing more is asked or acknowledged once the turns are held")
	# A long owed list goes out in acknowledgements of at most MAX_ACKED (the server refuses more); a failed chunk alone stays owed.
	var owed_hashes: Array = []
	for n in range(300): owed_hashes.append(str(n + 1).lpad(64, "0"))
	var empty_view := {"schema_version": 1, "mode": "attempts", "room": {"room_id": ROOM}, "attempts": []}
	var owed_scope := {"owner": OWNER, "server_key": SERVER}
	OpenTurnStore.new(OWNER, ROOM).note_acks(owed_hashes, false)
	server.ack_sizes.clear()
	await open_sync.recover_turns(ROOM, owed_scope, empty_view)
	_check(server.ack_sizes == [128, 128, 44] and OpenTurnStore.new(OWNER, ROOM).unacked().is_empty(), "300 owed acknowledgements go out as 3 acks of at most 128 and are all confirmed: %s" % [server.ack_sizes])
	OpenTurnStore.new(OWNER, ROOM).note_acks(owed_hashes, false)
	server.ack_sizes.clear()
	server.fail_ack_number = 2
	await open_sync.recover_turns(ROOM, owed_scope, empty_view)
	var still_owed: Array = OpenTurnStore.new(OWNER, ROOM).unacked()
	_check(server.ack_sizes == [128, 128, 44] and still_owed.size() == 128 and owed_hashes.slice(128, 256).all(func(name: String) -> bool: return name in still_owed), "If one chunk fails, only that chunk stays owed: %d owed" % still_owed.size())
	server.fail_ack_number = 0
	OpenTurnStore.new(OWNER, ROOM).note_acks(still_owed, true)
	OpenTurnStore.erase_owner(OWNER)
	open_store.erase_owner(OWNER)
	kept.erase_owner(OWNER)
	store.erase_owner(OWNER)
	other.erase_owner(OWNER)
	for path: String in [root, root + "-b", root + "-c", root + "-d"]:
		DirAccess.remove_absolute(path.path_join(SERVER.left(16)))
		DirAccess.remove_absolute(path)
	print("History sync: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
