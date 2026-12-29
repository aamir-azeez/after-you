extends RefCounted
## The one tab list every Wardrobe view builds its tab row from (the cream shop's
## chips in presentation/wardrobe_page.gd): the slot chips the catalog lists
## (services/cosmetic_catalog.gd chips(), which leaves out the held ones, so a held
## tab hides everywhere at once), then the Records chip,
## and Abilities while the server sells them. A view draws these ids in this order
## and nothing else, so a tab added or held back here shows or hides in all of them.
const Catalog = preload("res://services/cosmetic_catalog.gd")
const Records = preload("res://services/records.gd")

const ABILITIES := "abilities"
## The Talk tab (presentation/wardrobe_talk.gd), last, while the story is on.
const TALK := "talk"

## The tab ids, in row order, for the slot chips `kinds` the flow found something under.
static func list(kinds: Array, abilities: bool, talk: bool = false) -> Array[String]:
	var tabs: Array[String] = []
	var records_chip := Catalog.chip(Records.SLOT)
	for kind: Variant in kinds:
		if str(kind) != records_chip: tabs.append(str(kind))
	if records_chip in kinds: tabs.append(records_chip)
	if abilities: tabs.append(ABILITIES)
	if talk: tabs.append(TALK)
	return tabs
