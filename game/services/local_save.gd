extends RefCounted
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
## Recoverable generations. Device credentials are never stored in this file.
const PATH := "user://journey.json"
## Each copy start_fresh_if_unreadable moves aside keeps its own name, then
## this, then its SHA-256 and ".json".
const UNREADABLE := ".unreadable-"
var data: Dictionary = defaults()
var path := PATH
var last_error := ""
var read_only := false
var loaded_from := ""
## True after load_data found no copy of the file at all: a brand new install.
var fresh := false
## Set by load_data when the file exists and every copy of it opened but none
## parses as JSON.
var _unreadable := false

func _init(save_path: String = PATH) -> void:
	path = save_path

static func defaults() -> Dictionary:
	return {"version": 1, "generation": 0, "settings": {"haptics": true, "reduced_motion": false, "assistance": true, "left_handed": false, "photo_prompts": true, "photos": false, "turn_notifications": false, "turn_request_notifications": false, "share_online_status": true, "graphics_quality": GraphicsPolicy.DEFAULT_QUALITY, "unlimited_frame_rate": false, "frame_rate": GraphicsPolicy.DEFAULT_FRAME_RATE, "skip_waits": false, "race_ghost": true, "quick_chat": true, "pip_chatter": true, "record_home": true, "record_menus": true, "music_volume": 1.0, "sound_volume": 1.0, "ambience_volume": 1.0}, "attempts": {}, "completed": {}, "replays": {}, "room": {}}

## Settings a brand new install starts with, over defaults(), applied by Main
## to the main save only when it was `fresh`. defaults() stays as it was,
## because chapter journals (which use this class too) and older apps check
## saved envelopes against it; an existing save keeps whatever it holds.
const NEW_PLAYER_SETTINGS := {"assistance": false}
## One-time changes to the settings of saves that already exist, by number.
## The number done is kept at the top of the save, never inside "settings",
## so chapter envelopes (default_settings_envelope_valid) and the cloud
## bundle's settings stay as they were. Each change runs once, so a player who
## sets the value again afterwards keeps their choice.
## 1: Forgiving catches off for everyone (leaderboards only rank runs without it).
## 2: The Sound and Music switches became the volume sliders: a switch that was
## off sets its sliders to 0 and the old keys go (fold_mute_switches).
const SETTINGS_MIGRATION_KEY := "settings_migration"
const SETTINGS_MIGRATION := 2
## The old switches. Sound off muted all three levels, Music off only the music.
const SWITCH_SOUND := "sound"
const SWITCH_MUSIC := "music"

## After load_data and start_fresh_if_unreadable. A brand new save takes
## NEW_PLAYER_SETTINGS and counts as migrated, in memory only (the first
## ordinary save writes it). An older save gets each change it has not had and
## is written once; a failed write keeps the change in memory, and the next
## save writes it. A read-only save is left alone. True when something changed.
func settle_settings() -> bool:
	if read_only: return false
	var done: Variant = data.get(SETTINGS_MIGRATION_KEY, 0)
	var from := int(done) if Typed.whole_number(done) else 0
	if from >= SETTINGS_MIGRATION: return false
	if fresh:
		data.settings.merge(NEW_PLAYER_SETTINGS, true)
		data[SETTINGS_MIGRATION_KEY] = SETTINGS_MIGRATION
		return true
	if from < 1: data.settings.assistance = false
	fold_mute_switches(data.settings)
	data[SETTINGS_MIGRATION_KEY] = SETTINGS_MIGRATION
	# The write must not wipe the note load_data left for the player (a backup used, a fresh start).
	var note := last_error
	if flush(): last_error = note
	return true

## A saved "sound": false (everything muted) sets all three sliders to 0, a
## saved "music": false only the music slider; then the two old keys are dropped.
static func fold_mute_switches(settings: Dictionary) -> void:
	if Typed.equal(settings.get(SWITCH_SOUND, true), false):
		for key: String in ["music_volume", "sound_volume", "ambience_volume"]: settings[key] = 0.0
	elif Typed.equal(settings.get(SWITCH_MUSIC, true), false):
		settings.music_volume = 0.0
	settings.erase(SWITCH_SOUND)
	settings.erase(SWITCH_MUSIC)

