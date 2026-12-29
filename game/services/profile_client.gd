extends RefCounted
## One player's profile: GET /v1/profile/<ref> (backend src/profile.ts), behind the server's
## `profiles` capability (relay_online_session.gd profiles_supported). The page it feeds is
## presentation/profile_page.gd.
##
## `ref` is "me", a friend's id, "duel:<board>:<duel>:<seat>", "room:<id>:<host|guest>" or "board:<board>:<entry>:<slot>" (a top 10 player). The server
## never returns another player's id, and every refusal is the same 404 profile_not_found, which reads
## here as `missing` (the page shows a gentle "not available" state, never a code).
##
## - read() answers at once from the kept copy while it is under TTL_MS old (the friends list keeps its
##   page the same way), else asks the server. `force` asks anyway.
## - Replies out of order are dropped: only the newest read of a ref answers, an older one returns
##   {"stale": true} so a page never draws an answer that a later tap already replaced.
## - A change of signed-in player or server drops everything kept.
## - A reply is cleaned to the fields the page shows (clean()); anything that is not a profile reads
##   as a failure, never as a half page.
const Api = preload("res://services/rooms_api.gd")
const Typed = preload("res://services/typed_values.gd")
const OutfitPicture = preload("res://presentation/kit/outfit_picture.gd")
const Personality = preload("res://services/personality.gd")

## A kept profile is read again after this long (the plan's 10 minutes).
const TTL_MS := 600000
const MAX_KEPT := 16
const MAX_NAME := 64
const MAX_BEST := 64
const MAX_TICKS := 4000000000
const MAX_IDS := 16
const ME := "me"
static var _level_key := RegEx.create_from_string("^[a-z0-9-]{1,40}$")
static var _month := RegEx.create_from_string("^\\d{4}-(0[1-9]|1[0-2])$")
static var _seat_ref := RegEx.create_from_string("^(duel:[a-z0-9-]{1,48}@[1-9][0-9]{0,3}:[a-f0-9]{32}:[0-3]|room:[A-Za-z0-9_-]{22}:(host|guest)|board:[a-z0-9-]{1,48}@[1-9][0-9]{0,3}:[a-f0-9]{32}:[01])$")

var clock_ms: Callable = Time.get_ticks_msec
var _api: Node
var _identity: Callable
var _transport: Callable
var _binding: Dictionary = {}
var _kept: Dictionary = {}
var _latest: Dictionary = {}

func _init(api: Node, identity: Callable, transport: Callable = Callable()) -> void:
	_api = api
	_identity = identity
	_transport = transport

## Whether `ref` is a profile the server may be asked for.
static func valid_ref(ref: Variant) -> bool:
	if not ref is String: return false
	return ref == ME or Typed.valid_id(ref) or _seat_ref.search(ref) != null

## The signed-in player and server, or {} while there is none.
func context() -> Dictionary:
	var value: Variant = _identity.call() if _identity.is_valid() else null
	if not value is Dictionary or value.get("ready") != true or not Typed.valid_id(value.get("player_id")): return {}
	if not is_instance_valid(_api) or _api.player_id != value.player_id or _api.device_token.is_empty(): return {}
	return {"player_id": value.player_id, "epoch": value.get("epoch", 0), "base_url": _api.base_url, "credential_hash": str(_api.device_token).sha256_text()}

## Drops every kept profile and every read still out.
func invalidate() -> void:
	_binding = {}
	_kept = {}
	_latest = {}

## The kept profile for `ref` ({} when none, or it is past TTL_MS).
func kept(ref: String) -> Dictionary:
	var entry: Variant = _kept.get(ref)
	if not entry is Dictionary or context().is_empty() or context() != _binding: return {}
	if int(clock_ms.call()) - int(entry.at) >= TTL_MS: return {}
	return (entry.profile as Dictionary).duplicate(true)

## One answer: {"ok": true, "profile": {...}}, {"ok": false, "missing": true} for the server's 404 (not
## available to this player), {"ok": false} for anything else that failed, or {"stale": true} when a newer
## read of the same ref (or a change of player) replaced this one while it was out.
func read(ref: String, force: bool = false) -> Dictionary:
	if not valid_ref(ref): return {"ok": false}
	var current := context()
	if current.is_empty(): return {"ok": false}
	if current != _binding:
		invalidate()
		_binding = current
	if not force:
		var held := kept(ref)
		if not held.is_empty(): return {"ok": true, "profile": held, "kept": true}
	var token := int(_latest.get(ref, 0)) + 1
	_latest[ref] = token
	var path := "/v1/profile/" + ref
	var response: Variant = await _transport.call(HTTPClient.METHOD_GET, path, {}) if _transport.is_valid() else await _api.request_json(HTTPClient.METHOD_GET, path, {}, func() -> bool: return context() == _binding)
	if context() != _binding or int(_latest.get(ref, 0)) != token: return {"stale": true}
	if not response is Dictionary: return {"ok": false}
	if not response.get("ok", false):
		return {"ok": false, "missing": str(response.get("code", "")) == "profile_not_found" or int(response.get("status", 0)) == 404}
	var profile := clean(response.get("data"))
	if profile.is_empty(): return {"ok": false}
	_keep(ref, profile)
	return {"ok": true, "profile": profile.duplicate(true)}

