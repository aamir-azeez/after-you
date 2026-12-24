extends RefCounted
## The one way to replace a small file whole. A new copy is written beside the
## file, flushed, read back and only then renamed over the old one, so a write
## cut off part way leaves the previous file readable.
##
## The previous file can be kept as `path.backup` (see Backup). Each store
## keeps its own file suffixes, so files already on players' phones stay
## readable.
##
## Not power-cut safe on its own: nothing in GDScript syncs a file descriptor
## (native_files.gd has the synced Android write for room attempts).

const TMP := ".tmp"
const BACKUP := ".backup"
## The recovery label of a save the player started over from (set_aside).
const STARTED_OVER := ".started-over-"

## How a write keeps the previous file as `path.backup`. MOVE renames it there
## and renames it back if the new copy cannot land. COPY copies it there, so
## `path` itself stays whole until the new copy replaces it.
enum Backup { NONE, MOVE, COPY }
## The most bytes a candidate may hold before it is read into memory (a damaged
## restore must not allocate its whole size). Above the largest save kept here
## (the solo save cap, 3.5 MiB).
const MAX_READ_BYTES := 16 * 1024 * 1024
## Where a write stopped. DONE when the new copy is in place.
enum Step { DONE, OPEN, VERIFY, BACKUP, RENAME }

static func write_text(path: String, text: String, keep_backup: bool = false, tmp_suffix: String = TMP) -> bool:
	return write_bytes(path, text.to_utf8_buffer(), keep_backup, tmp_suffix)

static func write_bytes(path: String, bytes: PackedByteArray, keep_backup: bool = false, tmp_suffix: String = TMP) -> bool:
	return replace(path, bytes, Backup.MOVE if keep_backup else Backup.NONE, tmp_suffix) == Step.DONE

## write_bytes for a store that tells its players which step failed.
static func replace(path: String, bytes: PackedByteArray, backup: Backup = Backup.NONE, tmp_suffix: String = TMP) -> Step:
	var temporary := path + tmp_suffix
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return Step.OPEN
	file.store_buffer(bytes)
	file.flush()
	var stored := file.get_error() == OK
	file.close()
	if not stored or FileAccess.get_file_as_bytes(temporary) != bytes:
		_remove(temporary)
		return Step.VERIFY
	var previous := path + BACKUP
	if backup != Backup.NONE and FileAccess.file_exists(path) and _keep(path, previous, backup) != OK:
		_remove(temporary)
		return Step.BACKUP
	if _rename(temporary, path) == OK: return Step.DONE
	# Windows may refuse to rename over an existing file: remove it and try once more.
	if FileAccess.file_exists(path) and _remove(path) == OK and _rename(temporary, path) == OK: return Step.DONE
	if backup == Backup.MOVE and not FileAccess.file_exists(path) and FileAccess.file_exists(previous): _rename(previous, path)
	# A file is still at `path` (the previous one, or the backup put back): the write
	# failed, so its new copy goes too, or a later read could take the refused change.
	# With nothing at `path`, the new copy is the newest whole one, so it stays for reads.
	if FileAccess.file_exists(path): _remove(temporary)
	return Step.RENAME

## Every place a write may leave this file's contents, in the order to read
## them: the file, the new copy a cut-off write left, then the backup.
static func read_candidates(path: String, tmp_suffix: String = TMP) -> Array[String]:
	return [path, path + tmp_suffix, path + BACKUP]

## True when `path` opens and holds at most `limit` bytes: the length is read
## from the open handle, before anything is read into memory.
static func fits(path: String, limit: int = MAX_READ_BYTES) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return false
	var length := file.get_length()
	file.close()
	return length <= limit

## The text of `path`, or of the copy a write cut off between its steps left
## behind (the new copy, then the backup). `accept` checks a candidate's text;
## the first one it accepts is returned. "" when none is readable and accepted.
static func read_text(path: String, accept: Callable = Callable(), tmp_suffix: String = TMP) -> String:
	for candidate: String in read_candidates(path, tmp_suffix):
		if not FileAccess.file_exists(candidate): continue
		if not fits(candidate): continue
		var bytes := FileAccess.get_file_as_bytes(candidate)
		if bytes.is_empty() and FileAccess.get_open_error() != OK: continue
		var text := bytes.get_string_from_utf8()
		if accept.is_valid() and not accept.call(text): continue
		return text
	return ""

## The ConfigFile kept at `path` (written as encode_to_text through write_text),
## or in the copy a cut-off write left beside it; null when none parses.
static func read_config(path: String, tmp_suffix: String = TMP) -> ConfigFile:
	var text := read_text(path, func(candidate: String) -> bool: return ConfigFile.new().parse(candidate) == OK, tmp_suffix)
	if text.is_empty(): return null
	var config := ConfigFile.new()
	config.parse(text)
	return config

