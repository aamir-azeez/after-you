extends RefCounted
## This phone's own count of its solo play since the last send the server confirmed: ticks
## played, and finished chapters per level id. It feeds the player's stats only (backend
## player-stats.ts noteTally); it pays no XP, Pollen or anything else.
##
## The ticks are the time a solo level is live (relay_preview.gd hands them over in chunks),
## kept turns or not: retries, falls and a level left halfway count too. Counting goes on while
## signed out, offline or with the server not taking a tally; only the send waits for it.
##
## It rides on a clear-claims request the client already makes (services/pollen_client.gd):
## with a clear claim that goes anyway, or alone when SEND_EVERY has passed since the last
## confirmed send. Never on a timer of its own. One send has a sequence number; a send whose
## reply was lost goes again with the same number and the server counts it once. The server
## bounds what it takes to the real time since its last tally, so one send here carries at most
## the time since the last confirmed send and the rest waits for a later one (allowance).
##
## The server's word on taking a tally (set_on, from its capabilities) gates sending only.
## The count is kept in one small file written whole with AtomicFile. A file that cannot be read
## reads as empty: the count starts again, nothing else is lost.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const WorkerReaper = preload("res://services/worker_reaper.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const Typed = preload("res://services/typed_values.gd")

const PATH := "user://solo_tally.json"
const VERSION := 1
## A tally with nothing to claim waits this long (seconds) after the last confirmed send.
const SEND_EVERY := 3600
const TICK_RATE := 30
## The server's bounds on one tally's ticks (backend player-stats.ts noteTally): the real time
## since its last tally, a first one up to a week, any one up to two weeks. A send keeps under them
## by MARGIN seconds, so the phone's clock and the server's never cut a send short.
const FIRST_SPAN := 7 * 86400
const MAX_SPAN := 14 * 86400
const MARGIN := 60
## One saved solo turn counts at most this much when carried over (turns are at most 10 minutes).
const MAX_SAVED_TURN := 20 * 60 * TICK_RATE
const MAX_JOURNAL_BYTES := 4 * 1024 * 1024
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
## Whether the time of solo turns saved before this count began was added once (carry_saved).
var _carried := false
var _carrying := false

static func shared() -> RefCounted:
	if _shared == null: _shared = LazyScripts.fetch("res://services/solo_tally.gd").new()
	return _shared

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

func _init(storage_path: String = PATH) -> void:
	path = storage_path
	_load()

## Whether the server takes a tally (its capabilities). Off, the count goes on and nothing is sent.
func set_on(on: bool) -> void:
	if _on == on: return
	_on = on
	_save()

func is_on() -> bool:
	return _on

## Ticks a solo level was live for, kept turns or not.
func add_time(ticks: int) -> void:
	if ticks <= 0: return
	_open.ticks = mini(MAX_TICKS, int(_open.ticks) + ticks)
	_save()

## One solo game: a chapter finished solo.
func record_finish(level_id: String) -> void:
	var plays: Dictionary = _open.plays
	if _level.search(level_id) == null or not (plays.has(level_id) or plays.size() < MAX_LEVELS): return
	plays[level_id] = mini(MAX_TICKS, int(plays.get(level_id, 0)) + 1)
	_save()

## Before this count took every solo second, only kept turns were counted, and only from 0.9.0:
## the time of the solo turns still saved on this phone (`paths`: each chapter's journal, with its
## kept attempts) is added once. What the earlier count still holds unsent is in those turns, so it
## is taken off. `wanted` false (a brand new install, whose journals can only be a restore from
## another phone that counted them) marks it done with nothing added. The journals are read on a
## worker thread; a quit before it ends leaves it for the next start.
func carry_saved(wanted: bool, paths: Array) -> void:
	if _carried or _carrying: return
	_carrying = true
	if wanted:
		var counted := int(_open.ticks) + int(_pending.get("ticks", 0))
		var saved: Variant = await WorkerReaper.run(Callable(LazyScripts.fetch("res://services/solo_tally.gd"), "saved_ticks").bind(paths.duplicate()))
		if not saved is int:
			_carrying = false
			return
		_open.ticks = mini(MAX_TICKS, int(_open.ticks) + maxi(0, int(saved) - counted))
	_carrying = false
	_carried = true
	_save()

func carried() -> bool:
	return _carried

func _empty(part: Dictionary) -> bool:
	return int(part.ticks) <= 0 and (part.plays as Dictionary).is_empty()

