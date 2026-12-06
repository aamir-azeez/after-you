extends RefCounted
## The big props set on the Sleeping Lighthouse's walking floors, each in a dead
## corner no route, piece or pip needs (prop spec "nook": true,
## presentation/kit/prop_rules.gd nook_fits(): on its own floor, in a corner,
## NOOK_CLEAR from every crossing, control, goal and start on every stage it is
## dressed for). They are the dressing's props (content/dressing/
## sleeping_lighthouse_v3.gd lays them) and the definition's solid scenery
## (core/solid_footprint.gd scenery(): a spec's "solid" circles), so what a
## pip sees standing there it walks round. They live here, in core, so the one
## list feeds both and cannot drift; test_solid_footprint checks that every one
## is laid on its stage. In the roomy floors' own cm, never spread.
##
## "solid": [[dx, dz, radius_cm], ...] circles about the prop's "at", integer
## cm, drawn by hand (never turned with "rot", so every phone builds the same
## definition). Flat things (shells) and light ones stay walk-through.

const Solid = preload("res://core/solid_footprint.gd")

## The same on every stage.
const EVERY := [
	# The harbour's back corner, left of the lamp's beam: a fern and a big pot.
	{"kind": "fern", "at": [-955, -258], "surface": "harbour", "size": 1.5, "nook": true, "solid": [[0, 0, 14]]},
	{"kind": "pot", "at": [-880, -285], "surface": "harbour", "size": 2.0, "nook": true, "solid": [[0, 0, 22]]},
	# The harbour's front corner by the bridge: a net rack and a creel.
	{"kind": "net_rack", "at": [-475, 290], "surface": "harbour", "size": 1.0, "nook": true, "solid": [[-40, 0, 10], [0, 0, 10], [40, 0, 10]]},
	{"kind": "lobster_pot", "at": [-385, 290], "surface": "harbour", "rot": 30, "size": 1.3, "nook": true, "solid": [[0, 0, 22]]},
	# The north isle's front corner: fishing gear.
	{"kind": "crate", "at": [505, -475], "surface": "north", "size": 1.8, "rot": 20, "nook": true, "solid": [[0, 0, 36]]},
	{"kind": "lobster_pot", "at": [440, -480], "surface": "north", "rot": 80, "size": 1.3, "nook": true, "solid": [[0, 0, 22]]},
	{"kind": "lobster_pot", "at": [520, -530], "surface": "north", "rot": 12, "size": 1.3, "nook": true, "solid": [[0, 0, 22]]},
	# The south isle's front corner, right of the path pipe's end: a stack of crates.
	{"kind": "crate", "at": [522, 870], "surface": "south", "stack": true, "size": 1.5, "rot": 10, "nook": true, "solid": [[0, 0, 32]]},
	# The tower isle's front corner, along the front edge clear of the bridge's landing: a pot,
	# a net rack and a barrel beside it.
	{"kind": "lobster_pot", "at": [1285, 294], "surface": "tower", "rot": 70, "size": 1.2, "nook": true, "solid": [[0, 0, 20]]},
	{"kind": "net_rack", "at": [1405, 290], "surface": "tower", "size": 1.0, "nook": true, "solid": [[-40, 0, 10], [0, 0, 10], [40, 0, 10]]},
	{"kind": "barrel", "at": [1332, 288], "surface": "tower", "size": 1.5, "nook": true, "solid": [[0, 0, 22]]},
]

## The court's back corner: a big pot in the corner and a fern beside it. On the
## stage with the goal by the back wall it takes the other corner.
const COURT_LEFT := [
	{"kind": "fern", "at": [-44, -188], "surface": "court", "size": 1.5, "nook": true, "solid": [[0, 0, 14]]},
	{"kind": "pot", "at": [-132, -200], "surface": "court", "size": 2.0, "nook": true, "solid": [[0, 0, 22]]},
]
## Stage 3's court has beams across most of its floor, so its pair stands in the free south-east corner.
const COURT_SOUTH_EAST := [
	{"kind": "fern", "at": [420, 194], "surface": "court", "size": 1.5, "nook": true, "solid": [[0, 0, 14]]},
	{"kind": "pot", "at": [480, 194], "surface": "court", "size": 2.0, "nook": true, "solid": [[0, 0, 22]]},
]
const COURT_RIGHT := [
	{"kind": "fern", "at": [444, -188], "surface": "court", "size": 1.5, "nook": true, "solid": [[0, 0, 14]]},
	{"kind": "pot", "at": [532, -200], "surface": "court", "size": 2.0, "nook": true, "solid": [[0, 0, 22]]},
]

## The south isle's back corner on the stage whose pieces leave it free (stage 3
## lands a beam there): a barrel and a lobster pot.
const SOUTH_BACK := [
	{"kind": "barrel", "at": [-95, 492], "surface": "south", "size": 1.7, "nook": true, "solid": [[0, 0, 26]]},
	{"kind": "lobster_pot", "at": [-28, 468], "surface": "south", "rot": 25, "size": 1.3, "nook": true, "solid": [[0, 0, 18]]},
]

## The tower isle's back corner, on the stages whose pieces leave it free.
const TOWER_BACK := [
	{"kind": "crate", "at": [1320, -280], "surface": "tower", "size": 1.8, "rot": 14, "nook": true, "solid": [[0, 0, 36]]},
]

## What one stage has besides EVERY.
static func extra(stage_id: String) -> Array:
	match stage_id:
		"missing-piece": return COURT_RIGHT
		"two-promises": return COURT_SOUTH_EAST
		"after-the-first-bell": return COURT_LEFT + SOUTH_BACK
		"what-carried-you", "a-welcome-left-on": return COURT_LEFT + TOWER_BACK
	return COURT_LEFT

## The solid scenery of a stage (core/solid_footprint.gd scenery()).
static func scenery(stage_id: String) -> Array:
	return Solid.scenery(EVERY + extra(stage_id))
