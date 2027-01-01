extends RefCounted
## The match queue's requests (server contract: backend MatchQueue, one instance per
## mode) through the app's one request queue (services/rooms_api.gd request_json), and
## what this phone keeps of them. Two modes, each with its own queues and its own limit:
## "duel" (Duels) and "friend" (public Play with a friend). Hosting a room is not a queue.
## - read(mode): GET /v1/queue/<mode>/me, this player's entries, each waiting, paused (a
##   games cap holds it, it keeps its place) or matched (a duel or a room was made).
## - join(mode, levels): POST /v1/queue/<mode> {levels, key}. One idempotency key is made
##   for a level set and kept until the server answers, so a tap again, a retry after a lost
##   reply and two taps at once all mean the same entry, never two. A set that is already
##   queued merges into its entry on the server.
## - leave(mode, entry_id): DELETE /v1/queue/<mode>/<entry>. Leaving twice, or leaving an
##   entry that matched or expired meanwhile, ends the same: the entry is gone.
## The energy sprout (owner, 2026-12-13): a public queue spends one when it is joined and gives it
## back when the queue ends with no match (a leave, or the 2 days running out), never above the
## sprout limit. The server holds the only meter and says it in the `energy` part of every join,
## leave and read (services/wallet_reply.gd note_duel, the part with the newest server time
## stands), so nothing here adds or takes a sprout: a refused join (energy_empty) marks the kept
## meter empty, and the screens answer it with the existing out-of-energy words. A leave answer
## says `refunded`; a queue that ran out (or a match nobody played) says it as an "expired" entry with
## `refunded` in a read, told once by the expired game card (services/expired_games.gd). Hosting a room spends nothing.
## Answers come out of order: each request takes a number as it is asked, and only an answer
## newer than the last one applied changes what is kept, so a read that was out when a leave
## went never brings the entry back. A left entry stays hidden even from a later read until
## the server stops listing it. Every answer is checked before use; one this build cannot
## read is a failure, never a partial list. Match found is shown once per match, ever: the
## shown mark is kept in the seen file (services/expired_games.gd keep, per player) so Later and a
## restart both stay quiet (announce, mark_shown). The entry stays in the list as its room.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Typed = preload("res://services/typed_values.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const WalletReply = preload("res://services/wallet_reply.gd")
const DuelEnergy = preload("res://services/duel_energy.gd")
const ExpiredGames = preload("res://services/expired_games.gd")
const DisplayNames = preload("res://services/display_names.gd")
const PREFIX := "/v1/queue/"
const MODES := ["duel", "friend"]
const STATES := ["waiting", "paused", "matched", "expired"]
## The queues one player may hold in one mode (backend), when no read said another.
const LIMIT := 5
const MAX_ENTRIES := 12
const MAX_LEVELS := 64

var _api: Node
var _owner: String
## mode -> Array of entries as read.
var _entries := {"duel": [], "friend": []}
var _limits := {"duel": LIMIT, "friend": LIMIT}
## mode -> whether a read ever answered.
var _known := {"duel": false, "friend": false}
## Request numbers: the last one asked, and the last one applied, per mode.
var _asked := {"duel": 0, "friend": 0}
var _applied := {"duel": 0, "friend": 0}
## "mode|levels" -> the idempotency key of a join with no answer yet.
var _keys: Dictionary = {}
## Seconds before each further try of an Accept (a test shortens them).
var accept_waits: Array = [2.0, 8.0, 30.0]
## Entries this phone left: hidden from reads until the server stops listing them.
var _left: Dictionary = {}
## Matches Match found was already shown for, and expired queues that were told.
var _shown: Dictionary = {}
## Rooms a match made, kept for the session even after the entry leaves the list: a stranger's room (stranger_room).
var _matched_rooms: Dictionary = {}
## The file the shown marks live in (a test points it elsewhere).
var seen_path := ExpiredGames.PATH
static var _shared: RefCounted

## One client per signed-in player, so the screens share it.
static func shared(api: Node, owner: String) -> RefCounted:
	if _shared == null or _shared._api != api or _shared._owner != owner: _shared = LazyScripts.fetch("res://services/queue_client.gd").new(api, owner)
	return _shared

## Whether the player last seen here waits in any queue.
static func any_waiting() -> bool:
	return _shared != null and (_shared.waiting("duel") or _shared.waiting("friend"))

func _init(api: Node, owner: String) -> void:
	_api = api
	_owner = owner

## This player's entries in `mode`, as last read (and changed by joins and leaves since).
func entries(mode: String) -> Array:
	return _entries.get(mode, [])

