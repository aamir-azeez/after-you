extends RefCounted
## sleeping-lighthouse@3: the Sleeping Lighthouse on the shared journey rules,
## pinned to open turns with the new pieces (core/physical/pieces_rules.gd: 20, carry-over turns)
## and lit by the light pieces (core/physical/light_pieces.gd, the "light"
## block), so a stage passes back and forth until both pips end a turn at its
## goal with its light holding, up to its cap. Every control works for either
## pip. The rooms in cm: the harbour, the court, the north
## and south isles, Rest Rock and the tower, all at the water's level, joined
## by bridges that stand only while light reaches their receivers (the tide
## rules: a bridge whose light goes closes slowly and drowns whoever is on it).
## A light pad lights its lamp only while a pip stands on it, far from the
## bridge it lights, so the pip holding it never crosses that way itself.
##   1 borrowed-light (orange first, the host's pip): the harbour lamp shines
##     while someone stands on the light pad; the harbour mirror turned sends
##     it to the bridge's receiver. Over in the court, the court mirror turned
##     sends the court lamp to a second receiver on the same bridge, so the
##     one who crossed keeps the way lit for the one who held the light.
##   2 missing-piece: the lens rests on the north isle. The court lamp shines
##     while someone stands on the court's light pad, and the north mirror
##     turned lights the north bridge. Fitted in its cradle, the lens lights
##     the court's glow, the goal.
##   3 two-promises: the lens in its cradle shines west and south. West, the
##     upper mirror sends it north to the north promise, which holds the north
##     bridge. The south bridge stands while someone holds the north isle's
##     light pad, or once the south mirror sends the lens's light to the south
##     promise. Both promises lit light the goal.
##   4 after-the-first-bell: the path lamp on the south isle shines while
##     someone holds its pad; its light climbs the court, and the path selector
##     a few steps off it steers it east over the first path's bridge (to Rest
##     Rock) or on over the second's (to the tower), or puts it out, so the one holding the lamp steps off to turn it. On Rest Rock
##     and the tower, mirrors turned keep each path lit for the one who held
##     the lamp.
##   5 what-carried-you: the lens in its cradle lights the way to Rest Rock;
##     taken up, that way goes dark, so it is thrown from the court's edge to
##     Rest Rock's perch, where it lights the way again. The tower bridge
##     stands while someone holds the tower's light pad, or once the lens is in
##     the tower's projector, the goal.
##   6 a-welcome-left-on: the climax, two jobs at once. The bellows at the
##     tower's foot feed the lamp while a pip stands on them, and the lamp lights
##     the gallery ladder; up on the gallery the lens crank turns the big lens
##     until the beam lands on the harbour. Both pips on the keeper's step beside
##     the bellows, the beam home, ends the stage.
## Neither pip can do any stage alone (claude-20261011\lighthouse-open\
## solver_lighthouse.py; tests/test_level_checker.gd).
## No player words here: the title and hints are the descriptor's copy and
## stage_copy, so changing them never changes the definition hash.

const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const Nooks = preload("res://core/journey/sleeping_lighthouse_v3_nooks.gd")
## Turns a stage may take: ten on the first four, twenty on the last two.
const CAPS := {"borrowed-light": 10, "missing-piece": 10, "two-promises": 10, "after-the-first-bell": 10, "what-carried-you": 20, "a-welcome-left-on": 20}
## Roomy floors (2026-11-29): every isle is bigger and every point laid on it
## spreads with it, so each piece has open floor around it and the pips have
## room to walk between them. The rooms below are drawn at their first size in
## cm and `_room` moves every point, isle and bridge: x and z each stretch
## piece by piece (an isle's own scale, bridge gaps all 200 cm, so each spans
## at least 160 even where its deck hangs slack while shut), so a beam that ran
## along a row or a column still does. Every bridge spans 200, the court's
## four too.
##   x: harbour 1.6, court, north and south isles 1.8, Rest Rock 3.0, tower 1.8.
##   z: 1.8 everywhere, the north and south bridges 200.
const X_FROM := [-850, -450, -250, 150, 240, 340, 450, 850]
const X_TO := [-1000, -360, -160, 560, 760, 1060, 1260, 1980]
const Z_FROM := [-500, -240, -180, 180, 240, 500]
const Z_TO := [-902, -434, -324, 324, 434, 902]
## The light's plane, over every isle (first size, like the rooms).
const BOUNDS := [-900, -660, 1100, 660]
const LENS := "lens"

