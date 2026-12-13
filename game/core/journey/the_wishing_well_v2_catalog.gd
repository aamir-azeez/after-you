extends RefCounted
## the-wishing-well@2: the Wishing Well on the shared journey rules, pinned to
## open turns with the new pieces (core/physical/pieces_rules.gd: 20), so a
## stage passes back and forth until both pips end a turn at its bell, up to
## its cap, and thrown and carried items play. The well, rope and story in
## short walks (the rope-walks span 192 cm since 2026-11-28, so they hang long enough to read): the west end is 7.2 m further in (the cliff steps, the gate
## step and the starts move with it), the tower ends just past the winch, and
## the garden has a stream with a plank over it.
##   1 go-on-ahead (the host's pip first): a step in the garden holds the cliff
##     steps, the bucket rope at the bottom of the well holds the long stair,
##     and the ladder step beside the lookout bell lowers the rope bridge out of
##     the well and the rope-walks back; whoever holds it steps across to the
##     bell once the other is over the ropes (under the bell itself the step and
##     the bell would draw into each other, tests/test_level_checker.gd). An old crane at the cliff edge swings its bucket across the
##     garden plank on a steady beat (core/physical/swings.gd): a pip on the
##     plank where it passes is knocked off into the sky. The brake board on the
##     cliff path above parks it the next time it swings up, while someone
##     stands there; else the one in the garden dodges on the beat.
##   2 back-for-you: the winch has lost its handle, which lies on the floor of
##     the well. One hops in and holds the rope (the rope-walks come down); the
##     fall puts the handle in its hands (the stage's fall_takes) and the whole
##     well floor is the throw mark, so it throws the handle up to the landing
##     by the winch (carried_items.gd throws); the other catches it or picks it
##     up and fits it on the winch, which turns, unrolls the rope bridge out of
##     the well and holds it and the rope-walks down. The bridge and the
##     rope-walks need both hands, so the handle only goes up by the throw.
## Neither pip can do either stage alone (tests/test_level_checker.gd; the
## design solver claude-20261011\wishing-well-redesign\solve.py). No player
## words here: the title and hints are the descriptor's copy and stage_copy.

const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
## Turns a stage may take.
const CAPS := {"go-on-ahead": 10, "back-for-you": 10}
const CLIFF := 160
## How long the stairs keep their floor after the crank is let go (ticks; every other crossing keeps the
## shared 25). A pip that cranks them down and lets go walks to their foot in more ticks than this
## (tests/test_swing_piece.gd _stairs_solo), so the stairs are gone before it gets there.
const GRACE_TICKS := 8
## The lookout bell, and the ladder step at the foot of the rope-walks'
## mouth, a metre and more east of it, so the step's board and the bell's
## frame stand clear of each other.
const LOOKOUT := [1040, -110]
const LADDER_STEP := [1180, -85]
const REUNION := [1786, 16]
## The garden plank over the stream, and the stretch of it the crane's bucket
## sweeps: the bucket's own reach either side of the crane's line, half a metre
## (its half width and a pip's), so it covers the plank's whole length and
## 50 cm over each side, which leaves a pip little room to dodge beside it.
const PLANK := [150, 188, 250, 252]
const BUCKET_LANE := [150, 170, 250, 270]
## The bucket's beat (ticks): 1.5 s a swing, 1 s of it across the lane after
## 0.27 s of creaking (it was 90, 30 and 30: a 3 s beat, 1 s across, 1 s of warning).
## A pip alone has to set off across within about 0.45 s of each beat
## (tests/test_swing_piece.gd _solo walks it); the brake parks the bucket for the other.
const BUCKET_BEAT := {"period": 45, "sweep": 30, "warn": 8}

static func definition() -> Dictionary:
	return PiecesRules.pin(StageBlocks.expand(source()), CAPS)

static func source() -> Dictionary:
	return {"schema_version": 7, "simulation_version": 9, "id": "the-wishing-well", "version": 2, "premium": false, "closing_ticks": 30,
		"turn_limits": {"a_ticks":1800,"b_ticks":1800},
		"starts": {"p0": _at([-430, 215], "garden", 0), "p1": _at([-400, 250], "garden", 0)},
		"props": [],
		"items": [{"id": "handle", "at": "well-bottom"}],
		"item_spots": [
			{"id": "well-bottom", "surface_id": "well-floor", "position_cm": [1180, 28], "height_cm": 0, "radius_cm": 24},
			{"id": "winch-landing", "surface_id": "tower", "position_cm": [2156, -40], "height_cm": CLIFF, "radius_cm": 66},
			# The winch is solid: a pip fits the handle from beside it, on any side. The handle is fitted, not put down.
			{"id": "winch", "surface_id": "tower", "position_cm": [2236, -144], "height_cm": CLIFF, "radius_cm": 30, "solid": {"radius_cm": 22, "reach_cm": 20}, "fits": true}],
		"islands": [
			_island("garden", [-560, 144, 150, 288], 0),
			_island("garden-east", [250, 144, 1080, 288], 0),
			_island("cliff", [-560, -208, 1232, -16], CLIFF),
			_island("well-floor", [1120, -48, 1200, 48], 0),
			_island("tower", [1664, -208, 2336, 48], CLIFF)],
		"bridges": [
			{"id": "garden-plank", "rect_cm": PLANK, "from_surface": "garden", "to_surface": "garden-east", "height_cm": 0},
			_rope("rope-walk", [1232, -176, 1664, -112], "cliff", "tower")],
		"stairs": [
			_stair("cliff-steps", [-528, -16, -464, 144], "z", "cliff", "garden", CLIFF, 0).merged({"grace_ticks": GRACE_TICKS}),
			_stair("long-stair", [1000, -16, 1064, 144], "z", "cliff", "garden-east", CLIFF, 0),
			# The rope bridge out of the well needs both hands.
			_stair("well-ladder", [1200, -8, 1664, 40], "x", "well-floor", "tower", 0, CLIFF).merged({"hands": true})],
		# Every centre inside the mouth lands fully on the well floor below.
		"drops": [{"id": "well-mouth", "rect_cm": [1132, -36, 1188, -28], "surface_id": "cliff", "destination_surface": "well-floor", "height_cm": 0}],
		"obstacles": [
			{"id": "standing-stone-4", "rect_cm": [704, -208, 768, -88], "surface_id": "cliff"},
			{"id": "garden-bed-4", "rect_cm": [576, 208, 640, 288], "surface_id": "garden-east"},
			{"id": "rope-drum-1", "rect_cm": [2016, -208, 2080, -64], "surface_id": "tower"}],
		"stages": [_go_on_ahead(), _back_for_you()]}

