extends RefCounted
## What this player owns of the pip abilities, how far each has levelled, and
## which one is worn on the pip's back (services/ability_catalog.gd lists them).
## Kept per server and player (a scope) in one small file written whole with
## AtomicFile, and fed the way the Fruits are (services/wallet_reply.gd): every
## wallet read brings the server's `abilities` part ({rules, levels}) and every
## "ability" spend receipt the step it bought.
##
## - The server holds the real ownership and levels; this copy only grows
##   (a late read never takes a level back), and the rules (prices, XP, rarities)
##   come from the server, so no price lives in the app (backend/src/pollen/abilities.ts).
## - XP is counted here, on the phone, per ability: a finished stage gives the
##   ability the level was played with 1 XP (note_stage_finished(id), the level's
##   kept ability, never what is worn now). The server trusts the count an
##   upgrade carries and keeps none, so a stage costs the server nothing.
## - The worn ability is the phone's own: wear() takes an owned one, "" takes it
##   off. equipped() is what the game reads: {id, level}, or {} for none.
## - A free level (free_level()) is owned whatever the server says, also by a player no
##   server has heard of yet: what they wear then is kept beside the scopes and goes to the first one made.
## Every value read from the file or a server reply is checked; anything that
## fails is dropped, and a file that cannot be read reads as empty.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const Catalog = preload("res://services/ability_catalog.gd")
const Outfit = preload("res://services/outfit.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")

const PATH := "user://ability_state.json"
const VERSION := 1
const ID_PATTERN := "^[a-z]{1,16}$"
## An ability's XP never grows past this (the server's MAX_XP, well past the last level's need).
const MAX_XP := 1000000
const MAX_PRICE := 100000000
## Levels in play that keep an ability at once; the oldest let go first.
const MAX_LOCKS := 32

## What was kept for a scope changed (a read, a receipt, wearing, XP).
signal changed(server: String, owner: String)

static var _shared: RefCounted = null
static var _id := RegEx.create_from_string(ID_PATTERN)

var path := PATH
## The last save failed (see unsaved).
var _unsaved := false
var _scopes: Dictionary = {}
## The ability each level in play keeps (level_worn()): "<scope>#<level key>" -> {id, level}, oldest first.
var _locks: Dictionary = {}
## The scope key last read or worn: whose abilities equipped() answers for.
var _active := ""
## The free ability worn while there is no scope to keep it in (no player yet), "" for none.
var _free_worn := ""

static func shared() -> RefCounted:
	if _shared == null: _shared = LazyScripts.fetch("res://services/ability_state.gd").new()
	return _shared

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

func _init(storage_path: String = PATH) -> void:
	path = storage_path
	_load()

static func scope_key(server: String, owner: String) -> String:
	return server + "|" + owner

static func valid_id(value: Variant) -> bool:
	return value is String and _id.search(value) != null

## The level of `id` every player has without buying it: Sleep's first while the story is on (a new player's first
## pages put it on, presentation/first_wardrobe.gd), else 0.
static func free_level(id: String) -> int:
	return 1 if id == Catalog.SLEEP and ChapterIndex.story_on() else 0

# --- Server reads and receipts -----------------------------------------------

