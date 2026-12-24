extends RefCounted
## The records' music is not in the app: the first user of services/file_downloads.gd.
## Each file (content/cosmetics/record_files.gd, served from backend/public/records) comes
## down once the player owns or tries the record.
const RecordFiles = preload("res://content/cosmetics/record_files.gd")

const ROUTE := "/records/"

## Tests and captures keep the files elsewhere.
static var dir_override := ""

## iOS backs up user://, so there the records live in its caches. Android's backup
## agent copies only the files its plan names, which never include these.
static func dir() -> String:
	if not dir_override.is_empty(): return dir_override
	return OS.get_cache_dir().path_join("records") if OS.has_feature("ios") else "user://records"

## The file of record `id` on the phone (there or not), "" for no record.
static func path(id: String) -> String:
	return dir().path_join(str(RecordFiles.FILES[id].file)) if RecordFiles.FILES.has(id) else ""

static func is_path(file: String) -> bool:
	return file.get_base_dir() == dir()

## Whether record `id` is on the phone, whole.
static func ready(id: String) -> bool:
	var file := FileAccess.open(path(id), FileAccess.READ) if RecordFiles.FILES.has(id) else null
	return file != null and file.get_length() == int(RecordFiles.FILES[id].bytes)

static var _stream_path := ""
static var _stream: AudioStream

## The record's music from its file, or null while it is not there. The last one stays loaded.
static func stream(file: String) -> AudioStream:
	if file == _stream_path and _stream != null: return _stream
	if not FileAccess.file_exists(file): return null
	var loaded := AudioStreamOggVorbis.load_from_file(file)
	if loaded == null: return null
	_stream_path = file
	_stream = loaded
	return loaded

## Names every record to `downloads` and keeps the ones `owned` answers coming.
## `source` is a folder that stands in for the server.
static func attach(downloads: Node, owned: Callable, source: String = local_folder()) -> void:
	for id: String in RecordFiles.FILES:
		var row: Dictionary = RecordFiles.FILES[id]
		var name := str(row.file)
		downloads.register(id, ROUTE + name, int(row.bytes), str(row.sha256), path(id), source.path_join(name) if not source.is_empty() else "")
	downloads.wanted.append(owned)
	_sweep()

## The editor (tests, the Windows test build) takes the files from disk: the repo's
## own, or a "records-source" folder beside the executable.
static func local_folder() -> String:
	if not OS.has_feature("editor"): return ""
	for folder: String in [OS.get_executable_path().get_base_dir().path_join("records-source"), ProjectSettings.globalize_path("res://").path_join("../backend/public/records").simplify_path()]:
		if DirAccess.dir_exists_absolute(folder): return folder
	return ""

## Drops half downloads and files an older table named.
static func _sweep() -> void:
	if not dir_override.is_empty() or not DirAccess.dir_exists_absolute(dir()): return
	var named: Array = RecordFiles.FILES.values().map(func(row: Dictionary) -> String: return str(row.file))
	for file: String in DirAccess.get_files_at(dir()):
		if not file in named: DirAccess.remove_absolute(dir().path_join(file))
