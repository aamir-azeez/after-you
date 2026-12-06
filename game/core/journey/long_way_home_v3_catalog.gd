extends RefCounted
## long-way-home@3: the Long Way Home, pinned to the new pieces on open turns
## (core/physical/pieces_rules.gd: 20). Its controls carry no owner, and a
## stage passes back and forth until both pips end a turn at its window, up to its cap.
## Its words are the descriptor's copy and stage_copy, never the
## definition's. Its turns are the fallback until the owner plays it: twice the longest carry-over witness turn, at least 60 s
## (90 s every turn; scripts/chapter_turn_limits.py --suggested).
const OpenControls = preload("res://core/physical/open_controls.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const WORDS := ["title", "subtitle", "hint_a", "hint_b"]
## No crossing is kept owned: a stage ends with both pips at its goal, so no
## pip finishes alone whatever it can reach (tests/test_level_checker.gd).
const OWNED := []
## Turns a stage may take: the first stage teaches the path, ten; the ending's
## two windows and the porch take more arguing, twenty.
const CAPS := {"the-path-you-leave": 10, "a-place-beside-you": 20}
## The Path You Leave (2026-12-05): every crossing on the first stage is a
## swing span (core/physical/pieces_rules.gd), a plank bridge turning on its
## post, and its tiller on the post is the only control that moves it, so a
## way is open exactly while its span lies across it. The court span lies to
## the landing or turns down to a rock in the water; the bank span lies out
## over the water toward nothing or turns up to the same rock; the home span
## on the landing lies across to the garden side or turns right round to the
## rock. The friend reaches the rock only by turning the bank span, and leaves
## it only once the first pip has turned the court span or the home span
## toward it, so both pips work a span and the two halves meet in the middle.
## Turning your own span to the rock takes away your own way on, so you turn
## it back or go the long way round by the upper lane.
## A Place Beside You: the window lights only with the porch shutter down as
## well as the lamp and the gate matching, and the porch is reached only while
## someone stands at the near window inside, so one pip holds the window while
## the other lowers the shutter. Its spans rest where the first stage leaves
## them free: each lies at its rest stop, open, with no tiller to work.
## Swing span blocks (core/blocks/stage_blocks.gd), each starting at its first stop.
const SPANS := [
	{"block": "swing_span", "id": "court-span", "pivot": [-304, 112], "tiller": {"id": "court-swing", "surface": "source-court"},
		"stops": {"landing": "court-landing", "middle": "court-steps"}},
	{"block": "swing_span", "id": "bank-span", "pivot": [-304, 688], "tiller": {"id": "bank-swing", "surface": "partner-bank"},
		"stops": {"away": "bank-rest", "middle": "bank-steps"}},
	{"block": "swing_span", "id": "home-span", "pivot": [-16, 400], "tiller": {"id": "home-swing", "surface": "selector-landing"},
		"stops": {"home": "home-shortcut", "middle": "friend-crossing"}},
]
## The rock the two halves meet on, and the stops the spans add.
const MIDDLE_ROCK := [-352, 352, -256, 448]
const NEW_STOPS := {"court-steps": [[-352, 160, -256, 352], "source-court", "middle-rock"], "bank-rest": [[-544, 640, -352, 736], "partner-bank", "partner-bank"],
	"bank-steps": [[-352, 448, -256, 640], "middle-rock", "partner-bank"]}
## The friend starts on the bank, clear of its span's sweep.
const BANK_START := [-176, 848]
const MATCHED := {"any": [{"all": [{"control_id": "hall-lamp", "value": "rose"}, {"control_id": "walk-gate", "value": "rose"}]}, {"all": [{"control_id": "hall-lamp", "value": "moss"}, {"control_id": "walk-gate", "value": "moss"}]}]}

## The floors and crossings spread out (2026-11-28): a plank bridge that a gate
## holds shut hangs slack, and the old 64 to 128 cm gaps left it too short to
## read, so every gated crossing spans at least 192 cm (tests/test_level_checker.gd
## MIN_SPAN_CM asks 160). New rects of what moved, then the shift of everything
## placed on a moved floor (points: the surface they stand on). The garden walk
## is also wider: 224 cm deep, 96 before. The first stage's floors moved again
## for the swing spans (2026-12-05): each span's two stops meet at one corner.
const ISLANDS := {
	"partner-bank": [-352, 640, -96, 960], "selector-landing": [-64, -64, 32, 400], "recovery-landing": [224, 32, 384, 448], "near-porch": [960, 160, 1088, 288],
	"service-landing": [928, -128, 1088, 64],
	"garden": [384, -32, 768, 320], "drop-landing": [384, -352, 672, -160], "home-room": [1280, -96, 1664, 320], "garden-walk": [704, 512, 1344, 736],
}
const CROSSINGS := {
	"court-landing": [-256, 64, -64, 160], "friend-crossing": [-256, 352, -64, 448], "near-crossing": [768, 176, 960, 272], "porch-door": [1088, 176, 1280, 272],
	"garden-arch": [704, 320, 768, 512], "garden-door": [1280, 320, 1344, 512],
	"service-up": [768, -32, 928, 64], "service-down": [1088, -32, 1280, 64],
	"home-shortcut": [32, 352, 224, 448], "drop-garden": [576, -224, 672, -32],
}
const SHIFT := {"near-porch": [64, 0], "service-landing": [64, 0], "home-room": [160, 0], "garden-walk": [0, 176]}
## Controls moved onto what they work (2026-12-04, controls integrated with the level):
## the walk gate stands at the garden door's foot. The porch plate stands in the
## garden at the foot of the near crossing it holds open (2026-12-05, short links):
## [x, y] or [x, y, the floor it moves to]. The walk gate stands at the garden door's arch, which is
## its own gate, and the hall lamp stands in the garden at the foot of the garden arch it lights
## (2026-12-05), so each control is joined to the crossing it works.
const MOVED := {"walk-gate": [1236, 548], "near-window": [704, 176, "garden"], "hall-lamp": [520, 262, "garden"]}
## The partner's walk, one leg at a time through the new crossings.
const ROUTES := {
	"the-path-you-leave": [[-176, 848], [-232, 760], [-304, 600], [-304, 400], [-112, 400], [-56, 344], [48, 344], [80, 400], [300, 400], [300, 240], [640, 224]],
	"a-place-beside-you": [[736, 32], [736, 288], [736, 624], [800, 624], [1312, 624], [1312, 272], [1568, 272], [1568, 96]],
}

static func definition() -> Dictionary:
	var level: Dictionary = _base_definition_v2().duplicate(true)
	level.version = 3
	level.islands.append(_base_island("middle-rock", MIDDLE_ROCK.duplicate(), 0))
	for id: String in NEW_STOPS:
		var stop: Array = NEW_STOPS[id]
		level.bridges.append(_base_bridge(id, stop[0].duplicate(), stop[1], stop[2]))
	level.starts.p1.position_cm = BANK_START.duplicate()
	# The porch plate holds the near crossing only; the porch door opens on the shutter
	# beside it, so each control works what it stands at.
	for gate: Dictionary in level.stages[1].gates:
		if gate.route_id == "porch-door": gate.when = {"control_id": "porch-shutter", "value": "down"}
	_swing_spans(level)
	level = StageBlocks.expand(level)
	PiecesRules.pin(level, CAPS)
	level.turn_limits = {"a_ticks":2700,"b_ticks":2700}
	OpenControls.open_crossings(level, OWNED)
	for field: String in WORDS:
		level.erase(field)
		for stage: Dictionary in level.stages: stage.erase(field)
	level.stages[1].goal_policy.when = {"all": [{"control_id": "porch-shutter", "value": "down"}, MATCHED.duplicate(true)]}
	_spread(level)
	return level

## The first stage: one tiller a span on its post, each stop open while the
## tiller points the span at it; the upper lane's stairs and the drop stay open,
## and the window is lit from the start. The second: every span at rest, open.
static func _swing_spans(level: Dictionary) -> void:
	var path: Dictionary = level.stages[0]
	path.controls = []
	path.gates = [{"route_id": "upper-stair"}, {"route_id": "recovery-stair"}, {"route_id": "drop-garden"}]
	path.entry_latch_routes = []
	path.source_policy = {"kind": "route_endpoint", "when": {}}
	path.goal_policy = {"kind": "ring", "when": {}}
	path.blocks = SPANS.duplicate(true)
	level.stages[1].blocks = SPANS.map(func(span: Dictionary) -> Dictionary:
		var resting := span.duplicate(true)
		resting.erase("tiller")
		return resting)

static func _spread(level: Dictionary) -> void:
	for island: Dictionary in level.islands:
		if ISLANDS.has(island.id): island.rect_cm = ISLANDS[island.id].duplicate()
	for route: Dictionary in level.bridges + level.stairs:
		if CROSSINGS.has(route.id): route.rect_cm = CROSSINGS[route.id].duplicate()
	for start: Dictionary in level.starts.values(): _shift(start)
	for stage: Dictionary in level.stages:
		for field: String in ["controls", "levers", "pressure_pads", "ball_pads"]:
			for spot: Dictionary in stage.get(field, []):
				_shift(spot)
				if not MOVED.has(spot.id): continue
				var moved: Array = MOVED[spot.id]
				spot.position_cm = [moved[0], moved[1]]
				if moved.size() > 2:
					spot.surface_id = moved[2]
					spot.height_cm = _floor_height(level, str(moved[2]))
		_shift(stage.goal)
		_shift(stage.source_policy.get("endpoint", {}))
		stage.receiver_route_cm = ROUTES[stage.id].duplicate(true)

static func _floor_height(level: Dictionary, id: String) -> int:
	for island: Dictionary in level.islands:
		if island.id == id: return int(island.height_cm)
	return 0

static func _shift(spot: Dictionary) -> void:
	if not SHIFT.has(spot.get("surface_id", "")): return
	spot.position_cm = [int(spot.position_cm[0]) + int(SHIFT[spot.surface_id][0]), int(spot.position_cm[1]) + int(SHIFT[spot.surface_id][1])]

# The authored base this chapter is built from.
const GoalPlate = preload("res://core/goal_plate.gd")

static func _base_definition() -> Dictionary:
	return {"schema_version":7,"simulation_version":7,"id":"long-way-home","version":1,"title":"Long Way Home","premium":true,
		"starts":{"p0":{"position_cm":[-528,64],"height_cm":0,"surface_id":"source-court"},"p1":{"position_cm":[-416,400],"height_cm":0,"surface_id":"partner-bank"}},"props":[],
		"islands":[_base_island("source-court",[-640,-352,-256,160],0),_base_island("partner-bank",[-640,224,-256,544],0),_base_island("selector-landing",[-64,-64,192,320],0),
			_base_island("upper-lane",[-64,-352,480,-160],160),_base_island("drop-landing",[512,-320,640,-160],0),_base_island("recovery-landing",[288,32,384,128],0),_base_island("garden",[384,-96,768,320],0),
			_base_island("service-landing",[864,-128,1024,64],96),_base_island("near-porch",[896,160,1024,288],0),_base_island("garden-walk",[704,384,1184,480],0),_base_island("home-room",[1120,-96,1504,320],0)],
		"stairs":[_base_stair("upper-stair",[-256,-288,-64,-192],"x","source-court","upper-lane",0,160,"p0"),
			_base_stair("recovery-stair",[288,-160,384,32],"z","upper-lane","recovery-landing",160,0,"p0"),
			_base_stair("service-up",[768,-64,864,32],"x","garden","service-landing",0,96,"p1"),
			_base_stair("service-down",[1024,-64,1120,32],"x","service-landing","home-room",96,0,"p1")],
		"bridges":[_base_bridge("court-landing",[-256,-48,-64,48],"source-court","selector-landing","p0"),
			_base_bridge("friend-crossing",[-256,224,-64,320],"partner-bank","selector-landing","p1"),
			_base_bridge("home-shortcut",[192,32,384,128],"selector-landing","garden"),
			_base_bridge("drop-garden",[528,-160,624,-96],"drop-landing","garden","p0"),
			_base_bridge("near-crossing",[768,176,896,272],"garden","near-porch","p0"),
			_base_bridge("porch-door",[1024,176,1120,272],"near-porch","home-room","p0"),
			_base_bridge("garden-arch",[704,320,768,384],"garden","garden-walk","p0"),
			_base_bridge("garden-door",[1120,320,1184,384],"garden-walk","home-room","p0")],
		"drops":[{"id":"garden-descent","rect_cm":[416,-264,464,-216],"surface_id":"upper-lane","destination_surface":"drop-landing","height_cm":0}],
		"stages":[_base_leave_a_path(),_base_welcome_home()]}

## The house and the first stage, with a finale of three ways to win.
## It plays only rules 9.
static func _base_definition_v2() -> Dictionary:
	var level := _base_definition()
	level.version = 2
	level.simulation_version = 9
	level.stages = [_base_leave_a_path(), _base_welcome_home_v2()]
	return level

static func _base_leave_a_path() -> Dictionary:
	return {"id":"the-path-you-leave","version":1,"title":"The Path You Leave","first_player_slot":"p0","kind":"route_endpoint","levers":[],"pressure_pads":[],"ball_pads":[],
		"controls":[_base_selector("path-selector",[32,48],"selector-landing","p0",["home","friend"],"home"),_base_selector("return-selector",[32,304],"selector-landing","p1",["bank","garden"],"bank")],
		"gates":[{"route_id":"court-landing"},{"route_id":"upper-stair"},{"route_id":"recovery-stair"},{"route_id":"drop-garden"},
			{"route_id":"friend-crossing","when":{"all":[{"control_id":"path-selector","value":"friend"},{"control_id":"return-selector","value":"bank"}]}},
			{"route_id":"home-shortcut","when":{"any":[{"control_id":"path-selector","value":"home"},{"control_id":"return-selector","value":"garden"}]}}],
		"entry_latch_routes":["friend-crossing","home-shortcut"],
		"source_policy":{"kind":"route_endpoint","when":{"control_id":"path-selector","value":"friend"},"endpoint":_base_point("garden-wait",[640,32],"garden","p0",64)},
		"goal_policy":{"kind":"ring","when":{"control_id":"return-selector","value":"garden"}},"goal":GoalPlate.plated(_base_point("garden-window",[640,224],"garden","p1",28)),
		"receiver_route_cm":[[-416,304],[-16,304],[128,224],[128,80],[512,80],[640,224]],"receiver_action_ticks":2,
		"hint_a":"Leave a trail for your partner and then go to the garden on your own.","hint_b":"Reach the garden."}

static func _base_welcome_home() -> Dictionary:
	var near: Dictionary={"id":"near","pad_id":"near-window","receiver_route_cm":[[704,224],[960,224],[1168,224],[1408,96]],"receiver_action_ticks":2}
	var garden: Dictionary={"id":"garden","pad_id":"garden-window","receiver_route_cm":[[736,288],[736,432],[1152,432],[1152,272],[1408,96]],"receiver_action_ticks":1}
	return {"id":"a-place-beside-you","version":1,"title":"A Place Beside You","first_player_slot":"p1","kind":"choice_pad","controls":[],"ball_pads":[],
		"levers":[_base_point("porch-shutter",[960,224],"near-porch","p0",28)],
		"pressure_pads":[_base_point("near-window",[1200,32],"home-room","p1",36),_base_point("garden-window",[1200,144],"home-room","p1",36)],
		"gates":[{"route_id":"service-up"},{"route_id":"service-down"},
			{"route_id":"near-crossing","when":{"pad_id":"near-window"}},
			{"route_id":"porch-door","when":{"all":[{"pad_id":"near-window"},{"lever_id":"porch-shutter"}]}},
			{"route_id":"garden-arch","when":{"pad_id":"garden-window"}},{"route_id":"garden-door","when":{"pad_id":"garden-window"}}],
		"entry_latch_routes":["near-crossing","porch-door","garden-arch","garden-door"],
		"source_policy":{"kind":"choice_pad","branches":[near,garden]},"goal_policy":{"kind":"ring"},"goal":GoalPlate.plated(_base_point("second-window",[1408,96],"home-room","p0",28)),
		"receiver_route_cm":near.receiver_route_cm,"receiver_action_ticks":2,
		"hint_a":"Pick a window to greet your partner when they come home.","hint_b":"Follow the open path and light the second window."}

## A holds the porch window, or lights the hall lamp and waits at the garden
## window, or both. B owns the porch shutter (the door needs it down, the
## window needs it up) and the gate, which opens the garden door only when it
## matches the lamp.
static func _base_welcome_home_v2() -> Dictionary:
	var lamp_on: Dictionary={"any":[{"control_id":"hall-lamp","value":"rose"},{"control_id":"hall-lamp","value":"moss"}]}
	var code: Dictionary={"any":[{"all":[{"control_id":"hall-lamp","value":"rose"},{"control_id":"walk-gate","value":"rose"}]},{"all":[{"control_id":"hall-lamp","value":"moss"},{"control_id":"walk-gate","value":"moss"}]}]}
	var lamp: Dictionary=_base_selector("hall-lamp",[944,-96],"service-landing","p1",["off","rose","moss"],"off")
	lamp.height_cm=96
	return {"id":"a-place-beside-you","version":1,"title":"A Place Beside You","first_player_slot":"p1","kind":"route_endpoint","ball_pads":[],"levers":[],
		"controls":[lamp,_base_selector("porch-shutter",[960,224],"near-porch","p0",["up","down"],"up"),_base_selector("walk-gate",[800,448],"garden-walk","p0",["shut","rose","moss"],"shut")],
		"pressure_pads":[_base_point("near-window",[1200,32],"home-room","p1",36),_base_point("garden-window",[1200,144],"home-room","p1",36)],
		"gates":[{"route_id":"service-up"},{"route_id":"service-down"},
			{"route_id":"near-crossing","when":{"pad_id":"near-window"}},
			{"route_id":"porch-door","when":{"all":[{"pad_id":"near-window"},{"control_id":"porch-shutter","value":"down"}]}},
			{"route_id":"garden-arch","when":lamp_on.duplicate(true)},{"route_id":"garden-door","when":code.duplicate(true)}],
		"entry_latch_routes":["near-crossing","porch-door","garden-arch","garden-door"],
		"source_policy":{"kind":"route_endpoint","when":{"any":[{"pad_id":"near-window"},{"all":[{"pad_id":"garden-window"},lamp_on.duplicate(true)]}]}},
		"goal_policy":{"kind":"ring","when":{"any":[{"all":[{"pad_id":"near-window"},{"control_id":"porch-shutter","value":"up"}]},code.duplicate(true)]}},
		"goal":GoalPlate.plated(_base_point("second-window",[1408,96],"home-room","p0",28)),
		"receiver_route_cm":[[736,32],[736,288],[736,448],[800,448],[1152,448],[1152,272],[1408,272],[1408,96]],"receiver_action_ticks":4,
		"hint_a":"Wait at the porch window or light the hall lamp and wait at the garden window.",
		"hint_b":"Follow the trail they left behind. Match the gate to the lamp and light the second window."}

static func _base_island(id: String, rect: Array, height: int) -> Dictionary:
	return {"id":id,"rect_cm":rect,"height_cm":height}

static func _base_bridge(id: String, rect: Array, from: String, to: String, owner: String="") -> Dictionary:
	return {"id":id,"rect_cm":rect,"from_surface":from,"to_surface":to,"height_cm":0,"owner_slot":owner}

static func _base_stair(id: String, rect: Array, axis: String, from: String, to: String, low: int, high: int, owner: String) -> Dictionary:
	return {"id":id,"rect_cm":rect,"axis":axis,"from_surface":from,"to_surface":to,"from_height_cm":low,"to_height_cm":high,"owner_slot":owner}

static func _base_point(id: String, position: Array, surface: String, owner: String, radius: int) -> Dictionary:
	return {"id":id,"position_cm":position,"surface_id":surface,"height_cm":0,"owner_slot":owner,"radius_cm":radius}

static func _base_selector(id: String, position: Array, surface: String, owner: String, values: Array, initial: String) -> Dictionary:
	var result:=_base_point(id,position,surface,owner,28)
	result.merge({"kind":"selector","values":values,"initial":initial})
	return result