static func definition() -> Dictionary:
	var level := StageBlocks.expand(source())
	# The big props in the floors' corners are solid (core/solid_footprint.gd scenery()).
	for stage: Dictionary in level.stages: stage["scenery"] = Nooks.scenery(str(stage.id))
	return PiecesRules.pin(level, CAPS)

## `value` (cm along one axis) moved from the first size to the roomy one:
## stretched between the breakpoints, shifted unscaled past the ends.
static func _along(value: float, from: Array, to: Array) -> int:
	var last := from.size() - 1
	if value <= from[0]: return roundi(to[0] + value - from[0])
	if value >= from[last]: return roundi(to[last] + value - from[last])
	var index := 1
	while value > from[index]: index += 1
	return roundi(lerpf(to[index - 1], to[index], (value - from[index - 1]) / float(from[index] - from[index - 1])))

static func _room(at: Array) -> Array:
	return [_along(at[0], X_FROM, X_TO), _along(at[1], Z_FROM, Z_TO)]

## The corners of a rect [x0, z0, x1, z1].
static func _room_rect(rect: Array) -> Array:
	return _room([rect[0], rect[1]]) + _room([rect[2], rect[3]])

## A copy of `node` (a level, or the dressing's props, laid at the first size)
## moved to the roomy floors.
static func room(node: Variant) -> Variant:
	var moved: Variant = node.duplicate(true)
	_spread(moved)
	return moved

## Every `at`, `position_cm`, `from`, `to`, route point and rect under `node`.
static func _spread(node: Variant) -> void:
	if node is Array:
		for item: Variant in node: _spread(item)
	elif node is Dictionary:
		for key: String in node:
			var value: Variant = node[key]
			if key in ["at", "position_cm", "from", "to"] and value is Array and value.size() == 2 and value[0] is int: node[key] = _room(value)
			elif key == "receiver_route_cm":
				for index in range(value.size()): value[index] = _room(value[index])
			elif key in ["rect_cm", "rect", "bounds"] and value is Array and value.size() == 4: node[key] = _room_rect(value)
			else: _spread(value)

static func source() -> Dictionary:
	var level := _source()
	_spread(level)
	return level

static func _source() -> Dictionary:
	return {"schema_version": 7, "simulation_version": 9, "id": "sleeping-lighthouse", "version": 3, "premium": true, "closing_ticks": 30,
		"turn_limits": {"a_ticks":2700,"b_ticks":2700},
		"starts": {"p0": {"position_cm": [-760, 0], "height_cm": 0, "surface_id": "harbour"}, "p1": {"position_cm": [-520, 80], "height_cm": 0, "surface_id": "harbour"}},
		"props": [], "drops": [],
		# The iron ladder from the tower's floor up to the gallery deck (stage 6 lights it).
		"stairs": [{"id": "gallery-ladder", "rect_cm": [637, -298, 667, -180], "axis": "z", "from_surface": "gallery", "to_surface": "tower", "from_height_cm": 200, "to_height_cm": 0, "hands": true}],
		# Away until the lens appears on the north isle.
		"items": [{"id": LENS, "at": "away"}],
		"item_spots": [
			{"id": "court-cradle", "surface_id": "court", "position_cm": [-150, 60], "height_cm": 0, "radius_cm": 32},
			{"id": "north-shelf", "surface_id": "north", "position_cm": [40, -400], "height_cm": 0, "radius_cm": 32},
			{"id": "rest-perch", "surface_id": "rest-rock", "position_cm": [290, 50], "height_cm": 0, "radius_cm": 28},
			{"id": "tower-projector", "surface_id": "tower", "position_cm": [650, 0], "height_cm": 0, "radius_cm": 32}],
		"islands": [_island("harbour", [-850, -180, -450, 180]), _island("court", [-250, -130, 150, 130]), _island("north", [-250, -500, 150, -240]),
			_island("south", [-250, 240, 150, 500]), _island("rest-rock", [240, -100, 340, 100]), _island("tower", [450, -180, 850, 180]),
				# The lighthouse's gallery deck on the tower's west flank, 200 cm up (stage 6).
				{"id": "gallery", "rect_cm": [541, -443, 699, -298], "height_cm": 200},
				# The doorstep: a strip of the tower floor out to the lighthouse door.
				{"id": "doorstep", "rect_cm": [725, -263, 830, -176], "height_cm": 0}],
		"bridges": [_bridge("harbour-court", [-450, -50, -250, 50], "harbour", "court"), _bridge("court-north", [-100, -240, 0, -130], "court", "north"),
			_bridge("court-south", [-100, 130, 0, 240], "court", "south"), _bridge("court-rest", [150, -50, 240, 50], "court", "rest-rock"),
			_bridge("rest-tower", [340, -50, 450, 50], "rest-rock", "tower")],
		"stages": [_borrowed_light(), _missing_piece(), _two_promises(), _after_the_first_bell(), _what_carried_you(), _a_welcome_left_on()]}