static func default_settings_envelope_valid(value: Variant) -> bool:
	# Chapter journals do not own UI preferences. Older envelopes may omit
	# defaults introduced later; supplied fields must remain known defaults.
	if not value is Dictionary:
		return false
	var expected: Dictionary = defaults().settings
	for key: Variant in value:
		# An older journal carries the switches, both on (the defaults then).
		if (key == SWITCH_SOUND or key == SWITCH_MUSIC) and value[key] is bool and value[key]: continue
		if not expected.has(key) or typeof(value[key]) != typeof(expected[key]) or value[key] != expected[key]:
			return false
	return true

func load_data() -> void:
	data = defaults()
	last_error = ""
	read_only = false
	loaded_from = ""
	_unreadable = false
	var existing := 0
	var unparsed := 0
	var best_generation := -1
	for candidate: String in AtomicFile.read_candidates(path):
		if not FileAccess.file_exists(candidate):
			continue
		existing += 1
		var bytes: Variant = _copy_bytes(candidate)
		var parser := JSON.new()
		if not bytes is PackedByteArray or parser.parse(bytes.get_string_from_utf8()) != OK:
			if bytes is PackedByteArray:
				unparsed += 1
			continue
		var value: Variant = parser.data
		if candidate == path and _newer(value):
			read_only = true
			last_error = PlayerCopy.LOCAL_SAVE_59005ED74543
		if not _valid(value):
			continue
		var generation := int(value.get("generation", 0))
		if generation > best_generation:
			data = _with_defaults(value)
			loaded_from = candidate
			best_generation = generation
	fresh = existing == 0
	if loaded_from != path and not loaded_from.is_empty() and not read_only:
		last_error = PlayerCopy.LOCAL_SAVE_27DCFA34F3AD
	elif loaded_from.is_empty() and FileAccess.file_exists(path) and not read_only:
		read_only = true
		last_error = PlayerCopy.LOCAL_SAVE_34FCC2945DC1
		_unreadable = unparsed == existing

## After load_data, for a save that may start over. When load_data found the
## file and every copy of it opened but none parses, renames each copy to
## `<copy>.unreadable-<SHA-256>.json`, which nothing reads, writes or removes,
## and continues with defaults as if no save existed. Each copy is read again
## just before its rename and moves only if those same bytes still do not
## parse. Nothing is written here: the first ordinary save writes the new file.
## last_error holds the note for the player.
## False when there was nothing to recover, or when a copy could not be
## confirmed or renamed and the save stays read-only. The primary file moves
## last, so after a failed rename the next load still finds it and tries again.
func start_fresh_if_unreadable() -> bool:
	if not _unreadable:
		return false
	var copies := AtomicFile.read_candidates(path)
	copies.reverse()
	for candidate: String in copies:
		if not FileAccess.file_exists(candidate):
			continue
		var bytes: Variant = _copy_bytes(candidate)
		if not bytes is PackedByteArray or _parses(bytes) or not AtomicFile.move_aside(candidate, candidate + UNREADABLE, _sha256(bytes)):
			return false
	load_data()
	if read_only or not loaded_from.is_empty():
		return false
	last_error = PlayerCopy.LOCAL_SAVE_STARTED_FRESH
	return true

## Copies the save as it is on disk now, whichever copy holds its newest whole
## generation, to `path` + `label` + its SHA-256 + ".json", a recovery name
## nothing reads: called before a change that leaves something of it out. False
## when the copy cannot be confirmed.
func keep_copy(label: String) -> bool:
	var saved: RefCounted = get_script().new(path)
	saved.load_data()
	return not saved.loaded_from.is_empty() and AtomicFile.keep_copy(saved.loaded_from, path + label)

