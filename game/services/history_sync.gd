extends RefCounted
## Keeps this phone's copy of a room's finished attempts and lets the server keep
## only their hashes once both phones hold them (room history, replay transfer
## schema 2). Runs between turns, one room at a time, never during play.
##
## For each finished attempt the server lists:
## - held and not on this phone: download the exact bytes, check them on a worker
##   thread (length, SHA-256, the chain link, the room), write them durably, read
##   them back, and only then confirm (ACK) when no gameplay, photo or redo work
##   is waiting for the room;
## - offloaded and on this phone, when the friend's phone asked: send the bytes back;
## - offloaded and not on this phone: ask the friend's phone for it and report it.
## An open turns attempt (format 2) lists its turns as fingerprints, so after the
## attempts the pass also asks the friend's phone, through the room's turn send-back,
## for the turns this phone lacks, and sends back the ones the friend asked for.

const Store = preload("res://services/history_store.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Typed = preload("res://services/typed_values.gd")
const CheckpointPairs = preload("res://services/checkpoint_pairs.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")

const ATTEMPT_KEYS := ["position", "branch", "digest", "link", "byte_length", "last_stage", "state", "acked_by_you", "partner_acked", "wanted_by_partner", "pair_ids"]

var store: RefCounted
var _transport: Callable
var _eligibility: Callable
var _busy := false
var _checking := false

## transport(method, path, body, raw) -> {ok, status, code, data | bytes}.
## eligibility(room_id) -> {ok, owner, server_key, offload_enabled, gameplay_pending, photo_pending, redo_pending}.
func _init(transport: Callable, eligibility: Callable, history_store: RefCounted = null) -> void:
	_transport = transport
	_eligibility = eligibility
	store = Store.new() if history_store == null else history_store

func busy() -> bool:
	return _busy or _checking

## Most hashes one turn ask names (backend v2/turn-copies.ts MAX_ASKED), and the asks one pass repeats for turns the answer left out.
const MAX_ASKED := 128
## Most hashes one turn acknowledgement names. Must equal the server's MAX_ASKED (backend v2/turn-copies.ts):
## the ack route checks with the same parseAsked, so a longer owed list would be refused with a 422 forever.
const MAX_ACKED := 128
const ASK_ROUNDS := 4

static func copies_path(room_id: String, action: String = "") -> String:
	return "/v2/rooms/" + room_id + "/turn-copies" + ("/" + action if not action.is_empty() else "")

static func path(room_id: String, position: int = -1, action: String = "") -> String:
	var value := "/v2/rooms/" + room_id + "/history"
	if position >= 0: value += "/" + str(position)
	if not action.is_empty(): value += "/" + action
	return value

static func _hash(value: Variant) -> bool:
	return Store._hash(value)

static func _int(value: Variant, low: int, high: int) -> bool:
	return (value is int or (value is float and is_finite(value) and value == floor(value))) and int(value) >= low and int(value) <= high

## The server's list, checked: one record a finished attempt in order, and the head
## is the last link. Every attempt keeps the server's exact field set.
static func valid_view(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 6 or not Typed.equal(value.get("schema_version"), 1.0) or not value.get("mode") in ["attempts", "v1_transferred"] or not _hash(value.get("head")) or not value.get("attempts") is Array or not value.get("partner_supports") is bool: return false
	var room: Variant = value.get("room")
	if not room is Dictionary or room.size() != 6 or not Store._id(str(room.get("room_id"))) or not Store._id(str(room.get("host_id"))) or not (room.get("guest_id") == null or Store._id(str(room.guest_id))) or Registry.resolve(room).is_empty(): return false
	var attempts: Array = value.attempts
	if attempts.size() > Store.MAX_ATTEMPTS or (value.mode == "v1_transferred" and not attempts.is_empty()): return false
	for index in range(attempts.size()):
		var item: Variant = attempts[index]
		if not item is Dictionary or item.size() != ATTEMPT_KEYS.size() or ATTEMPT_KEYS.any(func(key: String) -> bool: return not item.has(key)): return false
		if not _int(item.position, index, index) or not _int(item.branch, index, index) or not _hash(item.digest) or not _hash(item.link) or not _int(item.byte_length, 1, Store.MAX_ATTEMPT_BYTES) or not _int(item.last_stage, 0, 8): return false
		if not item.state in ["held", "offloaded"] or not item.acked_by_you is bool or not item.partner_acked is bool or not item.wanted_by_partner is bool or not item.pair_ids is Array: return false
		for pair_id: Variant in item.pair_ids:
			if not pair_id is String or RegEx.create_from_string("^p%d-[0-7]$" % index).search(pair_id) == null: return false
	return value.head == (attempts.back().link if not attempts.is_empty() else Store.ZERO_LINK)

## Pure worker check of a downloaded attempt: the exact canonical bytes for this
## room at this place in the chain, or an empty result.
static func check_download(tagged: PackedByteArray, record: Dictionary, previous_link: String, room_id: String) -> Dictionary:
	var bytes := Store.verified_bytes(tagged, record)
	if bytes.is_empty(): return {}
	var blob: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	# Format 2 is an open turns room's (WIRE.md section 6): flat checkpoints and its turns as the server held them.
	if not blob is Dictionary or not Typed.equal(blob.get("format"), "after-you.attempt") or not blob.get("format_version") in [1.0, 2.0] or not Typed.equal(blob.get("room_id"), room_id) or not Typed.equal(blob.get("position"), float(record.position)): return {}
	if Store.link(blob, int(record.position), previous_link, record.digest, int(record.byte_length)) != record.link: return {}
	return blob

func _on_worker(task: Callable) -> Variant:
	_checking = true
	var result: Variant = await Reaper.run(task)
	_checking = false
	return result

func list(room_id: String) -> Dictionary:
	var response: Dictionary = await _transport.call(HTTPClient.METHOD_GET, path(room_id), {}, false)
	if not response.get("ok", false): return response
	if not valid_view(response.get("data")): return {"ok": false, "status": 0, "code": "invalid_history"}
	return {"ok": true, "view": response.data}

## Downloads, checks and durably saves one held attempt. True when this phone has it.
func download(room_id: String, scope: Dictionary, view: Dictionary, position: int) -> Dictionary:
	var record: Dictionary = view.attempts[position]
	var previous: String = view.attempts[position - 1].link if position > 0 else Store.ZERO_LINK
	var response: Dictionary = await _transport.call(HTTPClient.METHOD_GET, path(room_id, position), {}, true)
	if not response.get("ok", false): return response
	var tagged: PackedByteArray = response.get("bytes", PackedByteArray())
	var blob: Variant = await _on_worker(Callable(get_script(), "check_download").bind(tagged, record, previous, room_id))
	if not blob is Dictionary or blob.is_empty(): return {"ok": false, "status": 0, "code": "history_mismatch"}
	if not store.save(scope.server_key, scope.owner, room_id, record, tagged): return {"ok": false, "status": 0, "code": "history_unsaved"}
	return {"ok": true}

## One pass over a room. Safe to repeat: every step is keyed by an attempt's link.
## {mode: "v1"} means this room stays with replay transfer v1 and nothing was done.
func sync_room(room_id: String) -> Dictionary:
	if _busy: return {"ok": false, "status": 0, "code": "history_busy"}
	_busy = true
	var result := await _sync_room(room_id)
	_busy = false
	return result

func _sync_room(room_id: String) -> Dictionary:
	var scope: Dictionary = _eligibility.call(room_id)
	if not scope.get("ok", false): return {"ok": false, "status": 0, "code": "history_unavailable"}
	var listed := await list(room_id)
	if not listed.get("ok", false): return listed
	var view: Dictionary = listed.view
	# History runs once something already left the server, or when offload is on and
	# both phones keep attempts. Otherwise the room keeps replay transfer v1, as today.
	var offloaded: bool = view.attempts.any(func(item: Dictionary) -> bool: return item.state == "offloaded")
	if view.mode == "v1_transferred" or not (offloaded or (scope.get("offload_enabled", false) and view.partner_supports)):
		return {"ok": true, "mode": "v1", "missing": [], "acknowledged": [], "view": view}
	var missing: Array = []
	var acknowledged: Array = []
	var asked_turns: Array = []
	var lacking := 0
	for item: Dictionary in view.attempts:
		var position := int(item.position)
		var local: bool = store.has(scope.server_key, scope.owner, room_id, position, item.link)
		# A held attempt this phone is about to confirm must read back whole: a file damaged after its
		# save counts as missing, so it is downloaded again while the server still holds it.
		if local and item.state == "held" and not item.acked_by_you: local = store.has_verified(scope.server_key, scope.owner, room_id, position, item.link)
		if item.state == "held":
			if not local:
				var saved := await download(room_id, scope, view, position)
				if not saved.get("ok", false): return saved
				local = true
			# Re-read: a turn, photo or redo may have started while this ran.
			scope = _eligibility.call(room_id)
			var quiet: bool = scope.get("ok", false) and scope.get("offload_enabled", false) and not scope.gameplay_pending and not scope.photo_pending and not scope.redo_pending
			# An open turns attempt lists its turns as fingerprints: this phone confirms it, and so lets the
			# server release its copy, only once it holds the turns too (the friend's phone sends them while
			# the server still holds the room).
			var turns_ok := true
			if local and not item.acked_by_you:
				asked_turns.append(position)
				var still: Array = await recover_turns(room_id, scope, view, [position])
				lacking += still.size()
				# Nothing came back after GIVE_UP_ASKS asks: confirm anyway, those parts stay results with no replay.
				turns_ok = still.is_empty() or OpenTurnStore.new(scope.owner, room_id).fruitless_asks() >= OpenTurnStore.GIVE_UP_ASKS
			if local and quiet and turns_ok and not item.acked_by_you and store.has_verified(scope.server_key, scope.owner, room_id, position, item.link):
				var ack: Dictionary = await _transport.call(HTTPClient.METHOD_POST, path(room_id, position, "ack"), {"schema_version": 1, "link": item.link}, false)
				if not ack.get("ok", false): return ack
				acknowledged.append(position)
		elif local and item.wanted_by_partner and store.has_verified(scope.server_key, scope.owner, room_id, position, item.link):
			var sent := await upload(room_id, scope, position)
			if not sent.get("ok", false): return sent
		elif not local or item.wanted_by_partner:
			# Also a copy that no longer reads: the friend's phone is asked for it again.
			# A new or restored phone: ask the friend's phone for it (the server keeps one request).
			missing.append(position)
			var asked := await want(room_id, position)
			if not asked.get("ok", false): return asked
	# Turn copies are best effort: a failure waits for the next pass and never fails the attempts above.
	await send_back_turns(room_id, scope)
	var kept: Array = view.attempts.map(func(item: Dictionary) -> int: return int(item.position)).filter(func(position: int) -> bool: return not position in asked_turns)
	if not kept.is_empty(): lacking += (await recover_turns(room_id, scope, view, kept)).size()
	return {"ok": true, "mode": "attempts", "missing": missing, "acknowledged": acknowledged, "lacking_turns": lacking, "view": view}

## Sends this phone's exact bytes of an attempt back to the server.
func upload(room_id: String, scope: Dictionary, position: int) -> Dictionary:
	var loaded: Dictionary = store.read_attempt(scope.server_key, scope.owner, room_id, position)
	if not loaded.get("ok", false): return loaded
	return await _transport.call(HTTPClient.METHOD_POST, path(room_id, position), loaded.tagged, true)

## Asks the friend's phone (through the server) for an attempt this phone lacks.
func want(room_id: String, position: int) -> Dictionary:
	return await _transport.call(HTTPClient.METHOD_POST, path(room_id, position, "want"), {"schema_version": 1}, false)

## The turns the attempts this phone keeps name (their flat checkpoints' turn_hashes) and it lacks:
## {recording_hash: stage index}. A turn an attempt holds in full is kept first.
func missing_turns(server_key: String, owner: String, view: Dictionary, positions: Array = []) -> Dictionary:
	var room_id: String = view.room.room_id
	var copies := OpenTurnStore.new(owner, room_id)
	var missing := {}
	for item: Dictionary in view.attempts:
		if not positions.is_empty() and not int(item.position) in positions: continue
		var loaded: Dictionary = store.read_attempt(server_key, owner, room_id, int(item.position)) if store.has(server_key, owner, room_id, int(item.position), item.link) else {}
		if not loaded.get("ok", false): continue
		var blob: Variant = JSON.parse_string(loaded.bytes.get_string_from_utf8())
		if not blob is Dictionary or not Typed.equal(blob.get("format_version"), 2.0) or not blob.get("checkpoints") is Array: continue
		_keep_held_turns(copies, blob)
		for flat: Variant in blob.checkpoints:
			if not flat is Dictionary or not flat.get("turn_hashes") is Array: continue
			var stage := Typed.as_int(flat.get("stage_index"), 0) - 1
			for name: Variant in flat.turn_hashes:
				if stage >= 0 and name is String and _hash(name) and not copies.has_turn(stage, name): missing[name] = stage
	return missing

## Asks the friend's phone, through the room, for every turn missing_turns names: what the
## server still holds in full comes back at once, the rest once the friend's phone has
## sent it (send_back_turns, on its next pass). Keeps each copy and confirms it. Returns the
## hashes still missing (of `positions`' attempts, or of every attempt kept); never fails the pass.
func recover_turns(room_id: String, scope: Dictionary, view: Dictionary, positions: Array = []) -> Array:
	var copies := OpenTurnStore.new(scope.owner, room_id)
	# An acknowledgement that did not reach the server goes again (it is idempotent).
	# Each chunk stands on its own: a chunk that fails stays owed, the others are confirmed.
	var owed := copies.unacked()
	for from in range(0, owed.size(), MAX_ACKED): await _ack_turns(room_id, copies, owed.slice(from, from + MAX_ACKED))
	var missing := missing_turns(scope.server_key, scope.owner, view, positions)
	if missing.is_empty(): return []
	var pending: Array = missing.keys()
	var progress := false
	for _round in range(ASK_ROUNDS):
		var kept: Array = []
		var more := false
		for from in range(0, pending.size(), MAX_ASKED):
			var batch := pending.slice(from, from + MAX_ASKED)
			var asked: Dictionary = await _transport.call(HTTPClient.METHOD_POST, copies_path(room_id, "want"), {"schema_version": 1, "recording_hashes": batch}, false)
			if not asked.get("ok", false): return pending.filter(func(name: String) -> bool: return not name in kept)
			var data: Variant = asked.get("data")
			if not data is Dictionary or not data.get("copies") is Array: continue
			more = more or Typed.equal(data.get("more"), true)
			var batch_kept: Array = []
			for copy: Variant in data.copies:
				if copy is Dictionary and OpenTurnStore.full(copy) and str(copy.recording_hash) in batch and copies.keep_turn(int(missing[copy.recording_hash]), copy): batch_kept.append(copy.recording_hash)
			if batch_kept.is_empty(): continue
			kept.append_array(batch_kept)
			progress = true
			if not await _ack_turns(room_id, copies, batch_kept):
				copies.note_ask(true)
				return pending.filter(func(name: String) -> bool: return not name in kept)
		pending = pending.filter(func(name: String) -> bool: return not name in kept)
		if pending.is_empty() or not more or kept.is_empty(): break
	copies.note_ask(progress)
	return pending

## Tells the server this phone holds `hashes` again; a failure is remembered and retried by the next pass.
func _ack_turns(room_id: String, copies: RefCounted, hashes: Array) -> bool:
	var acked: Dictionary = await _transport.call(HTTPClient.METHOD_POST, copies_path(room_id, "ack"), {"schema_version": 1, "recording_hashes": hashes}, false)
	copies.note_acks(hashes, acked.get("ok", false))
	return acked.get("ok", false)

## Sends the friend's phone the turns it asked for that this phone keeps, read from the room
## (the same `open_turns.wanted` a turn poll carries). Skipped when this phone keeps no turns of
## the room; one room read otherwise. Best effort.
func send_back_turns(room_id: String, scope: Dictionary) -> void:
	var copies := OpenTurnStore.new(scope.owner, room_id)
	if copies.held().is_empty(): return
	var read: Dictionary = await _transport.call(HTTPClient.METHOD_GET, "/v2/rooms/" + room_id, {}, false)
	var room: Variant = read.get("data") if read.get("ok", false) else null
	if not room is Dictionary or not room.get("open_turns") is Dictionary or not room.open_turns.get("wanted") is Array: return
	var turns: Array = []
	for wanted: Variant in room.open_turns.wanted:
		var found: Dictionary = copies.find_turn(str(wanted))
		if not found.is_empty(): turns.append(found.record)
	for batch: Array in OpenTurnStore.send_back_batches(turns):
		var sent: Dictionary = await _transport.call(HTTPClient.METHOD_POST, copies_path(room_id), {"schema_version": 1, "turns": batch}, false)
		if not sent.get("ok", false): return

## Before a fork or redo on a finished room whose last attempt left the server:
## sends it back from this phone. {ok:false, code:"history_missing"} when this phone
## lacks it; {mode:"v1_transferred"} when the room left through replay transfer v1.
func restore_final(room_id: String) -> Dictionary:
	if _busy: return {"ok": false, "status": 0, "code": "history_busy"}
	_busy = true
	var result := await _restore_final(room_id)
	_busy = false
	return result

func _restore_final(room_id: String) -> Dictionary:
	var scope: Dictionary = _eligibility.call(room_id)
	if not scope.get("ok", false): return {"ok": false, "status": 0, "code": "history_unavailable"}
	var listed := await list(room_id)
	if not listed.get("ok", false): return listed
	var view: Dictionary = listed.view
	if view.mode == "v1_transferred": return {"ok": true, "mode": "v1_transferred"}
	if view.attempts.is_empty(): return {"ok": false, "status": 0, "code": "history_missing"}
	var final: Dictionary = view.attempts.back()
	if final.state == "held": return {"ok": true, "mode": "attempts"}
	if not store.has(scope.server_key, scope.owner, room_id, int(final.position), final.link): return {"ok": false, "status": 0, "code": "history_missing"}
	var sent := await upload(room_id, scope, int(final.position))
	return {"ok": true, "mode": "attempts", "restored": true} if sent.get("ok", false) else sent

## Every completed pair of every attempt this phone keeps for the room, rebuilt
## from the stored bytes (for the Replays cache).
func local_pairs(server_key: String, owner: String, view: Dictionary) -> Array:
	var room: Dictionary = view.room
	var chapter := Registry.resolve(room)
	var result: Array = []
	for item: Dictionary in view.attempts:
		if not store.has(server_key, owner, room.room_id, int(item.position), item.link): continue
		for pair_id: String in item.pair_ids:
			var pair := local_pair(server_key, owner, room.room_id, chapter, pair_id)
			if not pair.is_empty(): result.append(pair)
	return result

## One completed pair of an attempt this phone keeps, rebuilt from the attempt's last
## checkpoint (which nests every stage once), or {} when this phone lacks it.
func local_pair(server_key: String, owner: String, room_id: String, chapter_key: String, pair_id: String) -> Dictionary:
	var found := RegEx.create_from_string("^p([0-9]{1,2})-([0-7])$").search(pair_id)
	if found == null: return {}
	var position := int(found.get_string(1))
	var stage := int(found.get_string(2))
	var loaded: Dictionary = store.read_attempt(server_key, owner, room_id, position)
	if not loaded.get("ok", false): return {}
	var blob: Variant = JSON.parse_string(loaded.bytes.get_string_from_utf8())
	if not blob is Dictionary or not blob.get("checkpoint") is Dictionary or not Typed.equal(blob.get("room_id"), room_id): return {}
	var checkpoint: Dictionary = blob.checkpoint
	if Typed.equal(blob.get("format_version"), 2.0): checkpoint = _open_checkpoint(owner, room_id, chapter_key, blob, stage)
	if checkpoint.is_empty(): return {}
	var pair := CheckpointPairs.pair(chapter_key, checkpoint, stage, position)
	if not pair.is_empty(): pair.pair_id = pair_id
	return pair

## Open turns fingerprints (format 2): stage `stage`'s flat checkpoint from the
## attempt, nested from this phone's copies, which first keep every turn the
## attempt still holds in full. {} when this phone lacks a turn.
static func _open_checkpoint(owner: String, room_id: String, chapter_key: String, blob: Dictionary, stage: int) -> Dictionary:
	var copies := OpenTurnStore.new(owner, room_id)
	var flats: Array = blob.get("checkpoints", []) if blob.get("checkpoints") is Array else []
	_keep_held_turns(copies, blob)
	# The attempt's own flat checkpoints stand in for the earlier stages this phone never proved.
	var known := {}
	for item: Variant in flats:
		if item is Dictionary and item.get("checkpoint_hash") is String: known[item.checkpoint_hash] = item
	for item: Variant in flats:
		if item is Dictionary and Typed.as_int(item.get("stage_index"), -1) == stage + 1: return copies.nested(chapter_key, item, known)
	return {}

## Keeps every turn a format 2 attempt still holds in full, under the stage its flat checkpoint names.
static func _keep_held_turns(copies: RefCounted, blob: Dictionary) -> void:
	if not blob.get("checkpoints") is Array or not blob.get("turns") is Array: return
	for item: Variant in blob.checkpoints:
		if not item is Dictionary or not item.get("turn_hashes") is Array: continue
		for turn: Variant in blob.turns:
			if OpenTurnStore.full(turn) and turn.recording_hash in item.turn_hashes: copies.keep_turn(Typed.as_int(item.get("stage_index"), 0) - 1, turn)