## Both start on the harbour; the bell is in the court.
static func _borrowed_light() -> Dictionary:
	var stage := _stage("borrowed-light", "p0", [90, -60])
	stage.blocks = [
		_pad("harbour-pad", [-690, -90], "harbour"),
		{"block": "light", "bounds": BOUNDS,
			"lamps": [_lamp("harbour-lamp", [-690, -150], "east", {"pad_id": "harbour-pad"}), _lamp("court-lamp", [100, 95], "west")],
			"mirrors": [_mirror("harbour-mirror", [-500, -150], "harbour", "slash"), _mirror("court-mirror", [-230, 95], "court", "slash")],
			"receivers": [_receiver("harbour-eye", [-500, -95]), _receiver("court-eye", [-230, 45])],
			"routes": {"harbour-court": ["harbour-eye", "court-eye"]}},
		_goal("court-bell", [90, -60], "court")]
	return stage

## Both start at the court bell; the lens waits on the north isle.
static func _missing_piece() -> Dictionary:
	var stage := _stage("missing-piece", "p1", [-190, -50])
	stage.item_starts = {LENS: "north-shelf"}
	stage.blocks = [
		_pad("court-pad", [100, 60], "court"),
		{"block": "light", "bounds": BOUNDS,
			"lamps": [_lamp("court-lamp", [100, 0], "west", {"pad_id": "court-pad"}), _lamp("cradle-lamp", [-150, 116], "west", _in("court-cradle"))],
			"mirrors": [_mirror("north-mirror", [-50, 0], "court", "slash")],
			"receivers": [_receiver("north-eye", [-50, -90]), _receiver("court-glow", [-240, 116])],
			"routes": {"court-north": "north-eye"}},
		{"block": "open_route", "routes": ["harbour-court"]},
		_goal("lens-crest", [-190, -50], "court", {"signal_id": "court-glow"})]
	return stage

## Both start by the lens's cradle; the promises are on the north and south isles.
static func _two_promises() -> Dictionary:
	var stage := _stage("two-promises", "p0", [60, -60])
	stage.blocks = [
		_pad("north-pad", [-50, -440], "north"),
		{"block": "light", "bounds": BOUNDS,
			"lamps": [_lamp("lens-west", [-150, 116], "west", _in("court-cradle")), _lamp("lens-south", [-94, 60], "south", _in("court-cradle")),
				_lamp("north-lamp", [-50, -360], "south", {"pad_id": "north-pad"})],
			"fixed_mirrors": [{"id": "north-turn", "at": [-220, -90], "orientation": "slash"}, {"id": "south-turn", "at": [40, 350], "orientation": "slash"}],
			"mirrors": [_mirror("upper-mirror", [-220, 116], "court", "slash"), _mirror("south-mirror", [-94, 350], "south", "slash")],
			"receivers": [_receiver("north-promise", [-80, -90]), _receiver("south-promise", [40, 280]), _receiver("south-way", [-50, 280])],
			"routes": {"court-north": "north-promise", "court-south": ["south-way", "south-promise"]}},
		{"block": "open_route", "routes": ["harbour-court"]},
		_goal("promise-crest", [60, -60], "court", {"all": [{"signal_id": "north-promise"}, {"signal_id": "south-promise"}]})]
	return stage

