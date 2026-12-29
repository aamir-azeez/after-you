extends RefCounted
## Where cloud save reads and writes this phone's progress, always through the files' owners:
## Main's journey save (settings), HomeKeepsakes,
## the Hard marks (HardMode), the stamp book (StampBook) and the solo chapter journals. Built by Main; lives only while Main does.
##
## Safety, kept from the local save rules:
## - nothing is collected or applied while a save is held read-only (damaged or newer);
## - changes apply only at Home, where no chapter has its journal open;
## - a cloud journal fills a chapter this phone has never started, and only after the
##   journal class itself has loaded and checked it from a staging copy, so a bad copy can never
##   put a chapter on hold. Its unfinished draft is left behind (it would only be checked when the
##   chapter opens), and a copy that failed the check is remembered by digest and not checked again
##   until the app updates; a restore the phone could not write is not remembered and is tried again;
## - newest wins per chapter for a journal this install has not reconciled yet (one a phone backup
##   restored, up to a day old): the cloud copy replaces it, through the same check, when it has more
##   finished stages and a later save revision (its envelope's generation). Once reconciled, a journal
##   with local progress is never replaced;
## - settings this install has never synced (restored from a phone backup with them) have stamp 0,
##   so any real choice made since on another phone wins.
const Bundle = preload("res://services/platform_games/cloud_save_bundle.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RelayJourney = preload("res://services/relay_journey.gd")
const LocalSave = preload("res://services/local_save.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const State = preload("res://services/platform_games/platform_games_state.gd")
const HardMode = preload("res://services/hard_mode.gd")
const StampBook = preload("res://services/stamp_book.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")

const STAGING := "user://cloud-save-staging"
const MAX_JOURNAL_BYTES := RelayJourney.MAX_SAVE_BYTES
## Checking a cloud journal replays its stages; a run checks at most this many and comes back for the rest.
const JOURNALS_PER_RUN := 1

var _host: WeakRef
var _state: RefCounted
## Tests: journal file name -> chapter key and path (production reads the chapter registry).
var journal_paths: Dictionary = {}
## Tests: where the staging copies go.
var staging := STAGING
## Tests: the Hard marks file.
var hard_path := HardMode.MARKS_PATH
var kept_path := ChapterUnlocks.KEPT_PATH
## Journals the last apply could not write: the sync tries again, slowing down (cloud_save_sync.gd).
var failed := 0

func _init(host: Node, state: RefCounted) -> void:
	_host = weakref(host)
	_state = state
	for key: String in Registry.keys():
		var path := str(Registry.descriptor(key).get("local_path", ""))
		if path.begins_with("user://") and not path.get_file().is_empty(): journal_paths[path.get_file()] = {"chapter": key, "path": path}

func _main() -> Node:
	var host: Variant = _host.get_ref()
	return host if host is Node and is_instance_valid(host) else null

func ready() -> bool:
	var host := _main()
	return host != null and host.saves != null and not host.saves.read_only and host.home_keepsakes != null and not host.home_keepsakes.read_only

func at_home() -> bool:
	var host := _main()
	return host != null and host.mode == "home"

## A cheap fingerprint of every source file: size and modified time, no reads.
func stamp() -> String:
	var host := _main()
	var parts: Array[String] = []
	var paths: Array[String] = [host.saves.path if host != null else LocalSave.PATH, "user://home-keepsakes-v1.json", hard_path, kept_path]
	var names: Array = journal_paths.keys()
	names.sort()
	for name: String in names: paths.append(journal_paths[name].path)
	if StampBook.on(): paths.append(StampBook.path())
	for path: String in paths:
		parts.append("%s:%d:%d" % [path.get_file(), FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0, _size(path)])
	return "|".join(parts)

static func _size(path: String) -> int:
	if not FileAccess.file_exists(path): return 0
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return -1
	var length := file.get_length()
	file.close()
	return length

## The settings' change stamp: kept while they stay the same, set to now when they change.
## Settings on a phone that never synced (defaults, or a phone backup's day-old copy) count as
## stamp 0, so any real choice wins over them.
func settings_stamp(values: Dictionary) -> int:
	var digest := JSON.stringify(values, "", true).sha256_text()
	if _state.cloud("settings_hash") == digest: return int(_state.cloud("settings_stamp", 0))
	var stamp := 0 if _state.cloud("settings_hash") == null else State.now_ms()
	_state.set_cloud({"settings_hash": digest, "settings_stamp": stamp})
	return stamp

## The cloud's settings as this phone takes them: only Bundle.SYNCED_SETTINGS.
## A copy from an older build may still carry Forgiving catches; it stays on
## each phone, so a change on another phone never turns it on or off here.
static func cloud_values(values: Dictionary) -> Dictionary:
	var out := {}
	for key: String in Bundle.SYNCED_SETTINGS:
		if values.get(key) is bool: out[key] = values[key]
	return out

static func _values(settings: Variant) -> Dictionary:
	var out := {}
	if settings is Dictionary:
		for key: String in Bundle.SYNCED_SETTINGS:
			if settings.get(key) is bool: out[key] = settings[key]
	return out

## This phone's bundle, or {} when a source is held. Journals are read on a worker thread.
func collect() -> Dictionary:
	var host := _main()
	if host == null or not ready(): return {}
	var data: Dictionary = host.saves.data
	var keepsakes: Dictionary = host.home_keepsakes.earned_marks()
	var hard: Dictionary = HardMode.new(hard_path).marks()
	var task_paths := {}
	for name: String in journal_paths: task_paths[name] = journal_paths[name].path
	var result := {}
	var task := WorkerThreadPool.add_task(_read_journals.bind(task_paths, result))
	# Wait on the SceneTree, not Main: Main may be freed meanwhile, and the task is always joined.
	var tree := Engine.get_main_loop() as SceneTree
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	host = null
	if _main() == null or not ready(): return {}
	return Bundle.collect(data, settings_stamp(_values(data.get("settings"))), keepsakes, result, hard, ChapterUnlocks.record(kept_path), StampBook.marks())

## Worker: each journal's envelope as parsed JSON. Reads only; skips anything odd.
static func _read_journals(paths: Dictionary, out: Dictionary) -> void:
	for name: String in paths:
		var path: String = paths[name]
		if not FileAccess.file_exists(path) or _size(path) > MAX_JOURNAL_BYTES: continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not parsed is Dictionary or Bundle.journal_stages(parsed) <= 0: continue
		# A journal never reads its settings, and 0.9.0 refuses one naming a setting added since.
		parsed.erase("settings")
		out[name] = parsed

## Brings what the merged bundle has and this phone lacks into the owners. True when nothing
## more can be applied later (the rest, if any, is held back by design); false to try again.
func apply(merged: Dictionary) -> bool:
	failed = 0
	var host := _main()
	if host == null or not ready() or not at_home(): return false
	var data: Dictionary = host.saves.data
	var changes := {}
	var local_values := _values(data.get("settings"))
	var local_stamp := settings_stamp(local_values)
	var settings_changed := false
	var incoming := cloud_values(merged.settings.values)
	if int(merged.settings.stamp) > local_stamp and incoming != local_values and not incoming.is_empty():
		var settings: Dictionary = data.settings.duplicate(true)
		for key: String in incoming: settings[key] = incoming[key]
		changes.settings = settings
		settings_changed = true
	if not changes.is_empty() and not host.saves.update_values(changes): return false
	if settings_changed:
		_state.set_cloud({"settings_hash": JSON.stringify(_values(changes.settings), "", true).sha256_text(), "settings_stamp": int(merged.settings.stamp)})
		host._apply_settings()
	# The record lands before the clears it came with, so they are never judged without it.
	var kept: Variant = Bundle.kept_record(merged)
	if kept != null and not ChapterUnlocks.add_record(kept, kept_path): return false
	if not host.home_keepsakes.adopt_earned(merged.keepsakes): return false
	if not HardMode.new(hard_path).adopt(merged.get("hard", {})): return false
	if not StampBook.adopt(Bundle.stamp_marks(merged)): return false
	return _fill_journals(merged.journals)

## Writes cloud journals for chapters this phone has never started, and newer ones over journals
## this install has not reconciled yet. False while some remain; once none do, every local journal
## counts as reconciled.
func _fill_journals(journals: Dictionary) -> bool:
	var checked := 0
	var rejected: Array = _state.cloud("rejected_journals", [])
	var known: Array = _state.cloud("journals_known", [])
	for name: String in journals:
		var target: Dictionary = journal_paths.get(name, {})
		if target.is_empty(): continue
		var replace := _exists(target.path)
		if replace and (name in known or not newer_journal(journals[name].envelope, _local_envelope(target.path))): continue
		# By build too: another build may read what this one cannot.
		var digest := (str(ProjectSettings.get_setting("application/config/version", "")) + JSON.stringify(journals[name].envelope)).sha256_text()
		if digest in rejected: continue
		if checked >= JOURNALS_PER_RUN: return false
		checked += 1
		var adopted := _adopt_journal(target, journals[name], replace)
		if failed > 0: return false
		if not adopted and (replace or not _exists(target.path)):
			rejected = (rejected + [digest]).slice(-16)
			_state.set_cloud({"rejected_journals": rejected})
	var names: Array = known.duplicate()
	for name: String in journal_paths:
		if name not in names and _exists(journal_paths[name].path): names.append(name)
	names.sort()
	_state.set_cloud({"journals_known": names})
	return true

## Whether a cloud journal envelope is newer than the local one: more finished stages and a later
## save revision (LocalSave's generation, which travels inside the envelope). An unreadable local
## copy is never replaced here; its own recovery handles it when the chapter opens.
static func newer_journal(cloud: Variant, local: Variant) -> bool:
	if not cloud is Dictionary or not local is Dictionary: return false
	return Bundle.journal_stages(cloud) > Bundle.journal_stages(local) and int(cloud.get("generation", 0)) > int(local.get("generation", 0))

static func _local_envelope(path: String) -> Variant:
	if _size(path) <= 0 or _size(path) > MAX_JOURNAL_BYTES: return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func _exists(path: String) -> bool:
	for candidate: String in AtomicFile.read_candidates(path):
		if FileAccess.file_exists(candidate): return true
	return false

## Loads the cloud envelope through RelayJourney from a staging copy; only a journal that loads
## clean with the same finished stages is written to the real path (over a stale local copy only
## when `replace`, keeping it as the file's backup). Anything else is skipped. A write that fails counts in `failed`.
func _adopt_journal(target: Dictionary, entry: Dictionary, replace: bool = false) -> bool:
	# A cloud journal on an earlier definition of its level (Registry.retired) would only start
	# the chapter over here, so it never replaces anything.
	if entry.get("envelope") is Dictionary and Registry.retired(entry.envelope.get("relay")): return false
	DirAccess.make_dir_recursive_absolute(staging)
	var staged := staging.path_join(str(target.path).get_file())
	AtomicFile.remove(staged)
	var envelope: Dictionary = entry.envelope.duplicate(true)
	if envelope.get("relay") is Dictionary: envelope.relay.draft = {}
	var text := JSON.stringify(envelope)
	if text.to_utf8_buffer().size() > MAX_JOURNAL_BYTES: return false
	if not AtomicFile.write_text(staged, text): return _write_failed()
	var journey := RelayJourney.new(staged, null, str(target.chapter))
	journey.load_data()
	var good: bool = not journey.read_only and journey.pairs().size() == int(entry.stages)
	journey = null
	AtomicFile.remove(staged)
	# A journal that no longer plays here was put aside beside the staging copy; the cloud still has it.
	for filename: String in DirAccess.get_files_at(staging):
		if filename.begins_with(staged.get_file()): DirAccess.remove_absolute(staging.path_join(filename))
	if not good or (_exists(target.path) and not replace): return false
	return AtomicFile.write_text(target.path, text, replace) or _write_failed()

func _write_failed() -> bool:
	failed += 1
	return false
