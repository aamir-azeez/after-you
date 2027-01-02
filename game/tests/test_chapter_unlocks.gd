extends SceneTree
## The chapter unlock gate (services/chapter_unlocks.gd): one chain in the
## Chapters page order, advanced by a clear in any mode, with existing players
## keeping every chapter they have been in, and the join line a room checks.
## A clear is what earns the chapter's keepsake on Home
## (services/home_keepsake_states.gd), read from the same marks. Pure: marks,
## played chapters and Full Journey access go in as data.
const Unlocks = preload("res://services/chapter_unlocks.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const WorldPicker = preload("res://presentation/world_picker.gd")
const UnreadSources = preload("res://services/unread_sources.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const KeepsakeStates = preload("res://services/home_keepsake_states.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Fixture = preload("res://tests/unlock_fixture.gd")
## The record of what the old order had open, for these checks.
const KEPT := "user://test-chapters-kept.json"
const BackupPlan = preload("res://services/backup_plan.gd")

var checks := 0
var failures := 0
var chain: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	chain = Unlocks.chain()
	_every_chapter()
	_list_order()
	_nobody_loses()
	_new_walk()
	_old_later()
	_record()
	_next_keepsake()
	_happened_earlier()
	_new_player()
	_any_mode()
	_same_clear_as_keepsakes()
	_existing_players()
	_full_journey()
	_hostable()
	_versions()
	_journals()
	_joining()
	print("CHAPTER UNLOCKS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Reached keys in chain order, for messages.
func _reached(state: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for key: String in chain:
		if Unlocks.reached(key, state): result.append(key)
	return result

## Progress from keepsake marks alone.
static func _from(earned: Array, hard: Dictionary = {}, full_journey: bool = false) -> Dictionary:
	return Unlocks.progress(earned, hard, {}, full_journey)

## Every chain chapter has a keepsake on Home and ledger places, so it can be
## cleared and the chain goes on. A chapter scaffolded by scripts/new_chapter.py
## meets the same checks.
func _every_chapter() -> void:
	_check(chain.size() >= 8 and chain[0] == Registry.FIRST_STEPS, "First Steps leads the chain")
	var keepsakes := {}
	for entry: Dictionary in KeepsakeStates.entries(false): keepsakes[entry.id] = entry
	for index in chain.size():
		var level := chain[index].get_slice("@", 0)
		_check(keepsakes.has(level) and not keepsakes[level].places.is_empty(), "%s has a keepsake with places, so it can be cleared and the chain goes on" % chain[index])
		var earned := Fixture.cleared(chain[index])
		_check(Unlocks.reached(chain[index + 1] if index + 1 < chain.size() else chain[index], _from(earned)), "Clearing %s opens the chapter after it" % chain[index])
	_check(chain[-1].begins_with("turn-of-the-tide@"), "Turn of the Tide ends the chain: %s" % chain[-1])
	var fresh := _from([])
	_check(Unlocks.chain_key("") == "" and Unlocks.reached("", fresh) and Unlocks.reached("no-such@1", fresh), "Keys outside the chain, such as the earlier islands, are never gated")

## The one order every list shows (a level held back is not in it).
static var ORDER: Array = ["first-steps", "relay-isles", "high-and-low", "the-falls", "rolling-home", "a-house-for-two",
	"conservatory", "the-wishing-well", "fog-marsh", "long-way-home", "level-next", "turn-of-the-tide"].filter(func(level: String) -> bool: return Registry.keys().any(func(key: String) -> bool: return key.get_slice("@", 0) == level and Index.data(key).released))
## The order chapters opened in before, which nothing open then may be lost from. Sleeping Lighthouse is gone since.
const BEFORE := ["first-steps", "relay-isles", "high-and-low", "the-falls", "the-wishing-well", "fog-marsh",
	"sleeping-lighthouse", "rolling-home", "a-house-for-two", "conservatory", "long-way-home", "turn-of-the-tide"]

static func _level_ids(keys: Array) -> Array:
	return keys.map(func(key: String) -> String: return key.get_slice("@", 0))

## The offered chapter key of a level id, or the last key a level that is gone had.
func _key(level: String) -> String:
	var at := _level_ids(chain).find(level)
	return str(chain[at]) if at >= 0 else level + "@3"

static func _paid(key: String) -> bool:
	return bool(Registry.descriptor(key).get("premium", true))

func _list_order() -> void:
	var known := func(level: String) -> bool: return level in ORDER
	_check(_level_ids(chain).filter(known) == ORDER, "The chain is the list's order: %s" % [_level_ids(chain)])
	var cards := _level_ids(WorldPicker.registry_entries().map(func(item: Dictionary) -> String: return str(item.key)))
	_check(cards.filter(known) == ORDER, "And so is the picker: %s" % [cards])
	_check(Unlocks.first_paid() == _key("rolling-home"), "Rolling Home is the first Full Journey chapter on the way")
	var school := Registry.opening_key()
	if school.is_empty(): _check(cards[0] == ORDER[0], "With no level opening the game the first chapter leads the list")
	else: _check(cards[0] == school.get_slice("@", 0) and not school in chain and Unlocks.open(school, _from([])), "The tutorial leads the list, outside the chain and always open")
	# A free player's own order, each opened by the free one before it.
	var free := ["first-steps", "relay-isles", "high-and-low", "the-falls", "the-wishing-well", "fog-marsh"]
	var cleared: Array = []
	for index in free.size() - 1:
		cleared.append(_key(free[index]))
		var state := Unlocks.progress([], {}, {}, false, cleared)
		_check(Unlocks.opens_after(_key(free[index + 1])) == _key(free[index]) and Unlocks.reached(_key(free[index + 1]), state), "Without Full Journey %s opens %s" % [free[index], free[index + 1]])
		_check(Unlocks.join_refusal(state) == PlayerCopy.CHAPTER_JOIN_NOT_REACHED % Unlocks.title(_key(free[index + 1])), "And a refused join names it")
	var falls := Unlocks.progress([], {}, {}, true, chain.slice(0, 4))
	_check(Unlocks.open(_key("rolling-home"), falls) and Unlocks.open(_key("the-wishing-well"), falls), "After The Falls both the next free and the next paid chapter are open")
	_check(Unlocks.join_refusal(falls) == PlayerCopy.CHAPTER_JOIN_NOT_REACHED % Unlocks.title(_key("rolling-home")), "With Full Journey a refused join names the next in the list")
	var free_falls := Unlocks.progress([], {}, {}, false, chain.slice(0, 4))
	var news: Array = UnreadSources.chapter_ids(free_falls).ids
	_check(_key("the-wishing-well") in news and not _key("rolling-home") in news, "A chapter behind Full Journey is not news to a player without it")
	_check(_key("rolling-home") in UnreadSources.chapter_ids(falls).ids, "It is once they have it")
	var fresh := _from([])
	for level: String in ORDER.slice(1):
		var key := _key(level)
		var paid: bool = Registry.descriptor(key).premium
		var said := PlayerCopy.CHAPTER_LOCKED_FULL_JOURNEY if paid else PlayerCopy.CHAPTER_LOCKED % Unlocks.title(Unlocks.opens_after(key))
		_check(Unlocks.reason(key, fresh) == said and (paid or not Registry.descriptor(Unlocks.opens_after(key)).premium), "A player without Full Journey is never told to finish a paid chapter: %s" % level)

## The record as keep() would leave it for a player with none yet.
func _update(state: Dictionary) -> Dictionary:
	DirAccess.remove_absolute(KEPT)
	return Unlocks.keep(state, "", true, KEPT)

## Every set of chapters cleared before the update, without and with Full
## Journey and the Fruit unlock, against the rule as it was: nothing open then
## is closed at the update, after a restart or after buying.
func _nobody_loses() -> void:
	var before: Array = BEFORE.map(_key)
	var paid: Array = before.map(_paid)
	var lost: Array[String] = []
	var apart: Array[String] = []
	for mask in 1 << before.size():
		var cleared: Array = []
		var frontier := -1
		for index in before.size():
			if mask & (1 << index):
				cleared.append(before[index])
				frontier = index
		var headers := {}
		for bought: bool in [false, true]:
			for fruits: Array in [[], BEFORE]:
				var fresh := func(owns: bool) -> Dictionary: return Unlocks.progress([], {}, {}, owns, cleared, {"on": true, "open": fruits})
				var updated := _update(fresh.call(bought))
				headers[Unlocks.join_header(updated)] = true
				var restarted := Unlocks.keep(fresh.call(bought), "", true, KEPT)
				var after_buying := Unlocks.keep(fresh.call(true), "", true, KEPT)
				for index in before.size():
					var key: String = before[index]
					if Registry.descriptor(key).is_empty(): continue
					var was: bool = index <= frontier + 1
					var was_open: bool = was and (bought or not paid[index]) and (Unlocks.price(key) <= 0 or bought or BEFORE[index] in fruits)
					for state: Dictionary in [updated, restarted, after_buying]:
						if (was and not Unlocks.reached(key, state)) or (was_open and not Unlocks.open(key, state)): lost.append("%s %s %s" % [cleared, bought, key])
					if was and not Unlocks.open(key, after_buying): lost.append("after buying %s %s" % [cleared, key])
					if paid[index] and not bought and Unlocks.open(key, updated): lost.append("open unpaid " + key)
					if Unlocks.reached(key, after_buying) != Unlocks.reached(key, updated): lost.append("buying changed %s %s" % [cleared, key])
		# Friends with the same clears hold the same chapters, the one after the
		# furthest included, whoever has paid.
		var furthest := -1
		for key: String in cleared: furthest = maxi(furthest, chain.find(Unlocks.chain_key(key)))
		var next: String = ORDER[mini(furthest + 1, ORDER.size() - 1)]
		if headers.size() != 1 or not next in str(headers.keys()[0]).get_slice(": ", 1).split(","): apart.append(str(cleared))
		# A chapter only been in stays open too.
		var been: String = before[mask % before.size()]
		if not Registry.descriptor(been).is_empty() and not Unlocks.reached(been, _update(Unlocks.progress([], {}, {been: true}, true))): lost.append("been in " + been)
	_check(lost.is_empty(), "Nobody loses a chapter or gets a paid one unpaid: %d, such as %s" % [lost.size(), lost.slice(0, 3)])
	_check(apart.is_empty(), "A free and a paying friend in step join each other: %d, such as %s" % [apart.size(), apart.slice(0, 3)])
	DirAccess.remove_absolute(KEPT)

## The levels the new list allows after `cleared` (level ids): each opened by the
## one before it, a free one by the free one before it.
func _allowed(cleared: Array) -> Array:
	var furthest := -1
	for level: String in cleared: furthest = maxi(furthest, ORDER.find(Unlocks.chain_key(_key(level)).get_slice("@", 0)))
	var result: Array = []
	for index in ORDER.size():
		var leader := index - 1
		if not Registry.descriptor(_key(ORDER[index])).premium:
			while leader >= 0 and Registry.descriptor(_key(ORDER[leader])).premium: leader -= 1
		if leader <= furthest: result.append(ORDER[index])
	return result

func _reached_levels(state: Dictionary) -> Array:
	return ORDER.filter(func(level: String) -> bool: return Unlocks.reached(_key(level), state))

## A new player walking the list, free and with Full Journey: after every clear
## exactly what the new list allows is reached, and nothing else.
func _new_walk() -> void:
	for bought: bool in [false, true]:
		DirAccess.remove_absolute(KEPT)
		var cleared: Array = []
		var walk := ORDER.filter(func(level: String) -> bool: return bought or not Registry.descriptor(_key(level)).premium)
		for level: String in [""] + walk:
			if not level.is_empty(): cleared.append(level)
			var state := Unlocks.keep(Unlocks.progress([], {}, {}, bought, cleared.map(_key)), "", true, KEPT)
			_check(_reached_levels(state) == _allowed(cleared), "New player (%s) after %s: %s" % [bought, cleared, _reached_levels(state)])
			var open := _allowed(cleared).filter(func(item: String) -> bool: return bought or not (Registry.descriptor(_key(item)).premium or Unlocks.price(_key(item)) > 0))
			_check(ORDER.filter(func(item: String) -> bool: return Unlocks.open(_key(item), state)) == open, "And open: %s after %s" % [bought, cleared])
		_check(FileAccess.get_file_as_string(KEPT) == JSON.stringify({"levels": []}), "A new player's record is empty")
	DirAccess.remove_absolute(KEPT)

## A player who updated, clearing more: the new list plus the record, no more.
func _old_later() -> void:
	for furthest in BEFORE.size():
		var old: Array = BEFORE.slice(0, furthest + 1)
		var record: Array = BEFORE.slice(0, furthest + 2).filter(func(level: String) -> bool: return not level in _allowed(old)).map(Index.standing)
		var wrong: Array[String] = []
		_update(Unlocks.progress([], {}, {}, true, old.map(_key)))
		var cleared := old.duplicate()
		for level: String in [""] + ORDER:
			if not level.is_empty() and not level in cleared: cleared.append(level)
			var state := Unlocks.keep(Unlocks.progress([], {}, {}, true, cleared.map(_key)), "", true, KEPT)
			var expected := ORDER.filter(func(item: String) -> bool: return item in _allowed(cleared) or item in record)
			if _reached_levels(state) != expected: wrong.append("%s: %s" % [level, _reached_levels(state)])
		_check(wrong.is_empty(), "Updated at %s, later clears open the new list and the record %s: %s" % [BEFORE[furthest], record, wrong.slice(0, 2)])
	DirAccess.remove_absolute(KEPT)

## The record missing, damaged, not yet savable, and left alone while the ledger
## is held or a tester's view shows.
func _record() -> void:
	_check(Unlocks.KEPT_PATH.get_file() in BackupPlan.FIXED, "Android backup keeps the record")
	DirAccess.remove_absolute(KEPT)
	var old: Array = BEFORE.slice(0, 6).map(_key)
	var state := Unlocks.progress([], {}, {}, true, old)
	if not "level-next" in ORDER: return # Only its place differs between the two orders (test_level_swap.gd runs this suite with it offered).
	var kept_level := _key("level-next")
	_check(not Unlocks.reached(kept_level, state), "The clears alone no longer open it")
	for view: String in ["all", "fresh"]:
		_check(Unlocks.keep(state, view, true, KEPT) == state and not FileAccess.file_exists(KEPT), "A tester's %s view makes no record" % view)
	var held := Unlocks.unsettled(true)
	_check(Unlocks.keep(held, "", true, KEPT) == held and not FileAccess.file_exists(KEPT), "A held ledger makes no record")
	_check(Unlocks.reached(kept_level, Unlocks.keep(state, "", false, KEPT)) and not FileAccess.file_exists(KEPT), "Before the rooms are known it answers and saves nothing")
	Unlocks.keep(Unlocks.progress([], {}, {}, true), "", true, KEPT)
	_check(not FileAccess.file_exists(KEPT), "With no clear yet nothing is saved")
	_check(Unlocks.reached(kept_level, Unlocks.keep(state, "", true, KEPT)) and FileAccess.file_exists(KEPT), "Progress restored later makes it")
	_check(not Unlocks.reached(kept_level, Unlocks.keep(state, "fresh", true, KEPT)), "A tester's view does not use the real record")
	for damaged: String in ["", "{", "[]", "{\"levels\": 3}"]:
		var file := FileAccess.open(KEPT, FileAccess.WRITE)
		file.store_string(damaged)
		file.close()
		_check(Unlocks.reached(kept_level, Unlocks.keep(state, "", true, KEPT)), "A damaged record is made again: %s" % damaged)
		_check(Unlocks.reached(kept_level, Unlocks.keep(Unlocks.progress([], {}, {}, true), "", true, KEPT)), "And saved")
	DirAccess.remove_absolute(KEPT)

## Home's next keepsake follows the list, past Full Journey ones without it.
func _next_keepsake() -> void:
	var entries := KeepsakeStates.entries(false)
	var school := Registry.opening_key()
	var next := func(cleared: Array, bought: bool) -> Array:
		# The tutorial leads the list: past the new player it counts as cleared here.
		var earned: Array = [] if cleared.is_empty() else Fixture.cleared(school)
		for level: String in cleared: earned.append_array(Fixture.cleared(_key(level)))
		return KeepsakeStates.states(entries, earned, {}, true, bought).items.filter(func(item: Dictionary) -> bool: return item.look == "next").map(func(item: Dictionary) -> String: return item.id)
	var falls := ORDER.slice(0, 4)
	var first: String = ORDER[0] if school.is_empty() else school.get_slice("@", 0)
	_check(next.call([], false) == [first] and next.call([], true) == [first], "A new player's next keepsake")
	_check(next.call(falls, false) == ["the-wishing-well"], "Without Full Journey it passes the paid ones: %s" % [next.call(falls, false)])
	_check(next.call(falls, true) == ["rolling-home"], "Bought partway, it is the first one skipped: %s" % [next.call(falls, true)])
	_check(next.call(falls + ["the-wishing-well"], true) == ["rolling-home"], "Also with the free one after them cleared")
	_check(next.call(falls + ["the-wishing-well", "fog-marsh"], false) == [], "With every free one cleared there is none without Full Journey")

## The chapters that happen before one already cleared, told once by their story.
func _happened_earlier() -> void:
	var late := Unlocks.progress([], {}, {}, true, [_key("fog-marsh")])
	var on: bool = Index.story_on()
	for level: String in ORDER:
		var expected := on and level in ["rolling-home", "a-house-for-two", "conservatory"]
		_check(Unlocks.happened_earlier(_key(level), late) == expected, "%s after the later chapter (story %s)" % [level, on])
		_check(not Unlocks.happened_earlier(_key(level), _from([])), "%s for a new player" % level)
	var home := _key("rolling-home")
	_check(not Unlocks.happened_earlier(home, Unlocks.progress([], {}, {home: true}, true, [_key("fog-marsh")])), "Not for a chapter already been in")
	_check(not Unlocks.happened_earlier(home, Unlocks.progress([], {}, {}, true, [_key("fog-marsh"), home])), "Nor one already cleared")

## A new player has First Steps alone, and every other chapter says which
## chapter opens it.
func _new_player() -> void:
	var fresh := _from([])
	_check(_reached(fresh) == [Registry.FIRST_STEPS], "A new player has First Steps alone: %s" % [_reached(fresh)])
	_check(Unlocks.open(Registry.FIRST_STEPS, fresh) and Unlocks.reason(Registry.FIRST_STEPS, fresh).is_empty(), "First Steps is always open")
	_check(Unlocks.reason(chain[1], fresh) == PlayerCopy.CHAPTER_LOCKED % Unlocks.title(chain[0]), "The second chapter says to finish First Steps")
	_check(Unlocks.reason(chain[3], fresh, true) == PlayerCopy.CHAPTER_LOCKED_NOTE % Unlocks.title(chain[2]), "A locked card's note names the chapter just before it")
	var solo := _from(Fixture.cleared_through(chain[0]))
	_check(_reached(solo) == chain.slice(0, 2), "Clearing First Steps opens the next chapter and no further: %s" % [_reached(solo)])

## Solo, together and duel clears all move the chain; solo, together and duel
## play all ask the same gate.
func _any_mode() -> void:
	var together := _from(Fixture.cleared_through(chain[2], "friend"))
	_check(_reached(together) == chain.slice(0, 4), "A chain advanced only by clears with a friend: %s" % [_reached(together)])
	var duel := Unlocks.progress([], {}, {}, true, chain.slice(0, 2))
	_check(_reached(duel) == chain.slice(0, 3), "A duel clear advances the chain: %s" % [_reached(duel)])
	var mixed: Array = Fixture.cleared(chain[0], "solo") + Fixture.cleared(chain[1], "friend")
	_check(_reached(Unlocks.progress(mixed, {}, {}, true, [chain[2]])) == chain.slice(0, 4), "Clears in different modes chain on")
	var hard := _from([], {chain[3]: {"solo": true, "together": false}})
	_check(_reached(hard).has(chain[4]) and not Unlocks.reached(chain[5], hard), "A Hard mark is a clear, as it earns the keepsake")
	var mixed_stages: Array = []
	var places := Catalog.chapter_places(chain[0])
	for index in places.size(): mixed_stages.append({"id": places[index], "solo": index % 2 == 0, "friend": index % 2 == 1})
	_check(_reached(_from(mixed_stages)) == [chain[0]], "Stages split between solo and a friend are not a clear, as on the keepsake")

## The gate's clear is the keepsake's base, for every chapter and mark kind:
## there is no second idea of a finish.
func _same_clear_as_keepsakes() -> void:
	var entries := KeepsakeStates.entries(false)
	for key: String in chain:
		var level := key.get_slice("@", 0)
		var index := chain.find(key)
		var after := chain[index + 1] if index + 1 < chain.size() else ""
		for marks: Array in [[Fixture.cleared(key, "solo"), {}], [Fixture.cleared(key, "friend"), {}], [[], {key: {"solo": true, "together": false}}], [Fixture.cleared(key).slice(0, 1), {}]]:
			var states: Dictionary = KeepsakeStates.states(entries, marks[0], marks[1], true)
			var base := false
			for item: Dictionary in states.items:
				if item.id == level: base = item.base
			if after.is_empty(): continue
			_check(Unlocks.reached(after, _from(marks[0], marks[1])) == base, "%s opens the next chapter exactly when its keepsake shows (%s)" % [key, marks])

## Existing players never lose a chapter: a clear further along opens every
## chapter before it, and a chapter already played or in a room stays open
## without opening the one after it.
func _existing_players() -> void:
	var later := _from(Fixture.cleared(chain[5]))
	_check(chain.slice(0, 7).all(func(key: String) -> bool: return Unlocks.reached(key, later)), "A later clear opens every earlier chapter and the next one: %s" % [_reached(later)])
	var played := Unlocks.progress([], {}, {chain[4]: true}, true)
	_check(Unlocks.reached(chain[4], played) and not Unlocks.reached(chain[5], played) and not Unlocks.reached(chain[3], played), "A chapter already played stays open and opens nothing else")
	var partly := Unlocks.progress(Fixture.cleared(chain[3]).slice(0, 1), {}, Unlocks.touched([chain[6]]), true)
	_check(Unlocks.reached(chain[3], partly) and not Unlocks.reached(chain[4], partly), "A started keepsake keeps its chapter open")
	_check(Unlocks.reached(chain[6], partly) and not Unlocks.reached(chain[7], partly), "A room for a chapter keeps it open")
	_check(_reached(Fixture.all_played()) == chain, "A player who has been in every chapter keeps them all")
	_check(Unlocks.opens_after(chain[0]).is_empty() and Unlocks.opens_after(chain[3]) == chain[2] and Unlocks.opens_after("no-such@1").is_empty(), "Each chapter is opened by the one before it")
	var item := {"key": chain[3], "locked": false}
	var fresh := _from([])
	_check(Unlocks.lock_entry(item, fresh) and item.locked and item.note == Unlocks.reason(chain[3], fresh, true) and item.unlock_reason == Unlocks.reason(chain[3], fresh), "A card the chain has not reached is locked with its reason")
	var first := {"key": chain[0], "locked": false}
	_check(not Unlocks.lock_entry(first, fresh) and not first.locked and not first.has("note"), "A reached card is left as it was")

## A Full Journey chapter needs the chain and Full Journey; screens that keep
## their own Full Journey lock ask reached() and get the chain's reason first.
func _full_journey() -> void:
	var paid := _key("long-way-home")
	var index := chain.find(paid)
	var earned := Fixture.cleared_through(chain[index - 1])
	var without := _from(earned, {}, false)
	_check(Unlocks.reached(paid, without) and not Unlocks.open(paid, without), "A reached Full Journey chapter is not open without Full Journey")
	_check(Unlocks.reason(paid, without) == PlayerCopy.CHAPTER_LOCKED_FULL_JOURNEY, "Its reason is the Full Journey")
	_check(Unlocks.open(paid, _from(earned, {}, true)), "With Full Journey it is open")
	var early := _from([], {}, true)
	_check(not Unlocks.open(paid, early) and Unlocks.reason(paid, early) == PlayerCopy.CHAPTER_LOCKED % Unlocks.title(Unlocks.opens_after(paid)), "Full Journey alone does not open a chapter the chain has not reached")

## The number Settings says follows the chapter list: a chapter sold for Full Journey or Fruits leaves the free count.
func _hostable() -> void:
	var free := chain.filter(func(key: String) -> bool: return not Registry.descriptor(key).premium and Index.data(key).unlock.is_empty())
	_check(Unlocks.hostable_count(true) == chain.size(), "Full Journey hosts every chapter of the chain")
	_check(Unlocks.hostable_count(false) == free.size() and free.size() > 0 and free.size() < chain.size(), "Without it, the chapters nothing sells")
	Unlocks.prices_override = {str(free[0]).get_slice("@", 0): 3}
	_check(Unlocks.hostable_count(false) == free.size() - 1 and Unlocks.hostable_count(true) == chain.size(), "A Fruit price takes a chapter out of the free count alone")
	Unlocks.prices_override = {}

## An earlier version of a chapter counts for the one in the game: Hard marks
## and rooms kept under its key.
func _versions() -> void:
	for offered: String in chain:
		var earlier := "%s@%d" % [offered.get_slice("@", 0), int(offered.get_slice("@", 1)) - 1]
		var index := chain.find(offered)
		var state := _from(Fixture.cleared_through(chain[index - 1])) if index > 0 else _from([])
		_check(Unlocks.reached(earlier, state) == Unlocks.reached(offered, state) and Unlocks.reached(earlier, state), "%s answers as %s" % [earlier, offered])
		var next := chain[index + 1] if index + 1 < chain.size() else offered
		_check(Unlocks.reached(next, _from([], {earlier: {"solo": true, "together": false}})), "A Hard mark under %s counts for %s" % [earlier, offered])
		_check(Unlocks.reached(offered, Unlocks.progress([], {}, Unlocks.touched([earlier]), true)), "A room at %s keeps %s open" % [earlier, offered])

## A chapter's journal on this phone keeps it open, under any of its versions.
func _journals() -> void:
	var key := chain[4]
	var path := str(Registry.descriptor(key).local_path)
	if not _check(not FileAccess.file_exists(path), "The isolated run has no journal for %s yet" % key): return
	_check(not Unlocks.touched().has(key), "No journal, no played chapter")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	_check(Unlocks.touched().has(key), "A journal on this phone keeps %s open" % key)
	DirAccess.remove_absolute(path)

## A join carries the level ids the joiner has reached; a room refuses one
## that leaves out its chapter. A new player and a veteran both start at First
## Steps and move along together.
func _joining() -> void:
	var newcomer := _from([], {}, false)
	var veteran := _from(Fixture.cleared_through(chain[-1]))
	var line := Unlocks.join_header(newcomer)
	_check(line.begins_with(Unlocks.JOIN_HEADER + ": "), "The join line is the header the room reads")
	var levels := _levels(newcomer)
	# Chapters outside the chain (one not released yet) are never gated.
	var outside: Array = [Registry.FIRST_STEPS.get_slice("@", 0)]
	for key: String in Registry.keys():
		if Unlocks.chain_key(key).is_empty() and not key.get_slice("@", 0) in outside: outside.append(key.get_slice("@", 0))
	_check(levels == outside, "A new player's join names First Steps and nothing else of the chain: %s" % line)
	for key: String in Registry.keys():
		_check(Unlocks.chain_key(key).is_empty() or Unlocks.chain_key(key).get_slice("@", 0) == key.get_slice("@", 0), "%s answers as its own chapter's offered version" % key)
	_check(Unlocks.open(Registry.FIRST_STEPS, newcomer) and Unlocks.open(Registry.FIRST_STEPS, veteran), "A new player and a veteran can both play First Steps together")
	_check(Unlocks.open(chain[2], veteran) and not Unlocks.open(chain[2], newcomer), "Only the veteran has the third chapter")
	_check(not chain[2].get_slice("@", 0) in levels and chain[2].get_slice("@", 0) in _levels(veteran), "So a room for it refuses the new player and takes the veteran")
	_check(Unlocks.join_refusal(newcomer) == PlayerCopy.CHAPTER_JOIN_NOT_REACHED % Unlocks.title(Registry.FIRST_STEPS), "The refused new player is told to ask for First Steps")
	var after_first := _from(Fixture.cleared(chain[0], "friend"), {}, false)
	_check(Unlocks.join_refusal(after_first) == PlayerCopy.CHAPTER_JOIN_NOT_REACHED % Unlocks.title(chain[1]), "After First Steps together, the next chapter is the one to ask for")
	_check(chain[1].get_slice("@", 0) in _levels(after_first), "And a room for it now takes the new player")
	var finished_room := Unlocks.progress([], {}, {}, false, [chain[0]])
	_check(Unlocks.reached(chain[1], finished_room) and not Unlocks.reached(chain[2], finished_room), "A finished room counts as a clear before its places reach this phone")
	var unsettled := Unlocks.unsettled(false)
	_check(_reached(unsettled) == chain and Unlocks.join_header(unsettled).is_empty() and not Unlocks.open(_key("long-way-home"), unsettled), "Unsettled marks lock no chapter, send no join header and keep Full Journey as given")
	var named := RegEx.create_from_string("^[a-z0-9-]{1,64}$")
	var all := _levels(veteran)
	_check(all.size() <= 64, "A join names at most the 64 levels the room reads")
	for key: String in Registry.keys():
		var level := key.get_slice("@", 0)
		_check(level in all, "A veteran's join names %s" % level)
		_check(named.search(level) != null, "Level id %s fits the room's header pattern, or every join would be refused" % level)

static func _levels(state: Dictionary) -> Array:
	return Array(Unlocks.join_header(state).get_slice(": ", 1).split(","))