## Both start in the court; the bell is on the tower.
static func _after_the_first_bell() -> Dictionary:
	var stage := _stage("after-the-first-bell", "p1", [700, 100])
	stage.blocks = [
		_pad("path-pad", [-200, 400], "south"),
		{"block": "light", "bounds": BOUNDS,
			"lamps": [_lamp("path-lamp", [-200, 350], "east", {"pad_id": "path-pad"}), _lamp("rest-lamp", [320, -80], "west"), _lamp("beacon-lamp", [800, -120], "west")],
			"fixed_mirrors": [{"id": "path-mirror", "at": [56, 350], "orientation": "slash"}, {"id": "second-turn", "at": [56, 30], "orientation": "slash"}, {"id": "first-turn", "at": [56, -20], "orientation": "slash"}],
			"selectors": [{"id": "path-selector", "at": [-120, 420], "surface": "south", "owner": "p0", "values": ["off", "first", "second"], "initial": "off",
				"optics": {"off": {"path-lamp": {"enabled": false}}, "first": {"second-turn": {"enabled": false}}, "second": {"second-turn": {"enabled": true}}}}],
			"mirrors": [_mirror("rest-mirror", [260, -80], "rest-rock", "backslash"), _mirror("tower-mirror", [490, -120], "tower", "backslash")],
			"receivers": [_receiver("first-path", [310, -20]), _receiver("second-path", [500, 30]), _receiver("rest-eye", [260, 70]), _receiver("tower-path", [490, -70])],
			"routes": {"court-rest": ["first-path", "rest-eye"], "rest-tower": ["second-path", "tower-path"]}},
		{"block": "open_route", "routes": ["harbour-court", "court-north", "court-south"]},
		_goal("tower-bell", [700, 100], "tower")]
	return stage

## Both start at the tower bell; the lens rests in its cradle in the court.
static func _what_carried_you() -> Dictionary:
	var stage := _stage("what-carried-you", "p0", [720, -90])
	# From the court's edge to Rest Rock's perch: caught there, or it lands in it.
	stage.throws = [{"id": "lens-throw", "mark": {"position_cm": [110, -90], "surface_id": "court", "height_cm": 0, "radius_cm": 30}, "to": "rest-perch", "flight_ticks": 60, "catch_cm": 60}]
	stage.blocks = [
		_pad("tower-pad", [790, 0], "tower"),
		{"block": "light", "bounds": BOUNDS,
			"lamps": [_lamp("cradle-lamp", [-94, 60], "east", _in("court-cradle")), _lamp("perch-lamp", [320, -60], "west", _in("rest-perch")),
				_lamp("tower-lamp", [790, -60], "west", {"pad_id": "tower-pad"}), _lamp("projector-lamp", [610, 30], "west", _in("tower-projector"))],
			"receivers": [_receiver("cradle-eye", [130, 60]), _receiver("perch-eye", [130, -60]), _receiver("tower-eye", [480, -60]), _receiver("projector-eye", [480, 30])],
			"routes": {"court-rest": ["cradle-eye", "perch-eye"], "rest-tower": ["tower-eye", "projector-eye"]}},
		{"block": "open_route", "routes": ["harbour-court", "court-north", "court-south"]},
		_goal("projector-crest", [720, -90], "tower", _in("tower-projector"))]
	return stage

