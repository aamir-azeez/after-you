extends RefCounted
## The player level, 1 to 30: what the server says about it, kept per server and player (a scope) in memory.
## Every wallet read brings `abilities.player_level` ({rules, xp, level}) while the server counts levels
## (PLAYER_LEVELS), and every turn receipt brings `xp` ({gain, total, level}); services/wallet_reply.gd and
## services/pollen_wallet.gd feed it. The server counts the XP and holds the gates (backend/src/pollen/player-level.ts),
## so this copy keeps no number of its own: the curve, the amounts and the gates all come from `rules`.
## - Without that part (an older server, the flag off) a scope is off: level() answers 0, nothing is gated, no
##   level shows. A later read without the part turns it off again.
## - XP and the level only grow (a late read never takes them back).
## Every value read from a reply is checked; anything that fails is dropped.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Typed = preload("res://services/typed_values.gd")
const AtomicFile = preload("res://services/atomic_file.gd")

## Where the shared store keeps the last level it showed per scope, so Home can draw it before the first read lands.
const MEMORY_PATH := "user://player_level_last.json"

const MAX_XP := 100000000
## The most levels any rule set may have (the server's is 30).
const MAX_LEVEL := 100

## What was kept for a scope changed (a read or a receipt).
signal changed(server: String, owner: String)

static var _shared: RefCounted = null

var _scopes: Dictionary = {}
## The last level shown per scope ({level, progress}), kept in the file at `memory_path` (empty: kept in memory only).
var memory_path := ""
var _last: Dictionary = {}

static func shared() -> RefCounted:
	if _shared == null:
		_shared = LazyScripts.fetch("res://services/player_level.gd").new()
		_shared.use_memory(MEMORY_PATH)
	return _shared

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

## Keeps the last shown level in the file at `path` and reads what it holds.
func use_memory(path: String) -> void:
	memory_path = path
	_last = {}
	if path == "": return
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool: return value is Dictionary)
	if not parsed is Dictionary: return
	for key: Variant in parsed:
		var value: Variant = parsed[key]
		if not key is String or not value is Dictionary: continue
		if Typed.whole_number(value.get("level")) and int(value.level) >= 1 and int(value.level) <= MAX_LEVEL and value.get("progress") is float and float(value.progress) >= 0.0 and float(value.progress) <= 1.0:
			_last[key] = {"level": int(value.level), "progress": float(value.progress)}

## The last level shown for a scope ({level, progress}), or {} when none was kept.
func last_known(server: String, owner: String) -> Dictionary:
	return (_last.get(scope_key(server, owner), {}) as Dictionary).duplicate()

## Keeps `level` and `progress` as the last shown for a scope; the file is written only when it changed.
func remember(server: String, owner: String, level: int, progress: float) -> void:
	var key := scope_key(server, owner)
	var now := {"level": level, "progress": snappedf(clampf(progress, 0.0, 1.0), 0.001)}
	if level < 1 or _last.get(key, {}) == now: return
	_last[key] = now
	if memory_path != "": AtomicFile.write_text(memory_path, JSON.stringify(_last))

## What Home and the profile show for a scope ({level, progress}): what the server counts now, else the last level
## kept in the save (a launch before any read, the server down), else level 1. {} only when the server said it counts
## no levels for this player.
func shown(server: String, owner: String) -> Dictionary:
	var told := progress(server, owner)
	if not told.is_empty():
		return {"level": int(told.level), "progress": float(told.have) / float(told.need) if int(told.need) > 0 else 1.0}
	if bool(_scopes.get(scope_key(server, owner), {}).get("off", false)): return {}
	var last := last_known(server, owner)
	return last if not last.is_empty() else {"level": 1, "progress": 0.0}

## Whether a read or receipt has told this store anything about the scope yet.
func has_scope(server: String, owner: String) -> bool:
	return _scopes.has(scope_key(server, owner))

static func scope_key(server: String, owner: String) -> String:
	return server + "|" + owner

# --- The curve (pure: the rules in, a number out) ----------------------------------------------

## XP from level `level` to the next.
static func cost(rules: Dictionary, level: int) -> int:
	return int(rules.cost.base) + int(rules.cost.step) * level

## Total XP at which `level` starts (level 1 starts at 0).
static func xp_for_level(rules: Dictionary, level: int) -> int:
	var top := clampi(level, 1, int(rules.max_level))
	var sum := 0
	for n in range(1, top): sum += cost(rules, n)
	return sum

## The level a total XP reaches, 1 to the top.
static func level_of(rules: Dictionary, xp: int) -> int:
	var level := 1
	var left := maxi(0, xp)
	while level < int(rules.max_level) and left >= cost(rules, level):
		left -= cost(rules, level)
		level += 1
	return level

