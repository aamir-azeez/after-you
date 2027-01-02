extends RefCounted
## Chapter unlocks: one chain, in the Chapters page order, that every way to
## play a chapter asks: solo, hosting or joining a room with a friend, and
## duels. Progress is worked out from what the player already has, so a rebuilt
## keepsake ledger or a new phone gives the same answer. The one thing saved is
## what the order before this one had open (keep()).
##
## - The chain: every offered chapter with its own solo screen, in the one order
##   every list shows them (Index.shown_keys(), moved by "shown_after"), free
##   and Full Journey together and the same for every player.
## - First Steps is always open. A chapter opens once the chapter that leads to
##   it (opens_after) is cleared: the one before it, and for a free chapter the
##   free one before it, so a Full Journey chapter never holds up a free one. A
##   clear is what earns the chapter's keepsake on Home, read through the same
##   view (services/home_keepsake_states.gd "base"): every stage solo or every
##   stage with a friend, or either Hard mark. A finished room the keepsake
##   ledger has not taken yet, and a duel's clear, count too (progress()
##   `finished_elsewhere`). A clear further along opens every chapter before it,
##   so the rule is one comparison against the furthest cleared chapter (the
##   frontier).
## - The order before this one (BEFORE) counts once: what it had open that the
##   chain does not is saved as level ids, and only that record, the chain and
##   touched() count from then on (keep()).
## - A chapter the player has already been in stays open: its keepsake started
##   (a stage mark), its journal on this phone, or a room for it (touched()).
##   Being in one does not open the next.
## - reached() is the chain alone. Play Solo and Host a room ask it and keep
##   their own Full Journey lock and store routing. A join asks
##   it too: the host's Full Journey covers the guest, as it always has.
## - open() adds Full Journey: what a duel, which has no host to cover it, asks.
## - A chapter with a Fruit price (descriptor "unlock": {"fruits": n}) is
##   open to a free player once they paid it (the server's record, kept by
##   services/fruit_wallet.gd opened_levels) and always with Full Journey
##   (fruit_locked). While the server does not sell levels (`fruit_levels.on`
##   false) it stays a Full Journey chapter: its card says so and nothing is
##   offered. Play Solo and Host a room offer the spend (fruit_offered);
##   a join is covered by the host, as Full Journey is.
## - A build that sells nothing (`fruit_levels.free`, Main._paid_content_hidden) has
##   no Fruit prices: the chapter is free there.
## - Keys outside the chain and replays are never gated.
## - While the keepsake ledger is held (unreadable) or still being rebuilt from
##   the journals, its marks may be missing: the caller asks unsettled(), so
##   nothing is locked and a join carries no header, as an older build's.
##
## Callers build progress() once per draw and ask it per card; nothing here
## reads a file except touched(), which checks a few journal paths.
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const KeepsakeStates = preload("res://services/home_keepsake_states.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
## {"levels": [level ids]}: see keep(). Android backup copies it (services/backup_plan.gd).
const KEPT_PATH := "user://chapters-kept-v1.json"
## The order chapters opened in before it followed the list: history, never edited.
const BEFORE: Array[String] = ["first-steps", "relay-isles", "high-and-low", "the-falls", "the-wishing-well", "fog-marsh",
	"sleeping-lighthouse", "rolling-home", "a-house-for-two", "conservatory", "long-way-home", "turn-of-the-tide"]
## The request header a join carries: the level ids open to the joiner. The
## room refuses a guest whose list leaves out its chapter (backend v2 room
## join, chapter_not_open). A server without the check ignores it.
const JOIN_HEADER := "X-AfterYou-Open-Chapters"
const JOIN_REFUSAL := "chapter_not_open"

## Worked out on first ask, then only read.
static var _chain: Array[String] = []
static var _premium: Dictionary = {}
## Level id (a key before "@", how keepsakes join a chapter) -> chain key. A level that is gone has the key in its
## place, or while that one is held back the chapter before it.
static var _by_level: Dictionary = {}
## {level id: Fruits} in place of the descriptors' prices; tests set their own.
static var prices_override: Dictionary = {}

## The chain in order. A copy.
static func chain() -> Array[String]:
	_build()
	return _chain.duplicate()

## How many chapters a player can host with a friend, for text that says a number: the whole chain with Full
## Journey, else the ones neither Full Journey nor Fruits sell.
static func hostable_count(full_journey: bool) -> int:
	_build()
	if full_journey: return _chain.size()
	return _chain.filter(func(key: String) -> bool: return not _premium[key] and price(key) <= 0).size()

## The chain key `key` counts for: the offered version of its chapter, joined
## by level id as keepsakes join them, so every version (older, superseded or
## not yet released) answers as the offered one; "" when outside the chain.
static func chain_key(key: String) -> String:
	_build()
	return str(_by_level.get(key.get_slice("@", 0), ""))

## What the gate answers from, built once per draw. `earned` and `hard` are
## the marks Home's keepsakes read (HomeKeepsakes.earned_descriptors() and
## HardMode.marks()); `touched_keys` is touched(...) (chapters the player has
## already been in); `full_journey` whether the player has the Full Journey;
## `finished_elsewhere` chapter keys cleared where the keepsake marks do not
## show it yet: a finished room whose places this phone has not taken (a
## partner's last turn), and a duel's clear.
## `fruit_levels`: {"on": the server sells levels for Fruits, "open": the level
## ids this player paid for} (services/fruit_wallet.gd).
## A clear of a level that is gone (a descriptor's "replaces") counts for the one in its place, and while that one is
## held back for the chapter before it, so what came after it stays open either way.
static func progress(earned: Array, hard: Dictionary = {}, touched_keys: Dictionary = {}, full_journey: bool = false, finished_elsewhere: Array = [], fruit_levels: Dictionary = {}) -> Dictionary:
	_build()
	var cleared := {}
	var opened := {}
	var states: Dictionary = KeepsakeStates.states(KeepsakeStates.entries(false), earned, hard, true)
	for item: Dictionary in states.items:
		var counted := str(_by_level.get(item.id, ""))
		if counted.is_empty(): continue
		if item.base: cleared[counted] = true
		if item.base or item.look == "started": opened[counted] = true
	for gone: String in Index.replaced():
		if KeepsakeStates.gone_marks(gone, earned, hard).base: cleared[str(_by_level[gone])] = true
	cleared.erase("")
	for key: Variant in finished_elsewhere:
		var counted := chain_key(str(key))
		if not counted.is_empty(): cleared[counted] = true
	for key: Variant in touched_keys:
		var counted := chain_key(str(key))
		if not counted.is_empty(): opened[counted] = true
	var frontier := -1
	for key: String in cleared: frontier = maxi(frontier, _chain.find(key))
	return {"frontier": frontier, "cleared": cleared, "touched": opened, "full_journey": full_journey, "fruit_levels": fruit_levels}

## `state` with the record of what the order before this one had open ("kept").
## The record is made from the first clears there are: a player who updates has
## theirs at once, and a new one has only First Steps, where both orders agree,
## so theirs is empty. With no clear yet nothing is saved, so progress restored
## later (cloud save, account recovery) still makes it. A missing or unreadable
## record is made again. `settled` false (the player's rooms are not known yet)
## answers without saving; unsettled marks and a tester's `view`
## (services/tester_switches.gd) neither read nor save it. Cloud save carries it; account recovery
## without cloud save makes it again from the recovered clears: a few extra levels may open, never fewer.
static func keep(state: Dictionary, view: String = "", settled: bool = true, path: String = KEPT_PATH) -> Dictionary:
	if not view.is_empty() or state.get("unsettled", false): return state
	var saved: Variant = record(path)
	var levels: Array = saved if saved != null else _opened_before(state)
	if saved == null and settled and not (state.cleared as Dictionary).is_empty(): add_record(levels, path)
	var result := state.duplicate()
	result.kept = levels.map(func(level: Variant) -> String: return Index.standing(str(level)))
	return result

## The saved record's level ids, or null when there is none to read.
static func record(path: String = KEPT_PATH) -> Variant:
	var saved: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool: return value is Dictionary and value.get("levels") is Array)
	return null if saved == null else saved.levels

