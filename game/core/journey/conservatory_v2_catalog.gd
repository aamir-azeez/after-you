extends RefCounted
## conservatory@2: the Conservatory, pinned to open controls and open turns
## (core/physical/open_turns.gd: 14). Its controls carry no owner, and a
## stage passes back and forth until both pips end a turn in its lit garden, up to its cap.
## Its words are the descriptor's copy and stage_copy, never the
## definition's. Its turns are the fallback until the owner plays it: twice the longest carry-over witness turn, at least 60 s
## (60 s every turn; scripts/chapter_turn_limits.py --suggested).
##
## A Light Above: with open controls the second spirit could turn the court's
## two forks itself, light the top steps and finish alone. So the forks stand
## on a balcony over the court's west side, at the gallery's height, that only
## the first spirit reaches: it starts up there, and its one way down is a
## hatch on the balcony's west side, clear of the walk between the forks. The
## forks keep their places on the light's plane, so the light runs as before.
## The hatch is bolted from below (the owner, 2026-11-16: both pips work a
## control on every stage): a bolt lever on the court, west of the balcony,
## opens it, so the second spirit lets the first one down. The first turn ends
## at the hatch-wait spot on the balcony, beside the hatch. The second spirit
## walks under the balcony as it walks under the gallery.
##
## The Way Light Returns has a return shutter held by a pad in the
## lower room rather than a lever, so the shutter stays up only while someone
## stands on it, away from both returns: it holds the room return, and a
## second plate on the court holds the court return. One spirit holds a plate
## while the other turns the final mirror and comes back, by either door.
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const WORDS := ["title", "subtitle", "hint_a", "hint_b"]
const BALCONY := "fork-balcony"
const BALCONY_HEIGHT := 160
## Over the court, around both forks (each 28 cm in radius).
const BALCONY_RECT := [-512, -400, -368, 176]
const FORKS := ["court-fork", "high-return"]
const START := [-416, -224]
const BOLT := {"id": "hatch-bolt", "position_cm": [-584, -48], "radius_cm": 28, "surface_id": "court", "height_cm": 0}
const HATCH := {"id": "balcony-hatch", "rect_cm": [-504, -24, -464, 24], "surface_id": BALCONY, "destination_surface": "court", "height_cm": 0, "requires_lever": "hatch-bolt"}
const SHUTTER := {"id": "return-shutter", "position_cm": [376, 56], "radius_cm": 28, "surface_id": "lower-room", "height_cm": 0}
const COURT_SHUTTER := {"id": "court-shutter", "position_cm": [-215, 56], "radius_cm": 28, "surface_id": "court", "height_cm": 0}
## No crossing is kept owned: a stage ends with both pips at its goal, so no
## pip finishes alone whatever it can reach (tests/test_level_checker.gd).
const OWNED := []
## Turns a stage may take: A Light Above, ten; the ending's two lights, twenty.
const CAPS := {"a-light-above": 10, "the-way-light-returns": 20}
## The balcony's timber posts, solid (Navigation obstacles on the court), 12 cm
## square: a pip walks round them, never through. Just inside its corners and
## halfway along, clear of the court's floor seams.
const POSTS := [[-496, -404], [-397, -404], [-496, -112], [-397, -112], [-496, 166], [-397, 166]]
const POST_CM := 12
const WAIT := {"id": "hatch-wait", "position_cm": [-432, -64], "surface_id": BALCONY, "height_cm": BALCONY_HEIGHT, "owner_slot": "p0", "radius_cm": 40}

