extends RefCounted
## This phone's own count of its solo play since the last send the server confirmed: ticks
## played, and finished chapters per level id. It feeds the player's stats only (backend
## player-stats.ts noteTally); it pays no XP, Pollen or anything else.
##
## It rides on a clear-claims request the client already makes (services/pollen_client.gd):
## with a clear claim that goes anyway, or alone when SEND_EVERY has passed since the last
## confirmed send. Never on a timer of its own. One send has a sequence number; a send whose
## reply was lost goes again with the same number and the server counts it once. The server
## bounds what it takes, so a phone that is offline for days just sends one larger tally.
##
## Counting starts once the server has said it takes a tally (set_on, from its capabilities)
## and is kept in one small file written whole with AtomicFile. A file that cannot be read
## reads as empty: the count starts again, nothing else is lost.
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")

const PATH := "user://solo_tally.json"
const VERSION := 1
## A tally with nothing to claim waits this long (seconds) after the last confirmed send.
const SEND_EVERY := 4 * 3600
const MAX_LEVELS := 64
const MAX_TICKS := 4000000000
const MAX_SEQ := 2147483647
const LEVEL_PATTERN := "^[a-z0-9-]{1,40}$"

static var _level := RegEx.create_from_string(LEVEL_PATTERN)
static var _shared: RefCounted = null

var path := PATH
var _on := false
var _next_seq := 1
var _sent_at := 0
var _open := {"ticks": 0, "plays": {}}
var _pending := {}

static func shared() -> RefCounted:
	if _shared == null: _shared = load("res://services/solo_tally.gd").new()
	return _shared

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

func _init(storage_path: String = PATH) -> void:
	path = storage_path
	_load()

## Whether the server takes a tally (its capabilities). Off, nothing is counted or sent.
func set_on(on: bool) -> void:
	if _on == on: return
	_on = on
	_save()

func is_on() -> bool:
	return _on

## One accepted solo turn: its ticks, and `finished` when it closed the chapter.
func record(level_id: String, ticks: int, finished: bool) -> void:
	if not _on or _level.search(level_id) == null: return
	var plays: Dictionary = _open.plays
	if finished and (plays.has(level_id) or plays.size() < MAX_LEVELS): plays[level_id] = mini(MAX_TICKS, int(plays.get(level_id, 0)) + 1)
	_open.ticks = mini(MAX_TICKS, int(_open.ticks) + maxi(0, ticks))
	_save()

func _empty(part: Dictionary) -> bool:
	return int(part.ticks) <= 0 and (part.plays as Dictionary).is_empty()

## The tally to send now, as the route takes it ({seq, ticks, plays}), or {}. A send that was
## not confirmed comes back unchanged. A new one is made when `with_claims` (a clear claim goes
## anyway) or SEND_EVERY has passed. `claimed` says whether a level's first clear still waits
## for its own claim, which already counts that game once, so it is left out of the plays.
func take(now: int, with_claims: bool, claimed: Callable = Callable()) -> Dictionary:
	if not _on: return {}
	if not _pending.is_empty(): return _body(_pending)
	if _empty(_open) or not (with_claims or now - _sent_at >= SEND_EVERY): return {}
	var plays: Dictionary = {}
	for level: String in _open.plays:
		var n := int(_open.plays[level]) - (1 if claimed.is_valid() and claimed.call(level) else 0)
		if n > 0: plays[level] = n
	var ticks := int(_open.ticks)
	_open = {"ticks": 0, "plays": {}}
	if ticks <= 0 and plays.is_empty():
		_save()
		return {}
	_pending = {"seq": _next_seq, "ticks": ticks, "plays": plays}
	_next_seq = _next_seq % MAX_SEQ + 1
	_save()
	return _body(_pending)

## The server counted this send: forget it, and the wait for the next starts now.
func confirm(seq: Variant, now: int) -> void:
	if _pending.is_empty() or not Typed.equal(seq, _pending.seq): return
	_pending = {}
	_sent_at = now
	_save()

static func _body(tally: Dictionary) -> Dictionary:
	return {"seq": tally.seq, "ticks": tally.ticks, "plays": (tally.plays as Dictionary).duplicate()}

# --- File ------------------------------------------------------------------

static func _count(value: Variant, top: int) -> bool:
	return Typed.whole_number(value) and float(value) >= 0.0 and float(value) <= float(top)

## Level counts as read from the file, every one checked; null when any fails.
static func _plays(value: Variant) -> Variant:
	if not value is Dictionary or value.size() > MAX_LEVELS: return null
	var plays: Dictionary = {}
	for level: Variant in value:
		if not level is String or _level.search(level) == null or not _count(value[level], MAX_TICKS): return null
		plays[level] = Typed.as_int(value[level])
	return plays

func _load() -> void:
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool:
		return value is Dictionary and Typed.equal(value.get("schema_version"), VERSION))
	if not parsed is Dictionary: return
	var open_plays: Variant = _plays(Typed.as_dict(parsed.get("open")).get("plays"))
	var pending := Typed.as_dict(parsed.get("pending"))
	var pending_plays: Variant = _plays(pending.get("plays"))
	if open_plays == null or not _count(Typed.as_dict(parsed.get("open")).get("ticks"), MAX_TICKS): return
	if not pending.is_empty() and (pending_plays == null or not _count(pending.get("ticks"), MAX_TICKS) or not _count(pending.get("seq"), MAX_SEQ) or int(pending.seq) < 1): return
	if not _count(parsed.get("next_seq"), MAX_SEQ) or int(parsed.next_seq) < 1 or not _count(parsed.get("sent_at"), 9007199254740991): return
	_on = Typed.equal(parsed.get("on"), true)
	_next_seq = Typed.as_int(parsed.next_seq)
	_sent_at = Typed.as_int(parsed.sent_at)
	_open = {"ticks": Typed.as_int(parsed.open.ticks), "plays": open_plays}
	if not pending.is_empty(): _pending = {"seq": Typed.as_int(pending.seq), "ticks": Typed.as_int(pending.ticks), "plays": pending_plays}

func _save() -> bool:
	return AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "on": _on, "next_seq": _next_seq, "sent_at": _sent_at, "open": _open, "pending": _pending}))