## Saves `levels` into the record, keeping what it has. False when the write failed.
static func add_record(levels: Array, path: String = KEPT_PATH) -> bool:
	var saved: Variant = record(path)
	var all: Array = [] if saved == null else saved.duplicate()
	for level: Variant in levels:
		if not level in all: all.append(level)
	if saved != null and all.size() == saved.size(): return true
	return AtomicFile.write_text(path, JSON.stringify({"levels": all}))

## The level ids BEFORE had open for these clears (everything up to one past its
## furthest) that the chain does not.
static func _opened_before(state: Dictionary) -> Array:
	var furthest := -1
	var order := BEFORE.map(Index.standing)
	for key: String in state.cleared: furthest = maxi(furthest, order.find(key.get_slice("@", 0)))
	var result: Array = []
	for key: String in _chain:
		var level := key.get_slice("@", 0)
		var was := order.find(level)
		if was >= 0 and was <= furthest + 1 and _chain.find(opens_after(key)) > int(state.frontier): result.append(level)
	return result

## Progress while the keepsake marks cannot be trusted yet: every chapter
## reached, Full Journey as given, and no join header.
static func unsettled(full_journey: bool = false, fruit_levels: Dictionary = {}) -> Dictionary:
	_build()
	return {"frontier": _chain.size(), "cleared": {}, "touched": {}, "full_journey": full_journey, "unsettled": true,
		"fruit_levels": fruit_levels}