## Both start by the projector. The climax: the lighthouse's two jobs at once. The
## bellows at the tower's foot, trodden by a pip, keep the keeper's lamp fed (it burns
## only while a pip stands on them) and the lamp lights the gallery ladder; up on the
## gallery the lens crank turns the big lens south, west or north, and only west lands
## the beam on the harbour. The goal is the keeper's step beside the bellows: both pips
## stand there once the lens is set and the beam is home (the
## finale's ending starts from there, content/endings/sleeping_lighthouse.gd). The
## ladder leans from the floor's back edge, west of the door, to the gallery deck, 200 cm up.
## The bellows only feed the keeper's lamp, so the ladder stays lit while a pip treads
## them; the lens burns by itself, so once it is set west the beam stays home and both
## pips can stand on the step together (the bellows can't sit on the step: the checker keeps
## a pad and a goal from drawing into each other, and their reaches barely meet).
## The lens's three beams stand 40 apart in a row, the west one first so its beam leaves clear.
static func _a_welcome_left_on() -> Dictionary:
	var stage := _stage("a-welcome-left-on", "p1", [798, -90])
	stage.blocks = [
		{"block": "pad", "id": "bellows", "at": [802, -158], "surface": "tower", "owner": "p0", "radius": 60, "style": "bellows"},
		{"block": "light", "bounds": BOUNDS,
			"lamps": [_lamp("keeper-lamp", [700, -172], "west", {"pad_id": "bellows"}),
				_lamp("lens-west", [640, -125], "west"), _lamp("lens-north", [680, -125], "north"), _lamp("lens-south", [720, -125], "south")],
			"selectors": [{"id": "lens-crank", "at": [672, -330], "surface": "gallery", "height": 200, "owner": "p0",
				"values": ["south", "west", "north"], "initial": "south",
				"optics": {"south": _lens_beams("south"), "west": _lens_beams("west"), "north": _lens_beams("north")}}],
			"receivers": [_receiver("ladder-eye", [612, -172]), _receiver("home", [-650, -125])],
			"routes": {"gallery-ladder": "ladder-eye"}},
		{"block": "open_route", "routes": ["harbour-court", "court-north", "court-south", "court-rest", "rest-tower"]},
		_ring_goal("keeper-step", [798, -90], "tower", {"signal_id": "home"}, 80)]
	return stage

## The lens at `heading`: that beam on, the other two off.
static func _lens_beams(heading: String) -> Dictionary:
	var beams := {}
	for other: String in ["south", "west", "north"]: beams["lens-" + other] = {"enabled": other == heading}
	return beams

static func _pad(id: String, at: Array, surface: String) -> Dictionary:
	return {"block": "pad", "id": id, "at": at, "surface": surface, "owner": "p0", "radius": 32}

static func _lamp(id: String, at: Array, facing: String, when: Dictionary = {}) -> Dictionary:
	var lamp := {"id": id, "at": at, "facing": facing}
	if not when.is_empty(): lamp["when"] = when
	return lamp

static func _mirror(id: String, at: Array, surface: String, initial: String) -> Dictionary:
	return {"id": id, "at": at, "surface": surface, "owner": "p0", "initial": initial}

static func _receiver(id: String, at: Array) -> Dictionary:
	return {"id": id, "at": at}

## The lens resting at `spot`.
static func _in(spot: String) -> Dictionary:
	return {"item_id": LENS, "spot_id": spot}

static func _goal(id: String, at: Array, surface: String, when: Dictionary = {}, radius: int = 60) -> Dictionary:
	var goal := {"block": "ring_bell", "id": id, "at": at, "surface": surface, "owner": "p1", "radius": radius, "plate": true}
	if not when.is_empty(): goal["when"] = when
	return goal

## A goal both pips stand at together, anywhere in its ring (no split plate).
static func _ring_goal(id: String, at: Array, surface: String, when: Dictionary, radius: int) -> Dictionary:
	var goal := _goal(id, at, surface, when, radius)
	goal.erase("plate")
	return goal

static func _stage(id: String, first: String, goal: Array) -> Dictionary:
	return {"id": id, "version": 1, "first_player_slot": first, "kind": "route_endpoint", "controls": [], "levers": [], "pressure_pads": [], "ball_pads": [],
		"gates": [], "entry_latch_routes": [], "source_policy": {"kind": "route_endpoint", "when": {}}, "receiver_route_cm": [goal.duplicate()], "receiver_action_ticks": 2}

static func _island(id: String, rect: Array) -> Dictionary:
	return {"id": id, "rect_cm": rect, "height_cm": 0}

static func _bridge(id: String, rect: Array, from: String, to: String) -> Dictionary:
	return {"id": id, "rect_cm": rect, "from_surface": from, "to_surface": to, "height_cm": 0}
