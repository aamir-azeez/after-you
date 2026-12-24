extends RefCounted
## The low gravity test level, "The High Shelf": one stage about two screens
## wide, never registered in the app. register() puts it in for a test or a
## probe (tests/test_low_gravity.gd, the capture rig), so the real play screen,
## proof and recordings run on it like any chapter.
##
##   porch (60 cm, the cottage)      shelf (175 cm, the rock's plate)   lookout (240 cm, the bell)
##   yard (0 cm, both start here) --- the rock lift ---^        a 240 cm gap      ^
##
## A jump rises 100 cm, a pip's head is 84 cm up, and the shelf is 175 cm up.
##   1 One pip stands still at the cliff's foot; the other jumps up off its head.
##   2 The plate on the shelf winds the floating rock up by its rope, with whoever
##     stands on it. Hands that carry can't jump, so the parcel rides it.
##   3 The gap is a jump, so the parcel is thrown over it, slowly enough to jump
##     after it and catch your own throw.
## No pip gets off the yard alone: nothing there within a jump of the shelf is
## over 74 cm tall, and the tall things (the cottage, the lamp, the trees) stand too far off.
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const JourneyCatalog = preload("res://core/journey/stage_catalog.gd")
const Solid = preload("res://core/solid_footprint.gd")
const Dressing = preload("res://tests/low_gravity/dressing.gd")
const KEY := "low-gravity-test@1"
const STAGE := "the-high-shelf"
const PORCH := 60
const SHELF := 175
const LOOKOUT := 240
const GOAL := [790, -110]
## Gravity as a share of the ground's, in percent: the one value.
const GRAVITY := {"percent": 20, "jump": true}

static func definition() -> Dictionary:
	var level := PiecesRules.pin(StageBlocks.expand(source()), {STAGE: 10})
	level["gravity"] = GRAVITY.duplicate()
	for stage: Dictionary in level.stages: stage["scenery"] = Solid.scenery(Dressing.PROPS + Dressing.OWN)
	return level

static func source() -> Dictionary:
	return {"schema_version": 7, "simulation_version": 9, "id": "low-gravity-test", "version": 1, "premium": false, "closing_ticks": 30,
		"turn_limits": {"a_ticks": 2730, "b_ticks": 2730},
		"starts": {"p0": {"position_cm": [-900, 300], "height_cm": 0, "surface_id": "yard"}, "p1": {"position_cm": [-790, 380], "height_cm": 0, "surface_id": "yard"}},
		"props": [], "drops": [],
		"items": [{"id": "parcel", "at": "post"}],
		"item_spots": [_spot("post", "yard", [-430, 150], 0), _spot("landing", "lookout", [580, 40], LOOKOUT)],
		"islands": [_island("yard", [-1100, 60, 100, 480], 0), _island("porch", [-1100, -200, -640, 60], PORCH), _island("shelf", [-140, -260, 260, 60], SHELF), _island("lookout", [500, -260, 1120, 160], LOOKOUT)],
		"bridges": [_bridge("rock-low", 0), _bridge("rock-high", SHELF)],
		"stairs": [],
		"stages": [_stage()]}

static func _stage() -> Dictionary:
	return {"id": STAGE, "version": 1, "first_player_slot": "p0", "kind": "route_endpoint", "controls": [], "levers": [], "pressure_pads": [], "ball_pads": [],
		"gates": [], "entry_latch_routes": [], "source_policy": {"kind": "route_endpoint", "when": {}}, "receiver_route_cm": [GOAL], "receiver_action_ticks": 2,
		"item_starts": {"parcel": "post"},
		"throws": [{"id": "parcel-throw", "mark": {"position_cm": [215, 0], "surface_id": "shelf", "height_cm": SHELF, "radius_cm": 34}, "to": "landing", "flight_ticks": 80, "catch_cm": 90}],
		"blocks": [
			{"block": "pad", "id": "plate", "at": [0, -50], "surface": "shelf", "owner": "p0", "height": SHELF, "style": "crank"},
			{"block": "platform", "id": "rock", "stops": {"rock-low": {"not": {"pad_id": "plate"}}, "rock-high": {"pad_id": "plate"}}},
			{"block": "ring_bell", "id": "lookout-goal", "at": GOAL, "surface": "lookout", "owner": "p1", "height": LOOKOUT, "radius": 60, "plate": true, "when": {"item_id": "parcel", "carried": true}}]}

static func _spot(id: String, surface: String, at: Array, height: int) -> Dictionary:
	return {"id": id, "surface_id": surface, "position_cm": at, "height_cm": height}

static func _island(id: String, rect: Array, height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "height_cm": height}

static func _bridge(id: String, height: int) -> Dictionary:
	return {"id": id, "rect_cm": [100, 60, 260, 220], "from_surface": "yard", "to_surface": "shelf", "height_cm": height}

const DESCRIPTOR := {
	"key": KEY, "family": "journey", "released": false,
	"definition": ["res://tests/low_gravity/level.gd", "definition"],
	"world": "res://tests/low_gravity/world.gd", "scene": "res://first_steps_v2.tscn",
	"local_path": "user://low-gravity-test.json",
	"copy": {"title": "The High Shelf", "summary": "A test of low gravity.", "completion": "Both pips made it to the lookout."},
	"stage_copy": {STAGE: {"title": "The High Shelf", "hint_a": "Press Jump to float up. Everything can be stood on.", "hint_b": "Press Jump to float up. Even your friend can be stood on."}},
	"thumbnail": "res://assets/chapter_thumbnails/first-steps.png",
	"dressing": "res://tests/low_gravity/dressing.gd",
	"piece_styles": {"plate": "crank", "rock": "rock", "post": "pedestal", "lookout-goal-pedestal": "pedestal"},
	"server": {"flag": "", "max_branches": 7},
}

## Puts the level in for this run: the registry's rows, its dressing and its definition. Never in any chapter list.
static func register() -> void:
	JourneyCatalog.test_levels[KEY] = definition
	var Index: Script = load("res://content/chapters/index.gd")
	if KEY in Index._keys: return
	var data: Dictionary = Index.OPTIONAL.duplicate(true)
	data.merge(DESCRIPTOR.duplicate(true), true)
	data.make_read_only()
	var keys: Array[String] = Index.keys()
	keys.append(KEY)
	keys.make_read_only()
	var rows: Dictionary = Index._data.duplicate()
	rows[KEY] = data
	rows.make_read_only()
	Index._keys = keys
	Index._data = rows
	var Dressings: Script = load("res://content/dressing/catalog.gd")
	Dressings.FILES = Dressings._files()

# The catalog half two_pair_proof.gd asks of a catalog.

static func known(value: Dictionary) -> bool:
	return Canonical.same(value, definition())