## The tally to send now, as the route takes it ({seq, ticks, plays}), or {}. A send that was
## not confirmed comes back unchanged. A new one is made when `with_claims` (a clear claim goes
## anyway) or SEND_EVERY has passed. `claimed` says whether a level's first clear still waits
## for its own claim, which already counts that game once, so it is left out of the plays.
## Ticks beyond allowance(now) stay for a later send.
func take(now: int, with_claims: bool, claimed: Callable = Callable()) -> Dictionary:
	if not _on: return {}
	if not _pending.is_empty(): return _body(_pending)
	# A clock set back behind the last send starts the wait again from now, never stalls it.
	if now < _sent_at: _sent_at = now
	if _empty(_open) or not (with_claims or now - _sent_at >= SEND_EVERY): return {}
	var plays: Dictionary = {}
	for level: String in _open.plays:
		var n := int(_open.plays[level]) - (1 if claimed.is_valid() and claimed.call(level) else 0)
		if n > 0: plays[level] = n
	var ticks := mini(int(_open.ticks), allowance(now))
	# The games left out (their first clear's claim counts them) are done with either way.
	_open = {"ticks": int(_open.ticks) - ticks, "plays": {}}
	if ticks <= 0 and plays.is_empty():
		_save()
		return {}
	_pending = {"seq": _next_seq, "ticks": ticks, "plays": plays}
	_next_seq = _next_seq % MAX_SEQ + 1
	_save()
	return _body(_pending)

## The most ticks one send may carry now: the time since the last confirmed send, as the server bounds it.
func allowance(now: int) -> int:
	var span := FIRST_SPAN if _sent_at <= 0 else now - _sent_at
	return maxi(0, mini(span, MAX_SPAN) - MARGIN) * TICK_RATE

## The server counted this send: forget it, and the wait for the next starts now.
func confirm(seq: Variant, now: int) -> void:
	if _pending.is_empty() or not Typed.equal(seq, _pending.seq): return
	_pending = {}
	_sent_at = now
	_save()

static func _body(tally: Dictionary) -> Dictionary:
	return {"seq": tally.seq, "ticks": tally.ticks, "plays": (tally.plays as Dictionary).duplicate()}

# --- Saved solo turns ----------------------------------------------------------

## The ticks of every solo turn saved in these journals and their kept attempts (attempt_archive.gd).
## Read only: a file that is missing, too big or not a journal adds nothing.
static func saved_ticks(paths: Array) -> int:
	var total := 0
	for path: Variant in paths:
		if not path is String or path.is_empty(): continue
		for candidate: String in AtomicFile.read_candidates(path):
			var journal: Variant = _read(candidate)
			if journal is Dictionary and journal.get("relay") is Dictionary:
				total += _state_ticks(journal.relay)
				break
		var directory := DirAccess.open(path.get_base_dir())
		if directory == null: continue
		var prefix: String = path.get_file() + ".attempt-"
		for filename: String in directory.get_files():
			if not filename.begins_with(prefix) or not filename.ends_with(".json"): continue
			var archive: Variant = _read(path.get_base_dir().path_join(filename))
			if archive is Dictionary and archive.get("relay") is Dictionary: total += _state_ticks(archive.relay)
	return mini(total, MAX_TICKS)

static func _read(file_path: String) -> Variant:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null or file.get_length() > MAX_JOURNAL_BYTES: return null
	return JSON.parse_string(file.get_as_text())

## A journal state's kept turns: each pair's two and its passes, the open first turn and its passes.
static func _state_ticks(state: Dictionary) -> int:
	var turns: Array = [state.get("a")]
	turns.append_array(_list(state.get("passes")))
	for pair: Variant in _list(state.get("pairs")):
		if pair is Dictionary: turns.append_array(OpenTurns.pair_turns(pair))
	var total := 0
	for turn: Variant in turns:
		if turn is Dictionary and _count(turn.get("duration_ticks"), MAX_SAVED_TURN): total += int(turn.duration_ticks)
	return total

static func _list(value: Variant) -> Array:
	return value if value is Array else []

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
	_carried = Typed.equal(parsed.get("carried"), true)
	_next_seq = Typed.as_int(parsed.next_seq)
	_sent_at = Typed.as_int(parsed.sent_at)
	_open = {"ticks": Typed.as_int(parsed.open.ticks), "plays": open_plays}
	if not pending.is_empty(): _pending = {"seq": Typed.as_int(pending.seq), "ticks": Typed.as_int(pending.ticks), "plays": pending_plays}

func _save() -> bool:
	return AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "on": _on, "next_seq": _next_seq, "sent_at": _sent_at, "open": _open, "pending": _pending, "carried": _carried}))
