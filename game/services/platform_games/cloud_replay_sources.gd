extends RefCounted
## This phone's side of one replay or photo slot (cloud_replay_bundle.gd), for cloud_save_sync.gd:
## the current player's kept room history attempts, shared replay files, friend duel runs and photo
## library entries whose keys go to this slot. Built by Main's platform games flow; lives only while Main does.
##
## Restore runs once per player on this install (a new phone, a reinstall, or an identity brought
## back here), so a replay deleted or started over on this phone never comes back from the slot.
## It merges by key and never overwrites: an item this phone lacks is written through its
## owner after the owner's own checks, as if it had just been downloaded (HistoryStore.restore
## checks length and SHA-256, and history_sync.gd still checks the chain link against the server
## before use; a duel run must decode to its digest; a shared replay file must be the envelope
## its name and scope say, for this player; a photo goes through TurnPhotoLibrary.import_entry, the
## photo transfer's own checks of its JPEG, size and hash). Another player's items are kept in the
## slot, untouched. Photos deleted here are never sent.
## Items that no longer fit the slot are counted for the backup-limit notice (backup_limit.gd).
## Open turns rooms' own turn copies (services/open_turn_store.gd) go as room items keyed
## "room/<owner>/turns/<room>/s<stage>-<recording hash>", so builds that do not know them leave
## them in the slot; restore keeps a turn only when it hashes to its name.
const Bundle = preload("res://services/platform_games/cloud_replay_bundle.gd")
const HistoryStore = preload("res://services/history_store.gd")
const DuelTheirRun = preload("res://services/duel_their_run.gd")
const SharedReplayStore = preload("res://services/shared_replay_store.gd")
const PhotoLibrary = preload("res://services/turn_photo_library.gd")
const BlobCodec = preload("res://services/blob_codec.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const BackupLimit = preload("res://services/backup_limit.gd")
const Typed = preload("res://services/typed_values.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

const DUEL_NAME := "^(ghost-)?[a-f0-9]{32}\\.json$"
const SHARED_NAME := "^[a-f0-9]{64}\\.json$"
const SERVER := "^[a-f0-9]{16}$"
const PHOTO_ENTRY := "^[a-f0-9]{64}\\.json$"
const TURN_FILE := "^s[0-7]-[a-f0-9]{64}$"
const TURNS := "turns"
## restore_result(): written or already here; refused for good (it failed its own checks, so it
## stays in the slot and is never written); a write failed (full storage), so a later run tries again.
enum Result { SKIPPED, DONE, RETRY }
## Restore time on the main thread before it hands the frame back (microseconds).
const FRAME_BUDGET_US := 4000
## How long one scan of the collection serves every slot's stamp and collect.
const INVENTORY_TTL_MS := 15000
## A slot that is due only for a note re-scans if the shared scan is older than this.
const INVENTORY_FRESH_MS := 10000

var slot := 0
## Tests: where the files are, the owner id and the backup-limit file.
var root := "user://"
var owner_override := ""
var limit_path := BackupLimit.PATH
var _host: WeakRef
var _state: RefCounted
var _wrote_shared := false
## Tests: the restore's frame budget, and how many times it handed a frame back.
var budget_us := FRAME_BUDGET_US
var yields := 0
## Items of the last apply() that could not be written and will be tried again.
var failed := 0
var _toasted := false
## The one scan of the collection every slot shares: {"key", "at", "stamps", "by_slot"}.
static var _inventory := {}
static var inventory_scans := 0
static var clock_ms: Callable = Time.get_ticks_msec

## state: the platform games state, which remembers the player this slot was restored for.
func _init(host: Node, slot_index: int, state: RefCounted = null) -> void:
	_host = weakref(host)
	slot = slot_index
	_state = state

func _main() -> Node:
	var host: Variant = _host.get_ref()
	return host if host is Node and is_instance_valid(host) else null

func owner() -> String:
	if not owner_override.is_empty(): return owner_override
	var host := _main()
	var api: Variant = host.get("api") if host != null else null
	var id: Variant = api.get("player_id") if api is Object and is_instance_valid(api) else ""
	return id if Typed.valid_id(id) else ""

## An identity is needed: its items are the ones collected and restored.
func ready() -> bool:
	return not owner().is_empty()

func at_home() -> bool:
	var host := _main()
	return owner_override != "" or (host != null and host.mode == "home")

## Every candidate file of this slot, by size and modified time, with no reads. All ten slots'
## stamps come from one scan of the collection, made on a worker and kept for INVENTORY_TTL_MS.
func stamp() -> String:
	var player := owner()
	if player.is_empty(): return "".sha256_text()
	var found: Dictionary = await _shared(player)
	return found.stamps[slot] if not found.is_empty() else ""

## The scan for this root and player: from memory when recent, else one pass on a worker.
func _shared(player: String) -> Dictionary:
	var key := root + "|" + player
	var tree := Engine.get_main_loop() as SceneTree
	while _inventory.get("scanning", false) and tree != null: await tree.process_frame
	var held: Dictionary = _inventory
	if held.get("key") == key and int(clock_ms.call()) - int(held.at) < INVENTORY_TTL_MS: return held
	_inventory = {"scanning": true}
	warm()
	Reaper.ensure()
	var task_root := root
	var scanned: Variant = await Reaper.run(func() -> Dictionary: return scan(task_root, player), true)
	if not scanned is Dictionary:
		_inventory = {}
		return {}
	scanned["key"] = key
	scanned["at"] = int(clock_ms.call())
	inventory_scans += 1
	_inventory = scanned
	return scanned

## Something changed here: the next stamp or collect scans again. only_if_older: keep a scan
## made this recently (slots due in one pass share it).
func invalidate(only_if_older_ms: int = 0) -> void:
	if only_if_older_ms > 0 and int(clock_ms.call()) - int(_inventory.get("at", -1000000)) < only_if_older_ms: return
	_inventory = {}

## A slot is due for a sync: scan again unless the scan is from this same pass.
func refresh() -> void:
	invalidate(INVENTORY_FRESH_MS)

## Worker: {"stamps": the ten slots' stamps, "by_slot": [key, path] of each slot} from one listing.
static func scan(base: String, player: String) -> Dictionary:
	var parts: Array = []
	var by_slot: Array = []
	for index: int in Bundle.SLOTS:
		parts.append(PackedStringArray([player]))
		by_slot.append([])
	for entry: Array in listing(base, player):
		var index := Bundle.slot_of(entry[0])
		by_slot[index].append(entry)
		parts[index].append("%s:%d:%d" % [entry[0], FileAccess.get_modified_time(entry[1]), _size(entry[1])])
	var stamps: Array = []
	for index: int in Bundle.SLOTS: stamps.append("|".join(parts[index]).sha256_text())
	return {"stamps": stamps, "by_slot": by_slot}

## [key, path] of every file that may hold this player's items. Room keys are per attempt and
## are filled in from each room's index when collected.
static func listing(base: String, player: String) -> Array:
	var out: Array = []
	if player.is_empty(): return out
	var history := base.path_join("history")
	for server: String in _folders(history):
		for room: String in _folders(history.path_join(server).path_join(player)):
			var folder := history.path_join(server).path_join(player).path_join(room)
			for name: String in _files(folder):
				if name.ends_with(".bin"): out.append(["room/%s/%s/%s/%s" % [player, server, room, name.trim_suffix(".bin")], folder.path_join(name)])
	var copies := OpenTurnStore.new(player, "", base.path_join("open-turns"))
	for room: String in _folders(base.path_join("open-turns").path_join(player)):
		copies.room_id = room
		for held: Dictionary in copies.held(): out.append(["room/%s/%s/%s/s%d-%s" % [player, TURNS, room, held.stage_index, held.recording_hash], held.path])
	var duels := base.path_join("duel_runs").path_join(player)
	for name: String in _files(duels):
		if _matches(name, DUEL_NAME): out.append(["duel/%s/%s" % [player, name], duels.path_join(name)])
	var shared := base.path_join("shared-replays")
	for name: String in _files(shared):
		if _matches(name, SHARED_NAME): out.append(["shared/" + name, shared.path_join(name)])
	var photos := base.path_join("photo-library").path_join(player.sha256_text()).path_join("entries")
	for name: String in _files(photos):
		if _matches(name, PHOTO_ENTRY): out.append(["photo/%s/%s" % [player, name.trim_suffix(".json")], photos.path_join(name)])
	return out

## This slot's bundle: the newest of this player's items that fit. Files are read and the items
## fitted on a worker the reaper owns, so leaving the app mid-read joins it.
func collect() -> Dictionary:
	var player := owner()
	if player.is_empty(): return {}
	warm()
	var found: Dictionary = await _shared(player)
	if found.is_empty(): return {}
	var task_root := root
	var task_slot := slot
	var entries: Array = found.by_slot[slot]
	var fitted: Variant = await Reaper.run(func() -> Dictionary: return gather_fitted(task_root, player, task_slot, entries), true)
	if not fitted is Dictionary or player != owner(): return {}
	BackupLimit.note("saved-games-%d" % (slot + 1), int(fitted.left_out), limit_path)
	var bundle := Bundle.empty()
	bundle.items = fitted.items
	return bundle

## Worker: gather(), then Bundle.fit (it measures every item's JSON, tens of ms for a full slot).
static func gather_fitted(base: String, player: String, slot_index: int, entries: Variant = null) -> Dictionary:
	return Bundle.fit(gather(base, player, slot_index, entries))

## Worker: key -> item for this player's files in `slot`. Reads only; skips anything odd.
## entries: this slot's [key, path] from scan(); left out, the collection is listed here.
static func gather(base: String, player: String, slot_index: int, entries: Variant = null) -> Dictionary:
	var items := {}
	var indexes := {}
	for entry: Array in (entries if entries is Array else listing(base, player)):
		var key: String = entry[0]
		var path: String = entry[1]
		if Bundle.slot_of(key) != slot_index: continue
		var at := FileAccess.get_modified_time(path)
		var kind := key.get_slice("/", 0)
		if kind == "room" and key.get_slice("/", 2) == TURNS:
			var text := FileAccess.get_file_as_string(path) if _size(path) <= OpenTurnStore.MAX_TURN_BYTES else ""
			var record: Variant = JSON.parse_string(text) if not text.is_empty() else null
			var named := key.get_slice("/", 4).get_slice("-", 1)
			if OpenTurnStore.full(record) and record.recording_hash == named and OpenTurnStore.hash_ok(record):
				items[key] = {"kind": kind, "owner": player, "rev": 0, "at": at, "digest": named, "data": text, "meta": {}}
		elif kind == "room":
			var folder := path.get_base_dir()
			var room := folder.get_file()
			if not indexes.has(folder): indexes[folder] = HistoryStore.index_in(folder, room)
			for record: Dictionary in indexes[folder].values():
				if record.file != path.get_file(): continue
				var tagged := FileAccess.get_file_as_bytes(path)
				if HistoryStore.verified_bytes(tagged, record).is_empty(): continue
				items[key] = {"kind": kind, "owner": player, "rev": 0, "at": at, "digest": record.digest, "data": Marshalls.raw_to_base64(tagged),
					"meta": {"server": folder.get_base_dir().get_base_dir().get_file(), "room": room, "position": record.position, "link": record.link, "byte_length": record.byte_length}}
		elif kind == "duel":
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary and parsed.get("digest") is String and Bundle._matches(parsed.digest, Bundle.DIGEST) and Typed.whole_number(parsed.get("byte_length")) and parsed.get("body") is String:
				items[key] = {"kind": kind, "owner": player, "rev": 0, "at": at, "digest": parsed.digest, "data": parsed.body, "meta": {"byte_length": int(parsed.byte_length), "acked": Typed.equal(parsed.get("acked"), true)}}
		elif kind == "photo":
			var exported: Dictionary = PhotoLibrary.new(base.path_join("photo-library")).export_entry(player, key.get_slice("/", 2))
			if exported.get("ok", false) and not exported.entry.deleted:
				var created := int(Time.get_unix_time_from_datetime_string(str(exported.entry.created_at).left(19)))
				items[key] = {"kind": kind, "owner": player, "rev": int(exported.entry.photo_revision), "at": maxi(0, created), "digest": exported.entry.sha256, "data": JSON.stringify(exported.entry), "meta": {}}
		elif _size(path) <= SharedReplayStore.MAX_TRANSFER_BYTES:
			var text := FileAccess.get_file_as_string(path)
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary and _shared_owner(parsed, path.get_file()) == player:
				items[key] = {"kind": kind, "owner": player, "rev": int(parsed.get("generation", 0)), "at": at, "digest": text.sha256_text(), "data": text, "meta": {}}
	return items

## The player a shared replay file belongs to (its scope's id), or "" unless the file is named by that scope.
static func _shared_owner(value: Dictionary, file_name: String) -> String:
	var scope: Variant = value.get("shared_replay_scope")
	if not scope is String or scope.sha256_text() + ".json" != file_name: return ""
	return scope.get_slice(":", 1)

## The first time for this player here, writes what this phone lacks of their items, a few
## milliseconds a frame. True only when every item is on the phone or was refused for good (it
## failed its own checks and stays in the slot): then this player is marked restored. A write that
## failed (full storage) leaves the restore pending, so the next run tries again, and says why.
func apply(merged: Dictionary) -> bool:
	var player := owner()
	if player.is_empty() or not at_home(): return false
	var restored_key := "r%d_restored_for" % (slot + 1)
	if _state != null and _state.cloud(restored_key) == player: return true
	var history := HistoryStore.new(root.path_join("history"))
	var tree := Engine.get_main_loop() as SceneTree
	_wrote_shared = false
	failed = 0
	var items: Dictionary = merged.get("items", {})
	var turn_started := Time.get_ticks_usec()
	var aborted := false
	for key: String in items:
		var item: Dictionary = items[key]
		if item.owner == player and Bundle.slot_of(key) == slot and restore_result(history, key, item, player) == Result.RETRY: failed += 1
		if tree != null and Time.get_ticks_usec() - turn_started >= budget_us:
			yields += 1
			await tree.process_frame
			# The account changed or Home was left meanwhile: stop; the next run starts over.
			if owner() != player or not at_home():
				aborted = true
				break
			turn_started = Time.get_ticks_usec()
	invalidate()
	# The shared replay collection keeps its index in memory: it reads the restored files afresh.
	var host := _main()
	var collection: Variant = host.get("shared_replays") if host != null else null
	if _wrote_shared and collection is Object and collection.has_method("invalidate_identity"): collection.invalidate_identity()
	if aborted:
		failed = 0
		return false
	if failed > 0:
		if not _toasted and host != null and host.has_method("_news"):
			_toasted = true
			host._news(PlayerCopy.PLATFORM_GAMES_RESTORE_INCOMPLETE)
		return false
	_toasted = false
	settled()
	return true

## A run finished with this phone and the slot joined: from now on nothing is restored here for
## this player, whatever the slot holds that the phone has let go.
func settled() -> void:
	var player := owner()
	if _state != null and not player.is_empty(): _state.set_cloud({"r%d_restored_for" % (slot + 1): player})

## One item through its owner's checks; true once this phone has it.
func restore(history: RefCounted, key: String, item: Dictionary, player: String) -> bool:
	return restore_result(history, key, item, player) == Result.DONE

## One item through its owner's checks: DONE (on the phone), SKIPPED (refused for good) or RETRY.
func restore_result(history: RefCounted, key: String, item: Dictionary, player: String) -> int:
	var parts := key.split("/")
	var meta: Dictionary = item.meta
	if item.kind == "room" and parts.size() == 5 and parts[1] == player and parts[2] == TURNS and Typed.valid_id(parts[3]) and _matches(parts[4], TURN_FILE):
		var record: Variant = JSON.parse_string(str(item.data))
		if not OpenTurnStore.full(record) or record.recording_hash != parts[4].get_slice("-", 1) or record.recording_hash != item.digest or not OpenTurnStore.hash_ok(record): return Result.SKIPPED
		return _written(OpenTurnStore.new(player, parts[3], root.path_join("open-turns")).keep_turn(int(parts[4].substr(1, 1)), record))
	if item.kind == "room" and parts.size() == 5 and parts[1] == player and _matches(parts[2], SERVER) and str(meta.get("server")) == parts[2] and str(meta.get("room")) == parts[3]:
		var record := {"position": int(meta.get("position", -1)), "link": meta.get("link"), "digest": item.digest, "byte_length": int(meta.get("byte_length", 0))}
		if parts[4] != "%d-%s" % [record.position, str(record.link).left(16)] or not Typed.valid_id(parts[3]): return Result.SKIPPED
		var tagged := Marshalls.base64_to_raw(item.data)
		if history.restore(parts[2], player, parts[3], record, tagged): return Result.DONE
		# Failed: the item itself is bad (never written) or the phone could not write it (tried again).
		return Result.SKIPPED if HistoryStore.verified_bytes(tagged, record).is_empty() else Result.RETRY
	if item.kind == "duel" and parts.size() == 3 and parts[1] == player and _matches(parts[2], DUEL_NAME):
		var length := int(meta.get("byte_length", 0))
		if BlobCodec.verified(Marshalls.base64_to_raw(item.data), length, item.digest, DuelTheirRun.LeaderboardReplay.MAX_CANONICAL_BYTES).is_empty(): return Result.SKIPPED
		return _written(DuelTheirRun.restore(player, parts[2], {"digest": item.digest, "byte_length": length, "body": item.data, "acked": Typed.equal(meta.get("acked"), true)}, root.path_join("duel_runs")))
	if item.kind == "photo" and parts.size() == 3 and parts[1] == player:
		var entry: Variant = JSON.parse_string(item.data)
		if not entry is Dictionary or entry.get("entry_id") != parts[2] or entry.get("sha256") != item.digest or entry.get("deleted") != false: return Result.SKIPPED
		var library := PhotoLibrary.new(root.path_join("photo-library"))
		if library.export_entry(player, parts[2]).get("ok", false): return Result.DONE
		var imported: Dictionary = library.import_entry(player, entry)
		if imported.get("ok", false): return Result.DONE
		return Result.SKIPPED if str(imported.get("error", "")).begins_with("invalid") else Result.RETRY
	if item.kind == "shared" and parts.size() == 2 and _matches(parts[1], SHARED_NAME):
		var text: String = item.data
		var parsed: Variant = JSON.parse_string(text)
		if text.sha256_text() != item.digest or not parsed is Dictionary or _shared_owner(parsed, parts[1]) != player: return Result.SKIPPED
		var checked := SharedReplayStore.decode_scope({"ok": true, "scope": parsed.shared_replay_scope, "raw": [text.to_utf8_buffer()]})
		if not checked.get("ok", false) or not checked.get("found", false): return Result.SKIPPED
		var path := root.path_join("shared-replays").path_join(parts[1])
		for candidate: String in AtomicFile.read_candidates(path):
			if not FileAccess.file_exists(candidate): continue
			var held: Variant = JSON.parse_string(FileAccess.get_file_as_string(candidate))
			if held is Dictionary and _shared_owner(held, parts[1]) == player: return Result.DONE
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var wrote := AtomicFile.write_text(path, text)
		if wrote: _wrote_shared = true
		return _written(wrote)
	return Result.SKIPPED

static func _written(wrote: bool) -> int:
	return Result.DONE if wrote else Result.RETRY

static func _files(path: String) -> Array:
	return Array(DirAccess.get_files_at(path)) if DirAccess.dir_exists_absolute(path) else []

static func _folders(path: String) -> Array:
	return Array(DirAccess.get_directories_at(path)) if DirAccess.dir_exists_absolute(path) else []

static func _size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return 0
	var length := file.get_length()
	file.close()
	return length

## Compiles every pattern on the main thread, so the worker only reads the cache.
static func warm() -> void:
	Bundle.warm()
	for pattern: String in [DUEL_NAME, SHARED_NAME, SERVER, PHOTO_ENTRY, TURN_FILE]: _matches("", pattern)

static func _matches(text: String, pattern: String) -> bool:
	return Bundle._matches(text, pattern)