static func definition() -> Dictionary:
	var level: Dictionary = _base_definition().duplicate(true)
	level.version = 2
	OpenTurns.pin(level, CAPS)
	level.turn_limits = {"a_ticks":1800,"b_ticks":1800}
	OpenControls.open_crossings(level, OWNED)
	for field: String in WORDS:
		level.erase(field)
		for stage: Dictionary in level.stages: stage.erase(field)
	level.islands.append({"id": BALCONY, "rect_cm": BALCONY_RECT.duplicate(), "height_cm": BALCONY_HEIGHT})
	level.drops.append(HATCH.duplicate(true))
	var obstacles: Array = level.get_or_add("obstacles", [])
	for index in range(POSTS.size()):
		var at: Array = POSTS[index]
		var half := POST_CM / 2
		obstacles.append({"id": "balcony-post-%d" % (index + 1), "rect_cm": [at[0] - half, at[1] - half, at[0] + half, at[1] + half], "surface_id": "court"})
	level.starts.p0 = {"position_cm": START.duplicate(), "height_cm": BALCONY_HEIGHT, "surface_id": BALCONY}
	var first: Dictionary = level.stages[0]
	for control: Dictionary in first.controls:
		if control.id in FORKS:
			control.surface_id = BALCONY
			control.height_cm = BALCONY_HEIGHT
	first.levers.append(BOLT.duplicate(true))
	first.source_policy["endpoint"] = WAIT.duplicate(true)
	var returns: Dictionary = level.stages[1]
	returns.levers = returns.levers.filter(func(lever: Dictionary) -> bool: return lever.id != SHUTTER.id)
	returns.pressure_pads.append(SHUTTER.duplicate(true))
	returns.pressure_pads.append(COURT_SHUTTER.duplicate(true))
	for gate: Dictionary in returns.gates:
		if gate.get("when", {}) == {"lever_id": SHUTTER.id}: gate.when = {"pad_id": COURT_SHUTTER.id if gate.route_id == "court-return" else SHUTTER.id}
	_spread(level)
	return level

## The floors spread out (2026-11-28): a plank bridge that a gate holds shut
## hangs slack, and the old 64 and 96 cm gaps left it too short to read, so every
## gated crossing spans at least 160 cm. The mirror room moved east 96 cm, the
## lower room 64 and the garden 128; everything placed on them moved with them.
const SPREAD_CM := {"mirror-room": [96, 0], "lower-room": [64, 0], "garden": [128, 0]}
const CROSSINGS := {
	"court-return": [-160, 16, 0, 96], "room-return": [192, 16, 384, 96], "garden-door": [512, -32, 672, 64],
	"lower-crossing": [-160, 160, 384, 256],
}
## The recovery landing and its stair stand north of the mirror room, clear of it
## in plan (tests/test_level_checker.gd stacked): the landing used to hang over
## the room, its underside and the stair running through the room's floor and the
## final mirror's post.
const STAIR_CM := [128, -120, 384, -52]
const HATCH_CM := [456, -264, 504, -216]
## Light and walks laid by hand (cm), for what stands on the moved floors.
const FIELD_SHIFT := {"return-lamp": 96, "final-mirror": 96, "second-light": 96, "room-warm": 96,
	"garden-lamp": 128, "crossing-light": 128, "south-warm": 128, "lower-fork": 128, "crossing-return": 128}
const ROUTES := {
	"a-light-above": [[-208, -256], [384, -256], [384, -192], [480, -192], [480, -240], [480, 16], [880, 16], [880, 160]],
	"the-way-light-returns": [[-304, 208], [448, 208], [416, 64], [96, 64], [96, 0], [96, 64], [448, 64], [448, 16], [880, 16], [880, 64]],
}

static func _spread(level: Dictionary) -> void:
	for island: Dictionary in level.islands:
		if SPREAD_CM.has(island.id): island.rect_cm = [island.rect_cm[0] + SPREAD_CM[island.id][0], island.rect_cm[1], island.rect_cm[2] + SPREAD_CM[island.id][0], island.rect_cm[3]]
	for route: Dictionary in level.bridges:
		if CROSSINGS.has(route.id): route.rect_cm = CROSSINGS[route.id].duplicate()
	for route: Dictionary in level.stairs:
		if route.id == "recovery-stair": route.rect_cm = STAIR_CM.duplicate()
	for drop: Dictionary in level.drops:
		if drop.id == "gallery-hatch": drop.rect_cm = HATCH_CM.duplicate()
	for stage: Dictionary in level.stages:
		for field: String in ["controls", "levers", "pressure_pads", "ball_pads"]:
			for spot: Dictionary in stage.get(field, []): _shift(spot)
		_shift(stage.goal)
		_shift(stage.source_policy.get("endpoint", {}))
		stage.receiver_route_cm = ROUTES[stage.id].duplicate(true)
		var shifts: Dictionary = {}
		for control: Dictionary in stage.controls:
			if SPREAD_CM.has(control.surface_id): shifts[control.id] = SPREAD_CM[control.surface_id][0]
		var field: Dictionary = stage.optical_field
		field.bounds_cm = [-704, -512, 1056, 384]
		for mirror: Dictionary in field.mirrors:
			if shifts.has(mirror.id): mirror.position_cm = [mirror.position_cm[0] + shifts[mirror.id], mirror.position_cm[1]]
		for list: String in ["emitters", "receivers"]:
			for item: Dictionary in field[list]:
				if FIELD_SHIFT.has(item.id): item.position_cm = [item.position_cm[0] + FIELD_SHIFT[item.id], item.position_cm[1]]