## Whether a read of `mode` ever answered: before that, "In N of 5 queues" has no number.
func known(mode: String) -> bool:
	return _known.get(mode, false)

func limit(mode: String) -> int:
	return int(_limits.get(mode, LIMIT))

## The queues in `mode` that wait for a match: a matched entry is a game now, not a queue.
func queued(mode: String) -> Array:
	return entries(mode).filter(func(entry: Dictionary) -> bool: return entry.state in ["waiting", "paused"])

func count(mode: String) -> int:
	return queued(mode).size()

## Whether any queue in `mode` is waiting for a match, so a screen may read again on its own.
func waiting(mode: String) -> bool:
	return entries(mode).any(func(entry: Dictionary) -> bool: return entry.state == "waiting")

## The entry named `entry_id`, or {}.
func entry(mode: String, entry_id: String) -> Dictionary:
	for item: Dictionary in entries(mode):
		if item.entry_id == entry_id: return item
	return {}

## The first matched entry whose Match found card was not shown yet, or {}.
func announce(mode: String) -> Dictionary:
	for item: Dictionary in entries(mode):
		if item.state == "matched" and not shown(item): return item
	return {}

## Whether Match found was already shown for this matched entry, in this session or an earlier one.
func shown(item: Dictionary) -> bool:
	return _shown.has(_match_key(item)) or ExpiredGames.seen(_owner, ExpiredGames.MATCH_SHOWN, _match_key(item), seen_path)

## Whether `room_id` is a room this player's queue match made: its partner is a stranger, so Report is offered.
func stranger_room(mode: String, room_id: String) -> bool:
	if room_id.is_empty(): return false
	if _matched_rooms.has(mode + "|" + room_id): return true
	return entries(mode).any(func(item: Dictionary) -> bool: return item.state == "matched" and item.match.room_id == room_id)

func mark_shown(item: Dictionary) -> void:
	_shown[_match_key(item)] = true
	ExpiredGames.keep(_owner, ExpiredGames.MATCH_SHOWN, _match_key(item), seen_path)

static func _match_key(item: Dictionary) -> String:
	return str(item.get("match", {}).get("match_id", item.entry_id))

## {ok, entries} or {ok: false, code}.
func read(mode: String) -> Dictionary:
	if not mode in MODES: return {"ok": false, "code": "invalid_mode"}
	var number := _ask(mode)
	var response: Dictionary = await _api.request_json(HTTPClient.METHOD_GET, PREFIX + mode + "/me")
	return _settle(mode, number, response)

## Joins the queue for `levels` (chapter keys, picked order kept for the card's pictures).
## {ok, entries} or {ok: false, code, retryable}.
func join(mode: String, levels: Array) -> Dictionary:
	if not mode in MODES: return {"ok": false, "code": "invalid_mode"}
	var picked: Array = []
	for key: Variant in levels:
		if key is String and not key.is_empty() and not picked.has(key): picked.append(key)
	if picked.is_empty() or picked.size() > MAX_LEVELS: return {"ok": false, "code": "invalid_levels"}
	var signature := mode + "|" + ",".join(_sorted(picked))
	if not _keys.has(signature): _keys[signature] = RoomsApi.new_key()
	var key: String = _keys[signature]
	var number := _ask(mode)
	var response: Dictionary = await _api.request_json(HTTPClient.METHOD_POST, PREFIX + mode, {"schema_version": 1, "idempotency_key": key, "levels": picked})
	# A server's answer, a refusal included, settles the key: the next tap is a new join. A lost reply keeps it.
	if response.get("ok", false) or (int(response.get("status", 0)) >= 400 and int(response.get("status", 0)) < 500 and not bool(response.get("retryable", false))): _keys.erase(signature)
	return _settle(mode, number, response)

## Accept on a friend match's card or toast: the server counts the tap as this player's answer, so a player whose
## partner plays first is never expired for waiting. Nothing shows either way; a request that drops is sent again
## after each of accept_waits seconds (the server takes a repeat as the same answer).
func accept(room_id: String) -> void:
	if room_id.is_empty(): return
	for wait: float in [-1.0] + accept_waits:
		if wait >= 0.0: await (Engine.get_main_loop() as SceneTree).create_timer(wait).timeout
		# Another player signed in meanwhile.
		if not is_instance_valid(_api) or str(_api.get("player_id")) != _owner: return
		var item := matched("friend", room_id)
		# A tapped alert can come before anything read the queue (a fresh start, a while away).
		if item.is_empty():
			var listed: Dictionary = await read("friend")
			item = matched("friend", room_id)
			if item.is_empty():
				if listed.ok: return
				continue
		var response: Dictionary = await _api.request_json(HTTPClient.METHOD_POST, PREFIX + "friend/" + str(item.entry_id).uri_encode() + "/accept")
		if response.get("ok", false) or not bool(response.get("retryable", true)): return