## Both start in the garden; the lookout bell is on the cliff over the well.
static func _go_on_ahead() -> Dictionary:
	var stage := _stage("go-on-ahead", "p0", LOOKOUT)
	stage.blocks = [
		# A hand crank on the lawn, further out from the steps' foot than a pip gets in the stairs' short grace (GRACE_TICKS), so the one cranking cannot also climb.
		{"block": "hold_door", "pad": _step("gate-step", [-320, 190], "garden", 0, 32).merged({"style": "crank"}), "routes": ["cliff-steps"]},
		# The whole well floor lies inside the rope's reach, wherever the pip stands.
		{"block": "hold_door", "pad": _step("bucket-rope", [1160, 0], "well-floor", 0, 48), "routes": ["long-stair"]},
		{"block": "hold_door", "pad": _step("ladder-step", LADDER_STEP, "cliff", CLIFF, 32), "routes": ["rope-walk"]},
		{"block": "open_route", "routes": ["garden-plank", "well-ladder"]},
		# The crane stands in the gap below the cliff edge, its bucket over the plank.
		{"block": "swinging_bucket", "id": "well-crane", "pivot": [200, 40], "lane": {"surface": "garden-plank", "rect": BUCKET_LANE}, "period": BUCKET_BEAT.period, "sweep": BUCKET_BEAT.sweep, "warn": BUCKET_BEAT.warn,
			"brake": _step("brake-board", [200, -100], "cliff", CLIFF, 32).merged({"style": "crank"})},
		{"block": "ring_bell", "id": "lookout-bell", "at": LOOKOUT, "surface": "cliff", "owner": "p1", "height": CLIFF, "radius": 60, "plate": true}]
	return stage

## Both start at the lookout bell; the reunion bell is on the tower.
static func _back_for_you() -> Dictionary:
	var stage := _stage("back-for-you", "p1", REUNION)
	stage.item_starts = {"handle": "well-bottom"}
	# A pip that falls into the well takes the handle at once, and may throw it from anywhere on the well floor:
	# the mark covers the whole floor (80 by 96 cm, its corners within 63 cm of the middle).
	stage.fall_takes = [{"drop_id": "well-mouth", "item_id": "handle"}]
	stage.throws = [{"id": "handle-throw", "mark": {"position_cm": [1160, 0], "surface_id": "well-floor", "height_cm": 0, "radius_cm": 48}, "to": "winch-landing", "flight_ticks": 120, "catch_cm": 100}]
	var fitted := {"item_id": "handle", "spot_id": "winch"}
	stage.blocks = [
		# The rope at the bottom of the well, as yesterday: the pip still holding it.
		{"block": "pad", "id": "still-holding", "at": [1160, 0], "surface": "well-floor", "owner": "p0", "height": 0, "radius": 48},
		{"block": "raw", "gates": [
			{"route_id": "rope-walk", "when": {"any": [{"pad_id": "still-holding"}, fitted]}},
			{"route_id": "well-ladder", "when": fitted}]},
		{"block": "ring_bell", "id": "reunion-bell", "at": REUNION, "surface": "tower", "owner": "p0", "height": CLIFF, "radius": 60, "plate": true}]
	return stage

static func _stage(id: String, first: String, goal: Array) -> Dictionary:
	return {"id": id, "version": 1, "first_player_slot": first, "kind": "route_endpoint", "controls": [], "levers": [], "pressure_pads": [], "ball_pads": [],
		"gates": [], "entry_latch_routes": [], "source_policy": {"kind": "route_endpoint", "when": {}}, "receiver_route_cm": [goal.duplicate()], "receiver_action_ticks": 2}

static func _at(position: Array, surface: String, height: int) -> Dictionary:
	return {"position_cm": position, "height_cm": height, "surface_id": surface}

static func _island(id: String, rect: Array, height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "height_cm": height}

## A rope-walk at the cliff's height: both hands on the ropes.
static func _rope(id: String, rect: Array, from: String, to: String) -> Dictionary:
	return {"id": id, "rect_cm": rect, "from_surface": from, "to_surface": to, "height_cm": CLIFF, "hands": true}

static func _stair(id: String, rect: Array, axis: String, from: String, to: String, from_height: int, to_height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "axis": axis, "from_surface": from, "to_surface": to, "from_height_cm": from_height, "to_height_cm": to_height}

static func _step(id: String, at: Array, surface: String, height: int, radius: int) -> Dictionary:
	return {"id": id, "at": at, "surface": surface, "owner": "p0", "height": height, "radius": radius}
