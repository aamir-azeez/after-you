extends RefCounted
## Who can speak in a talk: the name on their tag, the tag's paint and their name's colour in a big moment. The voices are
## services/talk_voice.gd's and the stickers assets/talk/<id>/<feeling>_<n>.webp, by the same id; one without either still talks.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Look = preload("res://presentation/spirit_look.gd")
const WHO := {
	"elder": {"name": PlayerCopy.TALK_ELDER, "tag": Color("4d7a3a"), "light": Color("a9d47c")},
	"otter": {"name": PlayerCopy.TALK_OTTER, "tag": Color("a2603a"), "light": Color("eda071")},
	"keeper": {"name": PlayerCopy.TALK_KEEPER, "tag": Color("a8473c"), "light": Color("f0958a")},
	"crab": {"name": PlayerCopy.TALK_CRAB, "tag": Color("b8552f"), "light": Color("f7a27c")},
	"p0": {"name": PlayerCopy.TALK_ORANGE, "tag": Color("c67a3c"), "light": Color("ffc58f")},
	"p1": {"name": PlayerCopy.TALK_BLUE, "tag": Color("2f8577"), "light": Color("8fdcc9")},
	"both": {"name": PlayerCopy.TALK_BOTH, "tag": Color("8a7b3c"), "light": Color("ffe39a")}}
const NOBODY := {"name": "", "tag": Color("8a6248"), "light": Color("fff5dc")}
const PIP_COLOURS := {"p0": Look.PEACH, "p1": Look.MINT}
const PIP_VOICES := {"p0": ["orange"], "p1": ["blue"], "both": ["orange", "blue"]}
## `id`: a character, a pip by its slot, or "both".
static func who(id: String) -> Dictionary:
	return WHO.get(id, NOBODY)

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