## The kept entry whose match made `target_id` (its room or its duel), or {}.
func matched(mode: String, target_id: String) -> Dictionary:
	for item: Dictionary in entries(mode):
		if item.state == "matched" and target_id in [str(item.match.get("room_id", "")), str(item.match.get("duel_id", ""))]: return item
	return {}

## Leaves the queue `entry_id`. It is hidden at once; an entry the server no longer has counts as left.
## `queued_only`: a match made meanwhile stays, and the answer says "matched" (backend queue/match-queue.ts).
func leave(mode: String, entry_id: String, queued_only: bool = false) -> Dictionary:
	if not mode in MODES or entry_id.is_empty(): return {"ok": false, "code": "invalid_mode"}
	var before := entry(mode, entry_id)
	# A join whose reply was lost keeps its key; sent again after this leave it would only answer "ended".
	for signature: String in _keys.keys():
		if signature.begins_with(mode + "|"): _keys.erase(signature)
	_left[entry_id] = true
	_entries[mode] = entries(mode).filter(func(item: Dictionary) -> bool: return item.entry_id != entry_id)
	var number := _ask(mode)
	var response: Dictionary = await _api.request_json(HTTPClient.METHOD_DELETE, PREFIX + mode + "/" + entry_id.uri_encode() + ("/waiting" if queued_only else ""))
	# Only the queue's own answer: an older server has no /waiting, and its plain 404 left the entry queued.
	if str(response.get("code", "")) == "queue_entry_not_found":
		_applied[mode] = maxi(int(_applied[mode]), number)
		return {"ok": true, "entries": entries(mode)}
	# Still listed as matched: the match landed first, so there was no queue to leave and the entry stays.
	var data: Variant = response.get("data")
	var found := false
	if response.get("ok", false) and data is Dictionary and data.get("entries") is Array:
		found = data.entries.any(func(raw: Variant) -> bool: return raw is Dictionary and raw.get("entry_id") == entry_id and raw.get("state") == "matched")
	if found: _left.erase(entry_id)
	var settled := _settle(mode, number, response)
	if found and settled.ok: settled["matched"] = true
	if not settled.ok:
		# Still queued as far as this phone knows: it shows again, and a read says the rest.
		_left.erase(entry_id)
		if not before.is_empty() and entry(mode, entry_id).is_empty(): _entries[mode] = entries(mode) + [before]
	return settled

## Changes a queue's levels (the row's Levels button). The server has no edit: the old queue is left
## (its sprout comes back) and the new set joined (it takes one), so the player keeps the same
## sprout; the place in line starts over. A join that fails puts the old queue back.
func replace(mode: String, old_id: String, levels: Array) -> Dictionary:
	var old := entry(mode, old_id)
	if not old.is_empty() and _sorted(old.levels) == _sorted(levels): return {"ok": true, "entries": entries(mode), "refunded": false}
	var left := await leave(mode, old_id, true)
	# A match made meanwhile is the answer: no second queue, no second sprout; the screen shows Match found.
	if not left.ok or left.get("matched", false): return left
	var joined := await join(mode, levels)
	if joined.ok or old.is_empty(): return joined
	# A lost reply may still have joined the new set: only a list without it says to put the old queue back.
	if int(joined.get("status", 0)) == 0:
		var now := await read(mode)
		if not now.ok: return joined
		if entries(mode).any(func(item: Dictionary) -> bool: return _sorted(item.levels) == _sorted(levels)): return now
	await join(mode, old.levels)
	return joined

func _ask(mode: String) -> int:
	_asked[mode] = int(_asked[mode]) + 1
	return int(_asked[mode])

func _settle(mode: String, number: int, response: Dictionary) -> Dictionary:
	if not response.get("ok", false):
		if str(response.get("code", "")) == "energy_empty": DuelEnergy.shared().note_empty(_server(), _owner)
		return {"ok": false, "code": str(response.get("code", "")), "retryable": bool(response.get("retryable", true)), "status": int(response.get("status", 0)), "error": str(response.get("error", ""))}
	var data: Variant = response.get("data")
	if not data is Dictionary or not _readable(data): return {"ok": false, "code": "invalid_queue", "retryable": true, "status": 0}
	WalletReply.note_duel(_server(), _owner, data, DuelEnergy.shared())
	_apply(mode, number, data)
	return {"ok": true, "entries": entries(mode), "refunded": Typed.equal(data.get("refunded"), true)}