## The JSON value of `path`, or of the copy a write cut off between its steps
## left behind: the first one `accept` takes (any value without it), else null.
## Parsed without logging. A missing or empty copy is no data. A copy whose
## text does not parse is damaged: it is first kept aside when it can be
## (keep_unreadable), as the save keeps its own, so a later write does not
## replace its only copy. remove_unreadable forgets those kept copies.
static func read_json(path: String, accept: Callable = Callable(), tmp_suffix: String = TMP) -> Variant:
	for candidate: String in read_candidates(path, tmp_suffix):
		if not FileAccess.file_exists(candidate): continue
		if not fits(candidate): continue
		var text := FileAccess.get_file_as_string(candidate)
		if text.is_empty(): continue
		var json := JSON.new()
		if json.parse(text) != OK:
			keep_unreadable(candidate)
			continue
		if accept.is_valid() and not accept.call(json.data): continue
		return json.data
	return null

## Removes the file and every copy a write may have left beside it.
static func remove(path: String, tmp_suffix: String = TMP) -> bool:
	var removed := true
	for candidate: String in read_candidates(path, tmp_suffix):
		if FileAccess.file_exists(candidate) and _remove(candidate) != OK: removed = false
	return removed

## Renames `source` to `stem` + its SHA-256 + ".json", a recovery name no store
## reads, writes or removes. When that name already holds the same bytes,
## `source` is removed instead, since its bytes are kept there; other bytes
## there are a copy cut off part way, and are replaced. With `expected`,
## only a file whose SHA-256 is `expected` moves. False when the move cannot be
## confirmed.
static func move_aside(source: String, stem: String, expected: String = "") -> bool:
	var digest := FileAccess.get_sha256(source)
	if digest.is_empty() or (not expected.is_empty() and digest != expected):
		return false
	var aside := stem + digest + ".json"
	if FileAccess.file_exists(aside):
		if FileAccess.get_sha256(aside) == digest: return _remove(source) == OK
		if _remove(aside) != OK: return false
	return _rename(source, aside) == OK and FileAccess.get_sha256(aside) == digest

## Moves the file and every copy a write may have left beside it aside with
## move_aside, each to `<copy>` + `label` + its SHA-256 + ".json", the file
## itself last, so a set-aside cut off part way leaves the file where it was.
## Nothing is deleted. False when a move cannot be confirmed.
static func set_aside(path: String, label: String, tmp_suffix: String = TMP) -> bool:
	var copies := read_candidates(path, tmp_suffix)
	copies.reverse()
	for candidate: String in copies:
		if FileAccess.file_exists(candidate) and not move_aside(candidate, candidate + label): return false
	return true

## Copies a file that does not read to `path` + ".unreadable-" + its SHA-256,
## a recovery name no store reads or writes, before anything replaces it. A
## copy already there is reused only while its bytes still match. False when
## the copy cannot be confirmed.
static func keep_unreadable(path: String) -> bool:
	return keep_copy(path, path + ".unreadable-", "")

## Copies `source` whole to `stem` + its SHA-256 + `ending`, a recovery name no
## store reads or writes. The copy is made beside that name and renamed to it
## once it is whole. A copy already there is reused while its bytes match;
## otherwise it was cut off part way, and is replaced. False when the copy
## cannot be confirmed.
static func keep_copy(source: String, stem: String, ending: String = ".json") -> bool:
	var digest := FileAccess.get_sha256(source)
	if digest.is_empty(): return false
	var aside := stem + digest + ending
	if FileAccess.file_exists(aside) and FileAccess.get_sha256(aside) == digest: return true
	var temporary := aside + TMP
	if DirAccess.copy_absolute(ProjectSettings.globalize_path(source), ProjectSettings.globalize_path(temporary)) == OK and FileAccess.get_sha256(temporary) == digest:
		if (not FileAccess.file_exists(aside) or _remove(aside) == OK) and _rename(temporary, aside) == OK: return true
	if FileAccess.file_exists(temporary): _remove(temporary)
	return false

## Removes every copy keep_unreadable kept of `path` and of the copies a write
## may leave beside it (account deletion: a damaged copy cannot be cleared of
## one player only). False when one could not be removed.
static func remove_unreadable(path: String, tmp_suffix: String = TMP) -> bool:
	var removed := true
	var directory := path.get_base_dir()
	for name: String in DirAccess.get_files_at(directory):
		for candidate: String in read_candidates(path, tmp_suffix):
			if name.begins_with(candidate.get_file() + ".unreadable-") and _remove(directory.path_join(name)) != OK: removed = false
	return removed

static func _keep(path: String, previous: String, backup: Backup) -> Error:
	if backup == Backup.COPY: return DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(previous))
	if FileAccess.file_exists(previous) and _remove(previous) != OK: return FAILED
	return _rename(path, previous)

static func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))

static func _remove(path: String) -> Error:
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
