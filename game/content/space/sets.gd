extends RefCounted
## Each space level's own models, and from 40 up those of levels on the ground (a dressing names them): set_<slot>.gd beside its level file, data only, drawn by presentation/kit/space_set.gd from
## assets/models/space/<slot>/. A kind's name starts with its slot ("02_jar"), so a level loads its own set and no other, and a
## deleted level takes its set and folder with it.
##
## A set gives MODEL (its GLB, "" when all its parts are paper), COLORS (slot colours over the space kit's own) and KINDS (space_set.gd says a row's fields). Here a row may also say:
##   "colors" {slot: colour}: its own over the set's, so one model gives several kinds
##   "solid"  its shape to stand on, as content/space/kit.gd SOLIDS gives it; [] is walked through ("solids": one for each of its variants)
##   "goal"   {"back" (m behind the plate), "sign" (m up), "sign_back"? (the need sign's own m behind it, "back" by default)}: its name
##            is a goal style, stood behind the plate
##   "item"   {"material" (the sound it makes), "foot" [x, z] m, "size", "overhead"?: the most its half width is over a head, m}: its name is a carried item's style
##   "raft"   [x, z] m: its name is a raft style, a cover over the roped raft; its foot is the deck, stretched over the raft's own size
##   "loose"  true: it gives as a pip lands on it, or an ending puts it away, so it stays out of the folded scenery
##   "lift"   [x, z] m: its name is a lift style, or a sliding platform's own car on wheels (the "raft" slot, no rope); its top is
##            the deck, stretched over the lift's own rect. "works" beside it says what stands round it, tips, pours and ties
##            it to its controls (presentation/kit/pieces/lift_works.gd)
##   "pad"    its name is a pad style, one of two kinds. {"beside" [x, z] m}: a plain board with this beside it; the parts
##            with "works" (kit/pieces/set_works.gd) turn while a pip stands on the board, its link to what it moves.
##            {"wide" (m its head is across), "top" (m its head stands), "line" [x, y, z] (where a lift's line ties on)}:
##            the whole model is the pad and sinks under a pip
##   "stand"  {"rest" (how high an item set there lies, m), "reach" (how far it is drawn, m), "turn"? (degrees an item set there is turned)}: its name is an item spot style
##   "lever"  {"beside" [x, z] m, "bare"?}: the same beside a plain lever, turned while it is pulled; as a selector's style, while it
##            shows its first value. "bare" draws no lever of its own: a part of the model is the handle
##   "wet"    m: whoever walks that near it leaves footprints in its "color" for a few steps
##   "rim"    its name is a big wheel's style (presentation/kit/pieces/rim_wheel.gd ROW says its fields)
##   "pan"    {"spring" (its still part), "seat" (m up), "handle" (radians its handle points round from +x)}: its name is a current style, a
##            pan at a wound leg's start that flips what lands in it back to the leg's end (presentation/kit/pieces/current.gd)
##   "fold"   {"size" [along its hinge, out from it] m, "strut" (its part), "foot" [down, out] m}: its name is a deck style, a table that
##            folds down off a higher floor's side (presentation/kit/pieces/fold_table.gd)
##   "airy"   true: ropes and the like, that mostly cross thin air (tests/test_dressing_lint.gd)
##   "hung"   [ring over the deck, wheel over the top stop] m: a lift on a rope up to a wheel (kit/pieces/lift.gd); it shows its own link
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
const FIELDS := {"goal": "goal", "carried_item": "item", "lift": "lift", "raft": "raft", "item_spot": "stand", "pad": "pad", "lever": "lever", "selector": "lever", "rim": "rim", "current": "pan", "deck": "fold"}

## Whether `kind` can be the style of `slot`: a car on wheels ("lift") also serves the "raft" slot.
static func fits(slot: String, kind: String) -> bool:
	if slot == "raft" and row(kind).has("lift"): return true
	return FIELDS.has(slot) and row(kind).has(FIELDS[slot])
