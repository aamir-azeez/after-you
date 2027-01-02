extends RefCounted
## This phone's own finished together runs, for the leaderboard screen: which
## run on a board is ours (to pin "Your best" and say "Checking"), and our best
## time where the board does not list us.
##
## A run is a finished standalone chapter room with two players. Its id on the
## board is the server's (backend leaderboards/run.ts entryId): a hash of the
## room and the branch it finished on, so only the two members can find it.
## Its time is the sum of every turn's ticks on that branch, read from the
## room's final checkpoint, which nests every pair. A run with catch assistance
## on any turn is kept but marked, since it never ranks. Its `partner` is the
## other member's player id ("" for runs kept before it was), so a celebration
## (presentation/leaderboard_celebration.gd) can dress their pip in the look
## services/turn_looks.gd last heard for them, and its `seat` this player's own in the room (0 the host, 1 the
## guest, -1 for runs kept before it was), so the pair is drawn as it played and as the board's own rows draw it. Its `refused` says who the
## server found without a platform account when it would not post the run
## (REFUSED_YOU, REFUSED_PARTNER, "" for none; presentation/board_feedback_flow.gd).
##
## services/shared_replay_collection.gd calls note() for every chapter room it
## remembers; only a finished one is kept. One small file per phone, newest
## MAX_RUNS runs per player, written whole with services/atomic_file.gd.
const Registry = preload("res://services/chapter_registry.gd")
const Typed = preload("res://services/typed_values.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const TurnLooks = preload("res://services/turn_looks.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const PATH := "user://leaderboard-runs.json"
const OPENINGS_PATH := "res://content/board_openings.json"
const MAX_RUNS := 128
const TICK_RATE := 30
const ENTRY_DOMAIN := "after-you leaderboard entry v1\n"
## Who kept a run off its board for want of a platform account: this player
## (alone or with their partner), or only their partner.
const REFUSED_YOU := "you"
const REFUSED_PARTNER := "partner"

static var _path := PATH
static var _loaded := false
static var _data: Dictionary = {}

## Tests use their own file.
static func use_path(path: String) -> void:
	_path = path
	_loaded = false
	_data = {}

## The board a chapter version ranks on, or "": "<level_id>@<level_version>",
## or "<level_id>-<first 8 of its definition hash>@<level_version>" once the
## chapter has changed since its board opened (content/board_openings.json,
## which the server's leaderboards/boards.ts boardKey reads too). So a changed
## chapter ranks, races and replays on a fresh board, and the board older apps
## still read keeps its runs.
static func board_key(chapter_key: String) -> String:
	var known := Registry.descriptor(chapter_key)
	if known.is_empty(): return ""
	var plain := "%s@%d" % [known.level_id, int(known.level_version)]
	var opened: Variant = _openings().get(plain)
	if opened == null or opened == known.definition_hash: return plain
	return "%s-%s@%d" % [known.level_id, str(known.definition_hash).left(8), int(known.level_version)]

static var _opened: Dictionary = {}
static func _openings() -> Dictionary:
	if _opened.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OPENINGS_PATH))
		_opened = parsed.boards if parsed is Dictionary and parsed.get("boards") is Dictionary else {"": ""}
	return _opened

## The chapter a board ranks: the offered chapter version with that board, or "".
static func chapter_of(board: String) -> String:
	for key: String in Registry.keys():
		if board_key(key) == board: return key
	return ""

## The run's id on its board (32 hex characters).
static func entry_id(room_id: String, branch: int) -> String:
	return ("%s%s\n%d" % [ENTRY_DOMAIN, room_id, branch]).sha256_text().left(32)

## {ticks, assisted} of a whole run from its final checkpoint, or {} when the chain is not a whole run.
## `hashes` collects the recording hashes of the turns counted.
static func run_time(chapter_key: String, checkpoint: Dictionary, hashes: Array = []) -> Dictionary:
	var stages := int(Registry.descriptor(chapter_key).get("stage_count", 0))
	if stages < 1 or not Typed.equal(checkpoint.get("stage_index"), stages): return {}
	return kept_time(chapter_key, checkpoint, hashes)

## {ticks, assisted} of every stage a checkpoint has closed, or {} when one is missing.
static func kept_time(chapter_key: String, checkpoint: Dictionary, hashes: Array = []) -> Dictionary:
	var ticks := 0
	var assisted := false
	var current := checkpoint
	for index in range(Typed.as_int(checkpoint.get("stage_index"), 0), 0, -1):
		if not Typed.equal(current.get("stage_index"), index): return {}
		var stage := stage_time(current, hashes)
		if stage.is_empty(): return {}
		ticks += int(stage.ticks)
		assisted = assisted or bool(stage.assisted)
		current = Registry.previous_checkpoint(chapter_key, current)
	return {"ticks": ticks, "assisted": assisted} if Typed.equal(current.get("stage_index"), 0) else {}

