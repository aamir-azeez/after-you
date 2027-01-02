extends RefCounted
## Ending scenes: the short scene a chapter may end with, written as data in
## content/endings/<name>.gd (the descriptor's "ending" names it) and played in
## the chapter's own world with its real pips (presentation/ending_player.gd).
## This file is the timeline only: no nodes, no clock, no randomness.
## compile() turns the steps into keyframes from where the pips stand when the
## scene starts; state(t) is a closed-form function of t, so the scene looks
## the same at any frame rate and a skip is state(duration).
##
## A scene file declares `const DATA := {...}`:
##   "cast":   {"holds": a carried item id (core/physical/carried_items.gd),
##             "fallback": a slot, "left", "live" (whose turn it is) or "me" (the pip this phone plays)}. The pip carrying it in the final snapshot
##             is "carrier" (else the fallback slot's pip), the other "other".
##   "origin": "pips" (the pips' midpoint) a world anchor name (a world's
##             ending_anchor(name), when it has one) or "level" (the level's own
##             zero: its data's cm over 100). Every point is metres [x, y, z]
##             from it.
##   "props":  {id: {"shape": box|sphere|cylinder|cone, "size": [x, y, z] for a
##             box, [radius, height] for the others, "color", "at", "shown"
##             (true), "alpha" (1), "glow" (0), "rot": degrees [x, y, z],
##             "scale" (1), "ride": a prop id it rides on (it keeps its "at"
##             offset from that prop wherever that prop goes, a "to" of its own moves it as if that prop stood where it started, and grows and shrinks with its scale, offset and size), "flicker":
##             {"amp", "rate"} makes its size breathe}}:
##             props built when the scene starts and freed when it ends, for
##             what the world does not stand itself. "shape": "item" with a
##             "style" (kit/pieces/carried_item.gd) and no size is the real
##             carried item's look ("bare": without who rides on it); while the scene plays, the world's own item
##             of the cast's "holds" is hidden, so the scene's stands in for it.
##   "hides":  names of what the level itself shows (a dressing prop's "anchor", or a world's own big thing), put away while
##             the scene plays because it brings its moving double in "props". A dressing prop with "stands_for": a prop's id is
##             put away so by every scene that has that prop.
##   A prop may be "standing": true: part of the set the level itself shows all the time
##             (content/dressing "ending_set", kit/ending_set.gd), so the scene never builds
##             it or fades it in; it is a "model" or a "dock" ({"shape": "dock", "size":
##             [length, width] m, "at": the deck's middle with its top at "at" y, "rot"}: a
##             short plank jetty on piles) and no step moves it.
##             A prop with "floats" (a kit/floats.gd kind name) sits on the water as that kind
##             does, a waterline foam round its hull (kit/waterline_foam.gd) that goes as
##             it goes under, and while it is "afloat" (true from the start with
##             {"afloat": true}, else set by a prop step's "afloat") it bobs by that kind's
##             bob and tilts by its "tilt" degrees, never a flat slide.
##   "hops":   [{"kind": "stone" or "log" (kit/stone_hops.gd TYPES), "spots": [{"prop":
##             a prop id (its place) or "at": a point, "radius": metres}, ...]}]: the
##             crossings a pip walks over in the scene, spots in order along each.
##             A pip drawn between two spots lifts in the same cute hop as it does
##             over the game's own stepping stones and logs (kit/stone_hops.gd,
##             laid on the body by presentation/ending_player.gd), whatever walks
##             it there: no second hop look, and no per-step arcs for stones.
##   "touches": [[who, what], ...]: who is meant to be in what (somebody in a boat, a gate that closes round a post), for the
##             check that nobody goes through anything (tests/film_clips.gd, which says what may be named). Changes nothing shown.
##   "strikes": {"ids": [the world's own items, goals, pads, lift stops and builds with an "id"], "up": metres, "at", "time": seconds}:
##             the crew flies them up out of the picture as the scene opens (a world with struck(), presentation/space_world.gd).
##             They are back in place when it ends.
##   "steps":  in order. Each starts at the cursor; only "wait" moves the
##             cursor on, so the steps between two waits run together.
##     wait:    {"time"}
##     move:    {"who", "to": a point, or "home" (with "by": metres from it), "time", "ease", "arc": metres of lift at the
##              middle, "carried": true moves the pip without walking}. Two pips moved over the same "time" keep apart
##              when each stays on its side of the other ("fallback": "left").
##     walk:    {"who", "to": a point, or "home" (where the pip stood when the
##              scene began, a world point, so a scene can end where the play
##              was), "via": [points] (optional), "speed": m/s (2.4, a pip's own
##              walking pace), "hop": metres, "stride": metres, "together": true}:
##              the pip walks, in its own walking animation, from wherever it
##              stands at that moment (a level's end, the last step's end) to the
##              point, round whatever stands in between (services/ending_way.gd),
##              waiting a moment where the other pip is just going by,
##              through the `via` points in order (a stair's foot, a gap),
##              taking as long as the distance takes. With a "hop" height it
##              goes in little hops instead (a whole hop every "stride", 0.5 m,
##              at 1.7 m/s): the cuter way in. The cursor moves on when it
##              arrives unless "together" is true (a pip walking while the scene
##              goes on). Use it for every entrance and exit, so a scene flows
##              out of the play and back into it, and nobody glides or jumps to
##              its marks.
##     face:    {"who", "toward": a role or a point}
##     pose:    {"who", "face": a spirit_look.gd expression, "for": seconds,
##              "rest": rest|doze|sit ("on": a prop of the level a pip can sit on, a
##              chair or a post, kit/story_bits.gd SEATS: it sits there facing the way
##              the seat does; on the ground without one), "hop": seconds, "wake", "bump", "cheer", "sparkle" (the
##              game's little sparkles round the pip for half a second; none under Reduce motion),
##              "hidden": true|false (a pip that has gone indoors, or comes out),
##              "fade": 0..1 over "time" ("ease"): the pip fades to that strength
##              through kit/fade.gd (into a dark doorway; never a pop),
##              "wobble": {"amp": radians, "rate": per second, "for"},
##              "bob": {"amp": metres, "rate": per second, "for"}}
##     camera:  {"at": a point, or "who": a role, "size": metres of view
##              height, "time", "ease", "orbit": degrees the view turns
##              round the point over the time (a slow circle; it stays turned),
##              "tilt": degrees the view comes down from the game's own, towards
##              level (to see in under a roof; it stays there till the next tilt)};
##              {"home": true, "time", "ease"} glides back to the game's own
##              view (where the camera stood when the scene began, unturned),
##              so the world comes back without a jump;
##              {"who": a role, "track": true, "size", "time", "ease"} glides to
##              that pip and keeps following it through its moves until the
##              next camera step;
##              {"frame": a list of roles or points, "margin": metres round
##              them (1), "time", "ease"} picks the centre and size that fit
##              them all on the screen it plays on, narrow or wide (a role is
##              its pip, feet to leaf, where it stands when the step begins)
##     shake:   {"amount": 1 is a big change's shake (kit/big_change.gd), "for":
##              seconds, at most its max_seconds, "hold": 0 to under 1, the share of the
##              time it stays at full strength before fading (a rumble that keeps
##              building beat on beat)}: a short sway of the view for
##              a splash or a slam. The Haptics and Reduce motion settings turn
##              it off, as they do a big change's
##     bars:    {"show": true or false, "time", "ease"}: letterbox bars slide in
##              or out (each 10% of the screen's height), for the film feel.
##              Every scene has them by default: they slide in at time 0 (0.7 s,
##              inout) and out over its last 0.8 s, unless the scene's top
##              level "bars" is false. The scene's own bars steps win: a show
##              true step replaces the slide-in, a show false step the slide-out
##     tint:    {"color": hex, "alpha": 0..1, "time", "ease"}: the screen washes
##              toward a colour (warm glow, cool fog, black to fade out)
##     sound:   {"cue": a fixed cue of services/sound_cues.gd, "variant"}; the
##              variant defaults to how often the scene already played the cue,
##              so repeats walk the cue's pitch span
##     prop:    {"id", "to", "time", "ease", "arc", "show", "alpha",
##              "follow": a role it rides on, over its head, or with a "hold" where that says on its body (turned by its "rot" from the
##              way the pip faces, and left so when it goes elsewhere), or a character's prop id: in its hands; "hold" [x, y, z] m from its feet, z ahead
##              ("" lets go; with a "time" it goes there over it, "arc" m high: so a thing changes hands), "spin": degrees a second,
##              "scale": a size to grow or shrink to (1 is as built; an item
##              prop, shape "item", keeps the size it is carried at and takes none),
##              "turn": degrees to turn to about its own origin over "time" (0 is
##              as built, so a door that opens by a turn shuts by turning back to
##              0, never short by a spin's drift),
##              "shiver": {"amp": metres, "rate": per second, "for": seconds}
##              shakes it on the spot, building to a peak and easing away
##              (a rocket rumbling on its pad; its riders shake with it),
##              "tilt": [x, z] degrees to lean to about its own origin over "time" (eased
##              like a turn; negative z leans toward +x), "sway": {"amp": degrees, "rate":
##              per second, "for": seconds, "peak": 0.05 to 0.95, where in the time it is
##              widest (0.8)} rocks it on the spot, "squash": the height factor to
##              press or stretch it to (1 as built; the width gives back, so the volume
##              stays), "bend": [x, y, z] metres a move bulges sideways at its middle, so
##              the path is a curve, "level": 0 to 1, the share of its height a model prop stands
##              at, from its own origin up (fluid in a glass drains to its floor, a gauge fills
##              from its floor; the width is kept, unlike a squash). A prop that tilts, sways or squashes takes its
##              riders with it (they lean, turn and squash round its origin)}
##     caption: {"text": a PlayerCopy line, "for"}
##     splash:  {"at": a point, "size": metres across the thing that fell in}: the burst
##              of drops, foam and rings where something drops into the water
##              (kit/splash_burst.gd); put the "sound" cue beside it
## Times are seconds. "ease" is "inout" (default), "in", "out", "linear",
## "back" (runs a little past and settles: a landing, a pop into place) or
## "bounce" (drops and bounces to rest: something let fall).
## More prop shapes: "ring" (size [radius]) is a goal's flat cream ring that
## glows lit by its alpha (a spot a pip stands on); "outline" (a "style") is
## that carried item's dotted outline lying flat (the pedestal's, for a spot
## that wants the item set there); "rope" ({"from": a point, or a prop's id with "hangs": the place on it, "to": a prop id,
## "length": metres}) is a rope from there to the prop, hanging slack while
## the prop is nearer than its length and drawn straight once it is not.
## Scenes that wait for the player (a one-button prompt, as the Falls' Jump)
## use marks, which are only names for moments:
##   mark:    {"id"} names the moment the cursor is at.
##   restore: {"id"} puts every pip, prop, the camera and the wash back as they
##            were at that mark, at once (a branch that begins where another did).
##   hold:    {"id", "window", "miss", "who": the role it asks of (carrier)}: the player stops
##            here, the scene's clock held, a one-button prompt up for `window` seconds. A tap plays on
##            from here; a window that runs out jumps to the mark named by
##            "miss", whose steps end in a `fail`.
##   stop:    the play ends here (the steps after it are branches played only
##            when jumped to), so a scene's end is its stop, not its last step.
##   fail:    when the clock reaches it the scene is over as a failure: the player
##            stops there and tells its flow (EndingPlayer.failed), which shows the
##            fell-in-the-water card; its Try again plays the scene from the start.
##            Nothing of a miss is recorded or sent.
## Shape "placed" is something the level itself stands, moved by the scene: "node" a named node of the dressing (the
## schoolhouse's "SchoolBell"; a painted part, kit/models.gd moving(), which the scenery fold always leaves whole, never a
## still() one, which it takes: tests/test_film_props.gd looks after every film), "talker" a character of the dressing's "talkers", or "item" a carried item where it lies (with "part": a named painted part inside that item). Its
## "at" is where it stands ([0, 0, 0] and left out), so a step's "to" is metres from there, and turns, tilts and sways go
## round its own origin. The scene's end puts it back, or leaves it as the scene did with "stays": true (a door that opened),
## or with "stays": "talk" only until the talk the film is shown in is over. "ball" is a ball of the level by id, "goal" what its set stands behind that goal's plate.
## A talker also takes "act" in a prop step: a mood or clip of its own ("walk", "surprised") for "for" seconds; a level node
## with an act() of its own takes it too (the story's stream).
##   say:     {"id"}: the talk file's line with "on": "scene:<id>" is said now (presentation/level_talk.gd); none, nothing.
## Shape "actor" is a character the scene brings in ({"character": "keeper", "at", "rot"}, kit/talker.gd), gone again at its end,
## or left in the level until the stage is built again with "stays": true. Its clip "does" is what it
## does while no step asks for anything, and there afterwards; one with "floats" sits on the water as a prop does, its foam
## cut round its "hull" parts alone when it names them;
## one that stands in the level already is "placed" with its "talker". Either is moved by:
##   actor:   {"id", "to": a point or "path": [points], "gait": walk|run|climb, "speed": m/s, "clip": a mood or clip it plays once
##            there "for" seconds, or "rests": true, stays in until its next step (sat down), "toward": what it turns to there (a role, a character's prop id or a point), "arrive": true fades
##            it in as it sets off, "leave": true fades it out as it gets there, "parts": {a part of its model: shown or not},
##            "together": true}. Its "steps": what it goes over (sound_cues.gd STEP_SURFACES), so its feet are heard. With an "arc", metres high, it hops there without turning, its clip going on. Points are metres from the scene's origin, like a pip's walk, and it sets off from wherever it is;
##            the cursor moves on when it gets there unless "together" is true. A climb goes straight up or down facing as it did.
##   hurrah:  {"who": a role, or "both", "item": a prop id, "for": 1.6, "face"}: the pip is glad with a hop and a small one
##            after it (presentation/spirit_visual.gd HURRAH), the item held up close over its head; one it doesn't carry yet
##            goes up there from where it is. The cursor stays, as for a pose.
##   lick:    {"who": a role, "for": 0.7}: the pip leans to what it faces and boops it once with the tip of its tongue (a longer one stays on it)
##            (presentation/spirit_visual.gd play_lick). The cursor stays, as for a pose.
##   talk:    {"id"}: the whole talk with that id is had here (presentation/level_talk.gd): the scene's clock stands still, and it goes
##            on once the talk is over or skipped, or at once when there is none or it was had before a missed jump. "keeps" as for talk_on.
##   talk_on: a picture of that talk is drawn by the scene itself, from the talk (or its last picture) to here: at the talk's
##            next picture with no kind of its own the clock runs on to here, and the talk goes on. Skipped, or with fewer
##            pictures than these, the scene plays on through all of it, so it always ends the same. "asked": true is a picture
##            only some answers come to: a talk that ends without it leaves out the steps since the picture before (without_asked()).
##            "keeps": true: the talk is told over the view this picture ends with, until its next one.
##   scene:   {"of": the name of another scene file, "from": a step of it, "until": a later one}: its steps from the first like
##            "from" up to the next like "until" (left out: to its end) go here as they are, with every prop of it that this
##            scene has none of by that id. For a scene that shares a stretch with one that must stay as it is (whole()).
## "film": true at the top makes it a short film for an opening or a picture inside a talk (presentation/ending_flow.gd play_film):
## it can always be skipped, starts from the camera's place and goes back there by itself, and must leave the pips where they were
## ("home", or "restore" a mark under a full tint). Inside a talk it starts and ends behind black, so it needs none of its own:
## its first camera and tint steps are there at once, and it stops where its last step leaves it.
## Shape "kit" is any prop of a dressing (kit/props.gd): {"shape": "kit", "spec": its row, with no "at", "at", "rot"}; it needs no
## "size". What lives in it goes on living (kit/snail.gd), and a prop step's "act" says what it does from
## then on, or for "for" seconds (kit/gull.gd DOINGS, "" for its own beats). "level" is the share of an "ink_steps" row that is printed so far, for somebody
## who leaves them as they walk. With "stays": true it, like any prop, is left in the level after the scene, until the stage is built again;
## with "stays": a role it is left on that pip's back at "on" [x, y, z] from its feet, turned by "rot", and goes along with it (with "hung": degrees, "on" and "rot" count as if the pip faced that way, and it keeps to that side however the pip turns); "talk" for a
## kit prop or an item too.
## Shape "cloud" (size [radius], "count" puffs, "spread": [x, y, z] half-sizes of
## the box they scatter in): soft round puffs that always face the camera, in
## "color" (additive when it has a "glow", for a flame). One prop: alpha, scale
## and moves take the whole cloud, so a patch of fog lifts off a hill, smoke
## billows out of a pad and a flame flickers under a rocket from data alone.
## Shape "motes" (kit/motes.gd has every key): a few soft sprites that loop as a pure function of the
## scene's clock, no steps needed: bubbles climbing in a sight glass, puffs of smoke rising off a lid, blobs
## of fluid sliding along a hose to the coupling. The prop's alpha is the gate, so a prop step fades a
## stream or a fizz in and out; "level" (from the spec or a prop step) is how high a rising mote climbs;
## "color", "glow" (additive) and "ride" are a cloud's.
## A prop of shape "paper" is a picture cut out of paper (kit/paper_art.gd): {"shape": "paper", "part": name, "color": hex,
## "across" (a second one slotted through it), "scale", "at", "rot"}; it needs no "size", and turns, tilts and squashes as a model does.
## A prop of shape "shadow" is a pip's own outline, hat and all, flat and in one colour: {"shape": "shadow", "of": a role, "color": hex,
## "turn": degrees it shows itself from (0 its face), "at", "shown", "scale"}.
## A box, sphere, cylinder or cone with "flat": true is its colour exactly, no light on it: a silhouette set reads as one tone.
## A prop with "hand": {"part": a character's arm, "at": the arm's end in its own space} is at that arm's end, however it moves,
## while it follows that character.
## A prop with "on": a role is worn by that pip and moves with its body, "at" and "rot" from the pip's feet; steps leave it be.
## A prop of shape "model" is a part of a Blender model (kit/models.gd):
##   {"shape": "model", "model": res path, "part": name, "colors": {slot: hex},
##    "scale": 1, "at", "rot", "alpha", "glow" (0), "glow_color": hex}; it needs no "size".
##   "voice": a character who isn't there speaks out of it (kit/voice_box.gd), at "mouth" (its own space, going its +z).
##   A "glow" lights the whole part in "glow_color" at that strength (a lantern, a lit ring).
const SoundCues = preload("res://services/sound_cues.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const SpiritIdle = preload("res://presentation/spirit_idle.gd")
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const BigChange = preload("res://presentation/kit/big_change.gd")
const StoneHops = preload("res://presentation/kit/stone_hops.gd")
const Floats = preload("res://presentation/kit/floats.gd")
const Motes = preload("res://presentation/kit/motes.gd")
const Way = preload("res://services/ending_way.gd")

const ROLES := ["carrier", "other"]
const SHAPES := ["box", "sphere", "cylinder", "cone", "item", "model", "paper", "ring", "outline", "rope", "cloud", "dock", "motes", "placed", "actor", "kit", "shadow"]
## What a "placed" prop may name: exactly one of them.
const PLACED := ["node", "talker", "item", "ball", "goal"]
const EASES := Motion.EASES
const STEPS := ["wait", "move", "walk", "face", "pose", "camera", "sound", "prop", "caption", "splash", "bars", "tint", "shake", "mark", "restore", "hold", "stop", "fail", "say", "actor", "hurrah", "lick", "talk", "talk_on"]
## How a character goes: its clips (the first its model has) and its pace, m/s. It turns to each leg over TURN_TIME and fades
## in or out over ARRIVE (seconds).
const GAITS := {"walk": {"clips": ["walk"], "speed": 1.1}, "run": {"clips": ["run", "scuttle", "walk"], "speed": 2.4}, "climb": {"clips": ["climb", "walk"], "speed": 0.8}}
## The seconds between two of its footfalls as they are heard, at any pace: a small pitter-patter.
const FOOTFALLS := {"walk": 0.25, "run": 0.15, "climb": 0.22}
const TURN_TIME := 0.25
const ARRIVE := 0.45
## Where a character holds what it carries (its feet the origin, z ahead).
const HOLD := [0.0, 0.42, 0.24]
## A hurrah's length when the step names none, and how long its item takes up over its head.
const HURRAH_SECONDS := 1.6
const HURRAH_LIFT := 0.25
## How long the level's own item takes from where it lies to who has it as a scene starts, how high it goes on the way, and how
## far off (m) it has to lie.
const PICKS_UP := 0.5
const PICKS_UP_ARC := 0.2
const PICKS_UP_FROM := 0.4
const LICK_SECONDS := 0.7
## What comes after a talk starts this much later, so nothing of it shows before the talk.
const TALK_GAP := 0.01
## A film's way back to the camera's own place, when it has no step for it.
const FILM_BACK := 0.9
## The default letterbox bars (see the format above): the slide-in and the slide-out.
const BARS_IN := 0.7
const BARS_OUT := 0.8
## A pip's walking pace in a scene (presentation/spirit_visual.gd WALK_SPEED), m/s.
const WALK_SPEED := 2.4
## A walk that hops (its "hop" height): the pace, and the stride of each hop (m/s, m).
const HOP_WALK_SPEED := 1.7
## How far apart two pips pass each other (m), and the longest one waits for the other to be by (s).
const SIDE_BY_SIDE := 0.62
const LETS_BY := 2.4
const HOP_STRIDE := 0.5
## A prop riding on a pip sits this high over the pip's feet (its carried seed's height).
const FOLLOW_LIFT := 1.06
## A framed camera's margin round what it frames when the step names none, and
## the least view height it ever picks (metres).
const FRAME_MARGIN := 1.0
const FRAME_LEAST := 1.0
## The most a shake may be, as times a big change's.
const SHAKE_MOST := 4.0
## How long a scene may last at most (seconds). A test-time rule only
## (tests/test_ending_reach.gd sweeps every finishing place); a scene is compiled
## from where the pips really finished at runtime and never refused for its length.
const LONGEST := 60.0

## `data` without the stretches that are only drawn when asked for, from its `picture`th talk_on (from 0) to the next talk; {}
## when there are none.
static func without_asked(data: Dictionary, picture: int) -> Dictionary:
	var kept: Array = []
	var from := 0
	var seen := 0
	for index: int in data.steps.size():
		var step: Dictionary = data.steps[index]
		if step.do not in ["talk", "talk_on"]: continue
		if step.do == "talk" and seen > picture: break
		if step.do == "talk_on":
			if seen < picture or not bool(step.get("asked", false)): kept.append_array(data.steps.slice(from, index + 1))
			seen += 1
		else: kept.append_array(data.steps.slice(from, index + 1))
		from = index + 1
	kept.append_array(data.steps.slice(from))
	if kept.size() == data.steps.size(): return {}
	var made := data.duplicate()
	made.steps = kept
	return made

## `data` with the stretches it takes from other scenes ("scene" steps) in it, or itself when it takes none; "missing" names
## one that isn't there.
static func whole(data: Dictionary) -> Dictionary:
	var steps: Variant = data.get("steps")
	if not steps is Array or not steps.any(func(step: Variant) -> bool: return step is Dictionary and step.get("do") == "scene"): return data
	var made := data.duplicate()
	made.steps = []
	made.props = data.get("props", {}).duplicate()
	for step: Variant in steps:
		if not step is Dictionary or step.get("do") != "scene":
			made.steps.append(step)
			continue
		var path := "res://content/endings/%s.gd" % step.get("of", "")
		var other: Dictionary = LazyScripts.fetch(path).DATA if ResourceLoader.exists(path) else {}
		var from: int = other.get("steps", []).find(step.get("from"))
		var until: int = other.steps.find(step.until, from) if step.has("until") and from >= 0 else other.get("steps", []).size()
		if from < 0 or until < 0:
			made.missing = step
			continue
		# "without": props of the other scene this one has no use for, and the steps that are theirs.
		var without: Array = step.get("without", [])
		made.steps += other.steps.slice(from, until).filter(func(each: Dictionary) -> bool: return str(each.get("id", "")) not in without)
		var theirs: Dictionary = other.props.duplicate()
		for id: String in without: theirs.erase(id)
		made.props.merge(theirs)
	return made

## "" when `data` is a scene this player can play, else what is wrong with it
## (its shape only: its length is never a runtime question, see LONGEST).
static func check(data: Dictionary) -> String:
	data = whole(data)
	if data.has("missing"): return "no such stretch of a scene: %s" % [data.missing]
	var cast: Variant = data.get("cast", {})
	if not cast is Dictionary or str(cast.get("fallback", "")) not in ["p0", "p1", "left", "live", "friend", "me"]: return "cast needs a fallback slot"
	var props: Variant = data.get("props", {})
	if not props is Dictionary: return "props must be a dictionary"
	for id: String in props:
		var prop: Variant = props[id]
		if not prop is Dictionary or str(prop.get("shape", "")) not in SHAPES: return "prop %s needs a shape" % id
		if not _point(prop.get("at", [0, 0, 0])) is Vector3: return "prop %s needs a point" % id
		if prop.shape == "item" and prop.has("scale"): return "an item keeps the size it is carried at (prop %s)" % id
		if prop.shape == "dock" and not bool(prop.get("standing", false)): return "a dock is a standing prop (prop %s)" % id
		if bool(prop.get("standing", false)) and prop.shape not in ["model", "dock"]: return "a standing prop is a model or a dock (prop %s)" % id
		# (with "stays": a role, "on" is instead the place on that pip it is left at)
		if prop.has("hand") and not (prop.hand is Dictionary and not str(prop.hand.get("part", "")).is_empty() and _point(prop.hand.get("at")) is Vector3): return "prop %s has a hand with no part and place" % id
		if prop.get("on") is String and str(prop.on) not in ROLES and not (_is_actor(props.get(str(prop.on), {})) and not str(prop.get("part", "")).is_empty()): return "prop %s is worn by a role, or a part of a character" % id
		if prop.has("floats") and not Floats.KINDS.has(str(prop.floats)): return "prop %s floats as an unknown kind" % id
		if prop.shape == "model":
			if prop.has("voice") and (str(prop.voice).is_empty() or not _point(prop.get("mouth")) is Vector3): return "prop %s has a voice with no mouth" % id
			if not ResourceLoader.exists(str(prop.get("model", ""))) or str(prop.get("part", "")).is_empty() or not prop.get("colors", {}) is Dictionary: return "model prop %s needs a model, a part and colours" % id
			continue
		if prop.shape == "placed":
			if PLACED.filter(func(key: String) -> bool: return not str(prop.get(key, "")).is_empty()).size() != 1: return "placed prop %s names one node, talker, item, ball or goal" % id
		elif prop.shape == "shadow":
			if str(prop.get("of", "")) not in ROLES: return "shadow prop %s is of a role" % id
		elif prop.shape == "actor":
			if not ResourceLoader.exists("res://assets/characters/%s.glb" % str(prop.get("character", ""))): return "actor prop %s needs a character" % id
		elif prop.shape == "kit":
			if not prop.get("spec") is Dictionary or str(prop.spec.get("kind", "")).is_empty() or prop.spec.has("at"): return "kit prop %s needs a row with a kind and no place" % id
		elif prop.shape == "paper":
			if str(prop.get("part", "")).is_empty(): return "paper prop %s needs a part" % id
		elif prop.shape in ["item", "outline"]:
			if str(prop.get("style", "")).is_empty(): return "%s prop %s needs a style" % [prop.shape, id]
		elif prop.shape == "rope":
			if not (_point(prop.get("from")) is Vector3 or props.has(prop.get("from"))) or not props.has(str(prop.get("to", ""))) or float(prop.get("length", 0.0)) <= 0.0: return "rope prop %s needs from, a to prop and a length" % id
		elif prop.shape == "motes":
			var bad := Motes.problem(prop)
			if not bad.is_empty(): return "prop %s: %s" % [id, bad]
		elif prop.shape in ["ring", "cloud"]:
			if not prop.get("size") is Array or (prop.size as Array).is_empty(): return "%s prop %s needs a size" % [prop.shape, id]
			if prop.shape == "cloud" and (int(prop.get("count", 1)) < 1 or not (prop.get("spread", [0, 0, 0]) is Array and (prop.get("spread", [0, 0, 0]) as Array).size() == 3)): return "cloud prop %s needs a count and a spread" % id
		elif not prop.get("size") is Array or (prop.size as Array).size() != (3 if prop.shape == "box" else 2): return "prop %s has the wrong size" % id
	for id: String in props:
		if props[id].has("ride") and (not props.has(str(props[id].ride)) or str(props[id].ride) == id): return "prop %s rides on a prop that is not there" % id
	# Every ride chain must end at a prop that rides nothing: prop_position follows the chain recursively.
	for id: String in props:
		var seen: Array = [id]
		var up := str(props[id].get("ride", ""))
		while not up.is_empty():
			if up in seen: return "props ride each other in a loop"
			seen.append(up)
			up = str(props[up].get("ride", ""))
	for touch: Variant in data.get("touches", []):
		if not touch is Array or touch.size() != 2 or not touch.all(func(named: Variant) -> bool: return named is String and not named.is_empty()): return "a touch names who and what"
	var hops: Variant = data.get("hops", [])
	if not hops is Array: return "hops must be a list"
	for row: Variant in hops:
		if not row is Dictionary or str(row.get("kind", "")) not in StoneHops.TYPES or not row.get("spots") is Array or (row.spots as Array).size() < 2: return "a hop row needs a kind and two or more spots"
		for spot: Variant in row.spots:
			if not spot is Dictionary or not (_point(spot.get("at")) is Vector3 or props.has(str(spot.get("prop", "")))): return "a hop spot needs a point or a prop"
	var steps: Variant = data.get("steps", [])
	if not steps is Array or (steps as Array).is_empty(): return "a scene needs steps"
	for index in range((steps as Array).size()):
		var problem := _check_step(steps[index], props)
		if not problem.is_empty(): return "step %d: %s" % [index, problem]
	var asks: Array = steps.map(func(step: Dictionary) -> String: return str(step.do))
	if "talk_on" in asks and (not "talk" in asks or asks.find("talk_on") < asks.find("talk")): return "a talk_on comes after its talk"
	var marks := {}
	for step: Variant in steps:
		if step is Dictionary and str(step.get("do", "")) == "mark": marks[str(step.get("id", ""))] = true
	for step: Variant in steps:
		if not step is Dictionary: continue
		var kind := str(step.get("do", ""))
		if kind == "restore" and not marks.has(str(step.get("id", ""))): return "restore names a mark that is not there"
		if kind == "hold" and not marks.has(str(step.get("miss", ""))): return "a hold needs a miss mark"
	var compiled := compile(data, {"carrier": Vector3.ZERO, "other": Vector3.RIGHT, "origin": Vector3.ZERO, "camera": Vector3.ZERO, "camera_size": 10.0})
	if float(compiled.duration) <= 0.0: return "a scene lasts a moment at least"
	return _check_film(compiled, data.get("perch", {})) if bool(data.get("film", false)) else ""

## A film hands the game back as it was: the pips where they stood (but one it has "perch"ed, until the talk is over), whole,
## and nothing over the screen.
static func _check_film(compiled: Dictionary, perch: Dictionary) -> String:
	if not compiled.fails.is_empty() or float(compiled.stop) >= 0.0: return "a film has no stop and no fail"
	var last := state(compiled, float(compiled.duration))
	for role: String in ROLES:
		if (not perch.has(role) and not (last.actors[role].position as Vector3).is_equal_approx(compiled.actors[role].start)) or bool(last.actors[role].hidden) or float(last.actors[role].alpha) < 1.0: return "a film ends with both pips where they began"
	if float(last.screen.tint_alpha) > 0.0: return "a film ends with a clear screen"
	return ""

static func _check_step(step: Variant, props: Dictionary) -> String:
	if not step is Dictionary or str(step.get("do", "")) not in STEPS: return "unknown step"
	if float(step.get("time", 0.0)) < 0.0 or float(step.get("for", 0.0)) < 0.0: return "times are never negative"
	if str(step.get("ease", "inout")) not in EASES: return "unknown ease"
	if step.has("who") and str(step.who) not in ROLES and str(step.do) != "hurrah": return "unknown role %s" % step.who
	match str(step.do):
		"move":
			if not step.has("who") or not (_point(step.get("to")) is Vector3 or str(step.get("to", "")) == "home"): return "a move needs who and to (a point, or home)"
			if step.has("by") and not (str(step.to) == "home" and _point(step.by) is Vector3): return "a move's by is metres from home"
		"walk":
			if not step.has("who") or not (_point(step.get("to")) is Vector3 or str(step.get("to", "")) == "home"): return "a walk needs who and to (a point, or home)"
			if float(step.get("speed", WALK_SPEED)) <= 0.0 or float(step.get("hop", 0.0)) < 0.0 or float(step.get("stride", HOP_STRIDE)) <= 0.0: return "a walk's speed and stride are above zero, its hop is not negative"
			if step.has("via"):
				if not step.via is Array: return "a walk's via is a list of points"
				for stop: Variant in step.via:
					if not _point(stop) is Vector3: return "a walk's via is a list of points"
		"face":
			if not step.has("who") or not (str(step.get("toward", "")) in ROLES or _point(step.get("toward")) is Vector3): return "a face needs who and toward"
		"pose":
			if not step.has("who"): return "a pose needs who"
			if step.has("face") and not SpiritLook.has(StringName(str(step.face))): return "unknown face %s" % step.face
			if step.has("rest") and not SpiritIdle.has_pose(StringName(str(step.rest))): return "unknown rest %s" % step.rest
			if step.has("on") and (str(step.get("rest", "")) != "sit" or str(props.get(str(step.on), {}).get("shape", "")) != "placed"): return "a pose sits on a placed prop"
			if step.has("fade") and (float(step.fade) < 0.0 or float(step.fade) > 1.0): return "a pose's fade is from 0 to 1"
		"camera":
			if bool(step.get("home", false)): return ""
			if step.has("frame"):
				if step.has("who") or step.has("at") or step.has("size") or step.has("track"): return "a frame works out its own place and size"
				if not step.frame is Array or (step.frame as Array).is_empty(): return "a frame needs roles or points"
				for item: Variant in step.frame:
					if not (str(item) in ROLES or _point(item) is Vector3): return "a frame takes roles or points"
				if float(step.get("margin", FRAME_MARGIN)) < 0.0: return "a frame's margin is never negative"
				return ""
			if step.has("track") and (not step.track is bool or (step.track and not step.has("who"))): return "a track needs who and track true"
			if not (step.has("who") or _point(step.get("at")) is Vector3) or float(step.get("size", 0.0)) <= 0.0: return "a camera needs a place and a size"
		"sound":
			if not SoundCues.is_fixed(str(step.get("cue", ""))): return "sound %s is not a fixed cue" % step.get("cue", "")
		"prop":
			if not props.has(str(step.get("id", ""))): return "unknown prop %s" % step.get("id", "")
			if step.has("to") and not _point(step.to) is Vector3: return "a prop's to is a point"
			if step.has("follow") and str(step.follow) not in ROLES + [""] and not _is_actor(props.get(str(step.follow), {})): return "unknown follow %s" % step.follow
			if step.has("hold") and not _point(step.hold) is Vector3: return "a prop's hold is a point"
			if step.has("bend") and not _point(step.bend) is Vector3: return "a prop's bend is a point"
			if step.has("tilt") and not (step.tilt is Array and (step.tilt as Array).size() == 2): return "a prop's tilt is [x, z] degrees"
			if step.has("squash") and float(step.squash) <= 0.0: return "a prop's squash is above zero"
			if step.has("level") and (float(step.level) < 0.0 or float(step.level) > 1.0): return "a prop's level is from 0 to 1"
			for kind: String in ["shiver", "sway"]:
				if step.has(kind) and not step[kind] is Dictionary: return "a prop's %s is a dictionary" % kind
			if step.has("scale") and float(step.scale) < 0.0: return "a prop's scale is never negative"
			if bool(props[str(step.id)].get("standing", false)): return "a standing prop is the level's, no step moves it"
			if step.has("act") and not _is_actor(props[str(step.id)]) and not props[str(step.id)].has("node") and str(props[str(step.id)].shape) != "kit": return "only a character, a node or a kit prop acts"
			if step.has("afloat") and not props[str(step.id)].has("floats"): return "only a floating prop is afloat"
			if step.has("scale") and str(props[str(step.id)].shape) == "item": return "an item keeps the size it is carried at"
		"actor":
			if not _is_actor(props.get(str(step.get("id", "")), {})): return "an actor step needs the prop of a character"
			if str(step.get("gait", "walk")) not in GAITS: return "unknown gait %s" % step.gait
			if float(step.get("speed", 1.0)) <= 0.0: return "an actor's speed is above zero"
			for stop: Variant in _path(step):
				if not _point(stop) is Vector3: return "an actor's path is a list of points"
			if step.has("toward") and not (str(step.toward) in ROLES or _is_actor(props.get(str(step.toward), {})) or _point(step.toward) is Vector3): return "an actor turns toward a role, a character or a point"
			if step.has("parts") and not step.parts is Dictionary: return "an actor's parts are a dictionary"
			if step.has("steps") and not SoundCues.STEP_SURFACES.has(str(step.steps)): return "unknown ground %s" % step.steps
		"hurrah":
			if str(step.get("who", "")) not in ROLES + ["both"]: return "a hurrah needs who"
			if step.has("item") and (not props.has(str(step.item)) or str(step.who) == "both"): return "a hurrah's item is a prop, held by one pip"
			if step.has("face") and not SpiritLook.has(StringName(str(step.face))): return "unknown face %s" % step.face
		"lick":
			if str(step.get("who", "")) not in ROLES: return "a lick needs who"
		"mark", "restore", "say", "talk":
			if str(step.get("id", "")).is_empty(): return "%s needs an id" % step.do
		"hold":
			if str(step.get("id", "")).is_empty() or float(step.get("window", 0.0)) <= 0.0: return "a hold needs an id and a window"
		"splash":
			if not _point(step.get("at")) is Vector3 or float(step.get("size", 0.0)) <= 0.0: return "a splash needs a point and a size"
		"caption":
			if str(step.get("text", "")).is_empty() or float(step.get("for", 0.0)) <= 0.0: return "a caption needs text and for"
		"bars":
			if not step.get("show") is bool: return "bars need show true or false"
		"tint":
			if not Color.html_is_valid(str(step.get("color", ""))) or float(step.get("alpha", -1.0)) < 0.0 or float(step.get("alpha", 0.0)) > 1.0: return "a tint needs a colour and an alpha from 0 to 1"
		"shake":
			var amount := float(step.get("amount", 1.0))
			var length := float(step.get("for", 0.0))
			if amount <= 0.0 or amount > SHAKE_MOST or length <= 0.0 or length > float(BigChange.SHAKE.max_seconds): return "a shake needs an amount up to %d and for up to %.1f s" % [int(SHAKE_MOST), float(BigChange.SHAKE.max_seconds)]
	return ""

## Whether a prop is a character: brought in ("actor") or the level's own ("placed" with its "talker").
static func _is_actor(spec: Dictionary) -> bool:
	return str(spec.get("shape", "")) == "actor" or spec.has("talker")

static func _path(step: Dictionary) -> Array:
	if step.has("to"): return [step.to]
	return step.path if step.get("path") is Array else []

## The scene's hop rows ("hops") as kit/stone_hops.gd takes them, in the
## world's space with `origin` the scene's origin.
static func hop_rows(data: Dictionary, origin: Vector3) -> Array:
	var rows: Array = []
	for row: Dictionary in data.get("hops", []):
		var spots: Array = []
		for spot: Dictionary in row.spots:
			var place: Vector3 = origin + (_point(spot.at) if spot.has("at") else _point(data.props[str(spot.prop)].get("at", [0, 0, 0])))
			spots.append({"at": Vector2(place.x, place.z), "radius": float(spot.get("radius", 0.0))})
		rows.append({"kind": str(row.kind), "spots": spots})
	return rows

## The slot each role plays: {"carrier": slot, "other": slot}. The carrier
## carries the cast's item in `snapshot` (a journey snapshot's
## players[slot].carrying, rules 20), else it is the fallback slot; "fallback": "left" is
## whichever pip stands further left (smaller x, then z, a tie p0), for a scene that sends one each way; "friend" is the pip that is
## not this phone's (presentation/ending_flow.gd play_film):
## pips that keep their side all through never walk through each other.
static func cast(data: Dictionary, snapshot: Dictionary) -> Dictionary:
	var spec: Dictionary = data.get("cast", {})
	var carrier := str(spec.get("fallback", "p0"))
	var players: Variant = snapshot.get("players", {})
	if carrier == "friend": carrier = "p1"
	if carrier == "me": carrier = str(snapshot.get("me", "p0"))
	if carrier == "live": carrier = str(snapshot.get("active_slot", "p0"))
	if carrier == "left": carrier = "p1" if players is Dictionary and _place(players.get("p1")) < _place(players.get("p0")) else "p0"
	for slot: String in ["p0", "p1"]:
		var player: Variant = players.get(slot, {}) if players is Dictionary else {}
		if player is Dictionary and not str(spec.get("holds", "")).is_empty() and str(player.get("carrying", "")) == str(spec.get("holds", "")): carrier = slot
	return {"carrier": carrier, "other": "p1" if carrier == "p0" else "p0"}

## Where a snapshot's player stands, (x, z), for telling which is on the left.
static func _place(player: Variant) -> Vector2:
	return Vector2(float(player.get("x", 0)), float(player.get("z", 0))) if player is Dictionary else Vector2.ZERO

## The scene as keyframes. `at`: where things stand when it starts, in the
## world's own space: "carrier" and "other" (the pips), "origin" (the scene's
## origin), "camera" (the point the camera looks at), "camera_size" and
## "aspect" (the view's width over its height; 16:9 when not given) and
## "view" (where the camera stands from what it looks at; the game's own
## ViewFit.CAMERA_FROM when not given: a frame fits points as that angle sees them) and
## "lead" (seconds before the first step, 0 when not given: the player's, while the
## bridges the pips cross are pulled taut, with the bridge cue at 0) and
## "stands" ({prop id: {"at", "yaw"}}: where the level's own characters stand, radians; "seat" {"at", "radius"} for
## one a pip can sit on, "at" its top), "rests" ({role: {"rest", "on"}}: how a pip an earlier film left sitting rests) and
## "way" (services/ending_way.gd: what a walk goes round; straight when not given) with "bodies" ({a character's prop id: how far
## its body reaches}) and "lies" ({prop id: where the level has the item the scene goes on with}: the pip that has it from the
## start gets it from there).
static func compile(data: Dictionary, at: Dictionary) -> Dictionary:
	data = whole(data)
	var origin: Vector3 = at.origin
	var actors := {}
	for role: String in ROLES:
		actors[role] = {"start": at[role], "moves": [], "faces": [], "rests": [{"at": -INF, "rest": at.rests[role].rest, "on": at.rests[role].on}] if at.get("rests", {}).has(role) else [], "wobbles": [], "bobs": [], "facings": [], "hides": [], "alphas": [], "hurrahs": [], "licks": []}
	var camera := {"start": at.camera, "moves": [], "start_size": float(at.camera_size), "sizes": [], "orbits": [], "tilts": [], "shakes": []}
	var aspect := float(at.get("aspect", ViewFit.BASE.x / ViewFit.BASE.y))
	var view: Vector3 = at.get("view", ViewFit.CAMERA_FROM)
	var screen := {"bars": [], "tints": [], "tint_colors": []}
	var props := {}
	for id: String in data.get("props", {}):
		var spec: Dictionary = data.props[id]
		var flicker: Dictionary = spec.get("flicker", {})
		props[id] = {"start": origin + _point(spec.get("at", [0, 0, 0])), "moves": [], "start_alpha": float(spec.get("alpha", 1.0)), "alphas": [],
			"shows": [[-1.0, bool(spec.get("shown", true))]], "posed": false, "rot": _euler(spec.get("rot", [0, 0, 0])), "spins": [], "turns": [], "tilts": [], "sways": [], "squashes": [], "levels": [], "start_level": float(spec.get("level", 1.0)), "start_scale": float(spec.get("scale", 1.0)), "scales": [],
			"ride": str(spec.get("ride", "")), "acts": [], "parts": [], "shivers": [], "afloats": [[-1.0, bool(spec.get("afloat", false))]], "flicker": Vector2(float(flicker.get("amp", 0.0)), float(flicker.get("rate", 1.0)))}
		var stands: Dictionary = at.get("stands", {}).get(id, {})
		props[id].stand = stands.get("at", props[id].start)
		props[id].stand_yaw = float(stands.get("yaw", props[id].rot.y))
	var compiled := {"actors": actors, "camera": camera, "props": props, "screen": screen, "events": [], "captions": [], "duration": 0.0,
		"marks": {}, "holds": [], "talks": [], "talk_ons": [], "keeps": [], "fails": [], "stop": -1.0}
	# A rider keeps its offset from the prop it rides on.
	for id: String in props:
		if not str(props[id].ride).is_empty(): props[id].ride_offset = props[id].start - props[str(props[id].ride)].start
	# A scene may begin after a lead ("lead" in `at`: the player's, while the bridges its pips cross are pulled taut): nothing moves before it.
	var lead := maxf(float(at.get("lead", 0.0)), 0.0)
	var cursor := lead
	var ends := lead
	var film := bool(data.get("film", false))
	# It starts and ends behind black ("unseen" in `at`): the view and the wash it starts with are there at once, and nothing goes back.
	var unseen := film and bool(at.get("unseen", false))
	if lead > 0.0: compiled.events.append({"at": 0.0, "kind": "sound", "cue": "bridge_opened", "variant": 0})
	var bars_default := _default_bars(data)
	if bars_default.opens: _append(screen.bars, {"at": lead, "time": BARS_IN, "ease": "inout", "arc": 0.0, "to": 1.0}, 0.0)
	for step: Dictionary in data.get("steps", []):
		var time := float(step.get("time", 0.0))
		if unseen and cursor <= lead and str(step.get("do", "")) in ["camera", "tint"]: time = 0.0
		var ease := str(step.get("ease", "inout"))
		match str(step.get("do", "")):
			"wait":
				cursor += time
			"move":
				var actor: Dictionary = actors[step.who]
				_off_seat(actor, cursor)
				var target: Vector3 = actor.start + _point(step.get("by", [0, 0, 0])) if str(step.to) == "home" else origin + _point(step.to)
				_append(actor.moves, {"at": cursor, "time": time, "ease": ease, "arc": float(step.get("arc", 0.0)), "to": target, "carried": bool(step.get("carried", false))},
					position_of(compiled, str(step.who), cursor))
			"walk":
				var actor: Dictionary = actors[step.who]
				_off_seat(actor, cursor)
				var hop := float(step.get("hop", 0.0))
				var pace := float(step.get("speed", HOP_WALK_SPEED if hop > 0.0 else WALK_SPEED))
				var place: Vector3 = position_of(compiled, str(step.who), cursor)
				var stops: Array = []
				for stop: Variant in step.get("via", []): stops.append(origin + _point(stop))
				stops.append(actor.start if str(step.to) == "home" else origin + _point(step.to))
				stops = _by_way(compiled, at, str(step.who), place, stops, cursor)
				var spent := _lets_by(compiled, at, str(step.who), place, stops, pace, cursor)
				for stop: Vector3 in stops:
					var leg := place.distance_to(stop) / pace
					if hop <= 0.0:
						_append(actor.moves, {"at": cursor + spent, "time": leg, "ease": "linear", "arc": 0.0, "to": stop, "carried": false}, place)
					else:
						# Little hops all the way: whole strides, each a hop in the pip's own hop animation.
						var count := maxi(1, roundi(place.distance_to(stop) / float(step.get("stride", HOP_STRIDE))))
						for index in range(count):
							var when := cursor + spent + leg * float(index) / count
							_append(actor.moves, {"at": when, "time": leg / count, "ease": "linear", "arc": hop, "to": place.lerp(stop, float(index + 1) / count), "carried": true, "walk": true}, place.lerp(stop, float(index) / count))
							compiled.events.append({"at": when, "kind": "hop", "who": str(step.who), "time": leg / count})
					spent += leg
					place = stop
				ends = maxf(ends, cursor + spent)
				if not bool(step.get("together", false)): cursor += spent
			"face":
				var toward: Variant = step.toward
				actors[step.who].facings.append({"at": cursor, "toward": toward if str(toward) in ROLES else origin + _point(toward)})
			"pose":
				var actor: Dictionary = actors[step.who]
				if step.has("face"): actor.faces.append({"at": cursor, "until": cursor + float(step.get("for", 1.0)), "face": StringName(str(step.face))})
				if step.has("rest"):
					var seat: Dictionary = at.get("stands", {}).get(str(step.get("on", "")), {})
					actor.rests.append({"at": cursor, "rest": StringName(str(step.rest)), "on": seat.get("seat", {})})
					if not seat.is_empty():
						# Its feet's own spot is the floor under the seat; the pose lifts it onto it.
						_append(actor.moves, {"at": cursor, "time": 0.0, "ease": ease, "arc": 0.0, "to": seat.at, "carried": true}, position_of(compiled, str(step.who), cursor))
						actor.facings.append({"at": cursor, "toward": (seat.at as Vector3) + Vector3(sin(float(seat.yaw)), 0.0, cos(float(seat.yaw))) * 10.0})
				for wave: String in ["wobble", "bob"]:
					if step.has(wave): actor[wave + "s"].append({"at": cursor, "until": cursor + float(step[wave].get("for", 1.0)), "amp": float(step[wave].get("amp", 0.0)), "rate": float(step[wave].get("rate", 1.0))})
				if step.has("hidden"): actor.hides.append({"at": cursor, "hidden": bool(step.hidden)})
				if step.has("fade"): _append(actor.alphas, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": float(step.fade)}, _track(actor.alphas, 1.0, cursor))
				for kind: String in ["hop", "wake", "bump", "cheer", "sparkle"]:
					if step.has(kind): compiled.events.append({"at": cursor, "kind": kind, "who": str(step.who), "time": float(step[kind]) if kind == "hop" else 0.0})
			"camera":
				var home := bool(step.get("home", false))
				if step.has("orbit") or home:
					var turned: float = _track(camera.orbits, 0.0, cursor)
					_append(camera.orbits, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": 0.0 if home else turned + float(step.orbit)}, turned)
				if step.has("tilt") or home:
					_append(camera.tilts, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": 0.0 if home else float(step.tilt)}, _track(camera.tilts, 0.0, cursor))
				var move := {"at": cursor, "time": time, "ease": ease, "arc": 0.0}
				var size: float = float(camera.start_size) if home else float(step.get("size", 0.0))
				if home: move.to = camera.start
				elif step.has("frame"):
					var points: Array = []
					for item: Variant in step.frame:
						if str(item) in ROLES: points.append_array([position_of(compiled, str(item), cursor), position_of(compiled, str(item), cursor) + Vector3.UP * FOLLOW_LIFT])
						else: points.append(origin + _point(item))
					var fitted := frame(points, float(step.get("margin", FRAME_MARGIN)), _track(camera.orbits, 0.0, cursor + time), aspect, view_from(view, 0.0, _track(camera.tilts, 0.0, cursor + time)))
					move.to = fitted.center
					size = fitted.size
				elif bool(step.get("track", false)):
					move.to = Vector3.ZERO
					move.track = str(step.who)
				else: move.to = position_of(compiled, str(step.who), cursor) if step.has("who") else origin + _point(step.at)
				_append(camera.moves, move, camera_center(compiled, cursor))
				_append(camera.sizes, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": size}, _track(camera.sizes, camera.start_size, cursor))
			"shake":
				var length := minf(float(step["for"]), float(BigChange.SHAKE.max_seconds))
				camera.shakes.append({"at": cursor, "for": length, "amount": float(step.get("amount", 1.0)), "hold": clampf(float(step.get("hold", 0.0)), 0.0, 0.95)})
				ends = maxf(ends, cursor + length)
			"bars":
				_append(screen.bars, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": 1.0 if bool(step.show) else 0.0}, _track(screen.bars, 0.0, cursor))
			"tint":
				screen.tint_colors.append({"at": cursor, "color": Color(str(step.color))})
				_append(screen.tints, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": float(step.alpha)}, _track(screen.tints, 0.0, cursor))
			"sound":
				var cue := str(step.cue)
				var repeats: int = compiled.events.filter(func(event: Dictionary) -> bool: return event.kind == "sound" and event.cue == cue).size()
				compiled.events.append({"at": cursor, "kind": "sound", "cue": cue, "variant": int(step.get("variant", repeats))})
			"say":
				compiled.events.append({"at": cursor, "kind": "say", "id": str(step.id)})
			"splash":
				compiled.events.append({"at": cursor, "kind": "splash", "point": origin + _point(step.at), "size": float(step.size)})
			"prop":
				var prop: Dictionary = props[step.id]
				if step.has("act"):
					# What a kit prop is given to do it goes on doing, after the scene too.
					var acts := float(step.get("for", INF if str(data.props[step.id].shape) == "kit" else maxf(time, 2.0)))
					prop.acts.append({"at": cursor, "until": cursor + acts, "clips": [str(step.act)], "pace": 1.0})
					if is_finite(acts): ends = maxf(ends, cursor + acts)
				if step.has("show"): prop.shows.append([cursor, bool(step.show)])
				if step.has("afloat"): prop.afloats.append([cursor, bool(step.afloat)])
				if step.has("alpha"): _append(prop.alphas, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": float(step.alpha)}, _track(prop.alphas, prop.start_alpha, cursor))
				if step.has("spin"): prop.spins.append([cursor, float(step.spin)])
				if step.has("turn"): _append(prop.turns, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": float(step.turn)}, _track(prop.turns, 0.0, cursor))
				if step.has("tilt"): _append(prop.tilts, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": Vector3(float(step.tilt[0]), 0.0, float(step.tilt[1]))}, _track(prop.tilts, Vector3.ZERO, cursor))
				if step.has("level"): _append(prop.levels, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": float(step.level)}, _track(prop.levels, prop.start_level, cursor))
				if step.has("squash"): _append(prop.squashes, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": float(step.squash)}, _track(prop.squashes, 1.0, cursor))
				for kind: String in ["shiver", "sway"]:
					if not step.has(kind): continue
					var wave: Dictionary = step[kind]
					(prop[kind + "s"] as Array).append({"at": cursor, "until": cursor + float(wave.get("for", 1.0)), "amp": float(wave.get("amp", 0.03 if kind == "shiver" else 3.0)), "rate": float(wave.get("rate", 14.0 if kind == "shiver" else 1.0)), "peak": float(wave.get("peak", 0.8))})
					ends = maxf(ends, cursor + float(wave.get("for", 1.0)))
				if step.has("scale"): _append(prop.scales, {"at": cursor, "time": time, "ease": ease, "arc": 0.0, "to": float(step.scale)}, _track(prop.scales, prop.start_scale, cursor))
				if step.has("follow"):
					var into := _follow(str(step.follow), cursor, time, float(step.get("arc", 0.0)), step.get("hold"))
					var lies: Variant = at.get("lies", {}).get(str(step.id))
					# Handed over from where it lies, not there from one frame to the next.
					if lies != null and time <= 0.0 and prop.moves.is_empty() and str(step.follow) in ROLES and _hands(compiled, into, cursor).distance_to(lies) > PICKS_UP_FROM:
						prop.start = lies
						prop.stand = lies
						into.merge({"time": PICKS_UP, "arc": PICKS_UP_ARC}, true)
					_append(prop.moves, into, own_position(compiled, str(step.id), cursor))
				if step.has("to"):
					_append(prop.moves, {"at": cursor, "time": time, "ease": ease, "arc": float(step.get("arc", 0.0)), "bend": _point(step.bend) if step.has("bend") else Vector3.ZERO, "to": origin + _point(step.to)}, own_position(compiled, str(step.id), cursor))
			"actor":
				var spent := _act_out(compiled, step, at, cursor)
				ends = maxf(ends, cursor + spent + float(step.get("for", 0.0)))
				if not bool(step.get("together", false)): cursor += spent
			"hurrah":
				var length := float(step.get("for", HURRAH_SECONDS))
				for role: String in (ROLES if str(step.who) == "both" else [str(step.who)]):
					actors[role].hurrahs.append({"at": cursor, "until": cursor + length})
					actors[role].faces.append({"at": cursor, "until": cursor + length, "face": StringName(str(step.get("face", SpiritLook.YAY)))})
				var has: Dictionary = carried_by(compiled, str(step.item), cursor) if step.has("item") else {}
				if step.has("item") and not (str(has.role) == str(step.who) and bool(has.over)):
					_append(props[step.item].moves, _follow(str(step.who), cursor, HURRAH_LIFT, 0.0), own_position(compiled, str(step.item), cursor))
				ends = maxf(ends, cursor + length)
			"lick":
				var length := float(step.get("for", LICK_SECONDS))
				actors[step.who].licks.append({"at": cursor, "until": cursor + length})
				ends = maxf(ends, cursor + length)
			"talk":
				compiled.talks.append({"at": cursor, "id": str(step.id)})
				if bool(step.get("keeps", false)): compiled.keeps.append(cursor)
				cursor += TALK_GAP
			"talk_on":
				compiled.talk_ons.append(cursor)
				if bool(data.get("keeps", false)) or bool(step.get("keeps", false)): compiled.keeps.append(cursor)
				cursor += TALK_GAP
			"mark":
				compiled.marks[str(step.id)] = cursor
			"restore":
				_restore(compiled, float(compiled.marks[str(step.id)]), cursor)
			"hold":
				compiled.holds.append({"at": cursor, "id": str(step.id), "window": float(step.window), "miss": str(step.miss), "who": str(step.get("who", "carrier"))})
			"stop":
				compiled.stop = cursor
			"fail":
				compiled.fails.append(cursor)
			"caption":
				compiled.captions.append({"at": cursor, "until": cursor + float(step.get("for", 1.0)), "text": str(step.text)})
				ends = maxf(ends, cursor + float(step.get("for", 1.0)))
		# An ending's last wait counts twice, and those made so far are timed by it; a film's counts once.
		if not (film and str(step.get("do", "")) == "wait"): ends = maxf(ends, cursor + time)
	compiled.duration = maxf(cursor, ends)
	var back: float = compiled.duration
	if film and not unseen and not (camera_center(compiled, back).is_equal_approx(camera.start) and is_equal_approx(_track(camera.sizes, camera.start_size, back), camera.start_size) and is_zero_approx(_track(camera.orbits, 0.0, back)) and is_zero_approx(_track(camera.tilts, 0.0, back))):
		_append(camera.moves, {"at": back, "time": FILM_BACK, "ease": "inout", "arc": 0.0, "to": camera.start}, camera_center(compiled, back))
		_append(camera.sizes, {"at": back, "time": FILM_BACK, "ease": "inout", "arc": 0.0, "to": camera.start_size}, _track(camera.sizes, camera.start_size, back))
		_append(camera.orbits, {"at": back, "time": FILM_BACK, "ease": "inout", "arc": 0.0, "to": 0.0}, _track(camera.orbits, 0.0, back))
		_append(camera.tilts, {"at": back, "time": FILM_BACK, "ease": "inout", "arc": 0.0, "to": 0.0}, _track(camera.tilts, 0.0, back))
		compiled.duration += FILM_BACK
	# A prop that tilts, sways or squashes (and whatever rides it, through any chain) is posed: the player sets its whole turn and stretch.
	for id: String in props:
		var chain := id
		while not chain.is_empty():
			var link: Dictionary = props[chain]
			if not (link.tilts.is_empty() and link.sways.is_empty() and link.squashes.is_empty()):
				props[id].posed = true
				break
			chain = str(link.ride)
	if bars_default.closes:
		var out_at := maxf(lead, compiled.duration - BARS_OUT)
		_append(screen.bars, {"at": out_at, "time": BARS_OUT, "ease": "inout", "arc": 0.0, "to": 0.0}, _track(screen.bars, 0.0, out_at))
	for hold: Dictionary in compiled.holds: hold.miss_at = float(compiled.marks.get(hold.miss, 0.0))
	compiled.events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
	return compiled

## A prop's move into the hands of `rider` (a role, a character's prop id, "" to let go). With no `hold` a pip has it "over" its
## head.
static func _follow(rider: String, at: float, time: float, arc: float, hold: Variant = null) -> Dictionary:
	return {"at": at, "time": time, "ease": "inout", "arc": arc, "to": Vector3.ZERO, "follow": rider, "hold": _point(HOLD if hold == null else hold), "over": hold == null and rider in ROLES}

## `stops`, and the points between that go round whatever is in the way ("way" in `at`, services/ending_way.gd): things, and
## whoever stands there at `cursor`, the other pip where its own walk ends.
static func _by_way(compiled: Dictionary, at: Dictionary, who: String, place: Vector3, stops: Array, cursor: float) -> Array:
	if not at.has("way"): return stops
	var others: Array = []
	for role: String in ROLES:
		if role != who: others.append(Way.somebody(position_of(compiled, role, INF), Way.PIP))
	for id: String in at.get("bodies", {}):
		var prop: Dictionary = compiled.props[id]
		if id != who and _shows(prop, cursor) and not _moves_on(prop.moves, cursor): others.append(Way.somebody(stands_at(compiled, id, cursor), float(at.bodies[id])))
	var found: Array = []
	for stop: Vector3 in stops:
		found.append_array(at.way.stops(place, stop, others))
		place = stop
	return found

## How long the pip `who` waits before it walks `stops` at `pace` from `cursor` on, so it is never in the other pip, who is on
## its way as well: 0 when their ways don't meet, or when no wait up to LETS_BY parts them.
static func _lets_by(compiled: Dictionary, at: Dictionary, who: String, place: Vector3, stops: Array, pace: float, cursor: float) -> float:
	var other: String = ROLES[1 - ROLES.find(who)]
	if not at.has("way") or not _moves_on(compiled.actors[other].moves, cursor): return 0.0
	var ends: float = compiled.actors[other].moves.map(func(move: Dictionary) -> float: return float(move.at) + float(move.time)).max()
	# As near as they are now, and as they end up, is no walk's doing; going round somebody that near cuts a little closer yet.
	var room := minf(SIDE_BY_SIDE, minf(place.distance_to(position_of(compiled, other, cursor)), (stops[-1] as Vector3).distance_to(position_of(compiled, other, ends))) - 0.08)
	var wait := 0.0
	while wait <= LETS_BY:
		if not _meets(compiled, other, place, stops, pace, cursor, wait, ends, room): return wait
		wait += 0.15
	return 0.0

static func _meets(compiled: Dictionary, other: String, place: Vector3, stops: Array, pace: float, cursor: float, wait: float, ends: float, room: float) -> bool:
	var t := cursor
	var here := place
	var left := stops.duplicate()
	while t < ends or not left.is_empty():
		if here.distance_to(position_of(compiled, other, t)) < room: return true
		t += 0.1
		var step := pace * 0.1 if t > cursor + wait else 0.0
		while step > 0.0 and not left.is_empty():
			var leg := here.distance_to(left[0])
			here = here.move_toward(left[0], step)
			if leg > step: break
			step -= leg
			left.pop_front()
	return false

static func _shows(prop: Dictionary, t: float) -> bool:
	var shown := false
	for change: Array in prop.shows:
		if float(change[0]) <= t: shown = bool(change[1])
	return shown

static func _moves_on(moves: Array, t: float) -> bool:
	return moves.any(func(move: Dictionary) -> bool: return t >= float(move.at) and t < float(move.at) + float(move.time))

## An actor step on its prop's tracks from `cursor` on: its legs, a turn into each, its clips and its way in or out. How long
## it takes to get there.
static func _act_out(compiled: Dictionary, step: Dictionary, at: Dictionary, cursor: float) -> float:
	var origin: Vector3 = at.origin
	var id := str(step.id)
	var prop: Dictionary = compiled.props[id]
	var gait: Dictionary = GAITS[str(step.get("gait", "walk"))]
	var pace := float(step.get("speed", gait.speed))
	var hop := float(step.get("arc", 0.0))
	var place := stands_at(compiled, id, cursor)
	var spent := 0.0
	var stops: Array = _path(step).map(func(stop: Variant) -> Vector3: return origin + _point(stop))
	if str(step.get("gait", "walk")) != "climb" and at.get("bodies", {}).has(id): stops = _by_way(compiled, at, id, place, stops, cursor)
	for to: Vector3 in stops:
		var leg := place.distance_to(to) / pace
		if leg <= 0.0: continue
		if hop <= 0.0: _turn_to(prop, to - place, cursor + spent)
		_append(prop.moves, {"at": cursor + spent, "time": leg, "ease": "linear", "arc": hop, "to": prop.start + to - prop.stand}, prop.start + place - prop.stand)
		spent += leg
		place = to
	if spent > 0.0 and hop <= 0.0: prop.acts.append({"at": cursor, "until": cursor + spent, "clips": gait.clips, "pace": pace / float(gait.speed), "speed": pace})
	var there := cursor + spent
	if step.has("steps"):
		var every: float = FOOTFALLS[str(step.get("gait", "walk"))]
		for foot in int(spent / every): compiled.events.append({"at": cursor + (float(foot) + 0.5) * every, "kind": "footfall", "ground": str(step.steps)})
	if step.has("clip"): prop.acts.append({"at": there, "until": INF if bool(step.get("rests", false)) else there + float(step.get("for", 2.0)), "clips": [str(step.clip)], "pace": 1.0})
	if step.has("toward"):
		var toward := str(step.toward)
		_turn_to(prop, (position_of(compiled, toward, there) if toward in ROLES else stands_at(compiled, toward, there) if compiled.props.has(toward) else origin + _point(step.toward)) - place, there)
	if step.has("parts"): prop.parts.append({"at": cursor, "parts": step.parts})
	if bool(step.get("arrive", false)):
		prop.shows.append([cursor, true])
		_append(prop.alphas, {"at": cursor, "time": ARRIVE, "ease": "inout", "arc": 0.0, "to": 1.0}, 0.0)
	if bool(step.get("leave", false)):
		var gone := maxf(there, cursor + ARRIVE)
		_append(prop.alphas, {"at": gone - ARRIVE, "time": ARRIVE, "ease": "inout", "arc": 0.0, "to": 0.0}, _track(prop.alphas, prop.start_alpha, gone - ARRIVE))
		prop.shows.append([gone, false])
		spent = gone - cursor
	return spent

## A character's turn to face `way`, the short way round; straight up or down keeps it as it faces.
static func _turn_to(prop: Dictionary, way: Vector3, at: float) -> void:
	if Vector2(way.x, way.z).length() < 0.01: return
	var now: float = _track(prop.turns, 0.0, at)
	var to := now + rad_to_deg(angle_difference(prop.stand_yaw + deg_to_rad(now), atan2(way.x, way.z)))
	_append(prop.turns, {"at": at, "time": TURN_TIME, "ease": "inout", "arc": 0.0, "to": to}, now)

## Where a character is at `t`, as the world has it.
static func stands_at(compiled: Dictionary, id: String, t: float) -> Vector3:
	var prop: Dictionary = compiled.props[id]
	return prop.stand + own_position(compiled, id, t) - prop.start

## The default bars (see the format above): whether the scene slides them in at its
## start and out over its last BARS_OUT seconds. A show true (or show false) bars step
## in the scene's own steps replaces that default; a top level "bars": false drops both.
static func _default_bars(data: Dictionary) -> Dictionary:
	var on: bool = data.get("bars", true) != false
	var result := {"opens": on, "closes": on}
	for step: Variant in data.get("steps", []):
		if step is Dictionary and str(step.get("do", "")) == "bars":
			if bool(step.get("show", false)): result.opens = false
			else: result.closes = false
	return result

## Puts everything back as it stood at `at`, now, in no time (a restore step).
static func _restore(compiled: Dictionary, at: float, now: float) -> void:
	for role: String in ROLES:
		var actor: Dictionary = compiled.actors[role]
		_append(actor.moves, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": position_of(compiled, role, at), "carried": true}, position_of(compiled, role, now))
	for role: String in ROLES:
		var hide: Variant = _latest(compiled.actors[role].hides, at)
		compiled.actors[role].hides.append({"at": now, "hidden": hide != null and bool(hide.hidden)})
		_append(compiled.actors[role].alphas, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": float(_track(compiled.actors[role].alphas, 1.0, at))}, _track(compiled.actors[role].alphas, 1.0, now))
	var camera: Dictionary = compiled.camera
	_append(camera.moves, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": camera_center(compiled, at)}, camera_center(compiled, now))
	_append(camera.sizes, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": _track(camera.sizes, camera.start_size, at)}, _track(camera.sizes, camera.start_size, now))
	_append(camera.orbits, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": _track(camera.orbits, 0.0, at)}, _track(camera.orbits, 0.0, now))
	_append(camera.tilts, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": _track(camera.tilts, 0.0, at)}, _track(camera.tilts, 0.0, now))
	var screen: Dictionary = compiled.screen
	_append(screen.bars, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": _track(screen.bars, 0.0, at)}, _track(screen.bars, 0.0, now))
	_append(screen.tints, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": _track(screen.tints, 0.0, at)}, _track(screen.tints, 0.0, now))
	var wash: Variant = _latest(screen.tint_colors, at)
	if wash != null: screen.tint_colors.append({"at": now, "color": wash.color})
	for id: String in compiled.props:
		var prop: Dictionary = compiled.props[id]
		var shown := _shows(prop, at)
		prop.shows.append([now, shown])
		var afloat := bool(prop.afloats[0][1])
		for change: Array in prop.afloats:
			if float(change[0]) <= at: afloat = bool(change[1])
		prop.afloats.append([now, afloat])
		_append(prop.alphas, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": float(_track(prop.alphas, prop.start_alpha, at))}, _track(prop.alphas, prop.start_alpha, now))
		_append(prop.scales, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": float(_track(prop.scales, prop.start_scale, at))}, _track(prop.scales, prop.start_scale, now))
		_append(prop.turns, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": float(_track(prop.turns, 0.0, at))}, _track(prop.turns, 0.0, now))
		_append(prop.tilts, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": _track(prop.tilts, Vector3.ZERO, at)}, _track(prop.tilts, Vector3.ZERO, now))
		_append(prop.squashes, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": float(_track(prop.squashes, 1.0, at))}, _track(prop.squashes, 1.0, now))
		_append(prop.levels, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": float(_track(prop.levels, prop.start_level, at))}, _track(prop.levels, prop.start_level, now))
		_append(prop.moves, {"at": now, "time": 0.0, "ease": "linear", "arc": 0.0, "to": own_position(compiled, id, at)}, own_position(compiled, id, now))
		prop.acts.append({"at": now, "until": now, "clips": [], "pace": 1.0})
		prop.parts.append({"at": now, "parts": _parts_at(prop, at)})

## Which parts of its model a character shows by `t`: {part: shown}, for those a step has named.
static func _parts_at(prop: Dictionary, t: float) -> Dictionary:
	var shown := {}
	for change: Dictionary in prop.parts:
		if float(change.at) <= t: shown.merge(change.parts, true)
	return shown

static func _append(segments: Array, segment: Dictionary, from: Variant) -> void:
	segment.from = from
	segments.append(segment)

## A spec's "rot" (degrees x, y, z) as radians.
static func _euler(value: Variant) -> Vector3:
	var turn: Variant = _point(value)
	return Vector3(deg_to_rad(turn.x), deg_to_rad(turn.y), deg_to_rad(turn.z)) if turn is Vector3 else Vector3.ZERO

static func _point(value: Variant) -> Variant:
	if not value is Array or (value as Array).size() != 3: return null
	for part: Variant in value:
		if not (part is int or part is float): return null
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

## Every ease is the shared motion kit's (kit/motion.gd).
static func _eased(ease: String, u: float) -> float:
	return Motion.ease(ease, u)

## The value of a keyframe track at `t`: the newest segment begun by then, from
## where the track stood when it began.
static func _track(segments: Array, start: Variant, t: float) -> Variant:
	var found: Variant = null
	for segment: Dictionary in segments:
		if float(segment.at) > t: break
		found = segment
	if found == null: return start
	return _segment(found, t)

static func _segment(segment: Dictionary, t: float) -> Variant:
	var time := float(segment.time)
	var u := 1.0 if time <= 0.0 else clampf((t - float(segment.at)) / time, 0.0, 1.0)
	var value: Variant = segment.from
	if value is Vector3: value = (value as Vector3).lerp(segment.to, _eased(segment.ease, u)) + (Vector3.UP * float(segment.arc) + segment.get("bend", Vector3.ZERO)) * 4.0 * u * (1.0 - u)
	else: value = lerpf(float(value), float(segment.to), _eased(segment.ease, u))
	return value

static func position_of(compiled: Dictionary, role: String, t: float) -> Vector3:
	var actor: Dictionary = compiled.actors[role]
	return _track(actor.moves, actor.start, t)

## Where the camera looks at `t`: its newest move from where it stood, and a
## tracking move eases onto its pip and then follows it exactly.
static func camera_center(compiled: Dictionary, t: float) -> Vector3:
	var camera: Dictionary = compiled.camera
	var found: Variant = _latest(camera.moves, t)
	if found == null: return camera.start
	if not found.has("track"): return _segment(found, t)
	var time := float(found.time)
	var u := 1.0 if time <= 0.0 else clampf((t - float(found.at)) / time, 0.0, 1.0)
	return (found.from as Vector3).lerp(position_of(compiled, str(found.track), t), _eased(found.ease, u))

## The camera's centre and size (a KEEP_HEIGHT size, before ViewFit grows it)
## that fit `points` with `margin` metres round them in a view turned `orbit`
## degrees, `aspect` wide per unit of height. Once ViewFit has grown the size
## for that screen, the view fits them exactly on its tighter side.
static func frame(points: Array, margin: float, orbit: float, aspect: float, from: Vector3 = ViewFit.CAMERA_FROM) -> Dictionary:
	var axes := view_axes(orbit, from)
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var mean := Vector3.ZERO
	for point: Vector3 in points:
		var flat := Vector2(axes.x.dot(point), axes.y.dot(point))
		low = Vector2(minf(low.x, flat.x), minf(low.y, flat.y))
		high = Vector2(maxf(high.x, flat.x), maxf(high.y, flat.y))
		mean += point / points.size()
	var middle := (low + high) * 0.5
	var center: Vector3 = mean + axes.x * (middle.x - axes.x.dot(mean)) + axes.y * (middle.y - axes.y.dot(mean))
	var span := high - low + Vector2.ONE * margin * 2.0
	var shown := maxf(FRAME_LEAST, maxf(span.y, span.x / maxf(aspect, 0.01)))
	return {"center": center, "size": shown / ViewFit.fit(1.0, aspect)}

## The moment the talk had at `t` goes on after the scene has drawn its next picture; -1 with none left before the next talk.
static func talk_on_after(compiled: Dictionary, t: float) -> float:
	for at: float in compiled.get("talk_ons", []):
		if at <= t: continue
		return -1.0 if compiled.talks.any(func(talk: Dictionary) -> bool: return talk.at > t + TALK_GAP * 0.5 and talk.at < at) else at
	return -1.0

## Where the camera stands from what it looks at: `from`, turned `orbit`
## degrees round the point and brought `tilt` degrees down towards level.
static func view_from(from: Vector3, orbit: float, tilt: float = 0.0) -> Vector3:
	var turned := Basis(Vector3.UP, deg_to_rad(orbit)) * from
	return turned if is_zero_approx(tilt) else turned.rotated(Vector3.UP.cross(turned).normalized(), deg_to_rad(tilt))

## The camera's own axes in a view turned `orbit` degrees: x across the
## screen, y up it (as look_at builds them from ViewFit.CAMERA_FROM).
static func view_axes(orbit: float, from: Vector3 = ViewFit.CAMERA_FROM) -> Basis:
	var back := view_from(from, orbit).normalized()
	var across := Vector3.UP.cross(back).normalized()
	return Basis(across, back.cross(across), back)

## The shake's sway at `t` (kit/big_change.gd offset(): x across, y up, as
## shares of the view's height), zero when none is running.
static func shake_at(compiled: Dictionary, t: float) -> Vector2:
	var found: Variant = _latest(compiled.camera.get("shakes", []), t)
	if found == null: return Vector2.ZERO
	return BigChange.offset(t - float(found.at), float(found["for"]), float(found.get("hold", 0.0))) * float(found.amount)

## Where prop `id` is at `t`: its own place, and a rider keeps its offset from the prop it rides on.
static func prop_position(compiled: Dictionary, id: String, t: float) -> Vector3:
	var prop: Dictionary = compiled.props[id]
	if str(prop.ride).is_empty(): return own_position(compiled, id, t) + _shiver(prop, t)
	var parent: Dictionary = compiled.props[str(prop.ride)]
	var offset: Vector3 = (prop.ride_offset + own_position(compiled, id, t) - prop.start) * grown(compiled, str(prop.ride), t)
	# A parent that tilts, turns or squashes carries its riders round its origin.
	if bool(parent.get("posed", false)): offset = orientation(compiled, str(prop.ride), t) * (stretch(compiled, str(prop.ride), t) * offset)
	else: offset = offset.rotated(Vector3.UP, _carried_turn(compiled, str(prop.ride), t))
	return prop_position(compiled, str(prop.ride), t) + offset

## How much prop `id` has grown at `t` from the size it starts at, with whatever it rides (through any chain): a rider grows and shrinks
## with its parent, in size as in its offset, so a rocket's fins, door and flame shrink with it as it flies off.
static func grown(compiled: Dictionary, id: String, t: float) -> float:
	var prop: Dictionary = compiled.props[id]
	var own := float(_track(prop.scales, prop.start_scale, t)) / maxf(float(prop.start_scale), 0.0001)
	return own if str(prop.ride).is_empty() else own * grown(compiled, str(prop.ride), t)

## A prop's shake at `t`: round and round on the spot, growing for most of its time and easing away.
static func _shiver(prop: Dictionary, t: float) -> Vector3:
	return _rock(prop.shivers, t)

## A sway's lean at `t` in degrees: the same rocking as a shiver, about the origin.
static func _sway(prop: Dictionary, t: float) -> Vector3:
	return _rock(prop.sways, t)

## Round and round on the spot, growing to its peak and easing away (a shiver's metres, a sway's degrees).
static func _rock(waves: Array, t: float) -> Vector3:
	var found: Variant = _latest(waves, t)
	if found == null or t >= float(found.until): return Vector3.ZERO
	var u := (t - float(found.at)) / maxf(float(found.until) - float(found.at), 0.0001)
	var peak := clampf(float(found.get("peak", 0.8)), 0.05, 0.95)
	var strength := u / peak if u < peak else (1.0 - u) / (1.0 - peak)
	var phase := TAU * float(found.rate) * (t - float(found.at))
	return Vector3(sin(phase), 0.0, cos(phase * 1.31)) * float(found.amp) * strength

## Prop `id`'s own turn about the vertical, in radians (its spin and its turns).
static func _yaw(prop: Dictionary, t: float) -> float:
	var spin := 0.0
	for index in range(prop.spins.size()):
		var begin := float(prop.spins[index][0])
		if begin > t: break
		var end := t if index + 1 >= prop.spins.size() else minf(t, float(prop.spins[index + 1][0]))
		spin += deg_to_rad(float(prop.spins[index][1])) * (end - begin)
	return spin + deg_to_rad(float(_track(prop.turns, 0.0, t)))

## How a posed prop (one that tilts, sways or squashes, or rides one) is turned at `t`: its turn and lean, and its parent's round it.
static func orientation(compiled: Dictionary, id: String, t: float) -> Basis:
	var prop: Dictionary = compiled.props[id]
	var lean: Vector3 = (_track(prop.tilts, Vector3.ZERO, t) as Vector3) + _sway(prop, t)
	var turned: Vector3 = prop.rot
	var rides_posed: bool = not str(prop.ride).is_empty() and bool(compiled.props[str(prop.ride)].get("posed", false))
	var carried := _own_carried_turn(compiled, id, t) if rides_posed else _carried_turn(compiled, id, t)
	var own := Basis.from_euler(Vector3(turned.x + deg_to_rad(lean.x), turned.y + _yaw(prop, t), turned.z + deg_to_rad(lean.z)))
	if not is_zero_approx(carried): own = Basis(Vector3.UP, carried) * own
	return own if not rides_posed else orientation(compiled, str(prop.ride), t) * own

## How far a posed prop is pressed (y) and so spread (x, z) at `t`, its parent's too.
static func stretch(compiled: Dictionary, id: String, t: float) -> Vector3:
	var prop: Dictionary = compiled.props[id]
	var height := float(_track(prop.squashes, 1.0, t))
	var own := Vector3(1.0 / sqrt(height), height, 1.0 / sqrt(height))
	if str(prop.ride).is_empty() or not bool(compiled.props[str(prop.ride)].get("posed", false)): return own
	return stretch(compiled, str(prop.ride), t) * own

## Who prop `id` is carried by at `t` ({"role", "since", "time": how long it takes to get there, "hands": the place over its
## head on the timeline}, role "" when it moves on its own or has a "hold", held_by()): the player holds it on that pip as it is drawn.
static func carried_by(compiled: Dictionary, id: String, t: float) -> Dictionary:
	var found: Variant = null
	for segment: Dictionary in compiled.props[id].moves:
		if float(segment.at) > t: break
		found = segment
	if found == null or not bool(found.get("over", false)): return {"role": "", "since": 0.0}
	return {"role": str(found.follow), "since": float(found.at), "time": float(found.time), "hands": _hands(compiled, found, t)}

## Where whoever the move `into` follows has it at `t`.
static func _hands(compiled: Dictionary, into: Dictionary, t: float) -> Vector3:
	var rider := str(into.follow)
	if rider not in ROLES: return stands_at(compiled, rider, t) + Basis(Vector3.UP, _faces(compiled.props[rider], t)) * (into.hold as Vector3)
	return position_of(compiled, rider, t) + (Vector3.UP * FOLLOW_LIFT if into.over else Basis(Vector3.UP, looks(compiled, rider, t)) * (into.hold as Vector3))

## The prop at the bottom of what `id` rides on, `id` itself when it rides on nothing.
static func ride_top(compiled: Dictionary, id: String) -> String:
	var ride := str(compiled.props[id].ride)
	return id if ride.is_empty() else ride_top(compiled, ride)

## The pip that has prop `id` at a "hold" of its own at `t`, where that is from its feet, where on the timeline and how far it is
## there (0 to 1): {"role", "hold", "hands", "in"}, or {}. From one hold to the next it never leaves the pip.
static func held_by(compiled: Dictionary, id: String, t: float) -> Dictionary:
	var found := {}
	var before := {}
	for segment: Dictionary in compiled.props[id].moves:
		if float(segment.at) > t: break
		before = found
		found = segment
	if not _at_hold(found): return {}
	var held := {"role": str(found.follow), "hold": found.hold, "in": 1.0 if float(found.time) <= 0.0 else _eased(found.ease, clampf((t - float(found.at)) / float(found.time), 0.0, 1.0))}
	if _at_hold(before) and before.follow == found.follow: held.merge({"hold": (before.hold as Vector3).lerp(found.hold, float(held["in"])), "in": 1.0}, true)
	held.hands = _hands(compiled, {"follow": held.role, "hold": held.hold, "over": false}, t)
	return held

static func _at_hold(move: Dictionary) -> bool:
	return str(move.get("follow", "")) in ROLES and not bool(move.over)

## The character that has prop `id` in its hand (a spec's "hand") and how far it is there (0 to 1): {"id", "in"}, or {}.
static func in_hand(compiled: Dictionary, id: String, t: float) -> Dictionary:
	var found: Variant = _latest(compiled.props[id].moves, t)
	if found == null or str(found.get("follow", "")) in ["", "carrier", "other"]: return {}
	return {"id": str(found.follow), "in": 1.0 if float(found.time) <= 0.0 else _eased(found.ease, clampf((t - float(found.at)) / float(found.time), 0.0, 1.0))}

## Where prop `id` is by its own moves alone, a ride aside.
static func own_position(compiled: Dictionary, id: String, t: float) -> Vector3:
	var prop: Dictionary = compiled.props[id]
	var found: Variant = null
	for segment: Dictionary in prop.moves:
		if float(segment.at) > t: break
		found = segment
	if found == null: return prop.start
	if found.has("follow"):
		if str(found.follow).is_empty(): return found.from
		var held := held_by(compiled, id, t)
		var hands: Vector3 = held.hands if not held.is_empty() else _hands(compiled, found, t)
		# A thing the level stands is kept as a way from where it stands (stand), not from the scene's origin (start).
		hands -= (prop.get("stand", prop.start) as Vector3) - (prop.start as Vector3)
		var u := 1.0 if float(found.time) <= 0.0 else clampf((t - float(found.at)) / float(found.time), 0.0, 1.0)
		var along := float(held["in"]) if not held.is_empty() else _eased(found.ease, u)
		var place := (found.from as Vector3).lerp(hands, along)
		# Up before it is over a head, never in through the face.
		if found.over: place.y = lerpf(found.from.y, hands.y, _eased(found.ease, minf(u * 1.6, 1.0)))
		return place + Vector3.UP * float(found.arc) * 4.0 * u * (1.0 - u)
	return _segment(found, t)

## The way the pip `role` faces at `t`, radians: what it was told to, or its last walk's way.
static func looks(compiled: Dictionary, role: String, t: float) -> float:
	var facing: Variant = facing_of(compiled, role, t)
	if facing == null: facing = _heading(compiled.actors[role], t)
	return float(facing) if facing != null else 0.0

## The way a character faces at `t`, radians.
static func _faces(prop: Dictionary, t: float) -> float:
	return float(prop.stand_yaw) + _yaw(prop, t)

## How far prop `id` has been turned by whoever carried it, or what it rides on, by `t`: it turns with the one that has it, and what
## a pip has in front of it comes round to face its way.
static func _carried_turn(compiled: Dictionary, id: String, t: float) -> float:
	var ride := str(compiled.props[id].ride)
	return _own_carried_turn(compiled, id, t) + (0.0 if ride.is_empty() else _carried_turn(compiled, ride, t))

static func _own_carried_turn(compiled: Dictionary, id: String, t: float) -> float:
	var turned := 0.0
	var moves: Array = compiled.props[id].moves
	for index in range(moves.size()):
		if float(moves[index].at) > t: break
		var rider := str(moves[index].get("follow", ""))
		if rider.is_empty() or bool(moves[index].over): continue
		var until := t if index + 1 >= moves.size() else minf(t, float(moves[index + 1].at))
		if rider in ROLES:
			var there := _eased(moves[index].ease, clampf((until - float(moves[index].at)) / maxf(float(moves[index].time), 0.0001), 0.0, 1.0))
			turned = lerp_angle(turned, looks(compiled, rider, until), there)
			continue
		turned += _faces(compiled.props[rider], until) - _faces(compiled.props[rider], float(moves[index].at))
	return turned

## Whoever goes somewhere gets up from the seat it was on.
static func _off_seat(actor: Dictionary, at: float) -> void:
	if not actor.rests.is_empty() and not actor.rests[-1].on.is_empty(): actor.rests.append({"at": at, "rest": SpiritIdle.REST, "on": {}})

static func _latest(items: Array, t: float) -> Variant:
	var found: Variant = null
	for item: Dictionary in items:
		if float(item.at) > t: break
		found = item
	return found

static func _wave(items: Array, t: float) -> float:
	var found: Variant = _latest(items, t)
	if found == null or t >= float(found.until): return 0.0
	return float(found.amp) * sin(TAU * float(found.rate) * (t - float(found.at)))

## Everything at `t` (clamped to the scene): per role its "position",
## "carried" (moved without walking), "face" (&"" for none), "rest", "seat" ({} for the
## ground, or {"at", "radius"}), "lean"
## (Vector3 for set_ride_pose), "facing" (radians, or null to follow its walk), "heading" (the way it ends up
## facing: that, or its last walk's way, null before any), "hurrah" (seconds into one, -1 without) and "hurrah_for", "lick" and "lick_for" alike;
## the camera's "center", "size", "orbit", "tilt" and "shake" (shake_at); per prop "position", "shown", "alpha", "level", "act" (a character's: {at, until, clips, pace}, or null), "parts",
## "spin" (radians about y), "afloat_age" (seconds afloat, -1 while not); and the "caption" ("" for none).
static func state(compiled: Dictionary, t: float) -> Dictionary:
	t = clampf(t, 0.0, float(compiled.duration))
	var result := {"actors": {}, "props": {}, "camera": {}, "screen": {}, "caption": ""}
	for role: String in ROLES:
		var actor: Dictionary = compiled.actors[role]
		var face: Variant = _latest(actor.faces, t)
		var rest: Variant = _latest(actor.rests, t)
		var move: Variant = _latest(actor.moves, t)
		var facing: Variant = facing_of(compiled, role, t)
		var walking: bool = move != null and t < float(move.at) + float(move.time)
		var hide: Variant = _latest(actor.hides, t)
		var cheer: Variant = _latest(actor.hurrahs, t)
		var cheering: bool = cheer != null and t < float(cheer.until)
		var lick: Variant = _latest(actor.licks, t)
		var licking: bool = lick != null and t < float(lick.until)
		result.actors[role] = {"position": position_of(compiled, role, t) + Vector3.UP * _wave(actor.bobs, t),
			"carried": walking and bool(move.carried), "hidden": hide != null and bool(hide.hidden), "face": face.face if face != null and t < float(face.until) else &"",
			"rest": rest.rest if rest != null else SpiritIdle.REST, "seat": rest.on if rest != null else {}, "lean": Vector3(0, 0, _wave(actor.wobbles, t)), "facing": facing,
			"alpha": float(_track(actor.alphas, 1.0, t)), "heading": facing if facing != null else _heading(actor, t),
			"hurrah": t - float(cheer.at) if cheering else -1.0, "hurrah_for": float(cheer.until) - float(cheer.at) if cheering else 0.0,
			"lick": t - float(lick.at) if licking else -1.0, "lick_for": float(lick.until) - float(lick.at) if licking else 0.0}
	result.camera = {"center": camera_center(compiled, t), "size": _track(compiled.camera.sizes, compiled.camera.start_size, t),
		"orbit": _track(compiled.camera.get("orbits", []), 0.0, t), "tilt": _track(compiled.camera.get("tilts", []), 0.0, t), "shake": shake_at(compiled, t)}
	var screen: Dictionary = compiled.get("screen", {})
	var tint: Variant = _latest(screen.get("tint_colors", []), t)
	result.screen = {"bars": _track(screen.get("bars", []), 0.0, t), "tint": tint.color if tint != null else Color.BLACK, "tint_alpha": _track(screen.get("tints", []), 0.0, t)}
	for id: String in compiled.props:
		var prop: Dictionary = compiled.props[id]
		var shown := _shows(prop, t)
		var spin := _yaw(prop, t) + _carried_turn(compiled, id, t)
		var act: Variant = _latest(prop.acts, t)
		var breathe := 1.0 + float(prop.flicker.x) * sin(TAU * float(prop.flicker.y) * t)
		var carried := carried_by(compiled, id, t)
		# Seconds it has been afloat (-1 while it is not): a floating prop's bob and tilt start from rest.
		var afloat_age := -1.0
		var floated := false
		var since := 0.0
		for change: Array in prop.afloats:
			if float(change[0]) > t: break
			if bool(change[1]) and not floated: since = maxf(float(change[0]), 0.0)
			floated = bool(change[1])
		if floated: afloat_age = t - since
		result.props[id] = {"position": prop_position(compiled, id, t), "shown": shown, "alpha": _track(prop.alphas, prop.start_alpha, t), "level": float(_track(prop.levels, prop.start_level, t)), "spin": spin, "afloat_age": afloat_age,
			"scale": float(_track(prop.scales, prop.start_scale, t)) * breathe * (1.0 if str(prop.ride).is_empty() else grown(compiled, str(prop.ride), t)), "posed": bool(prop.posed),
			"basis": orientation(compiled, id, t) if prop.posed else Basis.IDENTITY, "stretch": stretch(compiled, id, t) if prop.posed else Vector3.ONE, "carried_by": carried.role, "carried": carried,
			"act": act if act != null and t < float(act.until) else null, "parts": _parts_at(prop, t)}
	for caption: Dictionary in compiled.captions:
		if float(caption.at) <= t and t < float(caption.until): result.caption = caption.text
	return result

## The way a pip is told to face at `t` (radians), null to follow its walk.
static func facing_of(compiled: Dictionary, role: String, t: float) -> Variant:
	var actor: Dictionary = compiled.actors[role]
	var move: Variant = _latest(actor.moves, t)
	# A hop or carried move (no walk animation to turn the pip) faces the way it travels, from the move itself so no frame rate changes it.
	if move != null and bool(move.carried) and t < float(move.at) + float(move.time):
		var run: Vector3 = (move.to as Vector3) - (move.from as Vector3)
		if Vector2(run.x, run.z).length() > 0.01: return atan2(run.x, run.z)
	var toward: Variant = _latest(actor.facings, t)
	if toward == null: return null
	var here := position_of(compiled, role, t)
	var there: Vector3 = position_of(compiled, str(toward.toward), t) if toward.toward is String else toward.toward
	return atan2(there.x - here.x, there.z - here.z) if Vector2(there.x - here.x, there.z - here.z).length() > 0.01 else null

## The way a pip's last walk before `t` went, null before any.
static func _heading(actor: Dictionary, t: float) -> Variant:
	var way: Variant = null
	for move: Dictionary in actor.moves:
		if float(move.at) > t: break
		var run: Vector3 = (move.to as Vector3) - (move.from as Vector3)
		if float(move.time) > 0.0 and Vector2(run.x, run.z).length() > 0.01: way = atan2(run.x, run.z)
	return way

## The instant events (hops, wakes, bumps, cheers and sounds) after `from` up
## to and including `to`, in order. A scene's events at 0 come with from < 0.
static func events_between(compiled: Dictionary, from: float, to: float) -> Array:
	return compiled.events.filter(func(event: Dictionary) -> bool: return float(event.at) > from and float(event.at) <= to)
