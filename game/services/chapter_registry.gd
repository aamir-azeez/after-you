extends RefCounted
## Executable chapter choices are bundled here, never supplied by a server.
## Each chapter is one descriptor file under content/chapters/ (listed in order
## by content/chapters/index.gd) plus its family's row in
## services/chapter_families.gd; every function here reads those.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const RecordingCodec = preload("res://core/v2/recording_codec.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const LevelWords = preload("res://services/level_words.gd")
const Emphasis = preload("res://presentation/emphasis.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Solid = preload("res://core/solid_footprint.gd")
const Index = preload("res://content/chapters/index.gd")
const Families = preload("res://services/chapter_families.gd")
const Typed = preload("res://services/typed_values.gd")
const RELAY := "relay-isles@3"
const FIRST_STEPS := "first-steps@2"

## The catalog, engine and world scripts chapters and families name, each
## loaded the first time something asks for it (_script), so Home loads none of
## them. Workers (replay checks, warmers) and the main thread may ask at once:
## one Mutex guards the table, and the load runs outside it, through the one
## loader (services/lazy_scripts.gd), which keeps loads on two threads apart,
## so a worker's load never holds a main thread lookup of a loaded script.
## prime() loads a chapter's ahead of use; prime_all() every one.
static var _scripts: Dictionary = {}
static var _scripts_lock := Mutex.new()
## Registered chapters held back from the pickers (a descriptor's released:
## false, or a version a newer one took over from: Index.newest). An unreleased
## key stays loadable for saves, replays, rooms and keepsakes; it is only not
## offered.
static var UNRELEASED: Array[String] = _unreleased()

static func keys() -> Array[String]:
	return Index.keys()

## Chapters to start or host. Use keys() for everything that loads.
## In the order every chapter list shows them (Index.shown_keys()).
static func offered_keys() -> Array[String]:
	var result: Array[String] = []
	for key: String in Index.shown_keys():
		if key not in UNRELEASED: result.append(key)
	return result

## Offered chapters that friends, duels, Hard mode, boards and the unlock chain
## know: all but the solo only ones (a descriptor's solo_only).
static func shared_keys() -> Array[String]:
	var result: Array[String] = []
	for key: String in offered_keys():
		if not solo_only(key): result.append(key)
	return result

static func solo_only(key: String) -> bool:
	return bool(_chapter(key).get("solo_only", false))

## The level a brand new player's first opening ends in (a descriptor's opens_game; services/first_opening.gd), or "".
static func opening_key() -> String:
	for key: String in offered_keys():
		if bool(_chapter(key).get("opens_game", false)): return key
	return ""

## Whether a turn of the chapter shows its clock (a descriptor's turn_clock).
static func turn_clock(key: String) -> bool:
	return bool(_chapter(key).get("turn_clock", true))

## Whether the turn that finishes the chapter saves itself in solo play (a descriptor's saves_last_turn).
static func saves_last_turn(key: String) -> bool:
	return bool(_chapter(key).get("saves_last_turn", false))

## The one-time gift the chapter gives (a descriptor's gift), or "".
static func gift(key: String) -> String:
	return str(_chapter(key).get("gift", ""))

## The file of the chapter's words (services/talk_script.gd), "" when it has no story (or that is off) or this build has not got them. Words in a folder of their own (a test's,
## a film's) are for whichever level is played there.
static func talk(key: String) -> String:
	var words: Script = LazyScripts.fetch("res://services/talk_script.gd")
	if str(_chapter(key).get("story", "")).is_empty() and words.folder == words.FOLDER: return ""
	var found: String = words.path(key)
	return found if FileAccess.file_exists(found) else ""

static func is_cooperative(key: String) -> bool:
	return bool(_family(key).get("cooperative", false))

static func is_journey(key: String) -> bool:
	return _chapter(key).get("family") == "journey"

## The version of `key`'s level that is offered when `key` is an earlier version of
## it, still in the game or not (a hard mark kept under an earlier version counts
## for the offered one), else `key`.
static func latest_key(key: String) -> String:
	if key in keys(): return Index.newest(key)
	for held: String in keys():
		if held.get_slice("@", 0) == key.get_slice("@", 0) and int(held.get_slice("@", 1)) > int(key.get_slice("@", 1)): return Index.newest(held)
	return key

## latest_key, and for a level that is gone (a descriptor's "replaces") the key of the one in its place.
static func standing_key(key: String) -> String:
	var gone: Dictionary = Index.replaced().get(key.get_slice("@", 0), {})
	return latest_key(key) if gone.is_empty() else Index.newest(str(gone.by))

static func solo_scene(key: String) -> String:
	return str(_chapter(key).get("scene", ""))

## A chapter's hashed definition: its catalog's, with the hand controls made
## solid (core/solid_footprint.gd with_hands, as the family catalogs give it).
static func definition(key: String) -> Dictionary:
	var source: Array = _chapter(key).get("definition", [])
	if source.is_empty(): return {}
	return Solid.with_hands(_script(source[0]).callv(source[1], source.slice(2)))

## descriptor() digests the whole bundled definition, up to 8 ms for the
## larger chapters, and a journey load asks for every chapter's. The bundled
## definitions never change while the game runs, so each key is worked out
## once; every caller gets its own copy. Workers call this too, hence the lock.
static var _descriptors: Dictionary = {}
static var _descriptors_lock := Mutex.new()

static func descriptor(key: String) -> Dictionary:
	_descriptors_lock.lock()
	var known: Variant = _descriptors.get(key)
	_descriptors_lock.unlock()
	if known is Dictionary: return known.duplicate(true)
	var made := _descriptor(key)
	_descriptors_lock.lock()
	_descriptors[key] = made.duplicate(true)
	_descriptors_lock.unlock()
	return made

## The descriptor worked out from the definition, never remembered.
static func _descriptor(key: String) -> Dictionary:
	var level := definition(key)
	if level.is_empty(): return {}
	var words := _words(key)
	return {"key": key, "level_id": level.id, "level_version": level.version,
		"definition_hash": Canonical.digest(level), "title": words.get("title", level.get("title", "")), "premium": level.get("premium", false) or _chapter(key).get("full_journey", false),
		"simulation_version": pinned_rules(key), "recording_version": level.schema_version,
		"stage_count": level.stages.size(), "local_path": _chapter(key).local_path,
		"summary": Emphasis.plain(str(words.get("summary", ""))),
		"checkpoint_title": words.get("checkpoint_title", ""), "checkpoint_text": words.get("checkpoint_text", ""),
		"completion_text": words.get("completion", ""), "ending": str(_chapter(key).get("ending", "")), "opening": str(_chapter(key).get("opening", ""))}

## The chapter's letter for About this chapter: {"greeting", "body" (the
## summary with its *emphasis* markup), "signoff", "address", "postmark",
## "stamp"}, from its descriptor's "letter", with the story's words and sender
## ("from") over them while it is on (services/level_words.gd). {} if unknown.
static func letter(key: String) -> Dictionary:
	if not Index.keys().has(key): return {}
	var envelope: Dictionary = _chapter(key).letter
	var written := {"greeting": PlayerCopy.LETTER_GREETING, "body": str(_words(key).get("summary", "")),
		"signoff": str(envelope.get("signoff", "")), "address": envelope.get("address", []).duplicate(),
		"postmark": str(envelope.get("postmark", "")), "stamp": str(envelope.get("stamp", ""))}
	written.merge(LevelWords.letter(key), true)
	return written

## A chapter's words: its descriptor's copy over its family's checkpoint copy.
static func _words(key: String) -> Dictionary:
	var words: Dictionary = _family(key).get("checkpoint_copy", {}).duplicate()
	words.merge(_chapter(key).get("copy", {}), true)
	# A chapter without its own words must never show another chapter's: debug
	# builds stop here, players see none.
	assert(words.has("summary") and words.has("completion") and words.has("checkpoint_title") and words.has("checkpoint_text"),
		"Chapter %s needs a summary, completion and checkpoint copy in its descriptor or family" % key)
	return words

static func resolve(value: Variant) -> String:
	if not value is Dictionary or not value.get("level_id") is String or not value.get("definition_hash") is String or not Typed.whole_number(value.get("level_version")):
		return ""
	for key: String in keys():
		if value.level_id != key.get_slice("@", 0):
			continue
		var known := descriptor(key)
		if value.level_id == known.level_id and value.level_version == known.level_version and value.definition_hash == known.definition_hash:
			return key
	return ""

## True for a save, room, checkpoint or recording of a level this build plays
## that is not on a version and definition it has: an earlier version of the
## level that is no longer in the game (only each chapter's latest version is),
## a level another one replaced (standing_key),
## an unreleased build's, or a chapter changed in place by a shared rule (the
## solid hand controls of 2026-11-20). Its turns cannot replay here, so the one
## rule is to put it aside and start that level again: a solo journal from its
## first stage (relay_journey.gd), a room in a new room (relay_online_session.gd,
## relay_room_coordinator.gd bind_room). Unlocks, keepsakes and cosmetics live
## in other saves and stay. A version newer than this build's is not retired:
## it is a newer app's, and stays untouched.
static func retired(value: Variant) -> bool:
	if not value is Dictionary or not value.get("level_id") is String or not value.get("definition_hash") is String or not Typed.whole_number(value.get("level_version")):
		return false
	var key := "%s@%d" % [value.level_id, int(value.level_version)]
	if key in keys(): return value.definition_hash != descriptor(key).definition_hash
	return retired_key(key)

## True for a "<level>@<version>" key of a level this build plays whose version is no longer in the game (a newer
## version of the level is registered, or another level has its place): the one test for rooms, duels and saved replays of retired versions, which
## 0.9.1 removes from every list and cache. An unknown level or a newer app's version is not retired.
static func retired_key(key: String) -> bool:
	return key.contains("@") and key not in keys() and standing_key(key) != key

## retired_key for a room, save or checkpoint dictionary (its level_id and level_version); a same-version room under a
## changed definition is `retired` but not a retired version.
static func retired_version(value: Variant) -> bool:
	if not value is Dictionary or not value.get("level_id") is String or not Typed.whole_number(value.get("level_version")): return false
	return retired_key("%s@%d" % [value.level_id, int(value.level_version)])

static func simulation_script(key: String) -> Script:
	return _script(simulation_path(key))

## The path of key's family simulation, without loading it; "" for an unknown key.
static func simulation_path(key: String) -> String:
	return str(_family(key).get("simulation", ""))

## key's journal path, without working out its descriptor (which loads the
## family's simulation); "" for an unknown key.
static func local_path(key: String) -> String:
	return str(_chapter(key).get("local_path", ""))

## `chain`: open turns only (core/physical/open_turns.gd), the stage's turns before `prior`.
static func reset_simulation(simulation: RefCounted, key: String, level: Dictionary, stage_id: String, checkpoint: Dictionary, prior: Dictionary, role: String, recording: Dictionary = {}, chain: Array = []) -> bool:
	# A replayed turn exports in its own form (core/v2/recording_codec.gd).
	if not recording.is_empty() and "packed_recordings" in simulation: simulation.packed_recordings = RecordingCodec.is_packed(recording)
	if not recording.is_empty() and "chat_enabled" in simulation: simulation.chat_enabled = recording.has("chat")
	if not _chapter(key).is_empty(): # Every family's engine takes the rules to play by.
		var rules := Typed.as_int(recording.get("simulation_version", prior.get("simulation_version", preferred_rules(key))), -1)
		return simulation.reset(level, stage_id, checkpoint, prior, role, rules, chain) if not chain.is_empty() else simulation.reset(level, stage_id, checkpoint, prior, role, rules)
	return simulation.reset(level, stage_id, checkpoint, prior, role)

static func supported_rules(key: String) -> Array:
	var family := _family(key)
	if family.is_empty(): return []
	if family.pinned_rules:
		# A chapter pinned to later rules (9+) is playable only under them.
		var pinned: int = simulation_script(key).pinned_rules(definition(key))
		if pinned > 0: return OpenControls.played(pinned)
	return family.rules.duplicate()

## Whether this build plays `key` under rules `version`, as a server, a save or a replay names it.
## The one check of a rules number: a new one counts everywhere once open_controls.gd plays it.
static func plays(key: String, version: Variant) -> bool:
	return Typed.whole_number(version) and int(version) in supported_rules(key)

## The rules the published level names, which a server advertises first; a new run plays preferred_rules.
static func pinned_rules(key: String) -> int:
	var versions := supported_rules(key)
	if versions.is_empty(): return -1
	return int(versions[0] if OpenControls.BONKS.has(versions[0]) else versions[-1])

## False: new runs keep the rules their level pins (tests/recorded_rules.gd). Set before any run starts.
static var new_runs_bonk := true

## The rules a new run takes: the latest the level plays under.
static func preferred_rules(key: String) -> int:
	if not new_runs_bonk: return pinned_rules(key)
	var versions := supported_rules(key)
	return int(versions[-1]) if not versions.is_empty() else -1

static func world_script(key: String) -> Script:
	return _script(str(_chapter(key).get("world", "")))

static func initial_checkpoint(key: String) -> Dictionary:
	var initial: Array = _family(key).get("initial", [])
	if initial.is_empty(): return {}
	var catalog: Script = _script(initial[0])
	return catalog.initial_checkpoint(definition(key)) if initial[1] else catalog.initial_checkpoint()

static func stage_presentation(key: String, stage: Dictionary) -> Dictionary:
	match stage_hud(key):
		"stage_copy":
			var shown: Variant = _chapter(key).stage_copy.get(stage.get("id"))
			if shown is Dictionary: return shown.duplicate()
		"native":
			# The hashed native stage carries its own title and hints.
			if stage.get("native") is Dictionary:
				return {"title":str(stage.native.title),"hint_a":str(stage.native.hint_a),"hint_b":str(stage.native.hint_b)}
	return stage

## The line a turn's hint is told from (services/level_words.gd steps()): its hint line, or the one a turn with no free
## line keeps for Ask Elder alone ("ask_a", "ask_b").
static func ask_line(key: String, stage: Dictionary, role: String) -> String:
	var shown := stage_presentation(key, stage)
	return str(shown.get("ask_" + role, shown.get("hint_" + role, "")))

static func previous_checkpoint(key: String, checkpoint: Dictionary) -> Dictionary:
	# The caller must first replay-verify the checkpoint with this exact engine.
	var proof: Variant = checkpoint.get("proof")
	if not proof is Dictionary: return {}
	var field := str(_family(key).get("checkpoint_field", ""))
	var previous: Variant = proof.get(field)
	return previous.duplicate(true) if previous is Dictionary else {}

static func supported_capabilities(value: Variant) -> Dictionary:
	# A room-level-2 answer (to X-AfterYou-Room-Level: 2) may list up to 64
	# chapters, names each one's stage count and says how long a join list may be.
	var level_two: bool = value is Dictionary and value.has("room_level")
	if level_two and (not Typed.whole_number(value.get("room_level")) or int(value.room_level) < 2 or not Typed.whole_number(value.get("max_join_versions")) or int(value.max_join_versions) < 8 or int(value.max_join_versions) > 64 or not Typed.whole_number(value.get("max_stages")) or int(value.max_stages) < 2):
		return {"valid": false, "chapters": [], "error": PlayerCopy.CHAPTER_REGISTRY_F13B5AC3829B}
	if not value is Dictionary or not Typed.equal(value.get("api_version"), 2) or not Typed.equal(value.get("simulation_version"), 2) or not Typed.equal(value.get("recording_version"), 2) or not value.get("mutations_enabled") is bool or not Typed.equal(value.get("validation"), "structural_client_replay_required") or not value.get("chapters") is Array or value.chapters.size() > (64 if level_two else 16):
		return {"valid": false, "chapters": [], "error": PlayerCopy.CHAPTER_REGISTRY_F13B5AC3829B}
	var found: Dictionary = {}
	for item: Variant in value.chapters:
		var key := resolve(item)
		if key.is_empty(): continue # Unknown chapters are not executable choices.
		if found.has(key):
			return {"valid": false, "chapters": [], "error": PlayerCopy.CHAPTER_REGISTRY_11371699AFFA}
		var known := descriptor(key)
		var old_relay: bool = key == RELAY and not item.has("simulation_version") and not item.has("recording_version")
		var supported_version: bool = plays(key, item.get("simulation_version"))
		# The server advertises the published definition's flag, so a full_journey chapter may say false.
		var premium_known: bool = Typed.equal(item.get("premium"), known.premium) or (_chapter(key).get("full_journey", false) and Typed.equal(item.get("premium"), false))
		if not premium_known or (not old_relay and (not supported_version or not Typed.equal(item.get("recording_version"), known.recording_version))):
			return {"valid": false, "chapters": [], "error": PlayerCopy.CHAPTER_REGISTRY_6FD55BE1E08F}
		if item.has("stage_count") and not Typed.equal(item.get("stage_count"), known.stage_count):
			return {"valid": false, "chapters": [], "error": PlayerCopy.CHAPTER_REGISTRY_6FD55BE1E08F}
		# Older clients retain their legacy capability and reject unsupported records.
		# New clients opt into cumulative rules only when this server advertises them.
		known.simulation_version = item.simulation_version if item.has("simulation_version") else definition(key).simulation_version
		if item.has("supported_simulation_versions"):
			var versions: Variant = item.supported_simulation_versions
			if not versions is Array or versions.is_empty() or versions.size() > 8:
				return {"valid": false, "chapters": [], "error": PlayerCopy.CHAPTER_REGISTRY_6FD55BE1E08F}
			var unique: Array = []
			for version: Variant in versions:
				if not Typed.whole_number(version) or int(version) in unique:
					return {"valid": false, "chapters": [], "error": PlayerCopy.CHAPTER_REGISTRY_6FD55BE1E08F}
				unique.append(int(version))
			if not int(known.simulation_version) in unique:
				return {"valid": false, "chapters": [], "error": PlayerCopy.CHAPTER_REGISTRY_6FD55BE1E08F}
			for version: int in supported_rules(key):
				if version in unique: known.simulation_version = version
		found[key] = known
	var supported: Array[Dictionary] = []
	for key: String in keys():
		if found.has(key): supported.append(found[key].duplicate(true))
	return {"valid": true, "chapters": supported, "error": ""}


## One chapter's descriptor (content/chapters/), {} if it is not registered. Read-only.
static func _chapter(key: String) -> Dictionary:
	return Index.data(key)

## Where in-play stage titles and hints come from (the family's stage_hud):
## "authored", "stage_copy" or "native".
static func stage_hud(key: String) -> String:
	return str(_family(key).get("stage_hud", ""))

## Whether the catch assistance setting applies to the chapter's turns.
static func catch_assistance(key: String) -> bool:
	return bool(_family(key).get("catch_assistance", true))

## The text above a turn's hint at one stage (the descriptor's turn_intro).
static func turn_intro(key: String, stage_index: int) -> String:
	var intro: Array = _chapter(key).get("turn_intro", [])
	return str(intro[stage_index]) if stage_index >= 0 and stage_index < intro.size() else ""

## One chapter's family row (services/chapter_families.gd), {} if unknown. Read-only.
static func _family(key: String) -> Dictionary:
	return Families.row(str(Index.data(key).get("family", "")))

## The script at path, loaded on first use; null for "" (an unknown chapter).
static func _script(path: String) -> Script:
	if path.is_empty(): return null
	_scripts_lock.lock()
	var held: Script = _scripts.get(path)
	_scripts_lock.unlock()
	if held != null: return held
	var loaded := LazyScripts.fetch(path) as Script
	_scripts_lock.lock()
	if not _scripts.has(path): _scripts[path] = loaded
	held = _scripts[path]
	_scripts_lock.unlock()
	return held

## The script paths key's chapter and family name; [] for an unknown key.
static func script_paths(key: String) -> Array[String]:
	var result: Array[String] = []
	if not key in keys(): return result
	var chapter := Index.data(key)
	var family := Families.row(str(chapter.get("family", "")))
	for path: String in [chapter.definition[0], chapter.world, family.simulation, family.initial[0]]:
		if not result.has(path): result.append(path)
	return result

## Loads key's chapter scripts now, so a later use on this or any thread
## finds them loaded. Safe from a worker.
static func prime(key: String) -> void:
	for path: String in script_paths(key): _script(path)

## Loads every chapter's scripts (tests, tools, the solver).
static func prime_all() -> void:
	for key: String in keys(): prime(key)

## Whether key's chapter scripts are all loaded already.
static func primed(key: String) -> bool:
	_scripts_lock.lock()
	var result := true
	for path: String in script_paths(key):
		if not _scripts.has(path): result = false
	_scripts_lock.unlock()
	return result

static func _unreleased() -> Array[String]:
	var result: Array[String] = []
	for key: String in Index.keys():
		if not Index.data(key).released: result.append(key)
	result.make_read_only()
	return result