## Where a total XP stands in its level: {level, have, need, max}; `have` and `need` are 0 at the top level.
static func progress_of(rules: Dictionary, xp: int) -> Dictionary:
	var level := level_of(rules, xp)
	var top: bool = level >= int(rules.max_level)
	return {"level": level, "have": 0 if top else xp - xp_for_level(rules, level), "need": 0 if top else cost(rules, level), "max": top}

## The player level a gate needs ("sleep", "ability_tier_2", "world_space"); 1 (always open) for one the rules do not list.
static func gate_of(rules: Dictionary, gate: String) -> int:
	return int(rules.gates.get(gate, 1))

## The player level buying step `step_level` of ability `id` needs: its own gate, and the tier's gate for level 2 and 3.
static func ability_need(rules: Dictionary, id: String, step_level: int) -> int:
	return maxi(gate_of(rules, id), gate_of(rules, "ability_tier_%d" % step_level) if step_level > 1 else 1)

# --- Server reads and receipts ---------------------------------------------------------------

## The rules as kept ({max_level, cost: {base, step}, xp: {new_stage, replay, first_of_day, duel}, gates: {id: level}}),
## or {} when the part is off the contract.
static func checked_rules(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var top: Variant = value.get("max_level")
	if not Typed.whole_number(top) or int(top) < 2 or int(top) > MAX_LEVEL: return {}
	var kept := {"max_level": int(top), "cost": {}, "xp": {}, "gates": {}}
	var cost_part: Variant = value.get("cost")
	var xp_part: Variant = value.get("xp")
	var gates: Variant = value.get("gates")
	if not cost_part is Dictionary or not xp_part is Dictionary or not gates is Dictionary: return {}
	for field: String in ["base", "step"]:
		var amount: Variant = cost_part.get(field)
		if not Typed.whole_number(amount) or float(amount) < 0.0 or float(amount) > float(MAX_XP): return {}
		kept.cost[field] = int(amount)
	if int(kept.cost.base) + int(kept.cost.step) <= 0: return {}
	for field: String in ["new_stage", "replay", "first_of_day", "duel"]:
		var amount: Variant = xp_part.get(field)
		if not Typed.whole_number(amount) or float(amount) < 0.0 or float(amount) > float(MAX_XP): return {}
		kept.xp[field] = int(amount)
	for gate: Variant in gates:
		var need: Variant = gates[gate]
		if gate is String and (gate as String).length() <= 32 and Typed.whole_number(need) and int(need) >= 1 and int(need) <= int(top): kept.gates[gate] = int(need)
	return kept

## A wallet answer (services/wallet_reply.gd only): keeps its `abilities.player_level` part. An answer without a valid
## one says the server counts no levels now, so the scope turns off.
func note_view(server: String, owner: String, value: Variant) -> bool:
	if not value is Dictionary: return false
	var abilities: Variant = value.get("abilities")
	var part: Variant = (abilities as Dictionary).get("player_level") if abilities is Dictionary else null
	var rules := checked_rules((part as Dictionary).get("rules")) if part is Dictionary else {}
	var xp: Variant = (part as Dictionary).get("xp") if part is Dictionary else null
	var key := scope_key(server, owner)
	if rules.is_empty() or not Typed.whole_number(xp) or float(xp) < 0.0 or float(xp) > float(MAX_XP):
		# A first answer without the part also makes the scope known (off), so a level kept from before stops standing in.
		var seen: Dictionary = _scopes.get(key, {"xp": 0})
		if bool(seen.get("off", false)): return false
		seen.on = false
		seen.off = true
		_scopes[key] = seen
		changed.emit(server, owner)
		return false
	var scope: Dictionary = _scopes.get(key, {"xp": 0})
	var moved: bool = not scope.has("on") or not bool(scope.on) or scope.rules != rules or int(xp) > int(scope.xp) or (Typed.equal((part as Dictionary).get("gates_waived"), true)) != bool(scope.get("waived", false))
	scope.on = true
	scope.off = false
	# A tester (the server's own check) has no gates: nothing locks for them.
	scope.waived = Typed.equal((part as Dictionary).get("gates_waived"), true)
	scope.rules = rules
	scope.xp = maxi(int(scope.xp), int(xp))
	_scopes[key] = scope
	_remember_current(server, owner)
	if moved: changed.emit(server, owner)
	return true

## A turn receipt's `xp` ({gain, total, level}): the total only ever grows. Kept before the rules are known too
## (a receipt can come first); the scope is on once a read has brought the rules.
func note_receipt(server: String, owner: String, receipt: Variant) -> bool:
	var told := checked_xp(receipt.get("xp") if receipt is Dictionary else null)
	if told.is_empty(): return false
	var key := scope_key(server, owner)
	var scope: Dictionary = _scopes.get(key, {"xp": 0, "on": false})
	if int(told.total) <= int(scope.xp): return false
	scope.xp = int(told.total)
	_scopes[key] = scope
	if not _remember_current(server, owner): remember(server, owner, int(told.level), 0.0 if int(told.level) != int(last_known(server, owner).get("level", 0)) else float(last_known(server, owner).progress))
	changed.emit(server, owner)
	return true

## Keeps the level and fill the rules and XP give now as the last known; false while the rules are not known.
func _remember_current(server: String, owner: String) -> bool:
	var told := progress(server, owner)
	if told.is_empty(): return false
	remember(server, owner, int(told.level), float(told.have) / float(told.need) if int(told.need) > 0 else 1.0)
	return true

## A receipt's XP part as kept ({gain, total, level, note?, day_bonus?}), or {} when it is not the contract's.
static func checked_xp(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	for field: String in ["gain", "total", "level"]:
		var amount: Variant = value.get(field)
		if not Typed.whole_number(amount) or float(amount) < 0.0 or float(amount) > float(MAX_XP): return {}
	if int(value.level) < 1 or int(value.level) > MAX_LEVEL or int(value.total) < int(value.gain): return {}
	var kept := {"gain": int(value.gain), "total": int(value.total), "level": int(value.level)}
	if value.get("hard") == true: kept["hard"] = true
	# A solo repeat clear's reason for paying less (SOLO_REPEAT_XP): "repeat", or "cap" when the day's cap cut or ended it.
	if value.get("note") in ["repeat", "cap"]: kept["note"] = value.note
	# The first-of-the-day bonus inside `gain` (an older server sends none); a bad value is dropped, never a reason to hide the row.
	var bonus: Variant = value.get("day_bonus")
	if Typed.whole_number(bonus) and float(bonus) > 0.0 and int(bonus) <= int(value.gain): kept["day_bonus"] = int(bonus)
	# A duel result's win XP, inside `gain` (the win share the win bonus paid); absent or bad means no win note.
	var win: Variant = value.get("win")
	if Typed.whole_number(win) and float(win) > 0.0 and int(win) <= int(value.gain): kept["win"] = int(win)
	return kept

# --- What the screens read ---------------------------------------------------------------------

## Whether the server counts levels for this player (the last read brought the part). Off: show no level, gate nothing.
func on(server: String, owner: String) -> bool:
	return bool(_scopes.get(scope_key(server, owner), {}).get("on", false))

## Whether the server waives the gates for this player (a tester): their level still shows, nothing is locked.
func waived(server: String, owner: String) -> bool:
	var scope: Dictionary = _scopes.get(scope_key(server, owner), {})
	return bool(scope.get("on", false)) and bool(scope.get("waived", false))

## The rules as kept, or {} while off.
func rules(server: String, owner: String) -> Dictionary:
	var scope: Dictionary = _scopes.get(scope_key(server, owner), {})
	return (scope.rules as Dictionary).duplicate(true) if bool(scope.get("on", false)) else {}

## The player's total XP, 0 while off.
func xp(server: String, owner: String) -> int:
	var scope: Dictionary = _scopes.get(scope_key(server, owner), {})
	return int(scope.xp) if bool(scope.get("on", false)) else 0

## The player's level, 0 while off.
func level(server: String, owner: String) -> int:
	var told := rules(server, owner)
	return 0 if told.is_empty() else level_of(told, xp(server, owner))

## {level, have, need, max} (progress_of), or {} while off.
func progress(server: String, owner: String) -> Dictionary:
	var told := rules(server, owner)
	return {} if told.is_empty() else progress_of(told, xp(server, owner))

## The player level step `step_level` of ability `id` needs while it is not reached, else 0 (reached, or off): the
## "Reach level N" the shop's card shows, and what the server refuses with `level_required`.
func ability_lock(server: String, owner: String, id: String, step_level: int) -> int:
	var told := rules(server, owner)
	if told.is_empty() or waived(server, owner): return 0
	var need := ability_need(told, id, step_level)
	return need if level_of(told, xp(server, owner)) < need else 0

## The player level a gate needs while it is not reached, else 0 (reached, or off): `world_space` and the like.
func gate_lock(server: String, owner: String, gate: String) -> int:
	var told := rules(server, owner)
	if told.is_empty() or waived(server, owner): return 0
	var need := gate_of(told, gate)
	return need if level_of(told, xp(server, owner)) < need else 0