## Asks the player `ref` names (a top 10 player or a room's other member) to be friends: {"ok": true} once it went, else
## {"ok": false, "code", "status"}. The server resolves the ref, so the other id never reaches the phone, and the
## asker's own friends list hides the request until it is accepted. A tap on a ref that is already out is one request.
func befriend(ref: String) -> Dictionary:
	if not valid_ref(ref) or ref == ME or context().is_empty(): return {"ok": false}
	var path := "/v1/profile/%s/friend" % ref
	var body := {"schema_version": 1}
	var response: Variant = await _transport.call(HTTPClient.METHOD_POST, path, body) if _transport.is_valid() else await _api.request_json(HTTPClient.METHOD_POST, path, body)
	if not response is Dictionary: return {"ok": false}
	if not response.get("ok", false): return {"ok": false, "code": str(response.get("code", "")), "status": int(response.get("status", 0))}
	var data: Variant = response.get("data")
	return {"ok": data is Dictionary and Typed.equal(data.get("sent"), true)}

func _keep(ref: String, profile: Dictionary) -> void:
	_kept.erase(ref)
	_kept[ref] = {"profile": profile.duplicate(true), "at": int(clock_ms.call())}
	while _kept.size() > MAX_KEPT: _kept.erase(_kept.keys()[0])

## The fields the page shows, from a server answer; {} for anything that is not a profile.
## Numbers a profile lacks (the server sends null until stats or levels exist) are left out, never zero.
## Keys: own, name, level, time_ticks, duels, win_percent, games, solo_games, pollen, fruits, xp, since,
## best ({level key: ticks}), favourite, outfit ({h, ids}), record, personality (how their pip talks).
static func clean(value: Variant) -> Dictionary:
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), 1) or not value.get("own") is bool: return {}
	var result := {"own": value.own, "name": "", "best": {}, "outfit": {}, "record": "", "since": "", "favourite": ""}
	var shown: Variant = value.get("display_name")
	if not shown is String or shown.strip_edges().is_empty(): shown = value.get("username")
	if shown is String and not shown.strip_edges().is_empty() and shown.length() <= MAX_NAME: result.name = shown.strip_edges()
	var level := _count(value.get("level"), 999)
	if level >= 1: result.level = level
	for pair: Array in [["time_ticks", "time_ticks", MAX_TICKS * 8], ["duels", "duels", MAX_TICKS], ["win_percent", "win_percent", 100], ["games", "games", MAX_TICKS], ["solo_games", "solo_games", MAX_TICKS], ["xp_into_level", "xp", MAX_TICKS], ["pollen_earned", "pollen", MAX_TICKS * 8], ["fruits_earned", "fruits", MAX_TICKS * 8]]:
		var number := _count(value.get(pair[0]), pair[2])
		if number >= 0: result[pair[1]] = number
	var since: Variant = value.get("full_journey_since")
	if since is String and _month.search(since) != null: result.since = since
	var best: Variant = value.get("best")
	if best is Dictionary and best.size() <= MAX_BEST:
		for key: Variant in best:
			var ticks := _count(best[key], MAX_TICKS)
			if key is String and _level_key.search(key) != null and ticks > 0: result.best[key] = ticks
	var favourite: Variant = value.get("favourite_level")
	if favourite is String and _level_key.search(favourite) != null: result.favourite = favourite
	var outfit: Variant = value.get("outfit")
	if OutfitPicture.valid(outfit):
		var ids := {}
		if outfit.ids.size() <= MAX_IDS:
			for slot: Variant in outfit.ids:
				if slot is String and slot.length() <= 24 and outfit.ids[slot] is String and outfit.ids[slot].length() <= 64: ids[slot] = outfit.ids[slot]
		result.outfit = {"h": outfit.h, "ids": ids}
	var record: Variant = value.get("record")
	if record is String and record.length() <= 64: result.record = record
	# Left out when the server has none (an old one, or a player on an old app): the page then shows no pill.
	var talks: Variant = value.get("personality")
	if talks is String and talks in Personality.LIST: result.personality = talks
	return result

## A whole number from 0 to `top`, or -1 for anything else (null among them).
static func _count(value: Variant, top: int) -> int:
	if not Typed.whole_number(value): return -1
	var number := float(value)
	return int(number) if number >= 0.0 and number <= float(top) else -1
