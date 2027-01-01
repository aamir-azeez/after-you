extends RefCounted
## Prop slots and their styles: the mixable half of a dressing. A dressing prop
## may name a slot ("slot": "lamp") instead of a kind; the level's pick for that
## slot (content/dressing/themes.gd, then the dressing's own "picks") says which
## style stands there. A style is the kit/props.gd fields it fixes (the kind
## and its look); the prop keeps everything about where it stands and how big
## it is, and a field the prop gives itself wins over the style's.
##
## A slot prop with "from" and "to" lays a line: a line kind (fence, hedge,
## wall) runs along it, and any other kind repeats along it as a kit row
## ("count", "vary"). "style" on one prop pins that prop to a style whatever
## the level picks.
##
## A style added here is offered to every level at once. Nothing here is new
## art: every style is a kit/props.gd kind with fixed fields.

const Sets = preload("res://content/space/sets.gd")

const SLOTS := {
	"lamp": {
		"lantern": {"kind": "lantern"},
		"lamp_post": {"kind": "lamp_post"},
		"torch": {"kind": "torch"},
		"standard_lamp": {"kind": "standard_lamp"},
		"pile_lamp": {"kind": "pile_lamp"},
	},
	"tree": {
		"orchard": {"kind": "tree"},
		"pine": {"kind": "pine"},
		"potted_fern": {"kind": "fern"},
		"moon": {"kind": "moon_tree"},
	},
	"shrub": {
		"flowering": {"kind": "bush"},
		"green": {"kind": "bush", "flowers": false},
		"fern": {"kind": "fern"},
		"pot": {"kind": "pot"},
		"wild_fern": {"kind": "fern", "pot": false},
		"reeds": {"kind": "reeds"},
		"moss_puff": {"kind": "moss_puff"},
		"shrooms": {"kind": "shrooms"},
	},
	# Low things along the front of a bank. Each stays under kit/props.gd LOW
	# laid at trim size on a bank's front lip, so it never hides a spirit
	# (presentation/kit/prop_rules.gd TRIM_SIZE, TRIM_LIP; tests/test_dressing_mixes.gd).
	"trim": {
		"flowers": {"kind": "flowers"},
		"bollards": {"kind": "bollard"},
		"star_flowers": {"kind": "star_flowers"},
	},
	# Low bits that may lie on walkable ground. Lay them along a floor's edges,
	# off the walking lines. Shells lay about half as many clusters as a line
	# asks for ("row_every"), always at its two ends, the floor's corners.
	"scatter": {
		"tufts": {"kind": "tuft", "detail": true},
		"shells": {"kind": "shells", "size": 2.6, "row_every": 2},
		"starfish": {"kind": "starfish"},
	},
	# The low planted bank edge props stand on.
	"bank": {
		"meadow": {"kind": "bank"},
		"terracotta": {"kind": "bank", "side": "b97b5a", "top": "6b5240"},
		"moss": {"kind": "bank", "top": "8fa56c"},
		"sand": {"kind": "bank", "side": "c7a877", "top": "e7d5a6"},
		"moon": {"kind": "bank", "side": "a596bf", "top": "86c79c"},
		"cheese": {"kind": "bank", "side": "d7a456", "top": "f4d487"},
	},
	# A line along the ground at an island's side or back.
	"fence": {
		"hedge": {"kind": "hedge"},
		"picket": {"kind": "fence"},
		"stone": {"kind": "stone_wall"},
		"stars": {"kind": "star_fence"},
	},
	# A line along the back of a raised floor.
	"railing": {
		"picket": {"kind": "fence"},
		"timber": {"kind": "wall", "height": 32, "thickness": 8, "color": "8a6b4e"},
		"plaster": {"kind": "wall", "height": 36, "thickness": 10, "color": "efe2c4"},
	},
	"bench": {
		"bench": {"kind": "bench"},
		"crates": {"kind": "crate", "stack": true},
		"barrel": {"kind": "barrel"},
		"moon": {"kind": "moon_bench"},
	},
	# Flat on the floor: never in a spirit's way.
	"path": {
		"stones": {"kind": "path"},
		"rug": {"kind": "rug"},
		"boards": {"kind": "rug", "color": "a5845f"},
	},
	# Small things left about on a bank or the foreshore.
	"clutter": {
		"crates": {"kind": "crate"},
		"barrel": {"kind": "barrel"},
		"lobster_pot": {"kind": "lobster_pot"},
		"rock": {"kind": "rock"},
		"cheese": {"kind": "cheese_rock"},
		"moon_rock": {"kind": "moon_rock"},
	},
	"landmark": {
		"cottage": {"kind": "cottage"},
		"school": {"kind": "school"},
		"tower": {"kind": "tower"},
		"waterfall": {"kind": "waterfall"},
		"mill": {"kind": "mill_wheel"},
		"hose": {"kind": "hose_run"},
		"valve": {"kind": "pipe_oddity", "type": "valve"},
		"gauge": {"kind": "pipe_oddity", "type": "gauge"},
		"junction": {"kind": "pipe_oddity", "type": "junction"},
		"patch_rocket": {"kind": "patch_rocket"},
		"moon_cottage": {"kind": "moon_cottage"},
	},
	# Hung on a room's back wall above head height.
	"wall_hanging": {
		"shelf": {"kind": "shelf", "wall": true},
		"frame": {"kind": "frame", "wall": true},
		"basket": {"kind": "basket", "wall": true},
	},
	# Not a prop: the frame of the level's pair tags (presentation/kit/pair_tags.gd
	# FRAMES). The letter and its colour are the same in every style.
	"tag": {
		"painted_tile": {"frame": "painted_tile"},
		"wooden_plaque": {"frame": "wooden_plaque"},
		"stone_tile": {"frame": "stone_tile"},
	},
	# Not a prop: how the route barriers (presentation/kit/route_barriers.gd
	# EDGE_LOOKS) edge a zone that one pip may not enter.
	"barrier": {
		"rope": {"edge": "rope"},
		"rail": {"edge": "rail"},
	},
	# Not a prop: the look of the pipes that link every control to what it
	# moves (presentation/kit/control_links.gd LOOKS).
	"link": {"workshop": {}, "harbour": {}},
	# Not props: the puzzle pieces' looks (content/dressing/piece_styles.gd),
	# each built by its kit under presentation/kit/pieces/. A piece behaves the
	# same in every style; only its look changes.
	"lever": {"plain": {}, "brass": {}, "winch": {}, "bolt": {}, "lantern": {}},
	"selector": {"plain": {}, "brass": {}, "valve": {}, "lamp_post": {}, "gate_arch": {}, "shutter": {}, "rope_wheel": {}, "lens_crank": {}, "ribbon_reel": {}},
	"pad": {"board": {}, "crank_board": {}, "crank": {}, "plate_crank": {}, "pan": {}, "bellows": {}},
	# A ball pad (kit/pieces/pad.gd BALL_STYLES, assets/models/ball_pads.glb): the floor
	# piece the shared ball rolls onto. The woven mat is the fallback.
	"ball_pad": {"woven_mat": {}, "stone_ring": {}, "tile_dish": {}},
	"goal": {"bell": {}, "harbour_lantern": {}, "crest": {}, "window": {}, "walled_window": {}, "planter": {}, "bike_horn": {}, "trampoline": {}, "boat_hooter": {}, "wheelbarrow": {}, "stack_of_pans": {}, "hand_pump": {}, "loo": {}},
	"lift": {"plain": {}, "rope_tower": {}, "wheel": {}, "rock": {}, "canvas": {}, "pop_chair": {}, "pop_brush": {}, "pop_paste": {}, "pop_mirror": {}, "pop_tooth": {}, "pop_gold_tooth": {}},
	# The new pieces' looks (rules 20): a crossing's deck, a rope raft, a stair
	# ridden up only (a pull-up rope ladder or a turning wheel), the fog round a
	# lit lantern and a spillway made a waterfall.
	"deck": {"plank": {}, "rope": {}, "plank_walk": {}, "stones": {}, "falls_path": {}, "ladder": {}},
	# Not a look: which sound set a crossing's taut and slack cues come from
	# (services/sound_cues.gd BRIDGE_CUES). A level with water under it
	# sounds "water" unless a pin says otherwise.
	"bridge_sound": {"rope": {}, "water": {}},
	"raft": {"logs": {}},
	"ladder": {"rope": {}},
	# What lets a pull-up ladder down (kit/pieces/ladder.gd): nothing drawn, or a pressure plate on the
	# landing at its foot joined to the roller by a cord. Only the look; a pip at the foot does it either way.
	"ladder_pull": {"none": {}, "plate": {}},
	# What a crossing that needs both hands looks like (carried_items.gd
	# hands_routes, minus the stepping stones): the shared ladder everywhere
	# ("ladder": a laid ladder over a gap, the standing one up a climb, a pull-up
	# ladder that rolls away), or a rope-walk, the world's own hung walk with
	# posts and hand ropes (the Wishing Well's).
	"leap": {"ladder": {}, "rope_walk": {}},
	"fog": {"mist": {}, "none": {}},
	"spillway": {"trickle": {}, "falls": {}},
	# Rules 20's carried items and floats (kit/pieces/carried_item.gd) and the
	# current that carries them (kit/pieces/current.gd).
	# "material" is what it sounds like taken and put down (services/sound_cues.gd ITEM_SOUNDS; no material
	# plays ITEM_DEFAULT_SOUND, "sound" names a set of its own instead).
	"carried_item": {"parcel": {"material": "paper"}, "pipsport": {"material": "paper"}, "pipsport_wet": {"material": "paper"}, "raft": {"material": "wood"}, "seed": {"material": "fruit_seed"}, "winch_handle": {"material": "metal"}, "lens": {"material": "glass"}, "basket": {"material": "wood"}},
	# Where an item rests (kit/pieces/socket.gd item_spot): nothing drawn, a
	# stone pedestal, a garden planter, the relay nest, a winch a handle fits
	# or a lens cradle, a ring round a desk (a solid spot a pip sets things on),
	# the Lighthouse keep's lens cradle (kit/pieces/socket.gd holder()), or a pad
	# a pan holds the item on (the pad is drawn already: only the outline), a tree
	# stump or a garden bench's seat.
	"item_spot": {"none": {}, "pedestal": {}, "planter": {}, "nest": {}, "winch": {}, "cradle": {}, "desk": {}, "keep_cradle": {}, "pad": {}, "stump": {}, "bench": {}},
	# What holds a Lighthouse mirror up (kit/pieces/mirror.gd): its post (the
	# default) or the keep's timber stand. The mirror turns on its holder in
	# every style.
	"mirror": {"post": {}, "keep_stand": {}, "glass_fork": {}},
	# A current's legs: marks on the water, or a hoist's bucket on a rope line
	# that winds an item up to another floor.
	"current": {"ripples": {}, "chevrons": {}, "bucket": {}, "sack": {}},
	# A swing (core/physical/swings.gd, kit/pieces/swing.gd): what hangs and
	# swings across its lane, and what it hangs from.
	"swing": {"crane_bucket": {}},
	# A swing span (core/physical/pieces_rules.gd, kit/pieces/swing_span.gd): a plank deck on
	# a round turntable turning on a timber drum with a capstan head, its tiller.
	"span": {"plank": {}},
	# A big wheel and its cabins (a platform's "rim", core/physical/pieces_rules.gd, kit/pieces/rim_wheel.gd).
	"rim": {"plain": {}},
	# The post by a missing crossing (kit/pieces/pulley.gd): each style names the
	# weight that hangs from it, down while the crossing is laid.
	"pulley": {"crook_hook": {"weight": "can"}, "theme_hanger": {"weight": "anchor"}, "little_roof": {"weight": "sack"}},
	# The floor under the water (content/water/looks.gd SEABEDS): rippled sand,
	# a pebbly stream bed or dark mud.
	"seabed": {"sand": {}, "pebbles": {}, "mud": {}},
}