## Whether the chain has reached the chapter for this player. Full Journey is
## not asked here.
static func reached(key: String, state: Dictionary) -> bool:
	var counted := chain_key(key)
	if counted.is_empty(): return true
	return state.get("touched", {}).has(counted) or _chain.find(opens_after(counted)) <= int(state.get("frontier", -1)) \
		or counted.get_slice("@", 0) in state.get("kept", [])

## Whether it is a Full Journey chapter and the player has no Full Journey.
static func paywalled(key: String, state: Dictionary) -> bool:
	_build()
	return _premium.get(chain_key(key), false) and not bool(state.get("full_journey", false))

## Whether the player can play the chapter now, in any mode: solo, with a
## friend or in a duel.
static func open(key: String, state: Dictionary) -> bool:
	return reached(key, state) and not paywalled(key, state) and not fruit_locked(key, state)

## The Fruits a free player pays once to open the chapter (its offered
## version's descriptor "unlock"), or 0 when it has no price.
static func price(key: String) -> int:
	if prices_override.has(key.get_slice("@", 0)): return int(prices_override[key.get_slice("@", 0)])
	var counted := chain_key(key)
	var unlock: Variant = Index.data(counted if not counted.is_empty() else key).get("unlock", {})
	return int(unlock.get("fruits", 0)) if unlock is Dictionary else 0

## Whether the chapter's Fruit price still stands between the player and it:
## it has one, they have no Full Journey and have not paid it.
static func fruit_locked(key: String, state: Dictionary) -> bool:
	if price(key) <= 0 or bool(state.get("full_journey", false)): return false
	if bool((state.get("fruit_levels", {}) as Dictionary).get("free", false)): return false
	var paid: Variant = (state.get("fruit_levels", {}) as Dictionary).get("open", [])
	return not (paid is Array and key.get_slice("@", 0) in paid)

## Whether a tap on the chapter offers its Fruit price: it is reached, locked
## by its price, and the server sells levels now.
static func fruit_offered(key: String, state: Dictionary) -> bool:
	return reached(key, state) and fruit_locked(key, state) and bool((state.get("fruit_levels", {}) as Dictionary).get("on", false))

## What a tap on a chapter to play or host it does: go on (the screen's own Full Journey gate still asks), say
## its reason(), offer its Fruit price, or show the Full Journey page. A Full Journey chapter shows that page
## whether or not the chain has reached it.
enum Tap {GO, SAY, FRUITS, JOURNEY}

static func tap(key: String, state: Dictionary) -> Tap:
	if not reached(key, state): return Tap.JOURNEY if paywalled(key, state) else Tap.SAY
	if not fruit_locked(key, state): return Tap.GO
	return Tap.FRUITS if fruit_offered(key, state) else Tap.JOURNEY

## Why the chapter is not open, as a sentence; "" when it is. `note` gives the
## short form a chapter card shows.
static func reason(key: String, state: Dictionary, note: bool = false) -> String:
	if not reached(key, state):
		# Without Full Journey no finish opens a Full Journey chapter for this player: its card names it as that.
		if paywalled(key, state):
			return "" if note else PlayerCopy.CHAPTER_LOCKED_FULL_JOURNEY
		return (PlayerCopy.CHAPTER_LOCKED_NOTE if note else PlayerCopy.CHAPTER_LOCKED) % title(opens_after(key))
	if open(key, state): return ""
	if fruit_offered(key, state): return PlayerCopy.LEVEL_UNLOCK_NOTE % PollenMoney.grouped(price(key))
	return PlayerCopy.CHAPTER_LOCKED_FULL_JOURNEY

## Locks a picker entry (ChapterArt.entry) the chain has not reached: its
## card shows the lock and the short reason, and "unlock_reason" carries the
## sentence for a tap. True when it locked it.
## A chapter reached but locked by its Fruit price is locked the same way, its
## note the price while the server sells levels.
## The one check for reading a chapter's letter (About this chapter): the same
## open() every way to play asks. Every letter surface asks it; a locked
## chapter's letter is shown greyed and cannot be opened.
static func letter_open(key: String, state: Dictionary) -> bool:
	return open(key, state)

