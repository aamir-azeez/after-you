extends RefCounted
## The story of one level as data: content/story/<level>.gd, named by the descriptor's "story" (content/chapters/index.gd, which
## also has the one switch for all of it, STORY). content/dressing/catalog.gd lays it over the level's dressing. It is looks and
## words only: no rule, floor, item or turn of a level knows it is there.
##
## A story file declares `const DATA := {...}`, every field optional:
##   "opening", "ending": the descriptor's fields of that name with the story on, in place of its own (files of content/endings/)
##   "talkers": who stands where, as in a dressing (content/dressing/catalog.gd); an id the dressing has too is this one's
##   "props":   {"*" or stage id: [kit/props.gd specs]}, added after the dressing's own; one with the "anchor" of a prop of the
##              dressing stands in its place, and one with "instead" in that of the dressing's prop at its very spot. A dressing
##              gets no anchor for a story: its pipe bakes are made for it as it is. One with "until": a place of the talk file is out of sight until a line is about it
##   "riders":  who sits on a part of the level that moves (presentation/island_world.gd _seat_riders)
##   "looks":   {piece slot: style} (content/dressing/piece_styles.gd), in place of the dressing's own pick
##   "places":  {trigger of the level's talk: what sets it off}, for a trigger that is no event by itself: the fields of a cue
##              (services/talk_cues.gd), as {"on": "spot", "at": [x, z] cm, "near": cm, "surface", "stage"} or {"on": "floor:loft"}.
##              One that "points" at a control needs no words: it points without them
##   "pictures": {trigger: [{"kind", "look"}, ...]}: what draws each picture of that talk, in the order the script has them ({} for one the
##              level or its ending draws itself). "kind" "film" is a short film, content/endings/<look>.gd; "window" is a small round
##              picture, with its "variant" when it has more than one. One more than the script has comes after the talk's last
##              line. One nobody can draw yet is passed over. A "window" with a number "at": n is no picture of the script's: it is up
##              (again) while the nth line is said, counted as in "airs". Any other with an "at" is not for a picture of the script
##              either: it goes in before that line, [line] or [line, answer, line of what the answer leads to] (0 the first), for
##              what has to move there.
##   "before":  a level id whose events come after this level's, for telling a player who cleared that one first
##              (services/chapter_unlocks.gd happened_earlier). A hook only: no card shows it, its words are not approved.
##   "airs":    {trigger: [{"from": n, "tint": hex, "alpha": 0..1, "quiet": bool}, ...]}: what is in the air of that talk from its nth line
##              or picture on (0 the first, answers not counted): a tint over the level, no music or ambience (presentation/talk/talk_air.gd).
##              "lit": [what stays bright in it: "pips", "goal", somebody's id, a place of the talk file's "spots", or {"at": [x, z] or
##              [x, z, floor], "up": cm over that floor, "wide": cm its light goes, "clear": 0..1}]
const FIELDS := ["opening", "ending", "talkers", "props", "riders", "looks", "places", "pictures", "airs", "before"]
## What stands in the level, laid over its dressing. The rest stays out of that: the pipes are baked for the dressing as it is
## (presentation/kit/control_links.gd), and words are no part of it.
const LAID := ["talkers", "props", "riders"]
const LOOKS := "looks"

## `dressing` with what `story` stands in the level over it: `dressing` itself when that is nothing.
static func laid(dressing: Dictionary, story: Dictionary) -> Dictionary:
	if not (LAID + [LOOKS]).any(func(field: String) -> bool: return story.has(field)): return dressing
	var result := dressing.duplicate()
	result.merge(story.get(LOOKS, {}), true)
	for field: String in LAID:
		if story.has(field): result[field] = dressing.get(field, {}).merged(story[field], true)
	if not story.has("props"): return result
	var anchors := {}
	var spots := {}
	for props: Array in story.props.values():
		for prop: Dictionary in props:
			if prop.has("anchor"): anchors[prop.anchor] = true
			if prop.has("instead"): spots[[prop.get("surface"), prop.at]] = true
	for stage: String in result.props:
		var own: Array = dressing.get("props", {}).get(stage, []).filter(func(prop: Dictionary) -> bool: return not anchors.has(prop.get("anchor")) and not spots.has([prop.get("surface"), prop.get("at")]))
		result.props[stage] = own + story.props.get(stage, [])
	return result

## A talk file's content with the places, pictures and airs of `story` in it.
static func told(talk: Dictionary, story: Dictionary) -> Dictionary:
	if talk.is_empty(): return talk
	var result := talk.merged({"cues": talk.get("cues", {}).merged(story.get("places", {}), true)}, true)
	if story.has("airs"): result.airs = story.airs
	var scenes: Array = talk.get("scenes", [])
	var told_of: Array = scenes.map(func(scene: Dictionary) -> String: return str(scene.trigger))
	var pointers: Array = story.get("places", {}).keys().filter(func(id: String) -> bool: return story.places[id].has("points") and id not in told_of)
	result.scenes = scenes + pointers.map(func(id: String) -> Dictionary: return {"trigger": id, "lines": []})
	var pictures: Dictionary = story.get("pictures", {})
	if pictures.is_empty(): return result
	result.scenes = result.scenes.map(func(scene: Dictionary) -> Dictionary:
		if not pictures.has(scene.trigger): return scene
		var drawn: Dictionary = scene.duplicate(true)
		var left: Array = pictures[scene.trigger].filter(func(look: Dictionary) -> bool: return not look.has("at"))
		_draw(drawn.lines, left)
		for look: Dictionary in left: drawn.lines.append({"picture": ""}.merged(look))
		for look: Dictionary in pictures[scene.trigger]:
			if look.get("at") is int and look.at < drawn.lines.size(): drawn.lines[look.at].window = look
		_put(drawn.lines, pictures[scene.trigger].filter(func(look: Dictionary) -> bool: return look.get("at") is Array))
		return drawn)
	return result

## Gives each picture of `lines`, in reading order, the next of `left`.
static func _draw(lines: Array, left: Array) -> void:
	for line: Dictionary in lines:
		if line.has("picture") and not left.is_empty(): line.merge(left.pop_front(), true)
		for option: Dictionary in line.get("options", []): _draw(option.get("leads_to", []), left)

## Puts each of `looks` before the line its "at" names, the last one first so the numbers stay the script's.
static func _put(lines: Array, looks: Array) -> void:
	for index in range(looks.size() - 1, -1, -1):
		var look: Dictionary = looks[index].duplicate()
		var at: Array = look.at
		look.erase("at")
		var into := lines
		while at.size() > 1 and int(at[0]) < into.size() and int(at[1]) < into[int(at[0])].get("options", []).size():
			var option: Dictionary = into[int(at[0])].options[int(at[1])]
			if not option.has("leads_to"): option.leads_to = []
			into = option.leads_to
			at = at.slice(2)
		if at.size() == 1: into.insert(mini(int(at[0]), into.size()), {"picture": ""}.merged(look))
