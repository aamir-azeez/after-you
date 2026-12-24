extends RefCounted
## End-of-run reactions: the faces a player can pick when a run ends, and what
## this phone knows of them. Presentation only: a face is never part of a
## recording, its hash, a checkpoint or a replay's bytes. The picker and the
## bubble are presentation/end_reactions.gd.
##
## A face belongs to a run, named by its recording hash:
## - a pick not yet sent lives in memory (pick/picked), so a review card that
##   is rebuilt keeps it, and Retry or Leave simply forget it;
## - a saved solo turn, or a room turn the server accepted, keeps its face in
##   this phone's file (keep), as does every face a room read brought (note_room
##   and remember, both players' alike);
## - each room's friend face (the face on the friend's latest turn) is kept per
##   room for the room's ready and waiting cards.
## Every change re-reads the file first, so screens that each hold one of these
## never undo each other's faces.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const Catalog = preload("res://services/reaction_catalog.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const FILE_PATH := "user://end-reactions.json"
const SCRIPT_PATH := "res://services/end_reaction_store.gd"
const VERSION := 1
## The faces and the heart: the shared catalog's (services/reaction_catalog.gd).
const FACES: Array[String] = Catalog.FACES
const HEART := Catalog.HEART
const DEFAULT_FACE := "happy"
const MAX_KEPT := 1024
const MAX_ROOMS := 128
## A room holds at most 128 turns; a server list longer than one more is refused.
const MAX_LISTED := 129
## Picks not yet sent, by run. Shared by every screen in this run of the app.
static var _picks: Dictionary = {}
const MAX_PICKS := 32
## The last face used, by file, as this run of the app last read, picked or
## used it, so a pill can show it without reading the file. A face used during
## a run (presentation/run_reactions.gd) waits here, marked unsaved, until
## flush_last() writes it outside play.
static var _last_known: Dictionary = {}
static var _unsaved: Dictionary = {}

var path := FILE_PATH
var _kept: Dictionary = {}
var _partners: Dictionary = {}
## Each room's friend line on their latest turn, as its wire form (core/physical/chat_lines.gd code_of).
var _lines: Dictionary = {}
var _reads: Dictionary = {}
var _last := ""

func _init(storage_path: String = FILE_PATH) -> void:
	path = storage_path
	_load()

static func is_face(value: Variant) -> bool:
	return Catalog.is_face(value)

## The spirit expression a face draws, or &"" for the heart.
static func expression(face: String) -> StringName:
	return Catalog.expression(face)

## A run's pick made on an ending card, before it is sent or saved.
static func pick(run: String, face: String) -> void:
	if run.is_empty() or not is_face(face): return
	_picks.erase(run)
	_picks[run] = face
	_trim(_picks, MAX_PICKS)

## The run's unsent pick, or "".
static func picked(run: String) -> String:
	return str(_picks.get(run, ""))

static func drop_pick(run: String) -> void:
	_picks.erase(run)

## The face a run carries: its kept face, else its unsent pick, else "".
func face(recording_hash: String) -> String:
	var kept := str(_kept.get(recording_hash, ""))
	return kept if not kept.is_empty() else picked(recording_hash)

## The kept face only: what was saved or sent, or what a room read said.
func kept(recording_hash: String) -> String:
	return str(_kept.get(recording_hash, ""))

## The last face this phone picked, for the split pill's quick half.
func last_face() -> String:
	var known := last_known(path)
	return known if not known.is_empty() else DEFAULT_FACE

## The last face used with `file`, from memory: "" until a store of it has
## loaded or a face was used this run of the app.
static func last_known(file: String = FILE_PATH) -> String:
	var known: Variant = _last_known.get(file, "")
	return known if is_face(known) else ""

## A face sent some other way (a reaction during a run): the quick halves
## offer it next. Memory only, so a tap in play writes no file.
static func use_last(face_id: String, file: String = FILE_PATH) -> void:
	if not is_face(face_id): return
	_last_known[file] = face_id
	_unsaved[file] = true

## Whether a face use_last() noted for `file` is still to be written.
static func has_unsaved(file: String = FILE_PATH) -> bool:
	return _unsaved.has(file)

## Writes a face use_last() noted for `file`, when it changed the file's: one
## read and at most one write, so call it outside play. Nothing noted, nothing read.
static func flush_last(file: String = FILE_PATH) -> void:
	if not _unsaved.has(file): return
	var face_id := last_known(file)
	_unsaved.erase(file)
	var store: RefCounted = LazyScripts.fetch(SCRIPT_PATH).new(file)
	_last_known[file] = face_id
	if store._last == face_id: return
	store._last = face_id
	store._save()

## A pick: remembered for its run and as the last face used.
func choose(run: String, face_id: String) -> void:
	if not is_face(face_id): return
	pick(run, face_id)
	_unsaved.erase(path)
	_load()
	_last_known[path] = face_id
	if _last == face_id: return
	_last = face_id
	_save()

## The run was saved, or its room turn accepted, with `face_id`: it is kept.
func keep(recording_hash: String, face_id: String) -> void:
	drop_pick(recording_hash)
	if not _hash(recording_hash) or not is_face(face_id): return
	_load()
	_keep(recording_hash, face_id)
	_save()

## A room's latest friend line as [id(, step)], or [] (quick chat, core/physical/chat_lines.gd).
func partner_line(room_id: String) -> Array:
	return ChatLines.parse_code(_lines.get(room_id, ""))

