extends RefCounted
## Finished turns the server has not confirmed, in rooms that are not open. This
## is the one place that decides what happens to them, so a room's turn never
## holds another room.
##
## The turn itself stays in its room's journal (services/relay_room_coordinator.gd):
## the exact request, saved before it was first sent. Nothing here copies it or
## writes that journal; the room settles it when it opens. One small file per
## player only lists the rooms that have one: {"key": the request's idempotency
## key, "" until the journal is read, "answered": the server took or refused it}.
##
## send() sends each turn again exactly as it was saved, one at a time. The
## server gives a request it already took the same receipt, so a turn can go any
## number of times and is taken once. Main calls it at a few moments (the launch
## and resume read, back online, the rooms page) and nothing repeats by itself:
## after a failure the room waits longer each time before a moment tries again.
signal changed(sent: bool)

const Coordinator = preload("res://services/relay_room_coordinator.gd")
const Store = preload("res://services/relay_online_store.gd")
const Typed = preload("res://services/typed_values.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const Proofs = preload("res://services/journey_proofs.gd")
const WAIT_MS := 15000
const WAIT_MAX_MS := 900000
## No reply, a refused sign-in or a rate limit is about every turn, not one room.
const STOPS_ALL := [0, 401, 429]

## Tests move the waits on instead of sleeping.
static var test_ahead_ms := 0

var _session: WeakRef
var _rooms: Dictionary = {}
var _loaded := false
## A file this build cannot read stays as it is; this run then remembers in memory only.
var _writable := false
## Rooms whose journal was read in this run and holds no such turn.
var _nothing: Dictionary = {}
var _waits: Dictionary = {}
## Rooms with a request of their own coordinator out, even one left meanwhile.
var _out: Dictionary = {}
var _sending := false
var _again := false
var _run := 0

func _init(session: RefCounted) -> void:
	_session = weakref(session)

## Another player, or none: nothing in memory stays, and a send still out is dropped.
func reset() -> void:
	_run += 1
	_rooms = {}
	_loaded = false
	_writable = false
	_nothing = {}
	_waits = {}
	_out = {}
	_sending = false
	_again = false

func sending() -> bool:
	return _sending

## The rooms the room list says still have a turn to send.
func rooms_to_send() -> Array:
	var session := _open()
	if session == null: return []
	var rooms: Array = _rooms.keys().filter(func(id: String) -> bool: return not _bound(session, id) and _waiting(id))
	if session.coordinator == null or not _bound(session, session.last_room()) or session.coordinator.busy(): return rooms
	# The last room's journal is in memory, so it speaks for itself.
	var request: Dictionary = session.coordinator.waiting_request()
	if not request.is_empty() and not request.held and not _answered(session.last_room(), request): rooms.append(session.last_room())
	return rooms

## Whether a room that is not open has a turn its journal has not settled yet, so it opens as the room.
func holds(room_id: String) -> bool:
	var session := _open()
	if session == null or _nothing.has(room_id): return false
	if _rooms.has(room_id) and not str(_rooms[room_id].key).is_empty(): return true
	if not _rooms.has(room_id) and room_id != session.last_room(): return false
	var saved: Dictionary = session._store.load_scope(_journal(session, room_id))
	var value: Variant = saved.get("value")
	return saved.get("ok", false) and value is Dictionary and value.get("pending") is Dictionary and not value.pending.is_empty()

## The room stops being the last room: its turn, if it has one, is remembered first.
func note_left(room_id: String) -> void:
	var session := _open()
	if session == null: return
	if _bound(session, room_id): _found(session, room_id, session.coordinator.waiting_request())
	elif not _rooms.has(room_id) and not _nothing.has(room_id): _put(session, room_id, "", false)

## The server no longer has the room, so there is nothing to send its turn to.
func room_gone(room_id: String) -> void:
	var session := _open()
	if session != null: _forget(session, room_id)

## The room's own request goes out, and its reply comes back (RelayOnlineSession.transport).
## A room left meanwhile no longer hears it, so the answer to its turn is noted here.
func went_out(room_id: String) -> void:
	_out[room_id] = true

func came_back(room_id: String, key: String, response: Dictionary) -> void:
	_out.erase(room_id)
	if key.is_empty() or _rooms.get(room_id) != {"key": key, "answered": false} or not _is_answer(room_id, key, response): return
	var session := _open()
	if session == null: return
	_put(session, room_id, key, true)
	changed.emit(true)

## Sends what waits. `back_online`: the phone just reached the server again, so no wait is left.
func send(back_online: bool = false) -> void:
	if back_online: _waits.clear()
	if _sending:
		_again = true
		return
	if _open() == null: return
	_sending = true
	var run := _run
	while true:
		_again = false
		var before := _rooms.duplicate(true)
		await _read_journals(run)
		if run != _run: return
		var sent := await _send_all(run)
		if run != _run: return
		if sent or before != _rooms: changed.emit(sent)
		if not _again or run != _run: break
	if run == _run: _sending = false

## What is not known yet, so the room list can say it even with no server. The
## last room is read too: the app may have closed before it was left.
func _read_journals(run: int) -> void:
	var session := _open()
	if session == null: return
	var last: String = session.last_room()
	for room_id: String in _rooms.keys() + ([last] if not last.is_empty() and not _rooms.has(last) else []):
		if _skipped(session, room_id): continue
		if not _bound(session, room_id) and (_nothing.has(room_id) or not str(_rooms.get(room_id, {}).get("key", "")).is_empty()): continue
		var request: Variant = await _request_of(session, room_id)
		if run != _run or _gone(session): return
		if request is Dictionary and not _skipped(session, room_id): _found(session, room_id, request)

func _send_all(run: int) -> bool:
	var session := _open()
	if session == null: return false
	var sent := false
	for room_id: String in _rooms.keys():
		if not _waiting(room_id) or _skipped(session, room_id) or _now() < int(_waits.get(room_id, {}).get("until", 0)): continue
		# Launched with no server: what it has on is not known yet.
		if session.capabilities.is_empty() and not session.busy():
			await session.load_capabilities(func() -> bool: return run == _run)
			if run != _run or _gone(session): return sent
		if not session.mutations_enabled(): break
		var request: Variant = await _request_of(session, room_id)
		if run != _run or _gone(session): return sent
		if not request is Dictionary:
			_wait(room_id)
			continue
		# Opened, or settled by its room, while its journal was read.
		if _skipped(session, room_id): continue
		_found(session, room_id, request)
		if not _waiting(room_id): continue
		request = request.duplicate(true)
		var response: Dictionary = await session.send_quietly(room_id, request)
		if run != _run or response.get("ignored", false): return sent
		if _is_answer(room_id, request.body.idempotency_key, response):
			sent = true
			# A newer turn of the room keeps its own state.
			if _rooms.get(room_id, {}).get("key") == request.body.idempotency_key: _put(session, room_id, request.body.idempotency_key, true)
			continue
		_wait(room_id, int(response.get("retry_after_ms", 0)))
		if int(response.get("status", 0)) in STOPS_ALL: break
	return sent

## The server's last word on a turn: its receipt, or a refusal (the room says why
## when it opens, and makes a new request where that helps). A build the server
## no longer takes turns from sends it again once it is updated.
static func _is_answer(room_id: String, key: String, response: Dictionary) -> bool:
	var status := int(response.get("status", 0))
	var code := str(response.get("code", ""))
	if not response.get("ok", false): return status != 426 and code not in PlayerCopy.ERR_NEEDS_UPDATE and Coordinator.refused_for_good(status, code)
	var data: Variant = response.get("data")
	var receipt: Variant = data.get("receipt") if data is Dictionary else null
	return receipt is Dictionary and Typed.equal(receipt.get("room_id"), room_id) and Typed.equal(receipt.get("idempotency_key"), key)

func _waiting(room_id: String) -> bool:
	return _rooms.has(room_id) and not _rooms[room_id].answered and not str(_rooms[room_id].key).is_empty()

func _answered(room_id: String, request: Dictionary) -> bool:
	return _rooms.get(room_id) == {"key": request.body.idempotency_key, "answered": true}

## The room on screen, or with a request still out, sends its own turn; a Story room is never played.
func _skipped(session: RefCounted, room_id: String) -> bool:
	return _out.has(room_id) or (_bound(session, room_id) and (session.room_up() or session.coordinator.busy())) or session.archived_room_kind(room_id) == "story"

## What a room's journal holds now, over what was remembered of it. A turn its
## room holds as refused is not sent again by itself.
func _found(session: RefCounted, room_id: String, request: Dictionary) -> void:
	if request.is_empty(): _forget(session, room_id)
	elif request.held or not _answered(room_id, request): _put(session, room_id, request.body.idempotency_key, request.held)

func _wait(room_id: String, at_least: int = 0) -> void:
	var wait := clampi(int(_waits.get(room_id, {}).get("wait", 0)) * 2, WAIT_MS, WAIT_MAX_MS)
	_waits[room_id] = {"wait": wait, "until": _now() + maxi(wait, at_least)}

static func _now() -> int:
	return Time.get_ticks_msec() + test_ahead_ms

static func _bound(session: RefCounted, room_id: String) -> bool:
	return session.coordinator != null and session._bound_room == room_id and not session.coordinator.read_only

static func _journal(session: RefCounted, room_id: String) -> String:
	return "relay-room-v2:" + session._owner + ":" + room_id

## The room's saved request, {} when it has none, or null when its journal cannot be read.
func _request_of(session: RefCounted, room_id: String) -> Variant:
	if _bound(session, room_id): return session.coordinator.waiting_request()
	var raw: bool = session._store.get_script() == Store
	var journal: Dictionary = session._store.capture_scope(_journal(session, room_id)) if raw else session._store.load_scope(_journal(session, room_id))
	return await Reaper.run(Callable(get_script(), "read_request").bind(journal, raw, session._owner, room_id), true)

## The worker: the coordinator's own checks, on private copies, so a turn that
## no longer plays after an update is never sent. It can write nothing.
static func read_request(journal: Dictionary, raw: bool, owner: String, room_id: String) -> Variant:
	var saved: Dictionary = Store.decode_scope(journal) if raw else journal
	if not saved.get("ok", false): return null
	var value: Variant = saved.get("value")
	if not saved.get("found", false) or not value is Dictionary or value.is_empty(): return {}
	if value.get("pending") is Dictionary and value.pending.is_empty(): return {}
	Proofs.prepare_traces()
	var reader := Coordinator.new(Callable(), func(_scope: String) -> Dictionary: return saved, func(_scope: String, _value: Dictionary) -> Dictionary: return {"ok": false},
		func() -> Dictionary: return {"ready": true, "player_id": owner, "epoch": 0})
	return reader.pending() if reader.bind_room(room_id) else null

## The screen that says who is signed in was freed: nothing more can go out for
## it. The turn stays in its journal and on the list for the next one.
static func _gone(session: RefCounted) -> bool:
	return not session._identity.is_valid()

func _open() -> RefCounted:
	var session: RefCounted = _session.get_ref()
	if session == null or _gone(session) or not session._ready(): return null
	if _loaded: return session
	_loaded = true
	var saved: Dictionary = session._store.load_scope("relay-unsent-v1:" + session._owner)
	var value: Variant = saved.get("value")
	_writable = saved.get("ok", false) and (not saved.get("found", false) or _valid(value, session._owner))
	if _writable and saved.get("found", false): _rooms = value.rooms.duplicate(true)
	return session

static func _valid(value: Variant, owner: String) -> bool:
	if not value is Dictionary or value.size() != 3 or not Typed.equal(value.get("schema_version"), 1) or not Typed.equal(value.get("owner_player_id"), owner) or not value.get("rooms") is Dictionary: return false
	return value.rooms.keys().all(func(room_id: Variant) -> bool:
		var entry: Variant = value.rooms[room_id]
		return Typed.valid_id(room_id) and entry is Dictionary and entry.size() == 2 and entry.get("key") is String and entry.key.length() <= 80 and entry.get("answered") is bool)

func _put(session: RefCounted, room_id: String, key: String, answered: bool) -> void:
	var entry := {"key": key, "answered": answered}
	if _rooms.get(room_id) == entry: return
	_rooms[room_id] = entry
	_nothing.erase(room_id)
	_waits.erase(room_id)
	_save(session)

func _forget(session: RefCounted, room_id: String) -> void:
	_nothing[room_id] = true
	_waits.erase(room_id)
	if _rooms.erase(room_id): _save(session)

## A failed save stops nothing: the turn is in its room's journal, and this run remembers it.
func _save(session: RefCounted) -> void:
	if _writable: session._store.save_scope("relay-unsent-v1:" + session._owner, {"schema_version": 1, "owner_player_id": session._owner, "rooms": _rooms.duplicate(true)})