## {ticks, assisted} of the stage a checkpoint closed, or {}: the turns that were kept (a turn
## played again replaces its earlier take), at their played ticks, so no talk, pause or replay.
static func stage_time(checkpoint: Dictionary, hashes: Array = []) -> Dictionary:
	var proof: Variant = checkpoint.get("proof")
	if not proof is Dictionary: return {}
	# Every turn of the stage: a and b, or every open turn (core/physical/open_turns.gd).
	return turns_time(OpenTurns.proof_turns(proof), hashes)

## {ticks, assisted} of one stage's turns in play order, or {}.
static func turns_time(turns: Array, hashes: Array = []) -> Dictionary:
	if turns.is_empty(): return {}
	var ticks := 0
	var assisted := false
	var lengths := []
	for turn: Variant in turns:
		if not turn is Dictionary or not Typed.whole_number(turn.get("duration_ticks")): return {}
		lengths.append(int(turn.duration_ticks))
		hashes.append(str(turn.get("recording_hash", "")))
		assisted = assisted or not Typed.equal(turn.get("catch_assistance"), false)
	# Carry-over turns overlap on one shared timeline: a stage counts once (OpenTurns.timeline_shares).
	var carried := turns.all(func(turn: Dictionary) -> bool: return turn.has(OpenTurns.HANDOFF_TICK))
	for share: int in (OpenTurns.timeline_shares(lengths) if carried else lengths): ticks += share
	return {"ticks": ticks, "assisted": assisted}

## A room this phone remembers; kept only when it is a finished run with a partner.
static func note(owner: String, snapshot: Dictionary, chapter_key: String) -> void:
	if owner.is_empty() or chapter_key.is_empty() or not Typed.equal(snapshot.get("active_role"), "complete"): return
	if not snapshot.get("guest_id") is String or snapshot.get("guest_id") == snapshot.get("host_id"): return
	if not snapshot.get("checkpoint") is Dictionary or not snapshot.get("room_id") is String or not Typed.whole_number(snapshot.get("branch")): return
	var board := board_key(chapter_key)
	# Open turns fingerprints: the checkpoint is flat on the server; this phone's copies nest it.
	var time := run_time(chapter_key, OpenTurnStore.nested_for(owner, snapshot.room_id, chapter_key, snapshot.checkpoint))
	if board.is_empty() or time.is_empty(): return
	var id := entry_id(snapshot.room_id, int(snapshot.branch))
	var partner: Variant = snapshot.guest_id if snapshot.get("host_id") == owner else snapshot.get("host_id")
	var seat := 0 if snapshot.get("host_id") == owner else 1
	var mine: Array = runs_of(owner)
	for run: Dictionary in mine:
		if run.entry_id != id: continue
		# A run kept before partners or seats were learns them once.
		var learns_partner: bool = run.partner.is_empty() and TurnLooks.valid_player(partner)
		if learns_partner: run.partner = partner
		if learns_partner or run.seat != seat:
			run.seat = seat
			_save(owner, mine)
		return
	mine.append({"board": board, "entry_id": id, "ticks": int(time.ticks), "assisted": bool(time.assisted), "finished_at": str(snapshot.get("updated_at", "")), "partner": partner if TurnLooks.valid_player(partner) else "", "seat": seat, "refused": ""})
	while mine.size() > MAX_RUNS: mine.pop_front()
	_save(owner, mine)

## Notes who the server found without a platform account for this run
## (REFUSED_YOU, REFUSED_PARTNER) and its room, so it can be posted again
## once this player links; "" once it posted (the room is then forgotten).
## False when the run is not kept or the file could not be written.
static func set_refused(owner: String, entry_id: String, who: String, room_id: String = "") -> bool:
	if who not in ["", REFUSED_YOU, REFUSED_PARTNER] or (not who.is_empty() and not Typed.valid_id(room_id)): return false
	var mine: Array = runs_of(owner)
	for run: Dictionary in mine:
		if run.entry_id != entry_id: continue
		var room := room_id if not who.is_empty() else ""
		if run.refused == who and str(run.get("room", "")) == room: return true
		run.refused = who
		if room.is_empty(): run.erase("room")
		else: run.room = room
		_data[owner] = mine
		return _write()
	return false

## Takes the marks off this player's runs that `view` (board `board`) lists in
## its top 10 or as checking: they reached the board after all (a partner
## linked and posted). True when something changed.
static func clear_listed(owner: String, board: String, view: Dictionary) -> bool:
	var listed: Dictionary = {}
	for row: Variant in view.get("top", []):
		if row is Dictionary: listed[row.get("entry_id")] = true
	for id: Variant in view.get("checking", []): listed[id] = true
	return _unmark(owner, func(run: Dictionary) -> bool: return run.board == board and listed.has(run.entry_id))

## Takes every mark off this player's runs (the server posts without platform
## accounts again). True when something changed.
static func clear_refused(owner: String) -> bool:
	return _unmark(owner, func(_run: Dictionary) -> bool: return true)