func flush() -> bool:
	if read_only:
		return false
	var candidate := data.duplicate(true)
	candidate["generation"] = int(data.get("generation", 0)) + 1
	if not _valid(candidate):
		last_error = PlayerCopy.LOCAL_SAVE_D4B7ABA2BF24
		return false
	if candidate.get("settings") is Dictionary:
		candidate.settings.graphics_quality = GraphicsPolicy.normalize(candidate.settings.get("graphics_quality"))
		# frame_rate is the choice; unlimited_frame_rate is kept for older builds.
		candidate.settings.frame_rate = GraphicsPolicy.frame_rate(candidate.settings)
		candidate.settings.unlimited_frame_rate = candidate.settings.frame_rate == "unlimited"
	# Never replace a good backup with a corrupted primary file.
	var backup := AtomicFile.Backup.COPY if FileAccess.file_exists(path) and _valid(_read_json(path)) else AtomicFile.Backup.NONE
	# A failed write leaves no complete newer generation behind (unless it is the
	# only whole one left), or the refused change would load after a restart.
	match AtomicFile.replace(path, JSON.stringify(candidate).to_utf8_buffer(), backup):
		AtomicFile.Step.OPEN:
			last_error = PlayerCopy.LOCAL_SAVE_2F0F16A1F066
			return false
		AtomicFile.Step.VERIFY:
			last_error = PlayerCopy.LOCAL_SAVE_5A7DDFC3534D
			return false
		AtomicFile.Step.BACKUP:
			last_error = PlayerCopy.LOCAL_SAVE_F6541C60A66B
			return false
		AtomicFile.Step.RENAME:
			last_error = PlayerCopy.LOCAL_SAVE_4CB79AD2E17E
			return false
	data = candidate
	last_error = ""
	return true

func update_values(changes: Dictionary, erase_keys: Array = []) -> bool:
	var previous := data.duplicate(true)
	data.merge(changes.duplicate(true), true)
	for key: String in erase_keys:
		data.erase(key)
	if flush():
		return true
	data = previous
	return false

static func _valid(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var version: Variant = value.get("version", 0)
	if not Typed.whole_number(version) or version != 1 or not Typed.valid_generation(value.get("generation", 0)):
		return false
	for key: String in ["settings", "attempts", "completed", "room"]:
		if value.has(key) and not value[key] is Dictionary:
			return false
	return true

## A save written by a newer version of the app. A numeric string counts too.
static func _newer(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var version: Variant = value.get("version", 0)
	return (version is int or version is float or version is String) and int(version) > 1

static func _read_json(file_path: String) -> Variant:
	return parse_json(FileAccess.get_file_as_string(file_path))

## The JSON value of `text`, or null when it does not parse. Parsed without logging.
static func parse_json(text: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(text)==OK else null

## The bytes of one copy of the save, or null when the file cannot be opened.
func _copy_bytes(file_path: String) -> Variant:
	var bytes := FileAccess.get_file_as_bytes(file_path)
	if bytes.is_empty() and FileAccess.get_open_error() != OK:
		return null
	return bytes

static func _parses(bytes: PackedByteArray) -> bool:
	return JSON.new().parse(bytes.get_string_from_utf8()) == OK

static func _sha256(bytes: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		hashing.update(bytes)
	return hashing.finish().hex_encode()

## JSON reads every number as a float, so int and float count as one kind.
static func _same_kind(value: Variant, default: Variant) -> bool:
	if (value is int or value is float) and (default is int or default is float): return true
	return typeof(value) == typeof(default)

static func _with_defaults(value: Dictionary) -> Dictionary:
	var result := defaults()
	result.merge(value.duplicate(true), true)
	var settings: Dictionary = defaults().settings
	var saved: Dictionary = value.get("settings", {})
	# A known setting of the wrong type (a damaged save) keeps its default, so
	# every reader can trust bool settings to be bools.
	for key: Variant in saved:
		if not settings.has(key) or _same_kind(saved[key], settings[key]): settings[key] = saved[key]
	settings.graphics_quality = GraphicsPolicy.normalize(settings.get("graphics_quality"))
	# A wrong-typed unlimited_frame_rate already fell back to its default above,
	# so read the older build's switch from the save itself.
	var legacy := {"frame_rate": settings.frame_rate, "unlimited_frame_rate": saved.get("unlimited_frame_rate")}
	settings.frame_rate = GraphicsPolicy.loaded_frame_rate(legacy)
	settings.unlimited_frame_rate = settings.frame_rate == "unlimited"
	result.settings = settings
	if not result.get("replays") is Dictionary:
		result.replays = {}
	return result
