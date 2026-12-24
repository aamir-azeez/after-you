extends RefCounted
## Each space level's own models: set_<slot>.gd beside its level file, data only, drawn by presentation/kit/space_set.gd from
## assets/models/space/<slot>/. A kind's name starts with its slot ("02_jar"), so a level loads its own set and no other, and a
## deleted level takes its set and folder with it.
##
## A set gives MODEL (its GLB), COLORS (slot colours over the space kit's own) and KINDS (space_set.gd says a row's fields). Here a row may also say:
##   "colors" {slot: colour}: its own over the set's, so one model gives several kinds
##   "solid"  its shape to stand on, as content/space/kit.gd SOLIDS gives it; [] is walked through
##   "goal"   {"back" (m behind the plate), "sign" (m up), "out" (m the sign stands in front of it, 0)}: its name is a goal style, stood behind the plate
##   "item"   {"material" (the sound it makes), "foot" [x, z] m}: its name is a carried item's style
##   "lift"   [x, z] m: its name is a lift style; its top is the deck, stretched over the lift's own rect
##   "stand"  {"rest" (how high an item set there lies, m), "reach" (how far it is drawn, m)}: its name is an item spot style
##   "pan"    {"spring" (its still part), "seat" (m up), "handle" (radians its handle points round from +x)}: its name is a current style, a
##            pan at a wound leg's start that flips what lands in it back to the leg's end (presentation/kit/pieces/current.gd)
##   "fold"   {"size" [along its hinge, out from it] m, "strut" (its part), "foot" [down, out] m}: its name is a deck style, a table that
##            folds down off a higher floor's side (presentation/kit/pieces/fold_table.gd)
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

## The field that makes a kind a style of each slot (content/dressing/prop_styles.gd).
const FIELDS := {"goal": "goal", "carried_item": "item", "lift": "lift", "item_spot": "stand", "current": "pan", "deck": "fold"}

## Whether `kind` can be the style of `slot`.
static func fits(slot: String, kind: String) -> bool:
	return FIELDS.has(slot) and row(kind).has(FIELDS[slot])