static func lock_entry(item: Dictionary, state: Dictionary) -> bool:
	var key := str(item.get("key", ""))
	item.letter_readable = letter_open(key, state)
	if reached(key, state) and not fruit_locked(key, state): return false
	item.locked = true
	item.note = reason(key, state, true)
	item.unlock_reason = reason(key, state)
	return true

## The chapter whose finish opens `key`: the one before it in the chain, for a
## free chapter the free one before it; "" for First Steps and keys outside the
## chain.
static func opens_after(key: String) -> String:
	_build()
	var counted := chain_key(key)
	var paid: bool = _premium.get(counted, false)
	for index in range(_chain.find(counted) - 1, -1, -1):
		if paid or not _premium[_chain[index]]: return _chain[index]
	return ""

## The first Full Journey chapter of the chain.
static func first_paid() -> String:
	_build()
	for key: String in _chain:
		if _premium[key]: return key
	return ""

## The offered chapter with a button of its own on the page shown once Full Journey is bought ("store_button"), or "".
static func store_pick() -> String:
	_build()
	for key: String in _chain:
		if not str(Index.data(key).store_button).is_empty(): return key
	return ""

## Whether `key` happens before a level the player has already cleared and they
## have never been in it: its story names that level as "before"
## (content/story/layer.gd). Always false while the story is off.
static func happened_earlier(key: String, state: Dictionary) -> bool:
	var counted := chain_key(key)
	var story := str(Index.data(counted).get("story", ""))
	if story.is_empty(): return false
	var later := chain_key(str(LazyScripts.fetch(story).DATA.get("before", "")))
	var cleared: Dictionary = state.get("cleared", {})
	return cleared.has(later) and not cleared.has(counted) and not state.get("touched", {}).has(counted)

static func title(key: String) -> String:
	return str(Registry.descriptor(key).get("title", key))

## Chapters the player has already been in, outside the keepsake marks
## (progress() reads those), keyed by chain key: a room for it
## (`room_chapters`, chapter keys) or, with `journals`, a version's journal on this phone.
static func touched(room_chapters: Array = [], journals: bool = true) -> Dictionary:
	_build()
	var result := {}
	for key: Variant in room_chapters: result[chain_key(str(key))] = true
	for source: String in (Index.keys() if journals else []):
		var key := chain_key(source)
		if result.has(key): continue
		var path := _journal(source)
		if not path.is_empty() and FileAccess.file_exists(path): result[key] = true
	if journals:
		for gone: String in Index.replaced():
			if FileAccess.file_exists(str(Index.replaced()[gone].journal)): result[chain_key(gone)] = true
	result.erase("")
	return result

## A join's header line: every registered chapter's level id the player has
## reached, so the room can refuse a chapter past them. "" while unsettled:
## the join then carries none and is never refused for a chapter.
static func join_header(state: Dictionary) -> String:
	if state.get("unsettled", false): return ""
	var levels: Array[String] = []
	for key: String in Index.keys():
		var level := key.get_slice("@", 0)
		if not level in levels and reached(key, state): levels.append(level)
	return JOIN_HEADER + ": " + ",".join(levels)

## The line a refused join shows: the chapter the player can play next, which
## the friend can host for them.
static func join_refusal(state: Dictionary) -> String:
	_build()
	var from := clampi(int(state.get("frontier", -1)) + 1, 0, _chain.size() - 1)
	var next := _chain[from]
	# Without Full Journey, the next free one while there is one.
	if not bool(state.get("full_journey", false)):
		for key: String in _chain.slice(from):
			if not _premium[key]:
				next = key
				break
	return PlayerCopy.CHAPTER_JOIN_NOT_REACHED % title(next)

static func _journal(key: String) -> String:
	return str(Index.data(key).local_path)

static func _build() -> void:
	if not _chain.is_empty(): return
	var offered: Array[String] = []
	var premium := {}
	for key: String in Registry.shared_keys():
		if Registry.solo_scene(key).is_empty(): continue
		offered.append(key)
		premium[key] = bool(Registry.descriptor(key).get("premium", false))
	var by_level := {}
	for key: String in offered: by_level[key.get_slice("@", 0)] = key
	for gone: String in Index.replaced():
		var place := ""
		for key: String in Index.shown_keys():
			if key in offered: place = key
			if key == str(Index.replaced()[gone].by): break
		by_level[gone] = place
	_premium = premium
	_by_level = by_level
	_chain = offered