## The server's rules as kept ({max_level, xp: {"2", "3"}, steps: {rarity: [{currency, price}]}, abilities: {id: rarity}}),
## or {} when the part is off the contract.
static func checked_rules(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var top: Variant = value.get("max_level")
	if not Typed.whole_number(top) or int(top) < 1 or int(top) > Catalog.MAX_LEVEL: return {}
	var xp_rows: Variant = value.get("xp")
	var steps: Variant = value.get("steps")
	var rarities: Variant = value.get("abilities")
	if not xp_rows is Dictionary or not steps is Dictionary or not rarities is Dictionary: return {}
	var kept := {"max_level": int(top), "xp": {}, "steps": {}, "abilities": {}}
	for reach in range(2, int(top) + 1):
		var need: Variant = xp_rows.get(str(reach))
		if not Typed.whole_number(need) or float(need) < 0.0 or float(need) > float(MAX_XP): return {}
		kept.xp[str(reach)] = int(need)
	for rarity: Variant in steps:
		var row: Variant = steps[rarity]
		if not rarity is String or not row is Array or (row as Array).size() != int(top): return {}
		var kept_row := []
		for step: Variant in row:
			if not step is Dictionary or not step.get("currency") in ["pollen", "fruits"] or not Typed.whole_number(step.get("price")) or float(step.price) <= 0.0 or float(step.price) > float(MAX_PRICE): return {}
			kept_row.append({"currency": step.currency, "price": int(step.price)})
		kept.steps[rarity] = kept_row
	for id: Variant in rarities:
		if valid_id(id) and rarities[id] is String and kept.steps.has(rarities[id]): kept.abilities[id] = rarities[id]
	return kept if not (kept.abilities as Dictionary).is_empty() else {}

static func _checked_levels(value: Variant, top: int) -> Dictionary:
	var kept := {}
	if not value is Dictionary: return kept
	for id: Variant in value:
		var reached: Variant = value[id]
		if valid_id(id) and Typed.whole_number(reached) and int(reached) >= 1 and int(reached) <= top: kept[id] = int(reached)
	return kept

## A wallet answer (services/wallet_reply.gd only): keeps its `abilities` part. An answer without one says the
## server does not sell abilities now, so they hide (what was bought stays kept).
func note_view(server: String, owner: String, value: Variant) -> bool:
	if not value is Dictionary: return false
	var part: Variant = value.get("abilities")
	var told := checked_rules((part as Dictionary).get("rules")) if part is Dictionary else {}
	var fresh := not told.is_empty() and not _scopes.has(scope_key(server, owner))
	var scope := _scope(server, owner, not told.is_empty())
	if scope.is_empty(): return false
	if told.is_empty():
		if not bool(scope.on): return false
		scope.on = false
		_save()
		changed.emit(server, owner)
		return false
	var owned := _checked_levels((part as Dictionary).get("levels"), int(told.max_level))
	var moved: bool = not bool(scope.on) or scope.rules != told
	# The server's wardrobe part says which pack it shows others. It replaces what this phone remembers telling it: none
	# said (an older server) is forgotten, so the worn one is told again, and a reinstall learns of a pack to take back.
	if value.get("wardrobe") is Dictionary:
		var shown: Variant = _checked_back((value.wardrobe as Dictionary).get("back"))
		if scope.get("back_told") != shown:
			_keep_back_told(scope, shown)
			moved = true
	scope.on = true
	scope.rules = told
	for id: String in owned:
		if int(owned[id]) > int(scope.levels.get(id, 0)):
			scope.levels[id] = int(owned[id])
			moved = true
	# Levels owned before this phone first heard of them (a new phone, a restore) are not news.
	if fresh: scope.seen = (scope.levels as Dictionary).duplicate()
	# The scope the shop reads (its cards' Wear and Take off, wear()) is the one the game's pips and buttons read
	# (equipped()): a read for the signed-in player makes it the active one, never leaving them on an older scope.
	_active = scope_key(server, owner)
	if moved:
		_save()
		changed.emit(server, owner)
	return true

## A spend receipt (services/wallet_reply.gd note_spend): the ability step an "ability" spend bought.
func note_spend(server: String, owner: String, receipt: Variant) -> bool:
	var scope := _scope(server, owner)
	if scope.is_empty() or not receipt is Dictionary or receipt.get("kind") != "ability": return false
	var parts := str(receipt.get("id", "")).split(":")
	if parts.size() != 2 or not valid_id(parts[0]) or not parts[1].is_valid_int(): return false
	var bought := int(parts[1])
	if bought < 1 or bought > Catalog.MAX_LEVEL or bought <= int(scope.levels.get(parts[0], 0)): return false
	scope.levels[parts[0]] = bought
	_save()
	changed.emit(server, owner)
	return true

# --- Reading -----------------------------------------------------------------

## Whether the server sells abilities to this player now (its last read had the part).
func on(server: String, owner: String) -> bool:
	return bool(_scope(server, owner).get("on", false))

func rules(server: String, owner: String) -> Dictionary:
	return (_scope(server, owner).get("rules", {}) as Dictionary).duplicate(true)

## The level owned of `id`, 0 for none.
func level(server: String, owner: String, id: String) -> int:
	return _owned(_scope(server, owner), id)

static func _owned(scope: Dictionary, id: String) -> int:
	return maxi(int((scope.get("levels", {}) as Dictionary).get(id, 0)), free_level(id))

## The XP counted for `id` on this phone.
func xp(server: String, owner: String, id: String) -> int:
	return int(_scope(server, owner).get("xp", {}).get(id, 0))

## The next step of `id`: {level, currency, price, xp_needed, xp, ready}, where `ready` says the
## XP is enough (a first buy needs none), or {} at the top level or for an ability the server does not sell.
func next_step(server: String, owner: String, id: String) -> Dictionary:
	var scope := _scope(server, owner)
	var kept: Dictionary = scope.get("rules", {})
	if kept.is_empty() or not (kept.abilities as Dictionary).has(id): return {}
	var next := _owned(scope, id) + 1
	if next > int(kept.max_level): return {}
	var row: Dictionary = kept.steps[kept.abilities[id]][next - 1]
	var need: int = int(kept.xp.get(str(next), 0))
	var have := int(scope.xp.get(id, 0))
	return {"level": next, "currency": row.currency, "price": int(row.price), "xp_needed": need, "xp": have, "ready": have >= need}

## The ids the server sells, in the catalog's order.
func sold_ids(server: String, owner: String) -> Array[String]:
	var kept := rules(server, owner)
	var out: Array[String] = []
	if kept.is_empty(): return out
	for id in Catalog.for_sale():
		if (kept.abilities as Dictionary).has(id): out.append(id)
	return out

## What the game reads: the ability worn on the pip's back, {id, level}, or {} for none (or one not owned).
func equipped() -> Dictionary:
	var scope: Dictionary = _scopes.get(_active, {})
	var wearing := str(scope.get("worn", "")) if not scope.is_empty() else _free_worn
	var owned := 0 if wearing.is_empty() else _owned(scope, wearing)
	# A free one needs no server to sell abilities; any other only counts while the server still has it (its flag can turn off).
	if owned < 1 or (free_level(wearing) < 1 and not (bool(scope.get("on", false)) and (scope.rules.abilities as Dictionary).has(wearing))): return {}
	return {"id": wearing, "level": owned}

## Whether a server read or receipt has listed this back item's level for this player (a free level alone does not count).
func server_owns(server: String, owner: String, back: String) -> bool:
	var levels: Dictionary = _scope(server, owner).get("levels", {})
	return not back.is_empty() and int(levels.get(Outfit.back_ability(back), 0)) >= int(back.get_slice(":", 1))

## The ability back item ("<ability>:<level>", "" for none) the server last confirmed for this player, or null while it was never told
## (services/wardrobe_client.gd report_back). Kept with the rest of this file, so a launch asks the server nothing about it.
func back_told(server: String, owner: String) -> Variant:
	var told: Variant = _scope(server, owner).get("back_told")
	return told if told is String else null

func note_back_told(server: String, owner: String, back: String) -> void:
	var scope := _scope(server, owner)
	if scope.is_empty() or scope.get("back_told") == back: return
	_keep_back_told(scope, back)
	_save()

## "<ability>:<level>" or "" as a String, anything else null.
static func _checked_back(value: Variant) -> Variant:
	return value if value is String and (value.is_empty() or Outfit.back_ability(value) != "") else null

static func _keep_back_told(scope: Dictionary, back: Variant) -> void:
	if back == null: scope.erase("back_told")
	else: scope["back_told"] = back

## The id worn by this player ("" for none).
func worn(server: String, owner: String) -> String:
	var scope := _scope(server, owner)
	return str(scope.worn) if not scope.is_empty() else _free_worn

## Wears an owned ability, or takes it off with "". False for one not owned. With no player yet ("" for both), only a
## free one can be worn.
func wear(server: String, owner: String, id: String) -> bool:
	if owner.is_empty() or server.strip_edges().is_empty():
		if _active.is_empty():
			if not id.is_empty() and free_level(id) < 1: return false
			_free_worn = id
			_save()
			changed.emit(server, owner)
			return true
		server = _active.get_slice("|", 0)
		owner = _active.get_slice("|", 1)
	var scope := _scope(server, owner, free_level(id) > 0)
	if scope.is_empty() or (not id.is_empty() and (not Catalog.has(id) or _owned(scope, id) < 1)): return false
	_active = scope_key(server, owner)
	if str(scope.worn) != id:
		scope.worn = id
		_save()
	changed.emit(server, owner)
	return true

# --- The ability a level keeps ---------------------------------------------------

## What the live pip wears for the whole of level `key` (the chapter and room or solo run), every stage and turn of
## it: {id, level}, or {} for none. The first ask of a level keeps `fresh` (what is worn now, equipped()), and every
## later ask answers that, whatever wear() does in between (a retry, a taken-back turn, the next stage or turn, a
## resume after the app closed: it is kept with the rest of this file); wearing another one counts from the next level.
## A level only ends when release_level() says so.
func level_worn(key: String, fresh: Dictionary) -> Dictionary:
	var full := _active + "#" + key
	if not _locks.has(full):
		_locks[full] = {"id": str(fresh.get("id", "")), "level": int(fresh.get("level", 0))}
		while _locks.size() > MAX_LOCKS: _locks.erase(_locks.keys()[0])
		_save()
	return _worn_of(_locks[full])

## Level `key` is over or starting new (not begun, finished, or started over): its next ask takes what is worn then.
func release_level(key: String) -> void:
	if _locks.erase(_active + "#" + key): _save()

## The note "your new ability waits for a new game" (services/ability_equip.gd change_note_due): true once per change
## of what is worn away from the ability level `key` keeps. `told` is what was last noted (or the kept one itself), so
## wearing the same other one again is quiet, wearing the kept one again re-arms it, and wearing a third one speaks again.
func take_change_note(key: String, worn_id: String) -> bool:
	var full := _active + "#" + key
	if not _locks.has(full): return false
	var lock: Dictionary = _locks[full]
	var told := str(lock.get("told", lock.id))
	if worn_id == told: return false
	lock["told"] = worn_id
	_save()
	return not worn_id.is_empty() and worn_id != str(lock.id)

static func _worn_of(lock: Dictionary) -> Dictionary:
	return {} if str(lock.id).is_empty() else {"id": str(lock.id), "level": int(lock.level)}

# --- Level-up moments ----------------------------------------------------------

## The level-up moment due for the worn ability (presentation/kit/ability_levelup.gd), or {}: {id, from, level},
## when it has reached a level this phone has not shown yet and it already had an earlier one. Asking changes nothing.
func levelup_due() -> Dictionary:
	var scope: Dictionary = _scopes.get(_active, {})
	var worn_id := str(scope.get("worn", ""))
	if scope.is_empty() or worn_id.is_empty() or not bool(scope.on): return {}
	var now := int(scope.levels.get(worn_id, 0))
	var before := int(scope.seen.get(worn_id, 0))
	if before < 1 or now <= before: return {}
	return {"id": worn_id, "from": before, "level": now}

## Takes the moment due (levelup_due()) and marks every level owned as shown, so it plays once per level, also after a
## restart. A first buy or a level of an ability that is not worn is marked without a moment. {} when none is due.
func take_levelup() -> Dictionary:
	var scope: Dictionary = _scopes.get(_active, {})
	if scope.is_empty() or scope.seen == scope.levels: return {}
	var due := levelup_due()
	scope.seen = (scope.levels as Dictionary).duplicate()
	_save()
	return due

# --- XP ----------------------------------------------------------------------

## A finished stage: `amount` XP to `id`, the ability the level was played with (AbilityEquip.in_level), never the
## one worn now (Wear in the Wardrobe mid-level changes the next level's). The ability that earned it, or "" when none
## was kept or it is at its top level (nothing more to gain).
func note_stage_finished(id: String, amount: int = 1) -> String:
	var scope: Dictionary = _scopes.get(_active, {})
	if scope.is_empty() or id.is_empty() or amount <= 0 or _owned(scope, id) < 1: return ""
	var kept: Dictionary = scope.get("rules", {})
	if kept.is_empty() or _owned(scope, id) >= int(kept.max_level): return ""
	var top := 0
	for need: Variant in (kept.xp as Dictionary).values(): top = maxi(top, int(need))
	var have := int(scope.xp.get(id, 0))
	scope.xp[id] = mini(have + amount, top)
	if int(scope.xp[id]) == have: return ""
	_save()
	var server := _active.get_slice("|", 0)
	var owner := _active.get_slice("|", 1)
	changed.emit(server, owner)
	return id

# --- File --------------------------------------------------------------------

## Forgets everything kept for a player on every server (account deletion).
## False when the file, or a damaged copy of it kept aside, could not be changed (services/deleted_identity_stores.gd tries again).
func clear_owner(owner: String) -> bool:
	for key: String in _scopes.keys():
		if key.get_slice("|", 1) == owner: _scopes.erase(key)
	for key: String in _locks.keys():
		if key.get_slice("#", 0).get_slice("|", 1) == owner: _locks.erase(key)
	if _active.get_slice("|", 1) == owner: _active = ""
	_free_worn = ""
	var saved := _save()
	return AtomicFile.remove_unreadable(path) and saved

func _scope(server: String, owner: String, create: bool = false) -> Dictionary:
	if owner.is_empty() or server.strip_edges().is_empty(): return {}
	var key := scope_key(server, owner)
	if not _scopes.has(key):
		if not create: return {}
		_scopes[key] = {"on": false, "rules": {}, "levels": {}, "xp": {}, "worn": _free_worn, "seen": {}}
		# What was put on before there was a player is theirs.
		if not _free_worn.is_empty():
			_free_worn = ""
			_active = key
	return _scopes[key]

func _load() -> void:
	_scopes = {}
	_locks = {}
	_active = ""
	_free_worn = ""
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool:
		return value is Dictionary and Typed.equal(value.get("schema_version"), VERSION) and value.get("scopes") is Dictionary)
	if not parsed is Dictionary or not parsed.get("scopes") is Dictionary: return
	for key: Variant in parsed.scopes:
		var value: Variant = parsed.scopes[key]
		if not key is String or not key.contains("|") or not value is Dictionary: continue
		var rules_kept := checked_rules(value.get("rules"))
		var top := int(rules_kept.get("max_level", Catalog.MAX_LEVEL))
		var scope := {"on": bool(value.get("on")) and not rules_kept.is_empty(), "rules": rules_kept, "levels": _checked_levels(value.get("levels"), top), "xp": {}, "worn": ""}
		var counted: Variant = value.get("xp")
		if counted is Dictionary:
			for id: Variant in counted:
				if valid_id(id) and Typed.whole_number(counted[id]) and float(counted[id]) >= 0.0 and float(counted[id]) <= float(MAX_XP): scope.xp[id] = int(counted[id])
		if valid_id(value.get("worn")): scope.worn = value.worn
		_keep_back_told(scope, _checked_back(value.get("back_told")))
		# A file from before level-up moments has no `seen`: what it owns is not news.
		scope.seen = (scope.levels as Dictionary).duplicate() if not value.get("seen") is Dictionary else _checked_levels(value.get("seen"), top)
		_scopes[key] = scope
	if valid_id(parsed.get("free_worn")): _free_worn = parsed.free_worn
	var active: Variant = parsed.get("active")
	if active is String and _scopes.has(active): _active = active
	var kept_locks: Variant = parsed.get("locks")
	if kept_locks is Dictionary:
		for key: Variant in kept_locks:
			var lock: Variant = kept_locks[key]
			if not key is String or not key.contains("#") or not lock is Dictionary: continue
			var id: Variant = lock.get("id")
			if not id is String or not (id.is_empty() or valid_id(id)): continue
			if not Typed.whole_number(lock.get("level")) or int(lock.level) < 0 or int(lock.level) > Catalog.MAX_LEVEL: continue
			_locks[key] = {"id": id, "level": int(lock.level)}
			var told: Variant = lock.get("told")
			if told is String and (told.is_empty() or valid_id(told)): _locks[key]["told"] = told

func _save() -> bool:
	_unsaved = not AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "active": _active, "free_worn": _free_worn, "scopes": _scopes, "locks": _locks}))
	return not _unsaved

## True while the last save failed: what is in memory (a claim, a receipt) is the
## only copy and the next save writes it whole.
func unsaved() -> bool:
	return _unsaved

## Writes again when the last save failed. True when nothing is left unsaved.
func retry_save() -> bool:
	return not _unsaved or _save()
