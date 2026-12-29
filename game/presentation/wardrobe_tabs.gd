extends RefCounted
## The one tab table of the Wardrobe (presentation/wardrobe_flow.gd and wardrobe_page.gd ask it, never a tab's name).
## The row under All items and Owned holds the slot chips the catalog lists (services/cosmetic_catalog.gd chips(),
## which leaves out the held ones, so a held tab hides everywhere at once) with the Records chip after Reactions,
## then every row of ROWS that is `offered`. A view draws these ids in this order and nothing else.
##
## A row, for any id (row()):
## - source: where its entries come from: "items" (the catalog's items in that slot), "reactions" or "abilities";
##   the flow keeps one list and one default pick per source;
## - side: a tab of its own (model.tab), else a chip under All items and Owned (model.kind);
## - filters: All items and Owned narrow it and stay on it, else they leave it;
## - offered: the model flag that shows a side tab ("" for a chip);
## - word: the chip's word; marks: the unread set its dot reads (services/unread_sources.gd).
const Catalog = preload("res://services/cosmetic_catalog.gd")
const Records = preload("res://services/records.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const UnreadSources = preload("res://services/unread_sources.gd")

const REACTIONS := "reactions"
const ABILITIES := "abilities"
## The Talk tab (presentation/wardrobe_talk.gd), last, while the story is on.
const TALK := "talk"

const ROWS := {
	REACTIONS: {"source": "reactions"},
	ABILITIES: {"source": "abilities", "side": true, "filters": true, "offered": "abilities_on", "word": PlayerCopy.ABILITIES_TAB, "marks": UnreadSources.ABILITIES},
	TALK: {"side": true, "offered": "talk_on", "word": PlayerCopy.TALK_TAB, "marks": ""},
}
const PLAIN := {"source": "items", "side": false, "filters": false, "offered": "", "marks": UnreadSources.WARDROBE}

## The row of tab `id` ("all", "owned" and every slot chip are plain ones).
static func row(id: String) -> Dictionary:
	var made: Dictionary = PLAIN.merged(ROWS.get(id, {}), true)
	if not made.has("word"): made.word = str(PlayerCopy.WARDROBE_SLOTS.get(id, id))
	return made

## The tab ids, in row order, for the slot chips `kinds` the flow found something under and the flags `on` (a model).
static func list(kinds: Array, on: Dictionary) -> Array[String]:
	var tabs: Array[String] = []
	var records_chip := Catalog.chip(Records.SLOT)
	for kind: Variant in kinds:
		if str(kind) != records_chip: tabs.append(str(kind))
	if records_chip in kinds: tabs.append(records_chip)
	for id: String in ROWS:
		if bool(on.get(row(id).offered, false)): tabs.append(id)
	return tabs