static func _shift(spot: Dictionary) -> void:
	if not SPREAD_CM.has(spot.get("surface_id", "")): return
	spot.position_cm = [int(spot.position_cm[0]) + int(SPREAD_CM[spot.surface_id][0]), int(spot.position_cm[1])]

# The authored base this chapter is built from.
const GoalPlate = preload("res://core/goal_plate.gd")

static func _base_definition() -> Dictionary:
	return {"schema_version":7,"simulation_version":7,"id":"conservatory","version":1,"title":"Conservatory","premium":true,
		"starts":{"p0":{"position_cm":[-528,144],"height_cm":0,"surface_id":"court"},"p1":{"position_cm":[-208,-256],"height_cm":0,"surface_id":"court"}},"props":[],
		"islands":[_base_island("court",[-640,-448,-160,320],0),_base_island("gallery",[32,-448,672,-128],160),_base_island("recovery-landing",[32,-128,128,-52],160),
			_base_island("lower-room",[320,-320,448,320],0),_base_island("garden",[544,-128,864,320],0),_base_island("mirror-room",[-96,-28,96,96],0)],
		"stairs":[_base_stair("high-stair",[-160,-304,32,-208],"court","gallery",0,160),_base_stair("recovery-stair",[128,-120,320,-52],"recovery-landing","lower-room",160,0)],
		"bridges":[_base_bridge("garden-door",[448,-32,544,64],"lower-room","garden"),_base_bridge("lower-crossing",[-160,160,320,256],"court","lower-room","p0"),
			_base_bridge("court-return",[-160,16,-96,96],"court","mirror-room","p0"),_base_bridge("room-return",[96,16,320,96],"mirror-room","lower-room","p0")],
		"drops":[{"id":"gallery-hatch","rect_cm":[392,-264,440,-216],"surface_id":"gallery","destination_surface":"lower-room","height_cm":0}],
		"stages":[_base_first(),_base_second()]}

static func _base_first() -> Dictionary:
	var controls: Array=[_base_mirror("court-fork",[-416,128],"court","p0",0,"backslash"),_base_mirror("high-return",[-416,-352],"court","p0",0,"backslash"),
		_base_mirror("preserved-turn",[-224,-352],"court","p0",0,"backslash"),_base_mirror("gallery-fork",[384,-352],"gallery","p1",160,"backslash"),_base_mirror("garden-return",[384,-192],"gallery","p1",160,"backslash")]
	var field:=_base_field(controls,[_base_emitter("court-lamp",[-592,128],"east"),_base_emitter("gallery-lamp",[192,-352],"east")],
		[_base_receiver("high-light",[-224,-196]),_base_receiver("low-warm",[-416,288]),_base_receiver("garden-light",[192,-192]),_base_receiver("east-warm",[576,-192])])
	return {"id":"a-light-above","version":1,"title":"A Light Above","first_player_slot":"p0","kind":"signal_route","controls":controls,"optical_field":field,"levers":[],"pressure_pads":[],"ball_pads":[],
		"gates":[{"route_id":"high-stair","when":{"signal_id":"high-light"}},{"route_id":"recovery-stair"},{"route_id":"garden-door","when":{"signal_id":"garden-light"}}],
		"entry_latch_routes":["high-stair","garden-door"],"source_policy":{"kind":"signal_route","when":{"signal_id":"high-light"}},
		"goal_policy":{"kind":"ring","when":{"all":[{"signal_id":"high-light"},{"signal_id":"garden-light"}]}},"goal":GoalPlate.plated(_base_point("first-garden",[752,160],"garden","p1",28)),
		"receiver_route_cm":[[-208,-256],[384,-256],[384,-192],[416,-192],[416,-240],[416,16],[752,16],[752,160]],"receiver_action_ticks":2,
		"hint_a":"Point the light at the top steps.","hint_b":"Reach the garden."}