func _server() -> String:
	var base: Variant = _api.get("base_url") if is_instance_valid(_api) else null
	return base if base is String else ""

## Whether a reply's entries (the list, or a lone entry) all read.
func _readable(data: Dictionary) -> bool:
	if data.has("entries"):
		if not data.entries is Array or (data.entries as Array).size() > MAX_ENTRIES: return false
		for raw: Variant in data.entries:
			if valid_entry(raw).is_empty(): return false
	if data.has("entry") and valid_entry(data.entry).is_empty(): return false
	return data.has("entries") or data.has("entry")

## Keeps a reply's entries when it is newer than what was applied. A lone entry (a join's) joins the list.
func _apply(mode: String, number: int, data: Dictionary) -> void:
	if number <= int(_applied[mode]): return
	_applied[mode] = number
	if data.get("entries") is Array:
		var listed: Array = []
		var present := {}
		for raw: Variant in data.entries:
			var item := valid_entry(raw)
			present[item.entry_id] = true
			if item.state == "expired":
				# Ended with no game: gone from the list, told once as an expired game.
				if not _shown.has("x:" + item.entry_id) and not _left.has(item.entry_id):
					ExpiredGames.note(_owner, ExpiredGames.QUEUE_DUEL if mode == "duel" else ExpiredGames.QUEUE_FRIEND, item.entry_id, {"refunded": item.refunded})
				_shown["x:" + item.entry_id] = true
			elif not _left.has(item.entry_id): listed.append(item)
		# The server no longer lists an entry this phone left: nothing to hide any more.
		for gone: Variant in _left.keys():
			if not present.has(gone): _left.erase(gone)
		_entries[mode] = listed
		_note_rooms(mode, listed)
		_known[mode] = true
		_limits[mode] = clampi(Typed.as_int(data.get("limit"), int(_limits[mode])), 1, 20)
	elif data.get("entry") != null:
		var item := valid_entry(data.entry)
		var kept: Array = entries(mode).filter(func(other: Dictionary) -> bool: return other.entry_id != item.entry_id)
		kept.append(item)
		_entries[mode] = kept
		_note_rooms(mode, [item])
		_left.erase(item.entry_id)
		_known[mode] = true

func _note_rooms(mode: String, items: Array) -> void:
	for item: Dictionary in items:
		if item.state == "matched" and not item.match.room_id.is_empty(): _matched_rooms[mode + "|" + item.match.room_id] = true

## An entry as the server sends it, checked, or {}:
## {entry_id, state, refunded, levels, wait_s (the shortest wait in seconds, -1 none), party, members, match}
## where match is {} until matched, else {match_id, level, room_id, duel_id, board, members, expires_ms}.
static func valid_entry(raw: Variant) -> Dictionary:
	if not raw is Dictionary: return {}
	var entry_id: Variant = raw.get("entry_id")
	if not entry_id is String or entry_id.is_empty() or entry_id.length() > 80: return {}
	if not raw.get("state") in STATES: return {}
	var levels: Variant = raw.get("levels")
	if not levels is Array or (levels as Array).is_empty() or (levels as Array).size() > MAX_LEVELS: return {}
	var keys: Array = []
	for key: Variant in levels:
		if not key is String or key.is_empty(): return {}
		keys.append(key)
	var members: Array = []
	if raw.get("members") is Array:
		for id: Variant in raw.members:
			if id is String and not id.is_empty(): members.append(id)
	var found := {}
	if raw.state == "matched":
		var made: Variant = raw.get("match")
		if not made is Dictionary or not made.get("match_id") is String: return {}
		var who: Array = []
		if made.get("members") is Array:
			for id: Variant in made.members:
				if id is String and not id.is_empty(): who.append(id)
		found = {"match_id": made.match_id, "level": str(made.get("level", "")), "room_id": str(made.get("room_id", "")), "duel_id": str(made.get("duel_id", "")),
			"board": str(made.get("board", "")), "members": who, "expires_ms": Typed.as_int(made.get("expires_in_ms"), -1)}
		# A friend room's stranger who shows their name (backend queue/match-queue.ts partnerName); checked as any name from a room.
		var named: Variant = made.get("partner_name")
		if named is String and DisplayNames.valid_remote(named): found["partner_name"] = named
	return {"entry_id": entry_id, "state": raw.state, "refunded": Typed.equal(raw.get("refunded"), true), "levels": keys, "wait_s": Typed.as_int(raw.get("shortest_wait_s"), -1),
		"party": Typed.equal(raw.get("party"), true), "members": members, "match": found}

static func _sorted(values: Array) -> Array:
	var copy := values.duplicate()
	copy.sort()
	return copy
