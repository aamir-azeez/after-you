extends RefCounted
## Who can speak in a talk: the name on their tag, the tag's paint and their name's colour in a big moment. The voices are
## services/talk_voice.gd's and the stickers assets/talk/<id>/<look>_<n>.webp, by the same id; one without either still talks.
## A character's name is services/cast_names.gd's, by the same id.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Look = preload("res://presentation/spirit_look.gd")
const CastNames = preload("res://services/cast_names.gd")
const Personality = preload("res://services/personality.gd")
const WHO := {
	"elder": {"tag": Color("4d7a3a"), "light": Color("a9d47c")},
	"otter": {"tag": Color("a2603a"), "light": Color("eda071")},
	"keeper": {"tag": Color("a8473c"), "light": Color("f0958a")},
	"crab": {"tag": Color("b8552f"), "light": Color("f7a27c")},
	"p0": {"name": PlayerCopy.TALK_ORANGE, "tag": Color("c67a3c"), "light": Color("ffc58f")},
	"p1": {"name": PlayerCopy.TALK_BLUE, "tag": Color("2f8577"), "light": Color("8fdcc9")},
	"both": {"name": PlayerCopy.TALK_BOTH, "tag": Color("8a7b3c"), "light": Color("ffe39a")}}
const NOBODY := {"name": "", "tag": Color("8a6248"), "light": Color("fff5dc")}
const PIP_COLOURS := {"p0": Look.PEACH, "p1": Look.MINT}
const PIP_VOICES := {"p0": ["orange"], "p1": ["blue"], "both": ["orange", "blue"]}
## A talk's moods as the pips' own faces.
const FACES := {"joy": Look.JOY, "sad": Look.SAD, "surprised": Look.SURPRISED, "thinking": Look.HUH}

## How a pip stands with nothing else on its mind, by personality: its face, which way it turns and leans (degrees) and how
## stretched it is. One table for every place that shows them.
const TEMPERS := {
	Personality.CHEERY: {"face": Look.YAY, "yaw": -12.0, "lean": 9.0, "tall": 1.06},
	Personality.CURIOUS: {"face": Look.CURIOUS, "yaw": -30.0, "lean": -13.0, "tall": 1.0},
	Personality.CALM: {"face": Look.PROUD, "yaw": -14.0, "lean": 0.0, "tall": 0.96},
	Personality.GRUMBLY: {"face": Look.ANNOYED, "yaw": 26.0, "lean": -3.0, "tall": 0.92}}
const PLAIN := {"face": Look.NORMAL, "yaw": -12.0, "lean": 0.0, "tall": 1.0}

## `id`: a character, a pip by its slot, or "both".
static func who(id: String) -> Dictionary:
	var row: Dictionary = WHO.get(id, NOBODY)
	return row if row.has("name") else row.merged({"name": CastNames.tag(id)})

static func voices(id: String) -> Array:
	return PIP_VOICES.get(id, [id])

static func face(mood: String) -> StringName:
	return FACES.get(mood, Look.NORMAL)

## How a pip of `temper` ("" when it is not known) looks in `mood`.
static func stance(mood: String, temper: String) -> Dictionary:
	if FACES.has(mood): return PLAIN.merged({"face": FACES[mood]}, true)
	return TEMPERS.get(temper, PLAIN)

static func font(name_: String, weight: float) -> Font:
	var made := FontVariation.new()
	made.base_font = LazyScripts.fetch("res://assets/fonts/%s.ttf" % name_)
	made.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return made

static func heading() -> Font:
	return font("fredoka", 600.0)

static func body() -> Font:
	return font("nunito", 800.0)
