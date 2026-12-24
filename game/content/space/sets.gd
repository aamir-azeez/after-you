extends RefCounted
## Each space level's own models: set_<slot>.gd beside its level file, data only, drawn by presentation/kit/space_set.gd from
## assets/models/space/<slot>/. A kind's name starts with its slot ("02_jar"), so a level loads its own set and no other, and a
## deleted level takes its set and folder with it.
##
## A set gives MODEL (its GLB), COLORS (slot colours over the space kit's own) and KINDS (space_set.gd says a row's fields). Here a row may also say:
##   "colors" {slot: colour}: its own over the set's, so one model gives several kinds
##   "solid"  its shape to stand on, as content/space/kit.gd SOLIDS gives it; [] is walked through
##   "goal"   {"back" (m behind the plate), "sign" (m up)}: its name is a goal style, stood behind the plate
##   "item"   {"material" (the sound it makes), "foot" [x, z] m}: its name is a carried item's style
##   "lift"   [x, z] m: its name is a lift style; its top is the deck, stretched over the lift's own rect. "works" beside it
##            says what stands round it, tips, pours and ties it to its controls (presentation/kit/pieces/lift_works.gd)
##   "pad"    {"wide" (m its head is across), "top" (m its head stands), "line" [x, y, z] (where a lift's line ties on)}:
##            its name is a pad style; the whole model sinks under a pip
const FILE := "res://content/space/set_%02d.gd"
const LazyScripts = preload("res://services/lazy_scripts.gd")

static var _lock := Mutex.new()
static var _files: Dictionary = {}

## The set `kind` is part of, null when its name has no slot or the slot no set.
static func of(kind: String) -> Script:
	if kind.length() < 4 or kind[2] != "_" or not kind.left(2).is_valid_int(): return null
	var slot := int(kind.left(2))
	_lock.lock()
	var known := _files.has(slot)
	var held: Script = _files.get(slot)
	_lock.unlock()
	if known: return held
	if ResourceLoader.exists(FILE % slot): held = LazyScripts.fetch(FILE % slot)
	_lock.lock()
	_files[slot] = held
	_lock.unlock()
	return held

## `kind`'s row, {} when no set has it.
static func row(kind: String) -> Dictionary:
	var held := of(kind)
	return held.KINDS.get(kind, {}) if held != null else {}

## Whether `kind` can be the style of `slot` ("goal", "carried_item", "lift" or "pad").
static func fits(slot: String, kind: String) -> bool:
	var field := "item" if slot == "carried_item" else slot
	return field in ["goal", "item", "lift", "pad"] and row(kind).has(field)
