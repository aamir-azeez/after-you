extends RefCounted
## What a recorded turn keeps of the talking in it, on this phone, by recording hash (like services/run_reaction_store.gd, whose
## rules it follows): how each pip talks, and which bubbles came up on which tick. A recording itself has no room for this and
## is never changed; one with no note (an old one, another phone's) simply plays without bubbles. Talks that hold the level are
## never noted: a replay leaves them out.
##   {"tempers": {"p0": one, "p1": one}, "me": the slot of "orange", "said": [[tick, talk id], ...]}
## A turn left before its recording has its hash keeps what was said and done so far in a file beside it, by its turn slot
## (services/turn_tries.gd): {"said": [...], "did": [event, ...], "owed": the full talk it was left in, when it was}.
## Both change while a level plays, so both are written on a worker (services/later_write.gd).
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const Personality = preload("res://services/personality.gd")
const LaterWrite = preload("res://services/later_write.gd")
const FILE_PATH := "user://talk_notes.json"
const VERSION := 1
const MAX_KEPT := 256
const MAX_SAID := 32
const MAX_LEFT := 64

var path := FILE_PATH

func _init(storage_path: String = FILE_PATH) -> void:
	path = storage_path

## The note of a recording, {} when it has none.
func of(recording_hash: String) -> Dictionary:
	return _load().get(recording_hash, {}) if _hash(recording_hash) else {}

## Keeps `note` with a recording. One that has a note keeps it: how a turn talks never changes later.
func keep(recording_hash: String, note: Dictionary) -> void:
	if not _hash(recording_hash) or not _valid(note): return
	var notes := _load()
	if notes.has(recording_hash): return
	notes[recording_hash] = note
	while notes.size() > MAX_KEPT: notes.erase(notes.keys()[0])
	LaterWrite.write(path, JSON.stringify({"schema_version": VERSION, "notes": notes}, "", false))

## What the unfinished turn of `slot` had said and done, {} when it keeps nothing.
func left(slot: String) -> Dictionary:
	var note: Variant = _load_left().get(slot.sha256_text())
	return note if note is Dictionary and note.get("said") is Array and note.get("did") is Array else {}

## Keeps it, or forgets the slot when there is nothing to keep.
func leave(slot: String, said: Array, did: Array, owed: String = "") -> void:
	var turns := _load_left()
	var key := slot.sha256_text()
	var kept := not said.is_empty() or not did.is_empty() or not owed.is_empty()
	if not turns.erase(key) and not kept: return
	if kept: turns[key] = {"said": said.slice(0, MAX_SAID), "did": did}
	if not owed.is_empty(): turns[key].owed = owed
	while turns.size() > MAX_LEFT: turns.erase(turns.keys()[0])
	LaterWrite.write(_left_path(), JSON.stringify({"schema_version": VERSION, "turns": turns}, "", false))

func _left_path() -> String:
	return path.get_basename() + "-left.json"

func _load_left() -> Dictionary:
	var data: Variant = _read(_left_path(), func(value: Variant) -> bool: return value is Dictionary and Typed.equal(value.get("schema_version"), VERSION) and value.get("turns") is Dictionary)
	return data.turns if data is Dictionary else {}

func _load() -> Dictionary:
	var data: Variant = _read(path, func(value: Variant) -> bool: return value is Dictionary and Typed.equal(value.get("schema_version"), VERSION) and value.get("notes") is Dictionary)
	var notes := {}
	if not data is Dictionary: return notes
	for key: Variant in data.notes:
		if _hash(key) and _valid(data.notes[key]): notes[key] = data.notes[key]
	return notes

## A file's JSON value as it will be once everything handed to the worker is written.
static func _read(file: String, fits: Callable) -> Variant:
	var waiting: Variant = LaterWrite.waiting(file)
	if not waiting is String: return AtomicFile.read_json(file, fits)
	var value: Variant = JSON.parse_string(waiting)
	return value if fits.call(value) else null

static func _hash(value: Variant) -> bool:
	return value is String and value.length() == 64 and value.is_valid_hex_number()

static func _valid(note: Variant) -> bool:
	if not note is Dictionary or not note.get("tempers") is Dictionary or not note.get("said") is Array: return false
	if note.get("me") not in ["p0", "p1"] or note.said.is_empty() or note.said.size() > MAX_SAID: return false
	for temper: Variant in note.tempers.values():
		if temper not in Personality.LIST and temper != "": return false
	return note.said.all(func(entry: Variant) -> bool: return entry is Array and entry.size() == 2 and (entry[0] is int or entry[0] is float) and entry[1] is String)