static func _unmark(owner: String, which: Callable) -> bool:
	if owner.is_empty(): return false
	var mine: Array = runs_of(owner)
	var changed := false
	for run: Dictionary in mine:
		if run.refused.is_empty() or not which.call(run): continue
		run.refused = ""
		run.erase("room")
		changed = true
	if changed:
		_data[owner] = mine
		_write()
	return changed

## This player's runs the server kept off for want of their own platform
## account, newest first, each with the `room` to post it from.
static func refused_by_me(owner: String) -> Array:
	var found: Array = runs_of(owner).filter(func(run: Dictionary) -> bool: return run.refused == REFUSED_YOU and run.has("room"))
	found.reverse()
	return found

static func _save(owner: String, mine: Array) -> void:
	_data[owner] = mine
	_write()

static func _write() -> bool:
	return AtomicFile.write_text(_path, JSON.stringify({"schema_version": 1, "players": _data}))

## Forgets every run kept for a player (account deletion); other players' runs stay.
## False when the file, or a damaged copy of it kept aside, could not be changed (services/deleted_identity_stores.gd tries again).
static func clear_owner(owner: String) -> bool:
	_load()
	_data.erase(owner)
	# Written even when nothing changed: a damaged file read as empty, and the
	# copy of it kept aside (AtomicFile.read_json), hold every player's runs here.
	var saved := _write()
	return AtomicFile.remove_unreadable(_path) and saved

## The earlier time `run` is compared with on its end card, in ticks, or 0 for
## none: of the runs on its board that rank and finished no later than it, this
## pair's fastest, or this player's fastest when the phone knows none with this
## partner (a public room's partner is a new stand-in in every room).
static func earlier_best(owner: String, run: Dictionary) -> int:
	var earlier := runs_of(owner).filter(func(other: Dictionary) -> bool:
		return other.board == run.board and other.entry_id != run.entry_id and not other.assisted and (str(run.finished_at).is_empty() or str(other.finished_at) <= str(run.finished_at)))
	var pair := earlier.filter(func(other: Dictionary) -> bool: return not str(run.partner).is_empty() and other.partner == run.partner)
	var best := 0
	for other: Dictionary in (earlier if pair.is_empty() else pair):
		if best == 0 or int(other.ticks) < best: best = int(other.ticks)
	return best

## This player's runs, oldest first.
static func runs_of(owner: String) -> Array:
	_load()
	var value: Variant = _data.get(owner, [])
	return value.duplicate(true) if value is Array else []

## `own` and `partner` in the order the pair sat in the room, as the board's rows list a pair.
static func seated(seat: int, own: Variant, partner: Variant) -> Array:
	return [partner, own] if seat == 1 else [own, partner]

## This player's runs on one board, fastest first.
static func on_board(owner: String, board: String) -> Array:
	var found: Array = runs_of(owner).filter(func(run: Dictionary) -> bool: return run.board == board)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.ticks) < int(b.ticks) or (int(a.ticks) == int(b.ticks) and str(a.finished_at) < str(b.finished_at)))
	return found

## A time as players read it: minutes, seconds and tenths ("1:05.3").
## Shown where there is no time: nothing was played, or nothing finished.
const NO_TIME := "–"

static func time_text(ticks: int) -> String:
	var tenths := maxi(ticks, 0) * 10 / TICK_RATE
	return "%d:%02d.%d" % [tenths / 600, (tenths / 10) % 60, tenths % 10]

static func _load() -> void:
	if _loaded: return
	_loaded = true
	_data = {}
	var parsed: Variant = AtomicFile.read_json(_path, func(value: Variant) -> bool:
		return value is Dictionary and Typed.equal(value.get("schema_version"), 1) and value.get("players") is Dictionary)
	if not parsed is Dictionary: return
	for owner: Variant in parsed.players:
		var list: Variant = parsed.players[owner]
		if not owner is String or not list is Array: continue
		var kept: Array = []
		for run: Variant in list:
			if run is Dictionary and run.get("board") is String and run.get("entry_id") is String and str(run.entry_id).length() == 32 and Typed.whole_number(run.get("ticks")) and run.get("assisted") is bool:
				var refused: Variant = run.get("refused", "")
				var entry := {"board": run.board, "entry_id": run.entry_id, "ticks": int(run.ticks), "assisted": run.assisted, "finished_at": str(run.get("finished_at", "")), "partner": run.partner if TurnLooks.valid_player(run.get("partner")) else "", "seat": 1 if Typed.equal(run.get("seat"), 1) else 0 if Typed.equal(run.get("seat"), 0) else -1,
					"refused": refused if refused is String and refused in [REFUSED_YOU, REFUSED_PARTNER] else ""}
				if not entry.refused.is_empty() and Typed.valid_id(run.get("room")): entry.room = run.room
				kept.append(entry)
		_data[owner] = kept.slice(maxi(kept.size() - MAX_RUNS, 0))
