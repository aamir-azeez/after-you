extends RefCounted
## Who can speak in a talk: the name on their tag, the tag's paint and their name's colour in a big moment. The voices are
## services/talk_voice.gd's and the stickers assets/talk/<id>/<feeling>_<n>.webp, by the same id; one without either still talks.
## A character's name is services/cast_names.gd's, by the same id, and a pip's its player's, or the list's while it has none ("called"). "without": the drawings (assets/talk/<name>) for when a part of its model
## doesn't show (kit/talker.gd shows()).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Look = preload("res://presentation/spirit_look.gd")
const CastNames = preload("res://services/cast_names.gd")
const WHO := {
	"elder": {"tag": Color("4d7a3a"), "light": Color("a9d47c")},
	"otter": {"tag": Color("a2603a"), "light": Color("eda071"), "without": {"Parcel": "otter_empty"}},
	"keeper": {"tag": Color("a8473c"), "light": Color("f0958a")},
	"crab": {"tag": Color("b8552f"), "light": Color("f7a27c")},
	"p0": {"called": "orange_name", "tag": Color("c67a3c"), "light": Color("ffc58f")},
	"p1": {"called": "blue_name", "tag": Color("2f8577"), "light": Color("8fdcc9")},
	"both": {"name": PlayerCopy.TALK_BOTH, "tag": Color("8a7b3c"), "light": Color("ffe39a")}}
const NOBODY := {"name": "", "tag": Color("8a6248"), "light": Color("fff5dc")}
const PIP_COLOURS := {"p0": Look.PEACH, "p1": Look.MINT}
const PIP_VOICES := {"p0": ["orange"], "p1": ["blue"], "both": ["orange", "blue"]}
## The speaker that is a card to read (post_card.gd): no voice, no sticker, and a line of it is one page.
const CARD := "card"
## `id`: a character, a pip by its slot, or "both".
## `players`: {slot: the name of its player}, as this phone shows them (level_talk.gd tags()).
static func who(id: String, players: Dictionary = {}) -> Dictionary:
	var row: Dictionary = WHO.get(id, NOBODY)
	if row.has("name"): return row
	return row.merged({"name": players.get(id, CastNames.called()[row.called]) if row.has("called") else CastNames.tag(id)})

## Every set of drawings `id` can be seen in; the one it is in now, as `figure` (its node here, null for none) stands.
static func drawings(id: String) -> Array:
	return [id] + who(id).get("without", {}).values()

static func drawn_as(id: String, figure: Node3D) -> String:
	var without: Dictionary = who(id).get("without", {})
	for part: String in without:
		if figure != null and figure.has_method("shows") and not figure.shows(part): return without[part]
	return id

static func voices(id: String) -> Array:
	return PIP_VOICES.get(id, [id])

static func font(name_: String, weight: float) -> Font:
	var made := FontVariation.new()
	made.base_font = LazyScripts.fetch("res://assets/fonts/%s.ttf" % name_)
	made.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return made

static func heading() -> Font:
	return font("fredoka", 600.0)

static func body() -> Font:
	return font("nunito", 800.0)

## The largest size from `most` down to `least` that `text` takes up no more than `box` at, wrapped as a Label wraps it: a player's
## name can be one long word that has to break.
const WRAPS := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
static func fitted(face: Font, text: String, box: Vector2, most: int, least: int) -> int:
	var made := most
	while made > least and face.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, box.x, made, -1, WRAPS).y > box.y: made -= 1
	return made