## Slots that pick a kit piece's look rather than a prop to stand: the resolved
## dressing carries the pick as a field of the same name ("tag": "stone_tile").
const LOOK_SLOTS := ["tag", "barrier", "lever", "selector", "pad", "ball_pad", "goal", "lift", "deck", "bridge_sound", "raft", "ladder", "ladder_pull", "leap", "fog", "spillway", "carried_item", "current", "pulley", "seabed", "item_spot", "swing", "span", "rim", "link", "mirror"]

## The pick for a slot that neither the theme nor the level names.
const DEFAULT_PICKS := {
	"lamp": "torch", "tree": "orchard", "shrub": "flowering", "trim": "flowers", "scatter": "tufts",
	"bank": "meadow", "fence": "hedge", "railing": "picket", "bench": "bench", "path": "stones",
	"clutter": "crates", "landmark": "cottage", "wall_hanging": "shelf", "tag": "painted_tile", "barrier": "rope",
	"lever": "plain", "selector": "plain", "pad": "board", "ball_pad": "woven_mat", "goal": "crest", "lift": "plain", "deck": "plank", "bridge_sound": "rope", "raft": "logs", "ladder": "rope", "ladder_pull": "none", "leap": "ladder", "fog": "mist", "spillway": "trickle", "carried_item": "parcel", "current": "ripples", "pulley": "crook_hook", "seabed": "sand", "item_spot": "none", "rim": "plain", "swing": "crane_bucket", "span": "plank", "mirror": "post", "link": "workshop",
}

## Kinds drawn along "from" to "to" by themselves; any other kind given a line
## repeats along it as a row.
const LINE_KINDS := ["fence", "hedge", "wall", "stone_wall", "star_fence"]
## The fields of a row itself; every other field of a slot line belongs to each prop in it.
const ROW_FIELDS := ["from", "to", "count", "surface", "y", "vary"]
## Style fields read only when a style is laid along a line: "row_every" N
## lays a line's count divided by N (rounded up, at least its two ends),
## spread evenly from end to end.
const LINE_FIELDS := ["row_every"]

static func has_style(slot: String, style: String) -> bool:
	return SLOTS.has(slot) and (SLOTS[slot].has(style) or Sets.fits(slot, style))

static func style(slot: String, name: String) -> Dictionary:
	return SLOTS.get(slot, {}).get(name, Sets.row(name).get("item", {}) if slot == "carried_item" else {})
