extends RefCounted
## 2D sticker art of the cosmetic items: which items have some, and their parts.
## An item's art is data, content/sticker/<id>.gd (generated from the drawings by
## claude-20261010/tools/sticker_art_gen.py): a list of parts, each naming
##   "band"    a depth band (sticker_bands.gd), so one item can have a part behind the head
##             and another in front;
##   "svg"     a file under assets/sticker/, authored with its origin on the anchor;
##   "anchor"  where it attaches (sticker_geometry.gd ANCHORS);
##   "clip"    optional: "body" clips a body skin's marks to the head and torso shapes.
## and optionally "leaf_lift" (a hat: how far up the worn leaf rises, canvas units, when the hat's
## catalogue leaf_mode is "sits_on_top"; the 3D pip's own lift in metres is a different unit, so a new hat's art
## sets it by eye in the maker page). A hat whose leaf_mode is "pokes_through" draws the leaf in front of it.
## An item with no art here draws nothing in a sticker, quietly; missing() lists
## which catalogue items have none (tests/test_sticker_maker.gd keeps that list in view).
const Index = preload("res://content/sticker/index.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const ART_DIR := "res://assets/sticker/"
const BASE_ART := ["base/eye_l.svg", "base/eye_r.svg"]
## The slots a sticker shows, in drawing order within a band (a hat over a leaf over a skin). Other slots
## (trail, carry, foot ring, sounds, records, faces) are not part of a portrait.
const SLOTS: Array[String] = ["body", "leaf", "hat"]

static var _data := {}
static var _text := {}

## The art manifest of `id`, or {} when it has none.
static func art(id: String) -> Dictionary:
	if _data.has(id): return _data[id]
	var path: String = Index.ART.get(id, "")
	var found: Dictionary = {}
	if not path.is_empty() and ResourceLoader.exists(path):
		found = (LazyScripts.fetch(path) as Script).get_script_constant_map().get("DATA", {})
	_data[id] = found
	return found

static func has(id: String) -> bool:
	return not art(id).is_empty()

## Every id that has art, in index order.
static func ids() -> Array[String]:
	var found: Array[String] = []
	for id: String in Index.ART: found.append(id)
	return found

## The catalogue items in a sticker slot that have no art yet, in catalogue order.
static func missing() -> Array[String]:
	var gaps: Array[String] = []
	for id in Catalog.ids():
		if SLOTS.has(Catalog.slot(id)) and not has(id): gaps.append(id)
	return gaps

## The SVG text of an art file (a path under assets/sticker/), "" when it is missing.
static func svg_text(file: String) -> String:
	if _text.has(file): return _text[file]
	var text := FileAccess.get_file_as_string(ART_DIR + file)
	_text[file] = text
	return text