static func _base_second() -> Dictionary:
	var controls: Array=[_base_mirror("lower-fork",[592,160],"garden","p1",0,"backslash"),_base_mirror("crossing-return",[592,-64],"garden","p1",0,"backslash"),_base_mirror("final-mirror",[0,0],"mirror-room","p0",0,"backslash")]
	var field:=_base_field(controls,[_base_emitter("garden-lamp",[784,160],"west"),_base_emitter("return-lamp",[-48,0],"east")],
		[_base_receiver("crossing-light",[784,-64]),_base_receiver("south-warm",[592,288]),_base_receiver("second-light",[0,-80]),_base_receiver("room-warm",[0,64])])
	return {"id":"the-way-light-returns","version":1,"title":"The Way Light Returns","first_player_slot":"p1","kind":"signal_route","controls":controls,"optical_field":field,"pressure_pads":[],"ball_pads":[],
		"levers":[_base_point("return-shutter",[352,64],"lower-room","p0",28)],
		"gates":[{"route_id":"lower-crossing","when":{"signal_id":"crossing-light"}},{"route_id":"court-return","when":{"lever_id":"return-shutter"}},{"route_id":"room-return","when":{"lever_id":"return-shutter"}}],
		"entry_latch_routes":["lower-crossing"],"source_policy":{"kind":"signal_route","when":{"signal_id":"crossing-light"},"endpoint":_base_point("garden-wait",[656,64],"garden","p1",96)},
		"goal_policy":{"kind":"ring","when":{"all":[{"signal_id":"crossing-light"},{"signal_id":"second-light"}]}},"goal":GoalPlate.plated(_base_point("two-lights",[752,64],"garden","p0",28)),
		"receiver_route_cm":[[-304,208],[384,208],[352,64],[0,64],[0,0],[0,64],[384,64],[384,16],[752,16],[752,64]],"receiver_action_ticks":3,
		"hint_a":"Leave the lower crossing lit and wait in the garden.","hint_b":"Open the return shutter and bring both lights to the garden."}

static func _base_field(controls: Array, emitters: Array, receivers: Array) -> Dictionary:
	var mirrors: Array=[]
	for control: Dictionary in controls:
		mirrors.append({"id":control.id,"position_cm":control.position_cm.duplicate(),"enabled":true,"orientation":control.initial})
	return {"schema_version":1,"bounds_cm":[-704,-512,928,384],"emitters":emitters,"mirrors":mirrors,"receivers":receivers,"blockers":[]}

static func _base_mirror(id: String, position: Array, surface: String, owner: String, height: int, initial: String) -> Dictionary:
	var result:=_base_point(id,position,surface,owner,28)
	result.merge({"kind":"mirror","height_cm":height,"initial":initial,"values":["slash","backslash"]},true)
	return result

static func _base_emitter(id: String, position: Array, direction: String) -> Dictionary:
	return {"id":id,"position_cm":position,"enabled":true,"direction":direction}

static func _base_receiver(id: String, position: Array) -> Dictionary:
	return {"id":id,"position_cm":position,"enabled":true}

static func _base_point(id: String, position: Array, surface: String, owner: String, radius: int) -> Dictionary:
	return {"id":id,"position_cm":position,"surface_id":surface,"height_cm":0,"owner_slot":owner,"radius_cm":radius}

static func _base_island(id: String, rect: Array, height: int) -> Dictionary:
	return {"id":id,"rect_cm":rect,"height_cm":height}

static func _base_bridge(id: String, rect: Array, from: String, to: String, owner: String="") -> Dictionary:
	return {"id":id,"rect_cm":rect,"height_cm":0,"from_surface":from,"to_surface":to,"owner_slot":owner}

static func _base_stair(id: String, rect: Array, from: String, to: String, low: int, high: int) -> Dictionary:
	return {"id":id,"rect_cm":rect,"axis":"x","from_surface":from,"to_surface":to,"from_height_cm":low,"to_height_cm":high,"owner_slot":"p1"}