## The rooms list's read is the newest word on each room's friend line: the line of every room it lists is kept
## here (and cleared when the row carries none), so the room page, opened offline right after a new turn, shows
## the same line as the list. `rooms` are the inbox's rows (partner_line {line, color}); one write, only on a change.
func note_inbox_lines(rooms: Array) -> void:
	_load()
	var changed := false
	for row: Variant in rooms:
		if not row is Dictionary or str(row.get("room_id", "")).is_empty(): continue
		var said: Variant = row.get("partner_line")
		var code := str(said.get("line", "")) if said is Dictionary and not ChatLines.parse_code(said.get("line")).is_empty() else ""
		var room_id := str(row.room_id)
		if code.is_empty():
			if _lines.erase(room_id): changed = true
		elif _lines.get(room_id, "") != code:
			_lines[room_id] = code
			changed = true
	if not changed: return
	_trim(_lines, MAX_ROOMS)
	_save()

## A room's latest friend face, or "".
func partner(room_id: String) -> String:
	return str(_partners.get(room_id, ""))

## What a room read or a turn reply carried (`end_reactions`): every face of the
## room by recording hash, and the friend's latest. A face this build does not
## know is kept as Catalog.FALLBACK_FACE (Catalog.shown_face); anything out of
## shape is skipped on its own; a reply with no list changes nothing.
func note_room(room_id: String, value: Variant) -> void:
	if room_id.is_empty() or not value is Dictionary or not Typed.equal(value.get("schema_version"), 1) or not value.get("faces") is Dictionary: return
	_load()
	_merge(value.faces)
	var friend := Catalog.shown_face(value.get("partner"))
	_partners.erase(room_id)
	if not friend.is_empty(): _partners[room_id] = friend
	_trim(_partners, MAX_ROOMS)
	_lines.erase(room_id)
	if not ChatLines.parse_code(value.get("partner_line")).is_empty(): _lines[room_id] = value.partner_line
	_trim(_lines, MAX_ROOMS)
	_save()

## Faces a Replays list read brought for a room, and what that read covered.
func remember(faces: Variant, room_id: String = "", covered: String = "") -> void:
	_load()
	if faces is Dictionary: _merge(faces)
	if not room_id.is_empty():
		_reads.erase(room_id)
		_reads[room_id] = covered
		_trim(_reads, MAX_ROOMS)
	_save()

## Whether a room's faces should be read again: `covered` names what the room
## lists (its parts), and changes when a turn is added.
func read_wanted(room_id: String, covered: String) -> bool:
	return _reads.get(room_id) != covered

func _merge(faces: Dictionary) -> void:
	if faces.size() > MAX_LISTED: return
	for recording_hash: Variant in faces:
		var face := Catalog.shown_face(faces[recording_hash])
		if _hash(recording_hash) and not face.is_empty() and kept(recording_hash) != face: _keep(recording_hash, face)

func _keep(recording_hash: String, face_id: String) -> void:
	_kept.erase(recording_hash)
	_kept[recording_hash] = face_id
	_trim(_kept, MAX_KEPT)

## Oldest first: a key is re-added at the end whenever it changes.
static func _trim(values: Dictionary, limit: int) -> void:
	while values.size() > limit: values.erase(values.keys()[0])

static func _hash(value: Variant) -> bool:
	return value is String and value.length() == 64 and value.is_valid_hex_number()

func _load() -> void:
	# The accepted copy is parsed once: its parse is kept from the check.
	var accepted: Array = [null]
	AtomicFile.read_json(path, func(candidate: Variant) -> bool:
		accepted[0] = _parse(candidate)
		return accepted[0] != null)
	var parsed: Variant = accepted[0]
	_kept = parsed.kept if parsed != null else {}
	_partners = parsed.partners if parsed != null else {}
	_lines = parsed.lines if parsed != null else {}
	_reads = parsed.reads if parsed != null else {}
	_last = parsed.last if parsed != null else ""
	# A face used in play and not written yet is newer than the file's.
	if not _unsaved.has(path): _last_known[path] = _last

## The checked contents of a saved file's JSON value, or null when it is not
## one. Entries that do not fit are dropped one by one.
static func _parse(value: Variant) -> Variant:
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), VERSION): return null
	for field: String in ["kept", "partners", "reads"]:
		if not value.get(field) is Dictionary: return null
	var kept_faces := {}
	for key: Variant in value.kept:
		if _hash(key) and is_face(value.kept[key]): kept_faces[key] = value.kept[key]
	var partners := {}
	for key: Variant in value.partners:
		if key is String and key.length() <= 64 and is_face(value.partners[key]): partners[key] = value.partners[key]
	var lines := {}
	var kept_lines: Variant = value.get("lines")
	if kept_lines is Dictionary:
		for key: Variant in kept_lines:
			if key is String and key.length() <= 64 and not ChatLines.parse_code(kept_lines[key]).is_empty(): lines[key] = kept_lines[key]
	var reads := {}
	for key: Variant in value.reads:
		if key is String and key.length() <= 64 and value.reads[key] is String and value.reads[key].length() <= 64: reads[key] = value.reads[key]
	_trim(kept_faces, MAX_KEPT)
	_trim(partners, MAX_ROOMS)
	_trim(reads, MAX_ROOMS)
	_trim(lines, MAX_ROOMS)
	return {"kept": kept_faces, "partners": partners, "lines": lines, "reads": reads, "last": value.get("last") if is_face(value.get("last")) else ""}

func _save() -> bool:
	return AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "kept": _kept, "partners": _partners, "lines": _lines, "reads": _reads, "last": _last}, "", false))
