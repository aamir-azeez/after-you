extends RefCounted
## What platform games remembers on this phone, in one small file. It holds no credentials and no
## platform account ids: only a one-way player key, the After You id a link was confirmed for,
## the server's last answer about the feature, and cloud save bookkeeping. Losing it costs one
## extra server read or cloud sync, never progress. Written only when something changed.
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")

const PATH := "user://platform-games-v1.json"
const MAX_BYTES := 8192
## An "on" answer is read again after this long (switching the feature off reaches phones within a day).
const CAPABILITY_TTL_MS := 24 * 3600 * 1000
## An "off" answer is read again much sooner, so switching the feature on reaches a phone on its
## next launch instead of a day later.
const OFF_CAPABILITY_TTL_MS := 15 * 60 * 1000
## After "no link for this account", a phone without an identity asks again after this long.
const RESTORE_PROBE_TTL_MS := 24 * 3600 * 1000

var path := PATH
var data: Dictionary = {}
## The last set_cloud could not be written to the file.
var _unsaved := false

func _init(file_path: String = PATH) -> void:
	path = file_path
	load_data()

static func defaults() -> Dictionary:
	return {"schema_version": 1, "capability": {}, "links": {}, "cloud": {}, "restore_probe": {}}

func load_data() -> void:
	data = defaults()
	var text := AtomicFile.read_text(path, func(value: Variant) -> bool: return _valid(value)) if FileAccess.file_exists(path) else ""
	if text.is_empty(): return
	var parsed: Variant = JSON.parse_string(text)
	if _valid(parsed):
		for key: String in data: data[key] = parsed[key]

static func _valid(value: Variant) -> bool:
	if value is String:
		if value.length() > MAX_BYTES: return false
		value = JSON.parse_string(value)
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), 1): return false
	for key: String in ["capability", "links", "cloud", "restore_probe"]:
		if not value.get(key) is Dictionary: return false
	return true

func save() -> bool:
	var text := JSON.stringify(data)
	if text.length() > MAX_BYTES: return false
	return AtomicFile.write_text(path, text)

static func now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)

## The server's last answer, or {} when it is missing or too old: a day for "on", a quarter
## of an hour for "off".
func capability(now: int = now_ms()) -> Dictionary:
	var held: Dictionary = data.capability
	if not Typed.whole_number(held.get("checked_ms")) or now < int(held.checked_ms): return {}
	var on: bool = Typed.equal(held.get("play_games"), true) or Typed.equal(held.get("game_center"), true)
	if now - int(held.checked_ms) > (CAPABILITY_TTL_MS if on else OFF_CAPABILITY_TTL_MS): return {}
	return held

func remember_capability(answer: Dictionary, now: int = now_ms()) -> void:
	data.capability = {"checked_ms": now, "play_games": Typed.equal(answer.get("play_games"), true), "web_client_id": str(answer.get("web_client_id", "")), "game_center": Typed.equal(answer.get("game_center"), true), "boards": Typed.equal(answer.get("boards"), true),
		"required": Typed.equal(answer.get("required"), true), "exempt": Typed.equal(answer.get("exempt"), true), "server_linked": Typed.equal(answer.get("server_linked"), true)}
	save()

func forget_capability() -> void:
	if data.capability.is_empty(): return
	data.capability = {}
	save()

## The link this phone last confirmed for a provider: {"player_key", "player_id", "marked"} or {}.
## "marked": the server answered this link itself, so it also counts for REQUIRE_PLATFORM (a link
## held from an older build is sent once more, which marks it).
func link(provider: String) -> Dictionary:
	var held: Variant = data.links.get(provider)
	return held if held is Dictionary and held.get("player_key") is String and held.get("player_id") is String else {}

func remember_link(provider: String, player_key: String, player_id: String) -> void:
	if link(provider) == {"player_key": player_key, "player_id": player_id, "marked": true}: return
	data.links[provider] = {"player_key": player_key, "player_id": player_id, "marked": true}
	save()

## The server's REQUIRE_PLATFORM mark for this player, as the capability last said or a link answer
## since confirmed it.
func note_server_linked(linked: bool) -> void:
	if data.capability.is_empty() or data.capability.get("server_linked") == linked: return
	data.capability.server_linked = linked
	save()

func forget_link(provider: String) -> void:
	if not data.links.has(provider): return
	data.links.erase(provider)
	save()

## A phone with no identity asked the server for this account's link and there was none.
func restore_probed(player_key: String, now: int = now_ms()) -> bool:
	var held: Dictionary = data.restore_probe
	return held.get("player_key") == player_key and Typed.whole_number(held.get("checked_ms")) and now - int(held.checked_ms) < RESTORE_PROBE_TTL_MS and now >= int(held.checked_ms)

func remember_restore_probe(player_key: String, now: int = now_ms()) -> void:
	data.restore_probe = {"player_key": player_key, "checked_ms": now}
	save()

func cloud(key: String, fallback: Variant = null) -> Variant:
	return data.cloud.get(key, fallback)

## True when the values are in the file (or were there already). The values stay in memory either way.
func set_cloud(values: Dictionary) -> bool:
	var next: Dictionary = data.cloud.duplicate()
	next.merge(values, true)
	# After a save that failed, the same values are written again instead of counted as done.
	if next == data.cloud and not _unsaved: return true
	data.cloud = next
	_unsaved = not save()
	return not _unsaved
