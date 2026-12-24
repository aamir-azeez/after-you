extends RefCounted
## The leaderboard requests (backend src/leaderboards/routes.ts) through the
## app's one request queue (services/rooms_api.gd request_json):
## - board(): GET /v1/leaderboards/<board>, the board anyone sees. Kept here for
##   VIEW_KEEP_MS, so moving between chapters asks the server once each. Every
##   board read from the server goes to services/leaderboard_placings.gd,
##   which notes this player's runs it confirms in the top 10.
## - report(): POST .../entries/<entry>/report.
## - post_room(): POST /v1/leaderboards/post, a finished room's run posted again
##   while posts need platform accounts (presentation/board_feedback_flow.gd).
## - replay(): GET .../replay/<entry>, a top 10 run's replay for the viewer
##   (services/leaderboard_replay.gd), checked on a worker. Never kept: each
##   Watch asks once, and the server answers from its cache.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Typed = preload("res://services/typed_values.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const LeaderboardReplay = preload("res://services/leaderboard_replay.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const Placings = preload("res://services/leaderboard_placings.gd")
const Outfit = preload("res://services/outfit.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PREFIX := "/v1/leaderboards/"
const POST_PATH := "/v1/leaderboards/post"
## Post refusals that never change: the room left the server, or its run is not the one this phone holds.
const GONE := ["room_not_found", "replay_transferred", "room_deleted", "room_closed", "run_mismatch"]
const VIEW_KEEP_MS := 60_000
## The name switch file of 0.9.0 and the 0.9.1 betas; nothing reads it now (forget_owner removes it).
const LEGACY_CHOICE_PATH := "user://leaderboard-name.json"
const MAX_ROWS := 10
const MAX_CHECKING := 64
## Nodes in this group hear `leaderboard_changed(owner)` after a board read from the server
## (services/platform_games/platform_games.gd posts chapter times then). The engine's own group call, so this client needs nothing from them.
const LISTENERS := "leaderboard_listeners"

var _api: Node
var _owner: String
var _views: Dictionary = {}

static var _shared: RefCounted

## One client per signed-in player, so every screen shares the kept boards.
static func shared(api: Node, owner: String) -> RefCounted:
	if _shared == null or _shared._api != api or _shared._owner != owner: _shared = LazyScripts.fetch("res://services/leaderboard_client.gd").new(api, owner)
	return _shared

func _init(api: Node, owner: String) -> void:
	_api = api
	_owner = owner

## {ok, view} or {ok: false, code}. A view is checked before it is used.
func board(key: String, fresh: bool = false) -> Dictionary:
	var kept: Dictionary = _views.get(key, {})
	if not fresh and not kept.is_empty() and Time.get_ticks_msec() - int(kept.at) < VIEW_KEEP_MS: return {"ok": true, "view": kept.view}
	var response: Dictionary = await _api.request_json(HTTPClient.METHOD_GET, PREFIX + key)
	if not response.get("ok", false): return {"ok": false, "code": str(response.get("code", "")), "error": RoomsApi.result_line(response, HTTPClient.METHOD_GET, PREFIX + key), "retry_helps": RoomsApi.result_retry_helps(response)}
	var view := valid_view(response.get("data"), key)
	if view.is_empty(): return {"ok": false, "code": "invalid_board"}
	_views[key] = {"at": Time.get_ticks_msec(), "unix": Time.get_unix_time_from_system(), "view": view}
	Placings.shared().learn(_owner, key, view)
	Runs.clear_listed(_owner, key, view)
	_tell_listeners()
	return {"ok": true, "view": view}

## The board this client last read from the server, however old, or {} (no request).
func kept_view(key: String) -> Dictionary:
	return (_views.get(key, {}) as Dictionary).get("view", {})

## Every board this client last read from the server (board -> view), however old (no request).
func kept_views() -> Dictionary:
	var views: Dictionary = {}
	for key: String in _views: views[key] = _views[key].view
	return views

## The boards the shared client of `owner` last read, however old, each with when it was read:
## board -> {view, read_unix}. {} when no client of `owner` exists (no request, and no client
## made: making one here would drop the boards another screen's client keeps).
static func kept_for(owner: String) -> Dictionary:
	var reads: Dictionary = {}
	if _shared == null or owner.is_empty() or _shared._owner != owner: return reads
	for key: String in _shared._views:
		var held: Dictionary = _shared._views[key]
		reads[key] = {"view": held.view, "read_unix": float(held.get("unix", 0.0))}
	return reads

func _tell_listeners() -> void:
	var tree: SceneTree = _api.get_tree() if is_instance_valid(_api) and _api.is_inside_tree() else null
	if tree != null and not _owner.is_empty(): tree.call_group(LISTENERS, "leaderboard_changed", _owner)

## {ok} for a report of a ranked run.
func report(key: String, entry_id: String) -> Dictionary:
	var response: Dictionary = await _api.request_json(HTTPClient.METHOD_POST, "%s%s/entries/%s/report" % [PREFIX, key, entry_id], {"schema_version": 1})
	var ok := bool(response.get("ok", false))
	return {"ok": ok, "code": str(response.get("code", "")), "error": "" if ok else RoomsApi.result_line(response, HTTPClient.METHOD_POST, PREFIX), "retry_helps": not ok and RoomsApi.result_retry_helps(response)}

## Posts the run of a finished together room again, while the server needs
## platform accounts for posts (POST /v1/leaderboards/post, backend
## leaderboards/routes.ts): {ok, status} where status is "posted",
## "not_placed", "not_postable", "off" (the server has the rule off now) or
## "platform_required" with `you` and `partner` (whether each has a link);
## {ok: false, code, retry_helps, gone} when it did not post: `retry_helps` when no
## answer or a busy server may pass, `gone` when the server has no such room or takes no such run, ever.
## `chapter_key`: an open turns chapter's run goes to POST_PATH/<room id> as this
## phone's own nested copy of it (WIRE.md section 10), whatever the platform
## rule says, since the server keeps only fingerprints.
func post_room(room_id: String, chapter_key: String = "") -> Dictionary:
	var path := POST_PATH
	var body := {"schema_version": 1, "room_id": room_id}
	if not chapter_key.is_empty() and OpenTurns.pinned(Registry.definition(chapter_key)):
		var run := OpenTurnStore.new(_owner, room_id).final_run(chapter_key)
		if run.is_empty(): return {"ok": false, "code": "turns_missing", "retry_helps": false, "gone": false}
		path = POST_PATH + "/" + room_id
		body = {"schema_version": 1, "checkpoint": run}
	var response: Dictionary = await _api.request_json(HTTPClient.METHOD_POST, path, body)
	if not response.get("ok", false):
		if int(response.get("status", 0)) == 404 and str(response.get("code", "")) == "not_found": return {"ok": true, "status": "off"}
		return {"ok": false, "code": str(response.get("code", "")), "retry_helps": RoomsApi.result_retry_helps(response), "gone": str(response.get("code", "")) in GONE}
	var data: Variant = response.get("data")
	if not data is Dictionary or not Typed.equal(data.get("schema_version"), 1): return {"ok": false, "code": "invalid_response", "retry_helps": false, "gone": false}
	var status: Variant = data.get("status")
	if status == "platform_required" and data.get("you") is bool and data.get("partner") is bool: return {"ok": true, "status": status, "you": data.you, "partner": data.partner}
	if status in ["posted", "not_placed", "not_postable"]: return {"ok": true, "status": status}
	return {"ok": false, "code": "invalid_response", "retry_helps": false, "gone": false}

## {ok, parts, reactions} for the run `row` (a row of board `key`, with a replay_hash) of
## chapter `chapter_key`: the viewer's parts, decoded and hash-checked, or {ok: false, code}.
func replay(key: String, chapter_key: String, row: Dictionary) -> Dictionary:
	if not _hash(row.get("replay_hash")) or not _entry(row.get("entry_id")): return {"ok": false, "code": "no_replay"}
	var response: Dictionary = await _api.request_json(HTTPClient.METHOD_GET, "%s%s/replay/%s" % [PREFIX, key, row.entry_id])
	if not response.get("ok", false): return {"ok": false, "code": str(response.get("code", ""))}
	var work := Callable(LeaderboardReplay, "parts").bind(response.get("data"), key, str(row.entry_id), str(row.replay_hash), chapter_key)
	var parts: Variant = await Reaper.run(work, true)
	if not parts is Array or parts.is_empty(): return {"ok": false, "code": "invalid_replay"}
	return {"ok": true, "parts": parts, "reactions": LeaderboardReplay.reactions(response.get("data"))}

## {ok, blob} for the run `entry_id` of board `key` whose replay is `replay_hash`:
## its replay still encoded ({digest, byte_length, body}, services/leaderboard_replay.gd
## blob), for a copy the phone keeps (the race ghost, services/race_ghost.gd); or {ok: false, code}.
func replay_blob(key: String, entry_id: String, replay_hash: String) -> Dictionary:
	if not _hash(replay_hash) or not _entry(entry_id): return {"ok": false, "code": "no_replay"}
	var response: Dictionary = await _api.request_json(HTTPClient.METHOD_GET, "%s%s/replay/%s" % [PREFIX, key, entry_id])
	if not response.get("ok", false): return {"ok": false, "code": str(response.get("code", ""))}
	var kept := LeaderboardReplay.blob(response.get("data"), key, entry_id, replay_hash)
	return {"ok": true, "blob": kept} if not kept.is_empty() else {"ok": false, "code": "invalid_replay"}

## The board as the server sent it, or {} when it is not one this build reads.
static func valid_view(value: Variant, key: String) -> Dictionary:
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), 1) or not Typed.equal(value.get("board"), key) or not value.get("top") is Array or not value.get("checking") is Array: return {}
	if value.top.size() > MAX_ROWS or value.checking.size() > MAX_CHECKING: return {}
	var top: Array = []
	for row: Variant in value.top:
		if not row is Dictionary or not Typed.whole_number(row.get("rank")) or not Typed.whole_number(row.get("ticks")) or not _entry(row.get("entry_id")) or not row.get("gold_leaf") is bool: return {}
		var names: Variant = row.get("names")
		if names != null and (not names is Array or names.size() != 2 or not names[0] is String or not names[1] is String): return {}
		# A server before replays sends no replay_hash: the row has no Watch.
		var replay_hash: Variant = row.get("replay_hash")
		if replay_hash != null and not _hash(replay_hash): return {}
		top.append({"rank": int(row.rank), "entry_id": row.entry_id, "ticks": int(row.ticks), "names": names, "gold_leaf": row.gold_leaf, "finished_on": str(row.get("finished_on", "")), "replay_hash": replay_hash, "looks": row_looks(row.get("looks"))})
	var checking: Array = []
	for id: Variant in value.checking:
		if not _entry(id): return {}
		checking.append(id)
	var view := {"board": key, "top": top, "checking": checking}
	# The owner's run as Our run (backend leaderboards/our-run.ts), for its names and looks; a bad one is left out, never refusing the board.
	var ours: Variant = value.get("our_run")
	if ours is Dictionary and _entry(ours.get("entry_id")) and _hash(ours.get("replay_hash")) and Typed.whole_number(ours.get("ticks")):
		var names: Variant = ours.get("names")
		var shown: bool = names is Array and names.size() == 2 and names[0] is String and names[1] is String
		view["our_run"] = {"entry_id": ours.entry_id, "ticks": int(ours.ticks), "replay_hash": ours.replay_hash, "names": names if shown else null, "looks": row_looks(ours.get("looks"))}
	return view

## A row's two looks in slot order (backend leaderboards/run-looks.ts), each
## cleaned by services/outfit.gd, or [] when the row has none (a server before
## looks, or looks off) or something else. Looks only dress pips, so a bad one
## never refuses the board.
static func row_looks(value: Variant) -> Array:
	if not value is Array or value.size() != 2: return []
	return [Outfit.from(value[0]), Outfit.from(value[1])]

static func _entry(value: Variant) -> bool:
	return value is String and value.length() == 32 and value.is_valid_hex_number()

static func _hash(value: Variant) -> bool:
	return value is String and value.length() == 64 and value.is_valid_hex_number() and value == value.to_lower()

## Account deletion: lets go of a client still holding `owner` (a request awaiting its answer must never write them
## back) and removes the old name switch file, which held every player's choice (services/deleted_identity_stores.gd).
## False when the file, or a damaged copy of it kept aside, could not be removed (it tries again).
static func forget_owner(owner: String) -> bool:
	if _shared != null and _shared._owner == owner:
		_shared._owner = ""
		_shared = null
	return AtomicFile.remove(LEGACY_CHOICE_PATH) and AtomicFile.remove_unreadable(LEGACY_CHOICE_PATH)
