extends RefCounted
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const Typed = preload("res://services/typed_values.gd")
## World kit: control links, how every control shows what it moves. The pairs
## are the stage's own control-to-gate wiring (kit/pair_tags.gd pairs_of: a
## lever, pad, selector or ball pad and each crossing its gates name, a light
## receiver and the crossing it opens), so a new level gets its links with no
## code of its own. kit/link_chooser.gd picks each one from the real geometry, and
## only ever a short, clean thing between the control's model and the moved piece's
## (LinkChooser.verdict: at most LinkChooser.LINK_MAX long, one bend at most, never
## on or low over floor people walk, a pipe never in the air):
## - a rope or chain (only where the control is itself drawn as a winch): off its own
##   drum's coil or wheel, the line its piece winds (link_models "line"), to an eye
##   on the crossing, one line to a crossing, none across another;
## - a pipe, where the way kit/link_route.gd finds over the stage's surfaces
##   (along a floor, over each edge, down the wall, under the water or a deck, never
##   through a floor, deck, wall, rail or prop) is short and clean. It ends in a
##   collar on its control and on what it moves, and a bead runs along it when the
##   control is used (style PIPE);
## - nothing for every other pair (style GLOW, the name the bakes keep): its letter marks
##   (kit/pair_tags.gd), a tile at what it moves and the letter in the pop-up at the control,
##   already tie the two, so no strip or ring is drawn. Its reason says why (a control
##   too far off, a line that would cross the floor), and the sweep lists the pair as
##   needing its control placed closer (tests/control_links_sweep.gd). A control
##   whose piece already shows its own line (shown_by) draws no other, and one further
##   from what it moves than a line is drawn is not routed at all.
## A pair it cannot lay (no surface joins the control to its gate: a gap with no
## water under it) is left out and named by skipped(), the pair tags still tying its
## ends. Look: the level's "link" slot (content/dressing/prop_styles.gd; LOOKS
## below), which colours the rope, iron, timber, brass, pipe, fittings and the bead.
##
## Every drawn end plugs into a socket on its own model (the world's link_models:
## the control's at one end, the crossing's at the other, never a floor or a
## neighbour), the last leg into it at least LinkSockets.MIN_END long and clear of
## everything else, and what sits round it there (a pipe's collar, an eye's plate)
## lies on that model all round (LinkSockets.covers); a pair with no such end is
## drawn as nothing (LinkChooser.R_DOCK). An end on a part that moves (a raft, a lift, a
## gangway) follows it: its collar or eye rides on the part and only its last leg
## is redrawn, and only while the part moves.
##
## Presentation only: built from the hashed stage and fed the snapshot;
## nothing here feeds the simulation, a recording or a checkpoint. Cost: the
## real links and pipes of a stage are baked once into one mesh (a surface per
## material) and never change; only a bead changes, and only while a trip runs,
## and a following leg, only while its part moves.
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const LinkRoute = preload("res://presentation/kit/link_route.gd")
const LinkChooser = preload("res://presentation/kit/link_chooser.gd")
const LinkSockets = preload("res://presentation/kit/link_sockets.gd")
const PairTags = preload("res://presentation/kit/pair_tags.gd")
const FloorSpots = preload("res://presentation/kit/floor_spots.gd")
const OwnerMark = preload("res://presentation/kit/owner_mark.gd")
const Props = preload("res://presentation/kit/props.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const DressingCatalog = preload("res://content/dressing/catalog.gd")
const PropStyles = preload("res://content/dressing/prop_styles.gd")
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")

## The look of each style of the "link" slot: the rope, the iron of rods and
## caps, the timber of sheave posts, the brass of eyes, the clearance
## radius (m) a way keeps and the bead's colour. The rope is the rope bridge's own rope
## (kit/pieces/parts.gd ROPE_TAN), so a link's rope and a bridge's rails are one material.
## The "drive" palette of a look (kit/drive_line.gd): the slots of drive_line.glb. This one is the wooden
## mill's, the wheel ride's own timber and iron (kit/pieces/lift.gd), so a drive line matches the wheel.
## A look for another level paints them another way (grey steel, painted) with no other code.
const WOOD_DRIVE := {"wood": Parts.TIMBER_LIGHT, "wood_dark": Parts.TIMBER_DARK, "metal": Parts.IRON}
const LOOKS := {
	"workshop": {"rope": Parts.ROPE_TAN, "iron": Color("4b5258"), "timber": Color("8a6238"), "brass": Color("c9a24a"), "pipe": Color("e0883f"), "fitting": Color("8a4f28"), "radius": 0.045, "light": Color("ffd666"), "drive": WOOD_DRIVE},
	"harbour": {"rope": Parts.ROPE_TAN, "iron": Color("3b4349"), "timber": Color("6e4f30"), "brass": Color("b88f3e"), "pipe": Color("e0883f"), "fitting": Color("8a4f28"), "radius": 0.045, "light": Color("9fe3f0"), "drive": WOOD_DRIVE},
}
const DEFAULT_STYLE := "workshop"
## The "link" look (a LOOKS key) the world's level draws, else the default.
static func style_of(world: Object) -> String:
	var named := str(world.dressing.get("link", DEFAULT_STYLE)) if world.get("dressing") != null else DEFAULT_STYLE
	return named if LOOKS.has(named) else DEFAULT_STYLE

## That look's colours.
static func look_of(world: Object) -> Dictionary:
	return LOOKS[style_of(world)]

## Why a pair has no pipe of its own: its row of stones has one.
const ROW := "its row of stones shares the pipe"
## The other reasons a pair may have no pipe: the control stands at its
## crossing (nothing to run), or on no floor (a boat or a stone in the water).
const TOUCH := "the control and its crossing touch"
const NO_SURFACE := "no surface joins them"
const AFLOAT := "the control stands on no floor"
## A pair the router found standing together, whose drawn models still stand apart
## (more than TOUCH_MODEL on the plan): it needs placing closer, or a link.
const APART := "the control stands at its crossing, but their models do not touch"
## The control's own footprint (m), by what it is: a link runs into it. A pad's
## footprint is its radius plus PAD_FOOT.
const FOOT := {"lever": 0.3, "other": 0.4, "receiver": 0.55}
const PAD_FOOT := 0.05
## How far into its footprint a pipe's end reaches: this share of the footprint's
## radius from the control's middle, so it ends under the control's own body.
const START_IN := 0.45
## A pipe reaches this far (m) into the crossing it opens, and to within TARGET_FOOT
## of the middle of an item spot (the ring an item sits in).
const TARGET_IN := 0.05
const SPOT_FOOT := 0.3
## Margin kept round everything a pipe lies beside (m), beyond its radius.
const MARGIN := 0.1
## A pipe keeps this far (m, past its radius) from a raft's swept footprint, and
## its end stops this much further off the raft's side (a port).
const RAFT_GAP := 0.03
const RAFT_PORT := 0.05
## The ring round a moored raft a pipe's end lies in (m): reaches the corners of
## the raft's footprint grown by the pipe, so a pipe that stops at the raft's side is "in".
const RAFT_RING := 0.7
## Margin kept round a drawn mesh (m), beyond the pipe's radius.
const MESH_MARGIN := 0.08
## A mesh wider than this (m) is split into cells SPLIT wide (_split).
const BIG_MESH := 2.0
const SPLIT := 0.2
## The most indices of a mesh that is split (_split).
const MAX_SPLIT_INDICES := 24000
## The last try ends a pipe this near its crossing (m), where its foot is crowded.
const WIDE_REACH := 1.3
## The nodes under the terrain that hold the water kit's walls.
const WALL_ROOTS := ["Parapets", "SeaWalls", "WalledCrossings"]
## What moves with the snapshot (the current's hoists, buckets and arrows) is
## no ground a pipe keeps off: the same pipes lie whatever state is shown.
const MOVING_ROOTS := ["Current"]
## A bend's radius (m): along a surface, and the small elbow over an edge.
const BEND := 0.2
const ELBOW := 0.07
## A pipe bead's still fade with reduced motion (s), and its draw order: before the
## fog sheet (kit/fog_cover.gd, priority -1), so fog covers it like everything else.
const BEAD_STILL := 1.2
const BEAD_PRIORITY := -2
const SIDES := 8
## A pipe's fittings: a collar ring where it enters its control and where it meets what
## it moves, a strap every STRAP_EVERY along a run, a wall bracket every BRACKET_EVERY down a wall.
const COLLAR := 2.1
const COLLAR_LONG := 0.07
## A crossing's socket post is tried at this many more spots when the line to the first is refused.
const POST_TRIES := 3
## A control whose drawn model lies within this (m) of its crossing's on the plan (between
## the real bounds of their drawn meshes, at heights that meet; socket posts and brackets
## never count) is mounted on or butted against it: part of it, so no link is needed
## (TOUCH; its letter marks tie the two). Only a link that finds no clean way in counts;
## one that docks keeps its link.
const TOUCH_MODEL := 0.15
## A control at its crossing whose model stands this far (m) from the crossing's own gets a
## short link to its end post (_reach_apart); further apart it is placed closer.
const APART_MIN := 0.15
const APART_MAX := 1.7
## The shortest link drawn between a control and its crossing's post there (m): a shorter one
## is no more than its two collars.
const APART_LINE := 0.6
## The way of such a link starts this far (m) past the control footprint, clear of its body.
const APART_CLEAR := 0.12
## A way no longer than this (m) may plug in at one point of itself at both ends (one bend,
## or none), the control's socket and the crossing's meeting there.
const SHORT_WAY := 1.6
## A collar shrinks to fit the face it plugs into (_fit_rim), the pipe's radius with
## it, down to the last of these shares of its full size; a face too small for that
## is no socket.
const COLLAR_STEPS := [1.0, 0.85, 0.7, 0.6, 0.5]
const STRAP_EVERY := 1.6
const BRACKET_EVERY := 0.7
## A pipe's bead: its speed (m/s) kept between these durations (s), and its radius (m).
const BEAD_SPEED := 5.0
const BEAD_MIN := 0.7
const BEAD_MAX := 1.6
const BEAD_RADIUS := 0.075
## The baked mesh's surfaces, one material each (a LOOKS key).
const SURFACES := ["rope", "iron", "timber", "brass", "pipe", "fitting"]
## A rope's radius (m).
const ROPE_RADIUS := 0.03
## Two straight links this near (m) seen from above count as crossing (_settle).
const CROSS_GAP := 0.35
## A crank's rope or chain sags this much of its run in the middle.
const SAG := 0.04
## An eye on a crossing: how high its ring stands (m), and half its square plate's
## side; the plate lies on the model out to its corners, EYE_RIM round.
const EYE_Y := 0.12
const EYE_PLATE := 0.045
const EYE_RIM := EYE_PLATE * 1.41421356
## A chain's links: the lever winch's own (kit/pieces/lever.gd _link), a ring this
## wide and this thick (m), drawn this much longer along the chain, one every PITCH.
const CHAIN_RING := 0.0175
const CHAIN_WIRE := 0.0065
const CHAIN_LONG := 1.5
const CHAIN_PITCH := 0.038
## Where an end plugs in (_dock): the way is tried this often (m), up to this far
## back from where it reaches the control or the crossing.
const DOCK_STEP := 0.1
## A leg into a socket keeps this share of its radius from everything else (the
## sweep holds every drawn line to its CLEAR_SHARE, a little less).
const LEG_SHARE := 0.9
## A socket is looked for on the faces of its model within this far (m) of
## where its last leg starts, the nearest AIMS of them first.
const AIM_REACH := 2.0
const AIMS := 16
const DOCK_BACK := 2.0
## A following end's last leg is redrawn for this long (s) after its control
## changes or its part is seen moving, and for FOLLOW_ON after the part last moved.
const FOLLOW_TIME := 2.5
const FOLLOW_ON := 0.5
## Where a stage's laid pipes are baked: one JSON file per chapter stage,
## {"digest", "links", "skipped"}, written by the control links sweep
## (tests/control_links_sweep.gd) from the same router. Routing costs seconds
## on a big stage, and the routes depend only on the level, so a stage opens
## from its bake and only routes when the bake is missing or its digest differs.
const BAKE_DIR := "res://content/link_routes/"
## Bump whenever the router would lay a pipe differently for the same level,
## so every bake falls back (logged) until it is rewritten.
const BAKE_VERSION := 8
## The numbers of a bake are compared to this far (m): the same router may land a
## last digit apart on another platform.
const BAKE_TOLERANCE := 0.0005
## Off in the sweep, which routes afresh to check the bakes.
static var use_bakes := true
## Bake files already found missing or stale, so each logs once.
static var _unbaked: Dictionary = {}

var _world: Node3D
var _links: Array[Dictionary] = []
## [control id, gate id] pairs with nothing drawn between them (skip).
var _skips: Array = []
var _skipped: Array[Dictionary] = []
## Controls whose floor no pipe leaves (every way tried): their other pairs are not searched again.
var _enclosed: Dictionary = {}
## How long the last build took, by step (ms), for a test to read.
var timing: Dictionary = {}
var _made: Array[Node] = []
var _holder: Node3D
var _trips: Array[Dictionary] = []
var _last: Dictionary = {}
var _style := DEFAULT_STYLE
## The stage plan waiting to be laid (prepare): the pipes are laid at the first
## look, after the world has drawn everything else of the stage.
var _view: Dictionary = {}
var _bake_file := ""
## Whether the last build took its pipes from the bake, and its digest.
var from_bake := false
var digest := ""
var _tags: Dictionary = {}
## The bake file and the stage the last build was asked for (a test reloads from them).
var file := ""
var _built_view: Dictionary = {}
var _built_radius := 0.0
var _built_pairs: Array[Dictionary] = []
## The boxes of the meshes and of the water kit's walls drawn before the
## scenery folded (before_fold).
var _unfolded: Array[Dictionary] = []
var _unfolded_walls: Array = []
var reduced_motion := false
## The stage's drawn meshes for one build, each marked with its model (_meshes),
## and their triangles by mesh.
var _seen: Array = []
var _faces: Dictionary = {}
## The welded pieces of each mesh read (_pieces_of), by its instance id.
var _piece_boxes: Dictionary = {}
## The ends that follow a moving part (link.follow), and how much longer (s)
## their last legs are redrawn.
var _followers: Array[Dictionary] = []
var _follow_left := 0.0
## What a drawn line is judged over (LinkChooser.verdict): the stage's floors,
## decks and water.
var _surfaces: Dictionary = {}
## The controls whose piece already shows its own line (shown_by).
var _shown_controls: Dictionary = {}

func _init(world: Node3D = null) -> void:
	_world = world

## A new stage: the links and beads of the old one come down.
func clear() -> void:
	for node: Node in _made:
		if not is_instance_valid(node): continue
		if node.get_parent() != null: node.get_parent().remove_child(node)
		node.queue_free()
	_made.clear()
	_links.clear()
	_skipped.clear()
	_enclosed.clear()
	_trips.clear()
	_last.clear()
	_view = {}
	_bake_file = ""
	_tags = {}
	from_bake = false
	file = ""
	_holder = null
	_seen = []
	_faces = {}
	_piece_boxes = {}
	_followers.clear()
	_follow_left = 0.0
	var anchors: Variant = _anchors()
	if anchors != null: anchors.clear()

## Draws nothing from control `control_id` to `gate_id` (to all it moves when `gate_id` is ""), or from any
## control to `gate_id` when `control_id` is "": the water, a rope or the piece itself already joins them. The
## letters stay (kit/pair_tags.gd). Kept until the next stage (forget_skips).
func skip(control_id: String, gate_id: String = "") -> void:
	_skips.append([control_id, gate_id])

func skips() -> Array:
	return _skips.duplicate(true)

func forget_skips() -> void:
	_skips.clear()

## The nodes this kit drew (the static fold leaves them whole).
func made() -> Array[Node]:
	return _made.duplicate()

## The scenery is about to fold into batches while the pipes still wait for
## the first look: notes the boxes of the meshes it draws now, which the
## batches no longer show apart (_mesh_blocks).
func before_fold() -> void:
	if _view.is_empty() or _world == null or _world.get("terrain") == null: return
	_unfolded = _live_meshes()
	_own(_unfolded)
	# A mesh folded with its neighbours is gone by then: an end rides the part it was in.
	for entry: Dictionary in _unfolded:
		if entry.moving: entry["node"] = entry.part
	_unfolded_walls = _walls()

## The stage's pairs: the pair tags' (a control and each crossing its gates
## name) and, for every control the current reads (a leg's wheel, and what
## its `when` or `stop` reads), a gate at each spot a leg starts from, since
## that control moves what rests there ({id: "current:<spot>", spot}). Used by
## the sweep too.
static func pairs_of(view: Dictionary, skips: Array = [], shown: Array = []) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for pair: Dictionary in PairTags.pairs_of(view, skips):
		if not (pair.gates as Array).is_empty(): found.append(pair.duplicate())
	var spots: Dictionary = {}
	for leg: Dictionary in view.get("current_legs", []):
		var ids: Array[String] = []
		if leg.has("control_id"): ids.append(str(leg.control_id))
		for key: String in ["when", "stop"]:
			if leg.get(key) is Dictionary:
				for id: String in PairTags.predicate_references(leg[key]):
					if id not in ids: ids.append(id)
		for id: String in ids:
			if not spots.has(id): spots[id] = []
			if str(leg.from) not in spots[id]: spots[id].append(str(leg.from))
	for id: String in spots:
		var input := PairTags.input_of(view, id)
		if input.is_empty(): continue
		var gates: Array = (spots[id] as Array).filter(func(spot: String) -> bool: return not PairTags.skipped(skips, id, "current:" + spot)).map(func(spot: String) -> Dictionary: return {"id": "current:" + spot, "spot": spot})
		if gates.is_empty(): continue
		var mine := found.filter(func(pair: Dictionary) -> bool: return pair.control == id)
		if mine.is_empty():
			found.append({"control": id, "entity": input.entity, "kind": input.kind, "group": input.group, "prompted": false, "gates": gates, "values": {}, "inputs": [], "index": found.size()})
		else: mine[0].gates = mine[0].gates + gates
	# A link some piece already shows physically (shown_by) gets no pipe.
	var kept: Array[Dictionary] = []
	for pair: Dictionary in found:
		pair.gates = (pair.gates as Array).filter(func(gate: Dictionary) -> bool: return not PairTags.skipped(shown, str(pair.control), str(gate.id)))
		if not (pair.gates as Array).is_empty(): kept.append(pair)
	return kept

## The [control, crossing] pairs that need no pipe: the world's pieces already
## link them physically (a lift's rope to its power spots, kit/new_pieces.gd
## shown_links; a crank's rope to its hoist, kit/pieces/current.gd), or the
## water level is their visible cause (a body's selector). Empty for a world with no new pieces.
static func shown_by(world: Node3D) -> Array:
	var pieces: Variant = world.get("new_pieces") if world != null else null
	var found: Array = pieces.shown_links() if pieces != null else []
	var current: Variant = world.get("_current_piece") if world != null else null
	if current != null: found.append_array(current.shown())
	# A world that draws a control's answer on the crossing itself (a lamp's colour
	# on the doorway's own lantern) names those pairs in shown_links().
	if world != null and world.has_method(&"shown_links"): found.append_array(world.call(&"shown_links"))
	# A board or lever whose own signal or barrier (kit/pieces/set_works.gd) shows what it moves.
	for held: String in ["pad_pieces", "_lever_pieces"]:
		var own: Variant = world.get(held) if world != null else null
		if own is Dictionary:
			for id: Variant in own:
				if own[id] != null and own[id].has_method(&"shows_link") and own[id].shows_link(): found.append([str(id), ""])
	# What moves because the water level changes needs no link: the water is the
	# visible cause. A control that sets a body's level (its selector) has none
	# drawn to what that level floats, sinks or covers.
	var waters: Variant = world.get("waters") if world != null else null
	if waters != null:
		for body: Dictionary in waters.water.get("bodies", []):
			if not str(body.get("selector", "")).is_empty(): found.append([str(body.selector), ""])
	return found

## The pipes laid this stage: {control, gate, pts (the centre line), under
## (1 where the pipe runs under a deck), length, group, kind, radius, walls}.
func links() -> Array[Dictionary]:
	_ensure_built()
	return _links

## The pairs no pipe could be laid for: {control, gate, reason}.
func skipped() -> Array[Dictionary]:
	_ensure_built()
	return _skipped

## What the pipes lie on the floor over: {rect, y, what}, which the pair tags
## keep off (a pipe's floor runs). Empty until the pipes are laid at the first
## present; the ownership marks, built first, are ground the pipes keep off.
func keep_clear() -> Array:
	var found: Array = []
	for link: Dictionary in _links:
		if str(link.style) == LinkChooser.GLOW: continue
		var apart := bool(link.get("end_post_only", false))
		# A short link between a control and the end post of a crossing standing apart is
		# drawn above the floor along its docked line; the letter marks keep off the floor under it.
		var pts: PackedVector3Array = link.get("dpts", link.pts) if apart else link.pts
		var radius: float = link.radius
		for index in range(1, pts.size()):
			var a := pts[index - 1]
			var b := pts[index]
			if apart:
				var span := Vector2(minf(a.x, b.x), minf(a.z, b.z))
				found.append({"rect": Rect2(span, Vector2(maxf(a.x, b.x), maxf(a.z, b.z)) - span).grow(radius + 0.08), "y": float(link.anchor.y) if link.has("anchor") else a.y, "what": "the link of %s" % link.control})
				continue
			if absf(a.y - b.y) > 0.05 or not _lies_on_floor(link, a): continue
			var low := Vector2(minf(a.x, b.x), minf(a.z, b.z))
			var high := Vector2(maxf(a.x, b.x), maxf(a.z, b.z))
			found.append({"rect": Rect2(low, high - low).grow(radius + 0.03), "y": a.y - radius, "what": "the link of %s" % link.control})
	return found

## Whether `at` of `link` is on a floor's top (not in the water).
static func _lies_on_floor(link: Dictionary, at: Vector3) -> bool:
	for floor: Dictionary in link.floors:
		if absf(at.y - (float(floor.y) + LinkRoute.ROOF + float(link.radius))) > 0.01: continue
		for piece: Rect2 in floor.pieces:
			if piece.grow(0.1).has_point(Vector2(at.x, at.z)): return true
	return false

# --- Building ---------------------------------------------------------------

## A new stage whose pipes are laid at the first look (present, links,
## skipped or keep_clear), when the world has drawn all it will: props, items
## and landings count as ground a pipe keeps off.
func prepare(view: Dictionary, bake_file := "") -> void:
	clear()
	_unfolded.clear()
	_unfolded_walls.clear()
	_view = view
	_bake_file = bake_file

## Lays the stage's pipes (and the sockets they ask for) now instead of at the first
## present: the world's warm-up does this before its fold, so its batches are the
## ones the first view makes.
func lay() -> void:
	_ensure_built()

func _ensure_built() -> void:
	if _view.is_empty(): return
	var view := _view
	var file := _bake_file
	_view = {}
	build(view, file)

## Where a chapter stage's pipes are baked.
static func bake_path(chapter_key: String, stage_id: String) -> String:
	return BAKE_DIR + "%s-%s.json" % [chapter_key, stage_id]

## Lays a pipe for every pair of `view` (the stage's plan) and bakes them. The
## routes come from the bake file `bake_file` when it was made from this very
## stage (its digest), else from the router (logged once in a debug build).
## A stage with letters and no pipe to lay still loads its bake, for the places
## of its letter tiles (baked_tags).
func build(view: Dictionary, bake_file := "") -> void:
	clear()
	if _world == null or _world.get("terrain") == null: return
	_style = style_of(_world)
	var look: Dictionary = LOOKS[_style]
	var radius := float(look.radius)
	var skips := _skips
	var shown := shown_by(_world)
	var pairs := pairs_of(view, skips, shown)
	if pairs.is_empty() and PairTags.pairs_of(view).is_empty(): return
	timing = {}
	var clock := Time.get_ticks_msec()
	digest = _digest(view, skips, shown)
	file = bake_file
	_built_view = view
	_built_radius = radius
	_built_pairs = pairs
	_surfaces = {"floors": _floors(view), "decks": LinkChooser.decks(view), "water": LinkChooser.water_of(_world.get("waters"))}
	_shown_controls = {}
	for shown_pair: Array in shown: _shown_controls[str(shown_pair[0])] = true
	if not (use_bakes and not bake_file.is_empty() and _load_bake(bake_file, radius, view)) and not pairs.is_empty():
		var router := _router(view, radius)
		var spent: Dictionary = timing
		spent["router"] = Time.get_ticks_msec() - clock
		for pair: Dictionary in pairs:
			for route: Dictionary in pair.gates:
				_lay(view, router, pair, route, radius)
		_attach(view, pairs)
		_settle(view, router, radius, pairs)
		timing["pairs"] = Time.get_ticks_msec() - clock - int(timing.router)
		timing["spent"] = router.spent
		# Drawn as a stage opened from its bake is: every way settled first, then each end plugged in once.
		for link: Dictionary in _links: _drop_post(link)
		var routes: Dictionary = JSON.parse_string(_routes_text())
		_links = []
		_skipped = []
		_read_bake(routes, radius, view)
	if not _attach(view, pairs):
		_keep_posts()
		_join_touching()
	if _links.is_empty(): return
	_holder = Node3D.new()
	_holder.name = "ControlLinks"
	_world.terrain.add_child(_holder)
	_made.append(_holder)
	_bake(look)
	_follow_build(look)
	for index in range(_links.size()): _links[index]["strip"] = _bead(look) if str(_links[index].style) == LinkChooser.PIPE else null

## Each laid link's two ends not yet plugged in: the control it runs into (the
## middle of its footprint, `foot` m across) and the crossing or spot it opens
## (`target`), whether it was routed now or read from its bake, each docked
## into its socket (_dock). Links read from a bake take the ends baked with them, all or none
## (_plug_baked); true when they did.
func _attach(view: Dictionary, pairs: Array[Dictionary]) -> bool:
	var fresh := _links.filter(func(link: Dictionary) -> bool: return not link.has("sockets"))
	for link: Dictionary in fresh:
		for pair: Dictionary in pairs:
			if str(pair.control) != str(link.control): continue
			for route: Dictionary in pair.gates:
				if str(route.id) != str(link.gate): continue
				link["anchor"] = _world.call(&"_pair_control_anchor", pair.entity)
				link["foot"] = foot_of(pair)
				link["target"] = target_of(view, route)
				link["route"] = route
	if _plug_baked(fresh): return true
	for link: Dictionary in fresh: _dock(link)
	return false

## Plugs the two ends of a drawn `link` into sockets on its own models (the
## world's link_models): link.sockets {"a" on the control's, "b" on the
## crossing's: each {"pos", "normal", "moving"}} and the line actually drawn,
## link.dpts and link.dunder (and its length, dlength). The routed way (pts, as
## baked) never changes. A link with no clean socket at either end is drawn as
## nothing (LinkChooser.R_DOCK), and so is one whose drawn line (a rope or chain
## as it hangs) is not short and clean (LinkChooser.verdict's reason); a glow has none.
func _dock(link: Dictionary) -> void:
	var pts: PackedVector3Array = link.pts
	_undock(link)
	if link.has("full_radius"): link["radius"] = link.full_radius
	if str(link.style) == LinkChooser.GLOW: return
	var ready: bool = pts.size() >= 2 and not (link.get("target", {}) as Dictionary).is_empty() and link.get("anchor", Vector3.INF) != Vector3.INF
	var rope := str(link.style) == "crank"
	var reason := LinkChooser.R_DOCK
	# A crossing with no clean face of its own gets a socket post built for this link
	# (_socket_end); one whose line the chooser refuses is tried at the next spot.
	var skip := 0
	while ready:
		link["post_skip"] = skip
		if not (_dock_rope(link) if rope else _dock_pipe_any(link)): break
		var drawn: PackedVector3Array = link.dpts
		var length := 0.0
		for index in range(1, drawn.size()): length += drawn[index - 1].distance_to(drawn[index])
		link["dlength"] = length
		var holds: Array[Vector3] = [drawn[0], drawn[1]]
		var verdict := LinkChooser.verdict(_sagged(holds) if rope else drawn, rope, rope_of(link) if rope else float(link.radius), _surfaces)
		if str(verdict.reason).is_empty() and length < float(link.get("min_line", 0.0)):
			verdict = {"reason": LinkChooser.R_DOCK, "detail": "the line would be %.2f m, shorter than its sockets" % length}
		if str(verdict.reason).is_empty():
			link.erase("post_skip")
			return
		reason = verdict.reason
		link["detail"] = verdict.detail
		if not (link.get("posts", {}) as Dictionary).has("b") or skip >= POST_TRIES: break
		_undock(link)
		if link.has("full_radius"): link["radius"] = link.full_radius
		skip += 1
	link.erase("post_skip")
	var why: Variant = link.get("dock")
	link["style"] = LinkChooser.GLOW
	link["reason"] = reason
	_undock(link)
	if why != null: link["dock"] = why

## `link` as routed, plugged into nothing yet (and no post of its own).
func _undock(link: Dictionary) -> void:
	_drop_post(link)
	link["sockets"] = {}
	link["dpts"] = link.pts
	link["dunder"] = link.under
	link["dlength"] = float(link.length)
	link["follows"] = []
	link.erase("dock")

## _dock_pipe, then (for a short way) again with one point serving both ends.
func _dock_pipe_any(link: Dictionary) -> bool:
	if _dock_pipe(link): return true
	_drop_post(link)
	return _dock_pipe(link, true)

## A pipe's ends: walking back from where its way enters the crossing, the first
## point from which a leg runs clean into the crossing's own model (a part that
## stays still before one that moves), then from the control's end of the way
## forward, the first into the control's own still model. Its line is the way
## between those points, each run on into its socket.
func _dock_pipe(link: Dictionary, short := false) -> bool:
	var pts: PackedVector3Array = link.pts
	var under: PackedByteArray = link.under
	var radius: float = link.radius
	var anchor: Vector3 = link.anchor
	var target: Dictionary = link.target
	var total := 0.0
	for index in range(1, pts.size()): total += pts[index - 1].distance_to(pts[index])
	if short and total > SHORT_WAY: return false
	var enter := total
	while enter > 0.0 and in_target(target, _flat(_along(pts, enter)[0]), 0.0): enter -= DOCK_STEP * 0.2
	var far: Vector3 = _along(pts, enter)[0]
	var b_froms: Array = []
	var at := enter
	while at >= (0.0 if short else maxf(enter - DOCK_BACK, total * 0.5)):
		b_froms.append(_along(pts, at) + [at])
		at -= DOCK_STEP
	var a_froms: Array = []
	at = 0.0
	while at <= (total if short else minf(DOCK_BACK, total * 0.5)):
		a_froms.append(_along(pts, at) + [at])
		at += DOCK_STEP
	if b_froms.is_empty() or a_froms.is_empty(): return _undocked(link, "the way is too short to plug in")
	var centre: Vector2 = (target.rect as Rect2).get_center() if target.has("rect") else target.centre
	var half: Vector2 = (target.rect as Rect2).size * 0.5 if target.has("rect") else Vector2.ONE * float(target.radius)
	var region_b := _box_round(b_froms, AABB(Vector3(centre.x - half.x, 0.0, centre.y - half.y), Vector3(half.x * 2.0, 0.0, half.y * 2.0)), 1.5)
	var aims_b := func(from: Vector3) -> Array: return [Vector3(centre.x, from.y, centre.y), Vector3(centre.x, from.y - 0.25, centre.y), Vector3(centre.x, from.y + 0.25, centre.y)]
	var notes := {}
	var b := _socket_end(link, "b", region_b, b_froms, aims_b, radius, "", notes, pts, total * 0.5, radius * COLLAR, false, true, far)
	if b.is_empty(): return _undocked(link, "no clean leg into %s's model %s" % [link.gate, notes])
	var from_b: Array = b_froms[int(b.from)]
	a_froms = a_froms.filter(func(entry: Array) -> bool: return float(entry[2]) <= float(from_b[2]) if short else float(entry[2]) < float(from_b[2]) - LinkSockets.MIN_END)
	if a_froms.is_empty(): return _undocked(link, "the crossing's end leaves no room for the control's")
	var foot: float = link.foot
	var region_a := _box_round(a_froms, AABB(anchor - Vector3(foot, 0.3, foot), Vector3(foot * 2.0, 1.3, foot * 2.0)), 0.6)
	var aims_a := func(from: Vector3) -> Array: return [Vector3(anchor.x, from.y, anchor.z), Vector3(anchor.x, from.y + 0.1, anchor.z), Vector3(anchor.x, from.y + 0.25, anchor.z)]
	notes = {}
	var a := _socket_end(link, "a", region_a, a_froms, aims_a, radius, "", notes, pts, float(from_b[2]) if short else total * 0.5, radius * COLLAR, false, true, far)
	if a.is_empty(): return _undocked(link, "no clean leg into %s's model %s" % [link.control, notes])
	var from_a: Array = a_froms[int(a.from)]
	var line := PackedVector3Array([a.pos, from_a[0]])
	var flags := PackedByteArray([under[0], under[int(from_a[1]) - 1]])
	for index in range(int(from_a[1]), int(from_b[1])):
		if pts[index].distance_to(from_a[0]) < 0.02 or pts[index].distance_to(from_b[0]) < 0.02: continue
		line.append(pts[index])
		flags.append(under[index])
	# One point may serve both ends of a short way (one bend there).
	if (from_b[0] as Vector3).distance_to(from_a[0]) < 0.02:
		line.append(b.pos)
		flags.append(under[int(from_b[1]) - 1])
	else:
		line.append_array([from_b[0], b.pos])
		flags.append_array([under[int(from_b[1]) - 1], under[int(from_b[1]) - 1]])
	link["sockets"] = {"a": a, "b": b}
	# The pipe, collars and all, is as wide as the thinner face lets it.
	var scale := minf(float(a.rim), float(b.rim)) / (radius * COLLAR)
	if scale < 1.0:
		link["full_radius"] = radius
		link["radius"] = radius * scale
	link["dpts"] = line
	link["dunder"] = flags
	var follows: Array = []
	if _rides(a): follows.append({"end": "a", "node": a.node, "local": (a.node as Node3D).global_transform.affine_inverse() * (a.pos as Vector3), "from": from_a[0]})
	if _rides(b): follows.append({"end": "b", "node": b.node, "local": (b.node as Node3D).global_transform.affine_inverse() * (b.pos as Vector3), "from": from_b[0]})
	link["follows"] = follows
	return true

## A rope's or chain's ends: from the middle of the control's drum coil or wheel
## (its pull part) to the crossing's own model, where its eye's plate lies flat,
## and back from the eye's ring to the coil's own surface. Its line: the coil, the
## eye's ring, the eye's foot; link.line is what the drum winds ("rope" or "chain").
func _dock_rope(link: Dictionary) -> bool:
	var anchor: Vector3 = link.anchor
	var target: Dictionary = link.target
	var pts: PackedVector3Array = link.pts
	var foot: float = link.foot
	var rest_y := pts[0].y - LinkRoute.ROOF - float(link.radius)
	var region_a := AABB(Vector3(anchor.x - foot - 0.3, rest_y - 0.3, anchor.z - foot - 0.3), Vector3(foot * 2.0 + 0.6, 1.6, foot * 2.0 + 0.6))
	var tris_a := _tris(region_a, link.floors)
	var pull := AABB()
	var found := false
	for tri: Array in tris_a:
		if not _owns(tri[3], str(link.control)) or not bool(tri[5]): continue
		pull = tri[8] if not found else pull.merge(tri[8])
		found = true
	if not found: return _undocked(link, "%s has no drum or wheel drawn" % link.control)
	var models: Dictionary = _world.call(&"link_models") if _world.has_method(&"link_models") else {}
	var own: Dictionary = models.get(str(link.control), {})
	link["line"] = str(own.get("line", "rope"))
	var coil: Dictionary = own.get("coil", {})
	link["rope"] = float(coil.get("rope", ROPE_RADIUS))
	var drum := pull.get_center()
	var centre: Vector2 = (target.rect as Rect2).get_center() if target.has("rect") else target.centre
	var half: Vector2 = (target.rect as Rect2).size * 0.5 if target.has("rect") else Vector2.ONE * float(target.radius)
	var region := _box_round([[drum]], AABB(Vector3(centre.x - half.x, rest_y, centre.y - half.y), Vector3(half.x * 2.0, 0.0, half.y * 2.0)), 1.5).merge(region_a)
	var aims_b := func(from: Vector3) -> Array: return [Vector3(centre.x, from.y, centre.y), Vector3(centre.x, from.y - 0.2, centre.y), Vector3(centre.x, from.y - 0.4, centre.y), Vector3(centre.x, from.y + 0.2, centre.y)]
	var notes := {}
	var b := _socket_end(link, "b", region, [[drum]], aims_b, rope_of(link), str(link.control), notes, PackedVector3Array(), 0.0, EYE_RIM, true, false, drum)
	if b.is_empty(): return _undocked(link, "no clean rope from the drum to %s's model %s" % [link.gate, notes])
	var tris := _tris(region.merge(link.posts.b.box) if link.get("posts", {}).has("b") else region, link.floors)
	var tie: Vector3 = (b.pos as Vector3) + (b.normal as Vector3) * EYE_Y
	var aims_a := func(_from: Vector3) -> Array: return [drum, drum + Vector3.UP * pull.size.y * 0.3, drum - Vector3.UP * pull.size.y * 0.3]
	notes = {}
	var leaves := _off_coil(coil, tie)
	var a := {}
	if not leaves.is_empty(): a = _socket(tris, [[tie]], func(_from: Vector3) -> Array: return leaves, str(link.control), ["pull"], rope_of(link), "", notes, PackedVector3Array(), 0.0, 0.0, false, false, true)
	var start: Vector3 = a.get("pos", Vector3.ZERO)
	# Off a coil the rope starts in the middle of the turn it leaves, so the two read as one.
	if not a.is_empty(): start = leaves[0] if start.distance_squared_to(leaves[0]) <= start.distance_squared_to(leaves[1]) else leaves[1]
	else:
		a = _socket(tris, [[tie]], aims_a, str(link.control), ["pull"], rope_of(link), "", notes)
		start = a.get("pos", Vector3.ZERO)
	if a.is_empty(): return _undocked(link, "the rope from the eye meets something before %s's drum %s" % [link.control, notes])
	link["sockets"] = {"a": a, "b": b}
	link["dpts"] = PackedVector3Array([start, tie, b.pos])
	link["dunder"] = PackedByteArray([0, 0, 0])
	# The eye (local) rides on its part; "at" is where it stands on it.
	var held: Transform3D = (b.node as Node3D).global_transform.affine_inverse() if _rides(b) else Transform3D.IDENTITY
	link["follows"] = [{"end": "b", "node": b.node, "local": held * tie, "at": held * (b.pos as Vector3), "from": start}] if _rides(b) else []
	return true

## Whether an end plugged in at `socket` rides on its part: one that moves, still drawn on its own.
static func _rides(socket: Dictionary) -> bool:
	return bool(socket.moving) and is_instance_valid(socket.node)

## How thick (its radius, m) a crank link's rope is drawn: as the rope already lying on its drum.
static func rope_of(link: Dictionary) -> float:
	return float(link.get("rope", ROPE_RADIUS))

## The two places a line to `tie` leaves the turns lying on a drum (`coil`, kit/pieces/piece.gd pull_coil) without a
## bend, in the turn's middle: first the one that is wound in as the drum turns forward. Empty without a coil.
static func _off_coil(coil: Dictionary, tie: Vector3) -> Array:
	if coil.is_empty(): return []
	var drum: Transform3D = (coil.node as Node3D).global_transform
	var at := drum.affine_inverse() * tie
	var flat := Vector2(at.z, at.y)
	var turn := float(coil.turn)
	if flat.length() <= turn: return []
	var lean := acos(turn / flat.length())
	var x := clampf(at.x, -float(coil.half), float(coil.half))
	return [flat.angle() - lean, flat.angle() + lean].map(func(angle: float) -> Vector3: return drum * Vector3(x, sin(angle) * turn, cos(angle) * turn))

## Socket at one end of `link` (end "a": its control, "b": the crossing it opens), found as
## _socket does on that model's drawn triangles. When the model has no clean face (a
## crossing's low, tucked faces; a pad's or lantern's flat ones), the posts kit builds a
## socket for this link (kit/crossing_anchors.gd): a bracket on one of the crossing's own
## end posts or a post flush against its model at an end (found from the real bounds of its
## drawn meshes, _parts), or a post flush against the control, the spot nearest where the
## link heads (`near`) first; each
## is tried with the post standing there, and the first whose leg runs clean keeps it
## (link.posts[end]: the post's instance id and box; at the crossing, spots the chooser's
## verdict refused are passed over, link.post_skip, by the next try). Only a crossing
## (never an item spot) takes a post. {} when nothing plugs in.
func _socket_end(link: Dictionary, end: String, region: AABB, froms: Array, aims_of: Callable, radius: float, spare: String, notes: Dictionary, way: PackedVector3Array, way_to: float, rim: float, plate: bool, shrink: bool, near: Vector3) -> Dictionary:
	var id := str(link.gate if end == "b" else link.control)
	var tris := _tris(region, link.floors)
	var found := _socket(tris, froms, aims_of, id, ["still"], radius, spare, notes, way, way_to, rim, plate, shrink)
	if found.is_empty(): found = _socket(tris, froms, aims_of, id, ["moving"], radius, spare, notes, way, way_to, rim, plate, shrink)
	var route: Dictionary = link.get("route", {})
	var anchors: Variant = _anchors()
	if not found.is_empty() or anchors == null: return found
	var spots: Array = []
	var skip := 0
	if end == "b":
		if route.is_empty() or route.has("spot"): return found
		spots = anchors.spots(route, near, _parts(id, true), _unfit(""), str(link.control))
		skip = int(link.get("post_skip", 0))
	else:
		var box := _model_box((_world.call(&"link_models") as Dictionary).get(id, {}))
		if box.size == Vector3.ZERO: return found
		spots = anchors.around(Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)), (link.anchor as Vector3).y, near, _unfit(id), id)
	var passed := 0
	for spot: Dictionary in spots:
		# A short link between a control and a crossing standing apart plugs into the crossing's
		# own end post (a bracket on it), never a stub post standing loose beside the model.
		if end == "b" and bool(link.get("end_post_only", false)) and str(spot.get("kind", "post")) != "bracket": continue
		var post: Node3D = anchors.place(id, spot, LOOKS[_style])
		_note_post(post, id)
		var rect: Rect2 = spot.rect
		var box_of: AABB = spot.get("box", AABB(Vector3(rect.position.x, float((spot.at as Vector3).y) - 0.2, rect.position.y), Vector3(rect.size.x, 0.8, rect.size.y)).grow(0.1))
		var held: Dictionary = link.get("posts", {})
		held[end] = {"id": post.get_instance_id(), "box": box_of, "spot": spot}
		link["posts"] = held
		# A bracket's leg aims at its ring first.
		var aims := aims_of
		if spot.has("aim"):
			var ring: Vector3 = spot.aim
			aims = func(from: Vector3) -> Array: return [ring, ring + Vector3.UP * 0.03, ring - Vector3.UP * 0.03] + aims_of.call(from)
		var hit := _socket(_tris(region.merge(box_of), link.floors), froms, aims, id, ["still"], radius, spare, notes, way, way_to, rim, plate, shrink)
		if not hit.is_empty():
			if passed >= skip: return hit
			passed += 1
		_drop_post(link, end)
	return {}

## What a socket post keeps off beside the stage's scenery: every control's model as
## drawn (its box on the plan), or its footprint (foot_of) when it
## draws none, but `except`'s own.
func _unfit(except: String) -> Array:
	var found: Array = []
	var models: Dictionary = _world.call(&"link_models")
	for pair: Dictionary in _built_pairs:
		if str(pair.control) == except: continue
		var at: Vector3 = _world.call(&"_pair_control_anchor", pair.entity)
		var box := _model_box(models.get(str(pair.control), {}))
		if box.size != Vector3.ZERO and box.has_point(Vector3(at.x, box.position.y + box.size.y * 0.5, at.z)):
			found.append({"rect": Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)), "y": at.y, "what": "model of %s" % pair.control})
		else:
			found.append({"centre": Vector2(at.x, at.z), "radius": foot_of(pair) + 0.04, "y": at.y, "what": "footprint of %s" % pair.control})
	return found

## The world's socket-post kit, or null.
func _anchors() -> Variant:
	return _world.get("crossing_anchors") if _world != null else null

## Notes the post's meshes as drawn triangles of crossing `id`'s model.
func _note_post(post: Node3D, id: String) -> void:
	_meshes()
	for node: Node in post.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		_seen.append({"id": mesh_node.get_instance_id(), "mesh": mesh_node.mesh, "xf": mesh_node.global_transform, "node": mesh_node, "model": id, "moving": false, "pull": false, "both": LinkSockets.two_sided(mesh_node)})

## Takes down the posts `link` stands on (those of `end`, "a" or "b", else both) and their
## meshes from the drawn list.
func _drop_post(link: Dictionary, end := "") -> void:
	var held: Dictionary = link.get("posts", {})
	for each: String in (held.keys() if end.is_empty() else [end]):
		if not held.has(each): continue
		var post := instance_from_id(int(held[each].id)) as Node
		held.erase(each)
		if post == null or not is_instance_valid(post): continue
		_forget(post)
		var anchors: Variant = _anchors()
		if anchors != null: anchors.drop(post)
	if held.is_empty(): link.erase("posts")

## Takes the meshes under `post` out of the drawn list.
func _forget(post: Node) -> void:
	_seen = _seen.filter(func(entry: Dictionary) -> bool: return not (is_instance_valid(entry.node) and (entry.node == post or post.is_ancestor_of(entry.node))))

## A link that found no clean way in, whose control is mounted on or butted against its
## crossing's model (model_gap within TOUCH_MODEL), is drawn as nothing and named as a
## pair that touches (skipped(), TOUCH): the control is part of its crossing. A pair the
## router named as touching whose drawn models stand further apart is named APART instead.
## Run once the sockets of links drawn as nothing are down (_keep_posts).
func _join_touching() -> void:
	for index in range(_skipped.size()):
		var gap: Dictionary = _skipped[index]
		if str(gap.reason) != TOUCH: continue
		var apart := model_gap(str(gap.control), str(gap.gate))
		if _touches(apart): continue
		_skipped[index] = {"control": str(gap.control), "gate": str(gap.gate), "reason": APART, "detail": "%.2f m apart on the plan" % apart if apart >= 0.0 else "not drawn"}
	var kept: Array[Dictionary] = []
	for link: Dictionary in _links:
		var undocked := str(link.style) == LinkChooser.GLOW and str(link.reason) in [LinkChooser.R_DOCK, LinkChooser.R_BENDS, LinkChooser.R_WALK, LinkChooser.R_AIR, LinkChooser.R_FAR, LinkChooser.R_ONE]
		var gap := model_gap(str(link.control), str(link.gate)) if undocked else -1.0
		if _touches(gap):
			_skipped.append({"control": str(link.control), "gate": str(link.gate), "reason": TOUCH})
		else:
			kept.append(link)
	_links = kept
	# A pair no surface joins whose control touches its crossing is joined all the same.
	for gap: Dictionary in _skipped:
		if str(gap.reason) != NO_SURFACE: continue
		var apart := model_gap(str(gap.control), str(gap.gate))
		if apart >= 0.0 and apart <= TOUCH_MODEL:
			gap["reason"] = TOUCH
			gap.erase("detail")

## Whether model_gap `gap` is within TOUCH_MODEL (to the millimetre).
static func _touches(gap: float) -> bool:
	return gap >= 0.0 and snappedf(gap, 0.001) <= TOUCH_MODEL

## The gap (m) on the plan between two models as the world drew them: between the nearest
## two of their drawn meshes' real bounds (_parts) whose heights meet (within TOUCH_MODEL),
## 0 where they touch; -1 when either is not drawn or no heights meet.
func model_gap(a: String, b: String) -> float:
	if _world == null or not _world.has_method(&"link_models"): return -1.0
	var ours := _parts(a)
	var theirs := _parts(b)
	var best := INF
	for x: Dictionary in ours:
		var p: AABB = x.box
		for y: Dictionary in theirs:
			var q: AABB = y.box
			if maxf(p.position.y - q.end.y, q.position.y - p.end.y) > TOUCH_MODEL: continue
			var gap := Vector2(maxf(0.0, maxf(p.position.x - q.end.x, q.position.x - p.end.x)), maxf(0.0, maxf(p.position.z - q.end.z, q.position.z - p.end.z)))
			best = minf(best, gap.length())
	return best if best < INF else -1.0

## Model `id`'s own drawn meshes as they stand, each {"box" (its real bounds), "moving"}:
## what this kit drew and the socket posts and brackets left out. With `pieces`, a mesh
## that joins several pieces into one (a crossing baked whole: deck, rails and posts) is
## read as its pieces (_pieces_of), so an end post shows as itself.
func _parts(id: String, pieces := false) -> Array:
	var found: Array = []
	var anchors: Variant = _anchors()
	for entry: Dictionary in _meshes():
		if not _owns(entry.get("model", ""), id): continue
		var node: Variant = entry.get("node")
		if is_instance_valid(node) and node is Node:
			if anchors != null and anchors.post_of(node) != null: continue
			if _made.any(func(holder: Node) -> bool: return is_instance_valid(holder) and (holder == node or holder.is_ancestor_of(node))): continue
		var xf: Transform3D = entry.xf
		var moving := bool(entry.get("moving", false))
		for box: AABB in (_pieces_of(entry.mesh) if pieces else [(entry.mesh as Mesh).get_aabb()]): found.append({"box": xf * box, "moving": moving})
	return found

## The pieces of `mesh` (its triangles joined where they share a corner), each as its box in
## the mesh's own space; the whole mesh as one when it is too big to read apart.
func _pieces_of(mesh: Mesh) -> Array:
	var key := mesh.get_instance_id()
	if _piece_boxes.has(key): return _piece_boxes[key]
	if not _faces.has(key): _faces[key] = mesh.get_faces()
	var all: PackedVector3Array = _faces[key]
	var found: Array = []
	if all.is_empty() or all.size() > MAX_SPLIT_INDICES:
		found.append(mesh.get_aabb())
		_piece_boxes[key] = found
		return found
	var parent: Array[int] = []
	parent.resize(all.size())
	var corner := {}
	for index in range(all.size()):
		parent[index] = index
		if index % 3 != 0: _join(parent, index, index - index % 3)
		var cell := Vector3i((all[index] * 10000.0).round())
		if corner.has(cell): _join(parent, index, int(corner[cell]))
		else: corner[cell] = index
	var boxes := {}
	for index in range(all.size()):
		var top := _root(parent, index)
		boxes[top] = AABB(all[index], Vector3.ZERO) if not boxes.has(top) else (boxes[top] as AABB).expand(all[index])
	found.assign(boxes.values())
	_piece_boxes[key] = found
	return found

static func _root(parent: Array[int], at: int) -> int:
	var top := at
	while parent[top] != top: top = parent[top]
	while parent[at] != top:
		var next := parent[at]
		parent[at] = top
		at = next
	return top

static func _join(parent: Array[int], a: int, b: int) -> void:
	var x := _root(parent, a)
	var y := _root(parent, b)
	if x != y: parent[maxi(x, y)] = mini(x, y)

func _model_box(model: Dictionary) -> AABB:
	var box := AABB()
	for root: Node in model.get("nodes", []):
		var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D: meshes.append(root)
		for node: Node in meshes:
			var mesh_node := node as MeshInstance3D
			if mesh_node.mesh == null or not mesh_node.is_visible_in_tree(): continue
			if _made.any(func(holder: Node) -> bool: return is_instance_valid(holder) and (holder == node or holder.is_ancestor_of(node))): continue
			var seen := mesh_node.global_transform * mesh_node.get_aabb()
			box = seen if box.size == Vector3.ZERO else box.merge(seen)
	return box

## Keeps only the posts a drawn link ends on: the others (a link left drawn as nothing,
## a spot passed over) come down, so every post has its link.
func _keep_posts() -> void:
	var anchors: Variant = _anchors()
	if anchors == null: return
	var used := {}
	for link: Dictionary in _links:
		if str(link.style) == LinkChooser.GLOW: continue
		for end: String in (link.get("sockets", {}) as Dictionary):
			var post: Node = anchors.post_of(link.sockets[end].get("node"))
			if post != null: used[post.get_instance_id()] = true
	for post: Node in anchors.unused(used): _forget(post)
	anchors.keep(used)

## Notes why `link` has no clean end (link.dock, for the sweep's log); false.
static func _undocked(link: Dictionary, why: String) -> bool:
	link["dock"] = why
	return false

## The point `at` m along `pts` and the index of the point after it.
static func _along(pts: PackedVector3Array, at: float) -> Array:
	var run := 0.0
	for index in range(1, pts.size()):
		var seg := pts[index - 1].distance_to(pts[index])
		if run + seg >= at and seg > 0.0: return [pts[index - 1].lerp(pts[index], clampf((at - run) / seg, 0.0, 1.0)), index]
		run += seg
	return [pts[pts.size() - 1], pts.size() - 1]

static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## `box` (its height ignored) and every point of `froms` ([pos, ...]), grown
## 0.3 m round and `tall` m up and down.
static func _box_round(froms: Array, box: AABB, tall: float) -> AABB:
	var low := Vector3(box.position.x, INF, box.position.z)
	var high := Vector3(box.end.x, -INF, box.end.z)
	for entry: Array in froms:
		var p: Vector3 = entry[0]
		low = low.min(p)
		high = high.max(p)
	if box.position.y != 0.0 or box.size.y != 0.0:
		low.y = minf(low.y, box.position.y)
		high.y = maxf(high.y, box.end.y)
	low -= Vector3(0.3, tall, 0.3)
	high += Vector3(0.3, tall, 0.3)
	return AABB(low, high - low)

## The socket of one end: from each point of `froms` ([pos, ...], best first), a
## ray toward the nearest point of the wanted triangles and toward each of
## `aims_of`(from). The first triangle it meets must be model `id`'s own, of a
## kind in `kinds` ("still", "moving", "pull"), showing its face to the ray, at
## least LinkSockets.MIN_END off, and the leg to it must keep `radius` clear of
## every other triangle (`spare`'s model left out: the one the leg starts in).
## What sits round the end, `rim` m round (a pipe's collar, square to the leg; an
## eye's plate when `plate`, flat on the face; `only`: no aims but `aims_of`'s), lies on the model all round
## (LinkSockets.covers): a post thinner than a collar is no socket.
## {"pos", "normal", "moving", "node", "from" (its index in froms)}, or {}.
static func _socket(tris: Array, froms: Array, aims_of: Callable, id: String, kinds: Array, radius: float, spare := "", notes := {}, way := PackedVector3Array(), way_to := 0.0, rim := 0.0, plate := false, shrink := false, only := false) -> Dictionary:
	var wanted: Array = tris.filter(func(tri: Array) -> bool: return _owns(tri[3], id) and _kind(tri) in kinds)
	if wanted.is_empty(): return {}
	var others: Array = tris if spare.is_empty() else tris.filter(func(tri: Array) -> bool: return _owns(tri[3], id) or not _owns(tri[3], spare))
	for index in range(froms.size()):
		var from: Vector3 = froms[index][0]
		# The way kept from here on (to `way_to` m along it) must keep clear as well.
		if not way.is_empty():
			var blocker := _way_blocker(others, way, float(froms[index][2]), way_to, radius)
			if not blocker.is_empty():
				notes["way " + blocker] = int(notes.get("way " + blocker, 0)) + 1
				continue
		var aims: Array = aims_of.call(from) if only else _aims(wanted, from, aims_of.call(from))
		# Only the triangles near some aim's ray (and the leg's width beside it) can be hit or block the leg;
		# the order is kept, so the nearest hit and the first blocker are the same as over every triangle.
		var run := AABB(from, Vector3.ZERO)
		for aim: Vector3 in aims:
			run = run.expand(from + (aim - from).normalized() * (from.distance_to(aim) + 0.5))
		run = run.grow(radius + 0.01)
		var nearby: Array = others.filter(func(tri: Array) -> bool: return run.intersects(tri[8]))
		for aim: Vector3 in aims:
			var reach := from.distance_to(aim)
			if reach < 0.001: continue
			var dir := (aim - from) / reach
			var far := from + dir * (reach + 0.5)
			var low := from.min(far)
			var span := AABB(low, from.max(far) - low).grow(0.002)
			var best := INF
			var hit: Array = []
			for tri: Array in nearby:
				if not span.intersects(tri[8]): continue
				var t := LinkSockets.ray(from, dir, tri[0], tri[1], tri[2])
				if t >= 0.0 and t < best:
					best = t
					hit = tri
			if hit.is_empty() or best > reach + 0.5 or best < LinkSockets.MIN_END:
				var why := "miss" if hit.is_empty() or best > reach + 0.5 else "near"
				notes[why] = int(notes.get(why, 0)) + 1
				continue
			if not _owns(hit[3], id) or not (_kind(hit) in kinds):
				var key := "hit %s/%s %s" % [hit[3], _kind(hit), _tail(hit[7]) if str(hit[3]) in ["", "-"] else ""]
				notes[key] = int(notes.get(key, 0)) + 1
				continue
			var normal := LinkSockets.front(hit[0], hit[1], hit[2])
			if normal.dot(dir) >= 0.0:
				if not bool(hit[6]):
					notes["back"] = int(notes.get("back", 0)) + 1
					continue
				normal = -normal
			var pos := from + dir * best
			var blocker := _leg_blocker(nearby, from, pos, radius, id, "")
			if not blocker.is_empty():
				notes["leg " + blocker] = int(notes.get("leg " + blocker, 0)) + 1
				continue
			var fit := rim
			if rim > 0.0:
				fit = _fit_rim(wanted, pos, -normal if plate else dir, rim, shrink)
				if fit <= 0.0:
					notes["rim"] = int(notes.get("rim", 0)) + 1
					continue
			return {"pos": pos, "normal": normal, "moving": bool(hit[4]), "node": hit[7], "from": index, "rim": fit}
	return {}

## The widest rim of `rim` m (when `shrink`, a COLLAR_STEPS share of it) that lies on
## the model all round (LinkSockets.covers); 0 when none does.
static func _fit_rim(wanted: Array, pos: Vector3, into: Vector3, rim: float, shrink: bool) -> float:
	for step: float in (COLLAR_STEPS if shrink else [1.0]):
		if LinkSockets.covers(wanted, pos, into, rim * step): return rim * step
	return 0.0

## What the drawn way `way` runs into between `from_at` and `to_at` m along it:
## as _leg_blocker, "" when clear.
static func _way_blocker(tris: Array, way: PackedVector3Array, from_at: float, to_at: float, radius: float) -> String:
	var steps := maxi(1, int(ceilf(absf(to_at - from_at) / 0.25)))
	var last: Vector3 = _along(way, from_at)[0]
	for step in range(1, steps + 1):
		var next: Vector3 = _along(way, lerpf(from_at, to_at, float(step) / float(steps)))[0]
		var blocker := _leg_blocker(tris, last, next, radius, "", "")
		if not blocker.is_empty(): return blocker
		last = next
	return ""

## Where a leg from `from` is aimed at its model: the nearest point of the
## `wanted` triangles, then `extra`, then the middles of the nearest AIMS of
## them that face `from` (each a little apart), within AIM_REACH.
static func _aims(wanted: Array, from: Vector3, extra: Array) -> Array:
	var near := INF
	var nearest := from
	var faces: Array = []
	for tri: Array in wanted:
		# A triangle whose box is farther than the nearest so far and than any aim reaches has nothing to give
		# (a rope bridge's thousands of triangles would each pay the closest-point search).
		var box: AABB = tri[8]
		var gap := Vector3(maxf(maxf(box.position.x - from.x, from.x - box.end.x), 0.0), maxf(maxf(box.position.y - from.y, from.y - box.end.y), 0.0), maxf(maxf(box.position.z - from.z, from.z - box.end.z), 0.0))
		var gap_squared := gap.length_squared()
		if gap_squared >= near and gap_squared > AIM_REACH * AIM_REACH: continue
		var p := LinkSockets.closest_on_triangle(from, tri[0], tri[1], tri[2])
		var d := p.distance_squared_to(from)
		if d < near:
			near = d
			nearest = p
		var middle: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
		var reach := middle.distance_to(from)
		if reach < LinkSockets.MIN_END or reach > AIM_REACH: continue
		if not bool(tri[6]) and LinkSockets.front(tri[0], tri[1], tri[2]).dot(from - middle) <= 0.0: continue
		faces.append([reach, middle])
	faces.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var found: Array = [nearest] + extra
	var taken := 0
	for face: Array in faces:
		if taken >= AIMS: break
		var middle: Vector3 = face[1]
		if found.any(func(p: Vector3) -> bool: return p.distance_squared_to(middle) < 0.0009): continue
		found.append(middle)
		taken += 1
	return found

## Whether a triangle's `model` (one id, or several joined by "|" for a part
## two models share) is model `id`'s.
static func _owns(model: Variant, id: String) -> bool:
	var named := str(model)
	return named == id or ("|" in named and id in named.split("|"))

static func _tail(node: Variant) -> String:
	if not is_instance_valid(node) or not (node is Node): return "?"
	var n: Node = node
	return "%s/%s" % [n.get_parent().name if n.get_parent() != null else "", n.name]

static func _kind(tri: Array) -> String:
	return "pull" if bool(tri[5]) else ("moving" if bool(tri[4]) else "still")

## What a tube of `radius` from `a` to `b` runs into: the model of the first
## triangle of `tris` it comes within LEG_SHARE of its radius of ("" when clear,
## "-" a floor, "?" a model of no one's), model `id`'s own where it plugs in at
## `b` and `spare`'s left out.
static func _leg_blocker(tris: Array, a: Vector3, b: Vector3, radius: float, id: String, spare: String) -> String:
	var low := a.min(b) - Vector3.ONE * radius
	var box := AABB(low, a.max(b) + Vector3.ONE * radius - low)
	var steps := maxi(2, int(ceilf(a.distance_to(b) / 0.03)))
	for tri: Array in tris:
		if not spare.is_empty() and _owns(tri[3], spare): continue
		if not box.intersects(tri[8]): continue
		var own := not id.is_empty() and _owns(tri[3], id)
		for step in range(steps + 1):
			var p := a.lerp(b, float(step) / float(steps))
			if own and p.distance_to(b) <= radius + 0.06: continue
			if LinkSockets.closest_on_triangle(p, tri[0], tri[1], tri[2]).distance_to(p) < radius * LEG_SHARE: return ("? " + _tail(tri[7])) if str(tri[3]).is_empty() else str(tri[3])
	return ""

## The drawn triangles inside `region`, each [a, b, c, model (its owner's id,
## "" for none, "-" for a floor), moving, pull, both sides drawn, mesh node, box].
func _tris(region: AABB, floors: Array) -> Array:
	var found: Array = []
	for entry: Dictionary in _meshes():
		var mesh: Mesh = entry.mesh
		var xf: Transform3D = entry.xf
		if not (xf * mesh.get_aabb()).grow(0.001).intersects(region): continue
		var key := mesh.get_instance_id()
		if not _faces.has(key): _faces[key] = mesh.get_faces()
		var all: PackedVector3Array = _faces[key]
		var model := str(entry.get("model", ""))
		# A floor's drawn top (its shade overlay, which reaches past the walkable edge) is floor.
		var ground := model.is_empty() and LinkSockets.is_ground(entry.get("node"))
		for index in range(0, all.size(), 3):
			var a := xf * all[index]
			var b := xf * all[index + 1]
			var c := xf * all[index + 2]
			var low := a.min(b).min(c)
			var box := AABB(low, a.max(b).max(c) - low).grow(0.001)
			if not region.intersects(box): continue
			var floor := model.is_empty() and (ground or LinkSockets.is_floor(floors, low, box.end))
			found.append([a, b, c, "-" if floor else model, bool(entry.get("moving", false)), bool(entry.get("pull", false)), bool(entry.get("both", false)), entry.get("node"), box])
	return found

## The stage's drawn meshes for this build ({id, mesh, xf, node} marked by _own):
## those noted before the scenery folded and those drawn since.
func _meshes() -> Array:
	if _seen.is_empty():
		var live := _live_meshes(not _unfolded.is_empty())
		_own(live)
		# A part noted before the fold that is still drawn (one that moves, kept whole)
		# is read where it stands now, from the live list.
		var drawn := {}
		for entry: Dictionary in live: drawn[entry.id] = true
		_seen = _unfolded.filter(func(entry: Dictionary) -> bool: return not drawn.has(entry.id)) + live + _drifting()
	return _seen

## The meshes the current moves (MOVING_ROOTS) that are part of a model (a raft,
## stones in a swirl), marked "drifts" and moving: a link may plug into them,
## though no pipe keeps off them (_mesh_blocks).
func _drifting() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for name: String in MOVING_ROOTS:
		var root: Node = _world.terrain.get_node_or_null(name)
		if root == null: continue
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := node as MeshInstance3D
			if mesh_node.mesh == null or not mesh_node.is_visible_in_tree(): continue
			found.append({"id": node.get_instance_id(), "mesh": mesh_node.mesh, "xf": mesh_node.global_transform, "node": mesh_node})
	_own(found)
	var owned: Array[Dictionary] = []
	for entry: Dictionary in found:
		if str(entry.model).is_empty(): continue
		entry["drifts"] = true
		entry["moving"] = true
		owned.append(entry)
	return owned

## Marks each mesh entry with the model it is part of (the world's link_models):
## "model" (the control's or crossing's id, "" for none), "moving" (on a part
## that moves), "pull" (on the part a rope leaves) and "both" (both sides drawn).
func _own(entries: Array) -> void:
	var models: Dictionary = _world.call(&"link_models") if _world.has_method(&"link_models") else {}
	var root_of := {}
	var moving := {}
	var pulls := {}
	for id: String in models:
		for node: Node in models[id].nodes:
			var key := node.get_instance_id()
			root_of[key] = id if not root_of.has(key) else "%s|%s" % [root_of[key], id]
		for node: Node in models[id].moving: moving[node.get_instance_id()] = true
		if models[id].pull is Node: pulls[(models[id].pull as Node).get_instance_id()] = true
	for entry: Dictionary in entries:
		var node: Node = entry.node
		entry["model"] = ""
		entry["moving"] = false
		entry["pull"] = false
		entry["both"] = LinkSockets.two_sided(node as MeshInstance3D)
		var at := node
		while at != null and at != _world.terrain:
			var key := at.get_instance_id()
			if moving.has(key):
				if not entry.moving: entry["part"] = at
				entry["moving"] = true
			if pulls.has(key): entry["pull"] = true
			if root_of.has(key) and str(entry.model).is_empty(): entry["model"] = root_of[key]
			at = at.get_parent()
		if str(entry.model).is_empty():
			entry["moving"] = false
			entry["pull"] = false

## The stage's floors as the router reads them (also what a baked pipe keeps).
func _floors(view: Dictionary) -> Array:
	var found: Array = []
	for island: Dictionary in view.get("islands", []):
		var pieces: Array = []
		for piece: Array in _world.call(&"drawn_pieces", island):
			pieces.append(LinkChooser.rect_m(piece))
		if pieces.is_empty(): pieces.append(LinkChooser.rect_m(island.rect_cm))
		var bounds: Rect2 = pieces[0]
		for piece: Rect2 in pieces: bounds = bounds.merge(piece)
		found.append({"id": str(island.id), "y": float(island.get("height_cm", 0)) / 100.0, "pieces": pieces, "bounds": bounds})
	return found

## The plan the router reads, from the stage and the world's own geometry.
func _router(view: Dictionary, radius: float) -> LinkRoute:
	var router := LinkRoute.new()
	router.r = radius
	# A stage that asks (its world's link_open_floor) keeps its pipes off open floor: along walls or under water.
	if Typed.equal(_world.get("link_open_floor"), true): router.open_cost = LinkRoute.OPEN_COST
	router.floors = _floors(view)
	router.crossings = LinkChooser.decks(view)
	var bridges: Array = view.get("bridges", [])
	for index in range(bridges.size()):
		if _world.has_method(&"_piece_style") and str(_world.call(&"_piece_style", "deck", str(bridges[index].id))) == "rope": router.crossings[index]["extra"] = LinkRoute.CROSS_EXTRA_MOST
	router.water = LinkChooser.water_of(_world.get("waters"))
	var clock := Time.get_ticks_msec()
	router.blocks = _blocks(view, radius)
	timing["blocks"] = Time.get_ticks_msec() - clock
	router.walls = _walls()
	timing["walls"] = Time.get_ticks_msec() - clock - int(timing.blocks)
	router.prepare()
	timing["prepare"] = Time.get_ticks_msec() - clock - int(timing.blocks) - int(timing.walls)
	return router

## The boxes of the walls, parapets and fenders the water kit built round the
## floors (kit/water_bodies.gd), in terrain space.
func _walls() -> Array:
	var found: Array = _unfolded_walls.duplicate()
	var folded := not _unfolded.is_empty()
	for name: String in WALL_ROOTS:
		var root: Node = _world.terrain.get_node_or_null(name)
		if root == null: continue
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.mesh != null and not (folded and str(node.name).begins_with("StaticBatch")): found.append(mesh.global_transform * mesh.get_aabb())
	return found

## What a pipe keeps clear of, grown by its radius and MARGIN: the scenery
## the marks and tags keep off (kit/floor_spots.gd) and the dressing's props.
## Each carries the id it belongs to, so a pipe may meet its own control.
func _blocks(view: Dictionary, radius: float) -> Array:
	var grow := radius + MARGIN
	var found: Array = []
	for thing: Dictionary in FloorSpots.scenery(view, _world, OwnerMark.reach_of("p1"), false):
		var entry := {"owner": str(thing.get("owner", ""))}
		if thing.has("y"): entry["y"] = thing.y
		if thing.has("rect"): entry["rect"] = (thing.rect as Rect2).grow(grow)
		elif thing.has("centre"): entry["centre"] = thing.centre; entry["radius"] = float(thing.radius) + grow
		else: continue
		found.append(entry)
	var heights: Dictionary = {}
	for island: Dictionary in view.get("islands", []): heights[str(island.id)] = float(island.get("height_cm", 0)) / 100.0
	if _world.get("dressing") != null and not (_world.dressing as Dictionary).is_empty():
		for spec: Dictionary in Props.expand(DressingCatalog.stage_props(_world.dressing, str(_world.call(&"_dressing_stage_id")))):
			var extent := Props.extent(spec)
			if bool(extent.get("flat", false)): continue
			var entry := {"owner": "", "rect": (extent.rect as Rect2).grow(grow)}
			if heights.has(str(spec.get("surface", ""))): entry["y"] = heights[str(spec.surface)]
			found.append(entry)
	found.append_array(_mesh_blocks(radius, heights.values()))
	# A raft rests at its moorings and glides between them: its whole swept
	# footprint is solid for a pipe in the water (the raft is a moving mesh, so
	# the mesh blocks above leave it out).
	for rect: Rect2 in raft_swept():
		found.append({"owner": "", "wet": true, "rect": rect.grow(radius + RAFT_GAP)})
	return found

## Where the current's raft lies as it rests at its moorings and glides between
## them (x, z metres), in every stage; empty when the stage's current is a hoist
## or there is none.
func raft_swept() -> Array[Rect2]:
	var piece: Variant = _world.get("_current_piece") if _world != null else null
	return piece.raft_swept() if piece != null else ([] as Array[Rect2])

## Item spot `id` as a moored raft's: {"centre", "rest" (the raft's footprint
## there), "ports": where a pipe may stop at its side, clear of every floor},
## or {} when no raft rests at the spot.
func _raft_spot(view: Dictionary, id: String) -> Dictionary:
	var piece: Variant = _world.get("_current_piece") if _world != null else null
	if piece == null: return {}
	var moored: Dictionary = piece.moorings()
	if not moored.has(id): return {}
	var at := Vector2((moored[id] as Vector3).x, (moored[id] as Vector3).z)
	var half: Vector2 = CarriedItemKit.FOOTPRINTS.raft / 2.0
	var reach := half + Vector2.ONE * (_built_radius + RAFT_GAP + RAFT_PORT)
	var floors := _floors(view)
	var ports: Array[Vector2] = []
	for offset: Vector2 in [Vector2(reach.x, 0), Vector2(-reach.x, 0), Vector2(0, reach.y), Vector2(0, -reach.y)]:
		var port := at + offset
		var dry := floors.any(func(floor: Dictionary) -> bool: return (floor.pieces as Array).any(func(piece_rect: Rect2) -> bool: return piece_rect.grow(LinkRoute.FOOT).has_point(port)))
		if not dry: ports.append(port)
	return {"centre": at, "rest": Rect2(at - half, half * 2.0), "ports": ports}

## The boxes of the meshes the world drew that stand over a floor (a prop, a
## pad, a pulley, a landing), whatever drew them, by height; the water, the
## walls (_walls), fog, the pips and this kit's own nodes are left out. Once
## the scenery has folded, its meshes are the ones noted by before_fold and the
## pieces drawn since.
func _mesh_blocks(radius: float, tops: Array) -> Array:
	var found: Array = []
	for entry: Dictionary in _meshes():
		if entry.has("drifts"): continue
		var mesh: Mesh = entry.mesh
		var box: AABB = (entry.xf as Transform3D) * mesh.get_aabb()
		var boxes: Array[AABB] = [box]
		if box.size.x > BIG_MESH or box.size.z > BIG_MESH: boxes = _split(mesh, entry.xf, tops)
		for part: AABB in boxes:
			found.append({"owner": "", "model": str(entry.get("model", "")), "rect": Rect2(Vector2(part.position.x, part.position.z), Vector2(part.size.x, part.size.z)).grow(radius + MESH_MARGIN), "low": part.position.y, "high": part.end.y})
	return found

## The visible meshes under the terrain ({id, mesh, xf, node}), without the batches
## the fold made when `unbatched`.
func _live_meshes(unbatched := false) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var skip: Array = _made.duplicate()
	var waters: Variant = _world.get("waters")
	if waters != null:
		for body: Node in waters.bodies.values(): skip.append(body)
	for name: String in WALL_ROOTS:
		var root: Node = _world.terrain.get_node_or_null(name)
		if root != null: skip.append(root)
	for name: String in MOVING_ROOTS:
		var moving: Node = _world.terrain.get_node_or_null(name)
		if moving != null: skip.append(moving)
	var spinning: Variant = _world.get("_spinning")
	if spinning is Array: skip.append_array(spinning)
	# The pips move: no pipe keeps off where one stood.
	var actors: Variant = _world.get("actors")
	if actors is Dictionary: skip.append_array((actors as Dictionary).values())
	for node: Node in _world.terrain.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null or not mesh_node.is_visible_in_tree() or str(node.name).begins_with("FogCover"): continue
		if unbatched and str(node.name).begins_with("StaticBatch"): continue
		var excluded := false
		for holder: Node in skip:
			if is_instance_valid(holder) and (holder == node or holder.is_ancestor_of(node)): excluded = true
		if excluded: continue
		found.append({"id": node.get_instance_id(), "mesh": mesh_node.mesh, "xf": mesh_node.global_transform, "node": mesh_node})
	return found

## A big mesh (a whole room's walls, a well, a mill) as the boxes of the
## triangles that stand up from its floor, in cells SPLIT wide, so a pipe may
## run across the open ground inside it. Flat floors and ceilings hold nothing.
func _split(mesh: Mesh, to_world: Transform3D, tops: Array) -> Array[AABB]:
	var size := 0
	if mesh is ArrayMesh:
		for surface in range(mesh.get_surface_count()):
			var indices: int = mesh.surface_get_array_index_len(surface)
			size += indices if indices > 0 else mesh.surface_get_array_len(surface)
	# Terrain-sized meshes stay one box (the walk over their triangles costs more than a stage's pipes).
	if size > MAX_SPLIT_INDICES: return [to_world * mesh.get_aabb()]
	var cells: Dictionary = {}
	var faces := mesh.get_faces()
	for index in range(0, faces.size(), 3):
		var a := to_world * faces[index]
		var b := to_world * faces[index + 1]
		var c := to_world * faces[index + 2]
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		var first := Vector2i(int(floorf(low.x / SPLIT)), int(floorf(low.z / SPLIT)))
		var last := Vector2i(int(floorf(high.x / SPLIT)), int(floorf(high.z / SPLIT)))
		var count := (last.x - first.x + 1) * (last.y - first.y + 1)
		# A big flat face lying at a floor's top (the room's own floor) holds nothing.
		if high.y - low.y < 0.01 and count > 25 and tops.any(func(top: float) -> bool: return absf(low.y - top) < LinkRoute.ROOF + 0.005): continue
		if count > 6000: continue
		for ix in range(first.x, last.x + 1):
			for iz in range(first.y, last.y + 1):
				var key := Vector2i(ix, iz)
				if cells.has(key): cells[key] = [minf(cells[key][0], low.y), maxf(cells[key][1], high.y)]
				else: cells[key] = [low.y, high.y]
	# Neighbouring cells of one height make one box, along x then along z.
	var keys: Array = cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var rows: Array[Dictionary] = []
	for key: Vector2i in keys:
		var low: float = cells[key][0]
		var high: float = cells[key][1]
		var last: Dictionary = rows[-1] if not rows.is_empty() else {}
		if not last.is_empty() and int(last.z) == key.y and int(last.x1) == key.x - 1 and absf(float(last.low) - low) < 0.03 and absf(float(last.high) - high) < 0.03:
			last["x1"] = key.x
			last["low"] = minf(float(last.low), low)
			last["high"] = maxf(float(last.high), high)
		else: rows.append({"z": key.y, "x0": key.x, "x1": key.x, "low": low, "high": high})
	var found: Array[AABB] = []
	var open: Dictionary = {}
	for row: Dictionary in rows:
		var id := "%d,%d" % [row.x0, row.x1]
		var above: Dictionary = open.get(id, {})
		if not above.is_empty() and int(above.z1) == int(row.z) - 1 and absf(float(above.low) - float(row.low)) < 0.03 and absf(float(above.high) - float(row.high)) < 0.03:
			above["z1"] = row.z
		else:
			if not above.is_empty(): found.append(_cell_box(above))
			open[id] = {"x0": row.x0, "x1": row.x1, "z0": row.z, "z1": row.z, "low": row.low, "high": row.high}
	for id: String in open: found.append(_cell_box(open[id]))
	return found

static func _cell_box(run: Dictionary) -> AABB:
	return AABB(Vector3(float(run.x0) * SPLIT, run.low, float(run.z0) * SPLIT), Vector3(float(int(run.x1) - int(run.x0) + 1) * SPLIT, float(run.high) - float(run.low), float(int(run.z1) - int(run.z0) + 1) * SPLIT))

## Lays the link for control `pair` and crossing `route`, or names why not:
## a straight rope or chain when the control is a winch and the run is clean, else
## a pipe along the way over the floors; _dock keeps either only when its drawn
## line is short and clean (style GLOW and its reason, nothing drawn, when not). A
## control whose piece shows its own line, or that stands further from what it
## moves than a line is drawn, is not routed: it keeps a straight record. `forced`:
## the reason a rope is not wanted here (_settle), so the way is laid at once.
func _lay(view: Dictionary, router: LinkRoute, pair: Dictionary, route: Dictionary, radius: float, forced := "") -> void:
	var control := str(pair.control)
	var gate := str(route.id)
	var anchor: Vector3 = _world.call(&"_pair_control_anchor", pair.entity)
	var start_layer := _floor_at(router, Vector2(anchor.x, anchor.z), anchor.y, str(pair.entity.get("surface_id", "")))
	# A control on no floor (a post, a boat) stands in the water: its link starts there.
	var afloat := false
	if start_layer < 0 and router.water.is_valid() and not (router.water.call(Vector2(anchor.x, anchor.z)) as Dictionary).is_empty():
		start_layer = router.floors.size()
		afloat = true
	var ends: Array = []
	if route.has("spot"):
		ends = _spot_ends(view, router, str(route.spot))
	else:
		for end: Vector3 in _world.call(&"_pair_gate_anchors", route):
			var layer := _floor_at(router, Vector2(end.x, end.z), end.y, "", [str(route.get("from_surface", "")), str(route.get("to_surface", ""))])
			if layer >= 0: ends.append({"pos": Vector3(end.x, float(router.floors[layer].y), end.z), "layer": layer})
	if ends.is_empty():
		# A row of stepping stones shows one link for the whole row.
		var row := _links.any(func(link: Dictionary) -> bool: return link.control == control and link.row == str(route.get("from_surface", "")) + ">" + str(route.get("to_surface", "")))
		_skipped.append({"control": control, "gate": gate, "reason": ROW if row else "the crossing's ends are on no floor"})
		return
	var target := target_of(view, route)
	var why := forced
	var winch := is_winch(pair)
	# A control on no floor of its own still stands somewhere a straight link can start.
	var base_y := float(router.floors[start_layer].y) if start_layer >= 0 and start_layer < router.floors.size() else anchor.y
	var from := Vector3(anchor.x, base_y, anchor.z)
	var by_reach := ends.duplicate()
	by_reach.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return (x.pos as Vector3).distance_to(from) < (y.pos as Vector3).distance_to(from))
	var lift := Vector3(0, LinkRoute.ROOF + radius, 0)
	var unrouted := ""
	var gap := _gap(from, target, by_reach[0].pos) - foot_of(pair) - LinkChooser.REACH_SLACK
	if _shown_controls.has(control): unrouted = LinkChooser.R_ONE
	elif gap > LinkChooser.LINK_MAX: unrouted = LinkChooser.R_FAR
	for end: Dictionary in by_reach:
		if not forced.is_empty() or not unrouted.is_empty(): break
		var facts := LinkChooser.facts(router, from, end.pos, control, target.get("rect"), gate)
		var pick := LinkChooser.choose(facts, route.has("spot"), winch)
		if str(pick.style) == LinkChooser.GLOW:
			if why.is_empty(): why = str(pick.reason)
			continue
		var straight := _finish(pair, PackedVector3Array([from + lift, (end.pos as Vector3) + lift]), anchor, target)
		if straight.is_empty():
			if not _reach_apart(pair, route, router, radius, from, by_reach[0].pos, lift, forced): _skipped.append({"control": control, "gate": gate, "reason": TOUCH})
			return
		_record(pair, route, straight, str(pick.style), "", [], router, radius)
		_links[_links.size() - 1]["src"] = {"pair": pair, "route": route}
		return
	if not unrouted.is_empty():
		var kept := _finish(pair, PackedVector3Array([from + lift, (by_reach[0].pos as Vector3) + lift]), anchor, target)
		if kept.is_empty():
			if not _reach_apart(pair, route, router, radius, from, by_reach[0].pos, lift, forced): _skipped.append({"control": control, "gate": gate, "reason": TOUCH})
			return
		_record(pair, route, kept, LinkChooser.GLOW, unrouted, [], router, radius)
		if unrouted == LinkChooser.R_FAR: _links[_links.size() - 1]["detail"] = "%.2f m past its footprint, most %.2f m" % [gap + LinkChooser.REACH_SLACK, LinkChooser.LINK_MAX + LinkChooser.REACH_SLACK]
		return
	if start_layer < 0 or afloat:
		# A winch out on the water whose rope would not run clean keeps no rope, and
		# no way leads off the water for a pipe: it says why its rope was refused.
		_skipped.append({"control": control, "gate": gate, "reason": why if winch and not why.is_empty() else AFLOAT})
		return
	if _enclosed.has(control) and ends.all(func(end: Dictionary) -> bool: return int(end.layer) != start_layer):
		_skipped.append({"control": control, "gate": gate, "reason": NO_SURFACE, "detail": "its floor is closed in (%s)" % _enclosed[control]})
		return
	var own := maxf(0.45, float(pair.entity.get("radius_cm", 0)) / 100.0 + 0.3)
	var found := router.route(from, start_layer, ends, own)
	if found.is_empty():
		router.allow_under = true
		found = router.route(from, start_layer, ends, own)
		if found.is_empty():
			router.goal_reach = WIDE_REACH
			found = router.route(from, start_layer, ends, own)
			router.goal_reach = LinkRoute.GOAL_REACH
		router.allow_under = false
	if found.is_empty():
		var ends_on: Array = ends.map(func(end: Dictionary) -> String: return "%s@%.1f,%.1f" % [router.floors[end.layer].id if int(end.layer) < router.floors.size() else "water", end.pos.x, end.pos.z])
		if (router.stats.get("reached", []) as Array).size() <= 1: _enclosed[control] = str(router.stats)
		_skipped.append({"control": control, "gate": gate, "reason": NO_SURFACE, "detail": "from %s@%.1f,%.1f to %s; %s" % [router.floors[start_layer].id if start_layer < router.floors.size() else "water", from.x, from.z, ends_on, router.stats]})
		return
	var line := _finish(pair, found.pts, anchor, target)
	if line.is_empty():
		if not _reach_apart(pair, route, router, radius, from, by_reach[0].pos, lift, forced): _skipped.append({"control": control, "gate": gate, "reason": TOUCH})
		return
	var length := 0.0
	for index in range(1, line.size()): length += line[index - 1].distance_to(line[index])
	# A way far longer than a line is drawn is not docked (its drawn line, a little
	# shorter at each end, would be refused all the same).
	var too_long := length > LinkChooser.LINK_MAX + LinkChooser.REACH_SLACK
	_record(pair, route, line, LinkChooser.GLOW if too_long else LinkChooser.PIPE, LinkChooser.R_FAR if too_long else "", found.get("walls", []), router, radius)
	if too_long: _links[_links.size() - 1]["detail"] = "the way is %.2f m" % length

## A control that stands inside its crossing's plan but whose drawn model stands APART_MIN to
## APART_MAX from the crossing's own (model_gap) has no way to route, yet its model does not
## touch: a short straight link runs from it to the crossing's nearest end, docked like any
## other into a bracket on that end's own post. A rope when the control is a winch (and none was
## refused: `forced`), else a pipe. False when the pair is not that case.
func _reach_apart(pair: Dictionary, route: Dictionary, router: LinkRoute, radius: float, from: Vector3, end: Vector3, lift: Vector3, forced: String) -> bool:
	var gap := model_gap(str(pair.control), str(route.id))
	if gap < APART_MIN or gap > APART_MAX: return false
	var rope := forced.is_empty() and is_winch(pair)
	# From the control's own edge (its body is no part of the way), else from inside it.
	var way := PackedVector3Array([from + lift, end + lift])
	var line := _start_after(way, from, foot_of(pair) + APART_CLEAR)
	if line.size() < 2: line = _start_after(way, from, foot_of(pair) * START_IN)
	if line.size() < 2: return false
	_record(pair, route, line, "crank" if rope else LinkChooser.PIPE, "", [], router, radius)
	_links[_links.size() - 1]["src"] = {"pair": pair, "route": route}
	_links[_links.size() - 1]["min_line"] = APART_LINE
	_links[_links.size() - 1]["end_post_only"] = true
	return true

## How far (m, on the plan) a control at `from` stands from what it moves: from
## `target`'s rectangle or ring, else from its nearest end `end`.
static func _gap(from: Vector3, target: Dictionary, end: Vector3) -> float:
	var flat := Vector2(from.x, from.z)
	if target.has("rect"): return LinkChooser._off(target.rect, flat)
	if target.has("centre"): return maxf(0.0, (target.centre as Vector2).distance_to(flat) - float(target.radius))
	return flat.distance_to(Vector2(end.x, end.z))

## Whether the control of `pair` is drawn as a winch (its piece style, so a theme
## or a pin decides): its own drum or wheel winds the line of its link.
func is_winch(pair: Dictionary) -> bool:
	if _world == null or not _world.has_method(&"piece_style"): return false
	var slot := "pad" if str(pair.group) in ["pressure_pads", "ball_pads"] else ("selector" if str(pair.entity.get("kind", "")) == "selector" else ("lever" if str(pair.group) == "levers" else ""))
	return not slot.is_empty() and LinkChooser.is_winch(slot, str(_world.call(&"piece_style", slot, str(pair.control))))

## Fewer lines: of the real links laid (each docked), every control keeps one,
## every crossing is reached by one, and no rope crosses another. Where two want
## the same, a rope comes before a pipe and the shorter before the longer; the
## other gives way: a rope is laid again as a way (which may still be a pipe), a
## pipe keeps its way, unlined.
func _settle(view: Dictionary, router: LinkRoute, radius: float, pairs: Array[Dictionary]) -> void:
	for _round in range(64):
		var real: Array = range(_links.size()).filter(func(index: int) -> bool: return str(_links[index].style) != LinkChooser.GLOW)
		real.sort_custom(func(x: int, y: int) -> bool: return _before(_links[x], _links[y], x, y))
		var giving := -1
		var why := ""
		var gates := {}
		var controls := {}
		var ropes: Array = []
		for index: int in real:
			var link: Dictionary = _links[index]
			if gates.has(_reach_key(link)): why = LinkChooser.R_SHARED
			elif controls.has(str(link.control)): why = LinkChooser.R_ONE
			elif str(link.style) == "crank" and ropes.any(func(other: Dictionary) -> bool: return _crosses(link, other)): why = LinkChooser.R_CROSS
			if not why.is_empty():
				giving = index
				break
			gates[_reach_key(link)] = true
			controls[str(link.control)] = true
			if str(link.style) == "crank": ropes.append(link)
		if giving < 0: return
		var loser: Dictionary = _links[giving]
		if str(loser.style) == "crank":
			_drop_post(loser)
			_links.remove_at(giving)
			var gaps := _skipped.size()
			_lay(view, router, loser.src.pair, loser.src.route, radius, why)
			# No way laid for it either: it keeps its straight run, unlined.
			if _skipped.size() > gaps:
				_skipped.resize(gaps)
				loser["style"] = LinkChooser.GLOW
				loser["reason"] = why
				_links.append(loser)
			_attach(view, pairs)
			continue
		loser["style"] = LinkChooser.GLOW
		loser["reason"] = why
		_dock(loser)

## What a link reaches: its crossing and the end of it the routed way arrives at (a crossing
## is reached by one link at each end, so a control at either end plugs into its own end's
## post); a spot, or a crossing whose ends are not told apart, by its id alone.
func _reach_key(link: Dictionary) -> String:
	var route: Dictionary = link.get("route", {})
	var pts: PackedVector3Array = link.get("pts", PackedVector3Array())
	if route.is_empty() or route.has("spot") or pts.is_empty(): return str(link.gate)
	var ends: Array = _world.call(&"_pair_gate_anchors", route)
	if ends.size() < 2: return str(link.gate)
	var last: Vector3 = pts[pts.size() - 1]
	var at := Vector2(last.x, last.z)
	var first_end := Vector2(ends[0].x, ends[0].z).distance_to(at) <= Vector2(ends[1].x, ends[1].z).distance_to(at)
	return "%s#%d" % [link.gate, 0 if first_end else 1]

## Whether real link `x` keeps its place before `y`: a rope first, then the shorter.
static func _before(x: Dictionary, y: Dictionary, at_x: int, at_y: int) -> bool:
	var rope_x := str(x.style) == "crank"
	var rope_y := str(y.style) == "crank"
	if rope_x != rope_y: return rope_x
	if absf(float(x.dlength) - float(y.dlength)) > 0.001: return float(x.dlength) < float(y.dlength)
	return at_x < at_y

## Whether two straight real links come within CROSS_GAP of each other seen from
## above (and are at the same height).
static func _crosses(a: Dictionary, b: Dictionary) -> bool:
	var pa: PackedVector3Array = a.pts
	var pb: PackedVector3Array = b.pts
	if absf(pa[0].y - pb[0].y) > 0.6 and absf(pa[pa.size() - 1].y - pb[pb.size() - 1].y) > 0.6: return false
	for i in range(1, pa.size()):
		for j in range(1, pb.size()):
			var p := Vector2(pa[i - 1].x, pa[i - 1].z)
			var q := Vector2(pa[i].x, pa[i].z)
			var r := Vector2(pb[j - 1].x, pb[j - 1].z)
			var t := Vector2(pb[j].x, pb[j].z)
			if _seg_gap(p, q, r, t) < CROSS_GAP: return true
	return false

## Whether two baked links (their "pts" packed) cross, as _crosses does.
static func bake_cross(a: Dictionary, b: Dictionary) -> bool:
	var lines: Array[Dictionary] = []
	for link: Dictionary in [a, b]:
		var flat := Marshalls.base64_to_raw(str(link.pts)).to_float32_array()
		var pts := PackedVector3Array()
		for index in range(0, flat.size(), 3): pts.append(Vector3(flat[index], flat[index + 1], flat[index + 2]))
		lines.append({"pts": pts})
	return _crosses(lines[0], lines[1])

## The nearest two segments come to each other (m).
static func _seg_gap(p: Vector2, q: Vector2, r: Vector2, t: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(p, q, r, t) != null: return 0.0
	var best := INF
	for point: Vector2 in [p, q]:
		best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, r, t)))
	for point: Vector2 in [r, t]:
		best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, p, q)))
	return best

## `pts` as a link's centre line: from where it leaves the control's footprint,
## smoothed, run on into its target. Empty when the control and target touch.
func _finish(pair: Dictionary, pts: PackedVector3Array, anchor: Vector3, target: Dictionary) -> PackedVector3Array:
	var line := _smooth(_start_after(pts, anchor, foot_of(pair) * START_IN))
	if line.size() >= 2 and not target.is_empty(): line = _join_target(line, target)
	if line.size() < 2 or (not target.is_empty() and in_target(target, Vector2(line[0].x, line[0].z), 0.0)): return PackedVector3Array()
	return line

func _record(pair: Dictionary, route: Dictionary, line: PackedVector3Array, style: String, reason: String, walls: Array, router: LinkRoute, radius: float) -> void:
	var under := PackedByteArray()
	for p: Vector3 in line: under.append(1 if _under_deck(router, p) else 0)
	var length := 0.0
	for index in range(1, line.size()): length += line[index - 1].distance_to(line[index])
	_links.append({"control": str(pair.control), "gate": str(route.id), "pts": line, "under": under, "length": length, "group": pair.group, "kind": pair.kind, "radius": radius, "row": str(route.get("from_surface", "")) + ">" + str(route.get("to_surface", "")), "walls": walls, "floors": router.floors, "style": style, "reason": reason})

## Where a pipe to the item spot `id` ends: on the floor the spot stands on, or
## in the water it floats in (the current's channel).
func _spot_ends(view: Dictionary, router: LinkRoute, id: String) -> Array:
	var spot := CarriedItems.spot(view, id)
	if spot.is_empty(): return []
	var at: Vector3 = _world.call(&"_item_point", CarriedItems.at_spot(spot)) if _world.has_method(&"_item_point") else Vector3.ZERO
	if at == Vector3.ZERO: return []
	var raft := _raft_spot(view, id)
	if not raft.is_empty():
		return (raft.ports as Array).map(func(port: Vector2) -> Dictionary: return {"pos": Vector3(port.x, 0.0, port.y), "layer": router.floors.size()})
	var surface := str(spot.get("surface_id", ""))
	if not surface.is_empty():
		var layer := _floor_at(router, Vector2(at.x, at.z), at.y, surface)
		return [{"pos": Vector3(at.x, float(router.floors[layer].y), at.z), "layer": layer}] if layer >= 0 else []
	if router.water.is_valid() and not (router.water.call(Vector2(at.x, at.z)) as Dictionary).is_empty():
		return [{"pos": Vector3(at.x, 0.0, at.z), "layer": router.floors.size()}]
	return []

## The radius of a control's footprint (m): what a pipe runs into.
static func foot_of(pair: Dictionary) -> float:
	if str(pair.kind) == "pad": return float(pair.entity.get("radius_cm", 30)) / 100.0 + PAD_FOOT
	return float(FOOT.get("receiver" if pair.group == "receivers" else str(pair.kind), 0.4))

## What a pipe to `route` runs into: {"rect"} (a crossing's own rectangle, in
## metres) or {"centre", "radius"} (an item spot); empty when there is none.
func target_of(view: Dictionary, route: Dictionary) -> Dictionary:
	if route.has("spot"):
		var spot := CarriedItems.spot(view, str(route.spot))
		if spot.is_empty() or not _world.has_method(&"_item_point"): return {}
		var at: Vector3 = _world.call(&"_item_point", CarriedItems.at_spot(spot))
		var raft := _raft_spot(view, str(route.spot))
		# A moored raft is solid: the pipe stops at its side, in a ring round it.
		if not raft.is_empty(): return {"centre": raft.centre, "radius": RAFT_RING, "ports": raft.ports, "swept": raft_swept().map(func(rect: Rect2) -> Rect2: return rect.grow(_built_radius + RAFT_GAP))}
		return {"centre": Vector2(at.x, at.z), "radius": SPOT_FOOT}
	if route.has("rect_cm"): return {"rect": LinkChooser.rect_m(route.rect_cm)}
	return {}

## Whether `at` (x, z) is in `target`, grown by `grow` (m).
static func in_target(target: Dictionary, at: Vector2, grow: float) -> bool:
	if target.has("rect"): return (target.rect as Rect2).grow(grow).has_point(at)
	return at.distance_to(target.centre) <= float(target.radius) + grow

## `line` carried on to run into `target`: from its last point to the nearest
## point of the crossing (a little way in), or to within the spot's ring.
static func _join_target(line: PackedVector3Array, target: Dictionary) -> PackedVector3Array:
	var last := line[line.size() - 1]
	var flat := Vector2(last.x, last.z)
	var goal := flat
	if target.has("rect"):
		var rect: Rect2 = target.rect
		if rect.has_point(flat): return line
		goal = Vector2(clampf(flat.x, rect.position.x, rect.end.x), clampf(flat.y, rect.position.y, rect.end.y))
		goal += (rect.get_center() - goal).normalized() * minf(TARGET_IN, rect.size.length() * 0.25)
	elif target.has("ports"):
		# Stops at the raft's side: the port nearest the line's last point that
		# the last stretch can reach without crossing the raft's footprint.
		var best := INF
		for port: Vector2 in target.ports:
			if flat.distance_to(port) < best and _clear_of(flat, port, target):
				best = flat.distance_to(port)
				goal = port
	else:
		var centre: Vector2 = target.centre
		var reach := float(target.radius) * 0.6
		if flat.distance_to(centre) > reach: goal = centre + (flat - centre).normalized() * reach
	if goal.distance_to(flat) < 0.005: return line
	var out := line.duplicate()
	out.append(Vector3(goal.x, last.y, goal.y))
	return out

## Whether the straight run `a` to `b` stays out of the raft's swept footprint
## (the target's "swept", already grown by the pipe).
static func _clear_of(a: Vector2, b: Vector2, target: Dictionary) -> bool:
	var steps := maxi(1, int(ceilf(a.distance_to(b) / 0.02)))
	for step in range(steps + 1):
		var p := a.lerp(b, float(step) / float(steps))
		for rect: Rect2 in target.swept:
			if rect.has_point(p): return false
	return true

static func _floor_at(router: LinkRoute, at: Vector2, y: float, surface: String, among: Array = []) -> int:
	var best := -1
	var gap := INF
	for index in range(router.floors.size()):
		var floor: Dictionary = router.floors[index]
		if not among.is_empty() and str(floor.id) not in among: continue
		var inside := false
		for piece: Rect2 in floor.pieces:
			if piece.grow(0.1 if among.is_empty() else 0.6).has_point(at): inside = true
		if not inside: continue
		var off := absf(float(floor.y) - y) if among.is_empty() else 0.0
		if str(floor.id) == surface: off = -1.0
		if off < gap and (off < 0.06 or not among.is_empty() or str(floor.id) == surface):
			gap = off
			best = index
	return best

## Whether `p` is under a crossing's deck.
static func _under_deck(router: LinkRoute, p: Vector3) -> bool:
	for crossing: Dictionary in router.crossings:
		if (crossing.rect as Rect2).has_point(Vector2(p.x, p.z)) and p.y < float(crossing.y) - 0.05: return true
	return false

## `pts` from where the line leaves the circle of `port` metres round `from`.
static func _start_after(pts: PackedVector3Array, from: Vector3, port: float) -> PackedVector3Array:
	var flat := Vector2(from.x, from.z)
	var out := PackedVector3Array()
	for index in range(1, pts.size()):
		var a := Vector2(pts[index - 1].x, pts[index - 1].z)
		var b := Vector2(pts[index].x, pts[index].z)
		if b.distance_to(flat) < port: continue
		var begin := pts[index - 1]
		if a.distance_to(flat) < port:
			var low := 0.0
			var high := 1.0
			for _step in range(12):
				var mid := (low + high) * 0.5
				if a.lerp(b, mid).distance_to(flat) < port: low = mid
				else: high = mid
			begin = pts[index - 1].lerp(pts[index], high)
		out.append(begin)
		out.append_array(pts.slice(index))
		return out
	return out

## The line with every corner rounded: wide along a surface, a small elbow
## where it turns down or up a wall.
static func _smooth(pts: PackedVector3Array) -> PackedVector3Array:
	if pts.size() < 3: return pts
	var out := PackedVector3Array([pts[0]])
	for index in range(1, pts.size() - 1):
		var a := pts[index - 1]
		var b := pts[index]
		var c := pts[index + 1]
		var to_a := a - b
		var to_c := c - b
		var steep := absf(to_a.normalized().y) > 0.8 or absf(to_c.normalized().y) > 0.8
		var radius := ELBOW if steep else BEND
		var cut := minf(radius, minf(to_a.length(), to_c.length()) * 0.5)
		if to_a.normalized().dot(to_c.normalized()) < -0.999 or cut < 0.01:
			out.append(b)
			continue
		var p0 := b + to_a.normalized() * cut
		var p1 := b + to_c.normalized() * cut
		for step in range(7):
			var t := float(step) / 6.0
			out.append(p0.lerp(b, t).lerp(b.lerp(p1, t), t))
	out.append(pts[pts.size() - 1])
	return out

# --- Bakes ------------------------------------------------------------------

## A digest of what the routes are worked out from: the stage's plan, the
## world's dressing and water, the pairs the tags skip and the bake version.
func _digest(view: Dictionary, skips: Array, shown: Array = []) -> String:
	var dressing: Variant = _world.get("dressing")
	var waters: Variant = _world.get("waters")
	var shape := [BAKE_VERSION, view, dressing if dressing is Dictionary else {}, skips]
	var swept := raft_swept()
	if Typed.equal(_world.get("link_open_floor"), true): shape.append("open floor")
	if not swept.is_empty(): shape.append(swept)
	if not shown.is_empty(): shape.append(shown)
	if waters != null and not (waters.water as Dictionary).is_empty(): shape.append([waters.water, waters.water_levels()])
	return JSON.stringify(_fixed(shape), "", true).sha256_text()

## `value` for the digest with every float a whole count of tenths of a
## millimetre (as WaterLocks.plan_digest rounds its walls), vectors, rects and
## colours too. JSON.stringify prints a float to 15 digits through the C
## library, whose last digit rounds differently on Windows and Linux (a varied
## prop's size 0.36851484954357150 prints ...572 on one and ...571 on the
## other), so the same stage would digest two ways.
static func _fixed(value: Variant) -> Variant:
	if value is Dictionary:
		var out := {}
		for key: Variant in value: out[key] = _fixed(value[key])
		return out
	if value is Array or (typeof(value) >= TYPE_PACKED_BYTE_ARRAY and typeof(value) <= TYPE_PACKED_VECTOR4_ARRAY):
		var out := []
		for item: Variant in value: out.append(_fixed(item))
		return out
	match typeof(value):
		TYPE_FLOAT: return roundi(float(value) * 10000.0) if is_finite(value) else str(value)
		TYPE_VECTOR2: return [_fixed(value.x), _fixed(value.y)]
		TYPE_VECTOR3: return [_fixed(value.x), _fixed(value.y), _fixed(value.z)]
		TYPE_COLOR: return [_fixed(value.r), _fixed(value.g), _fixed(value.b), _fixed(value.a)]
		TYPE_RECT2, TYPE_AABB: return [_fixed(value.position), _fixed(value.size)]
	return value

## The numbers of a bake are the exact floats the router made (base64 of their
## bytes), so a stage opened from its bake draws what the router would.
static func _pack32(values: PackedFloat32Array) -> String:
	return Marshalls.raw_to_base64(values.to_byte_array())

static func _pack64(values: PackedFloat64Array) -> String:
	return Marshalls.raw_to_base64(values.to_byte_array())

## The laid pipes and the pairs left out, as the bake file's text (what a bake
## is rewritten from).
func bake_text() -> String:
	return _routes_text(true)

## The bake file's text: the pipes' ways, and with `ends` where each is plugged in and
## where the letter tiles lie.
func _routes_text(ends := false) -> String:
	var links: Array = []
	for link: Dictionary in _links:
		var flat := PackedFloat32Array()
		for p: Vector3 in link.pts: flat.append_array(PackedFloat32Array([p.x, p.y, p.z]))
		var under := ""
		for flag: int in (link.under as PackedByteArray): under += str(flag)
		var walls: Array = []
		for wall: Dictionary in link.walls:
			var edge: Vector2 = wall.edge
			var n: Vector2 = wall.n
			var column: Vector2 = wall.column
			var kept := {"k": int(wall.k), "down": bool(wall.down), "v": _pack64(PackedFloat64Array([edge.x, edge.y, n.x, n.y, column.x, column.y, wall.top, wall["in"], wall.bottom]))}
			if wall.has("step"): kept["step"] = true
			walls.append(kept)
		links.append({"control": link.control, "gate": link.gate, "group": str(link.group), "kind": str(link.kind), "row": link.row, "style": str(link.style), "reason": str(link.reason), "pts": _pack32(flat), "under": under, "walls": walls}.merged({"ends": Marshalls.variant_to_base64(_ends_of(link))} if ends else {}).merged({"apart": true} if bool(link.get("end_post_only", false)) else {}))
	return JSON.stringify({"digest": digest, "links": links, "skipped": _skipped}.merged({"tags": Marshalls.variant_to_base64(_world.pair_tags.laid())} if ends else {}), "\t", true) + "\n"

## The letter tiles' rows as baked with this stage's links (kit/pair_tags.gd laid()), when they were placed for the
## rows `asked` for now; else [], and the tags find their own places.
func baked_tags(asked: Array) -> Array:
	return (_tags.rows as Array).duplicate(true) if not _tags.is_empty() and _alike(_tags.asked, asked) else []

## What a docked link keeps of its search for sockets, besides the nodes it found.
const ENDS := ["dpts", "dunder", "dlength", "radius", "full_radius", "line", "rope"]

## Where `link` plugs in, for its bake: the line drawn (ENDS), each socket, the posts built for it
## (their spots, kit/crossing_anchors.gd) and each end that rides a moving part, its node told by _way_to. Searching
## the drawn triangles for these again took 45 to 1,100 ms at every stage's first view.
func _ends_of(link: Dictionary) -> Dictionary:
	var kept := {"sockets": {}, "posts": {}, "follows": []}
	for key: String in ENDS:
		if link.has(key): kept[key] = link[key]
	for end: String in (link.get("sockets", {}) as Dictionary):
		kept.sockets[end] = (link.sockets[end] as Dictionary).duplicate()
		kept.sockets[end].erase("node")
	var anchors: Variant = _anchors()
	for end: String in (link.get("posts", {}) as Dictionary):
		var post := instance_from_id(int(link.posts[end].id))
		if anchors != null and anchors.post_of(post) != null: kept.posts[end] = link.posts[end].spot
	for follow: Dictionary in link.get("follows", []):
		var told := {}
		for key: String in ["end", "local", "at", "from"]:
			if follow.has(key): told[key] = follow[key]
		var node := follow.node as MeshInstance3D
		told["way"] = _way_to(node, str(link.gate if follow.end == "b" else link.control))
		told["box"] = node.get_aabb()
		told["stood"] = node.global_transform
		kept.follows.append(told)
	return kept

## The way from model `id`'s roots (the world's link_models) down to `node`: the root's index, then each
## child's. Empty when it is not under them.
func _way_to(node: Node, id: String) -> PackedInt32Array:
	var roots: Array = (_world.call(&"link_models") as Dictionary).get(id, {}).get("nodes", [])
	var way := PackedInt32Array()
	var at := node
	while at != null and at != _world.terrain:
		var root := roots.find(at)
		way.append(root if root >= 0 else at.get_index())
		if root >= 0:
			way.reverse()
			return way
		at = at.get_parent()
	return PackedInt32Array()

## The mesh `way` leads to from `roots` (_way_to), or null when the model is no longer built so (`box` was its bounds).
static func _at_way(roots: Array, way: PackedInt32Array, box: AABB) -> MeshInstance3D:
	if way.is_empty() or way[0] >= roots.size(): return null
	var at: Node = roots[way[0]]
	for index: int in way.slice(1):
		if index >= at.get_child_count(): return null
		at = at.get_child(index)
	var mesh := at as MeshInstance3D
	return mesh if mesh != null and mesh.get_aabb().is_equal_approx(box) else null

## Plugs `links` into the ends baked with them (_ends_of), posts and all. False, with nothing plugged, when one of
## them has none or rides a part its model no longer has: every end is then searched for again (_dock).
func _plug_baked(links: Array) -> bool:
	if links.is_empty() or not links.all(func(link: Dictionary) -> bool: return link.has("ends")): return false
	var models: Dictionary = {}
	for link: Dictionary in links:
		for told: Dictionary in link.ends.follows:
			if models.is_empty(): models = _world.call(&"link_models")
			told["node"] = _at_way(models.get(str(link.gate if told.end == "b" else link.control), {}).get("nodes", []), told.way, told.box)
			if told.node == null: return false
	var anchors: Variant = _anchors()
	for link: Dictionary in links:
		var ends: Dictionary = link.ends
		for key: String in ENDS:
			if ends.has(key): link[key] = ends[key]
		link["sockets"] = ends.sockets
		link["follows"] = []
		for end: String in ends.posts:
			var post: Node3D = anchors.place(str(link.gate if end == "b" else link.control), ends.posts[end], LOOKS[_style])
			link["posts"] = (link.get("posts", {}) as Dictionary).merged({end: {"id": post.get_instance_id(), "spot": ends.posts[end]}})
		for told: Dictionary in ends.follows:
			var follow := {}
			for key: String in ["end", "node", "local", "at", "from"]:
				if told.has(key): follow[key] = told[key]
			link.follows.append(follow)
			var socket: Dictionary = link.sockets[told.end]
			socket["node"] = told.node
			# Its part may stand elsewhere now than when it was baked: the end (a rope's eye, two points) stands there with it.
			var moved: Transform3D = (told.node as Node3D).global_transform * (told.stood as Transform3D).affine_inverse()
			if moved.is_equal_approx(Transform3D.IDENTITY): continue
			socket["pos"] = moved * (socket.pos as Vector3)
			socket["normal"] = (moved.basis * (socket.normal as Vector3)).normalized()
			var drawn: PackedVector3Array = link.dpts
			for index: int in ([0] if told.end == "a" else range(drawn.size() - (2 if told.has("at") else 1), drawn.size())): drawn[index] = moved * drawn[index]
			link["dpts"] = drawn
		link.erase("ends")
	return true

## _alike for two values as a bake file tells them (null: not told).
static func _alike_told(a: Variant, b: Variant) -> bool:
	if a == null or b == null: return a == b
	return _alike(Marshalls.base64_to_variant(str(a)), Marshalls.base64_to_variant(str(b)))

## Whether two baked values are alike, every number within BAKE_TOLERANCE.
static func _alike(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b): return false
	match typeof(a):
		TYPE_DICTIONARY: return a.size() == b.size() and a.keys().all(func(key: Variant) -> bool: return b.has(key) and _alike(a[key], b[key]))
		TYPE_ARRAY, TYPE_PACKED_VECTOR3_ARRAY: return a.size() == b.size() and range(a.size()).all(func(index: int) -> bool: return _alike(a[index], b[index]))
		TYPE_FLOAT: return absf(a - b) <= BAKE_TOLERANCE
		TYPE_VECTOR2, TYPE_VECTOR3: return a.distance_to(b) <= BAKE_TOLERANCE
		TYPE_RECT2, TYPE_AABB: return _alike(a.position, b.position) and _alike(a.size, b.size)
	return a == b

## Whether two bake texts hold the same pipes: the same names, walls and ends, every
## number within BAKE_TOLERANCE.
static func bakes_match(a_text: String, b_text: String) -> bool:
	var a: Variant = JSON.parse_string(a_text)
	var b: Variant = JSON.parse_string(b_text)
	if not (a is Dictionary and b is Dictionary): return false
	if a.get("digest") != b.get("digest") or JSON.stringify(a.get("skipped"), "", true) != JSON.stringify(b.get("skipped"), "", true): return false
	if not _alike_told(a.get("tags"), b.get("tags")): return false
	var left: Array = a.get("links", [])
	var right: Array = b.get("links", [])
	if left.size() != right.size(): return false
	for index in range(left.size()):
		var x: Dictionary = left[index]
		var y: Dictionary = right[index]
		for key: String in ["control", "gate", "group", "kind", "row", "under", "style", "reason"]:
			if x.get(key) != y.get(key): return false
		if not _alike_told(x.get("ends"), y.get("ends")): return false
		if not _close(Marshalls.base64_to_raw(x.pts).to_float32_array(), Marshalls.base64_to_raw(y.pts).to_float32_array()): return false
		if (x.walls as Array).size() != (y.walls as Array).size(): return false
		for at in range((x.walls as Array).size()):
			var u: Dictionary = x.walls[at]
			var v: Dictionary = y.walls[at]
			if u.k != v.k or u.down != v.down or u.get("step", false) != v.get("step", false): return false
			if not _close(Marshalls.base64_to_raw(u.v).to_float64_array(), Marshalls.base64_to_raw(v.v).to_float64_array()): return false
	return true

static func _close(a: Variant, b: Variant) -> bool:
	if a.size() != b.size(): return false
	for index in range(a.size()):
		if absf(float(a[index]) - float(b[index])) > BAKE_TOLERANCE: return false
	return true

## Lays the pipes again from the bake at `from` (a test round-trips a bake).
func reload(from: String) -> bool:
	var before := _links
	var gaps := _skipped
	_links = []
	_skipped = []
	from_bake = false
	if not _load_bake(from, _built_radius, _built_view):
		_links = before
		_skipped = gaps
		return false
	# The earlier build's socket posts come down, as the new docking stands its own: left up
	# they would be in the way of the second link of a crossing.
	for link: Dictionary in before: _drop_post(link)
	_attach(_built_view, _built_pairs)
	# The drawn strips and following legs stay those already built.
	for index in range(mini(before.size(), _links.size())):
		_links[index]["strip"] = before[index].get("strip")
		_links[index]["follows"] = before[index].get("follows", [])
	return true

## Takes the pipes from the bake at `path` when it was made from this stage.
## False (and logged once in a debug build) when it is missing or stale.
func _load_bake(path: String, radius: float, view: Dictionary) -> bool:
	var baked: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not (baked is Dictionary and str(baked.get("digest", "")) == digest and baked.get("links") is Array and baked.get("skipped") is Array):
		if OS.is_debug_build() and not _unbaked.has(path):
			_unbaked[path] = true
			print("Control links: no current bake at %s; routing from the plan." % path)
		return false
	_read_bake(baked, radius, view)
	from_bake = true
	return true

## The pipes and gaps a bake tells (_routes_text), as links with their ends still to plug in.
func _read_bake(baked: Dictionary, radius: float, view: Dictionary) -> void:
	var floors := _floors(view)
	for entry: Dictionary in baked.links:
		var line := PackedVector3Array()
		var flat := Marshalls.base64_to_raw(str(entry.pts)).to_float32_array()
		for index in range(0, flat.size(), 3): line.append(Vector3(flat[index], flat[index + 1], flat[index + 2]))
		var under := PackedByteArray()
		for flag in (str(entry.under) as String): under.append(int(flag))
		var length := 0.0
		for index in range(1, line.size()): length += line[index - 1].distance_to(line[index])
		var walls: Array = []
		for wall: Dictionary in entry.walls:
			var v := Marshalls.base64_to_raw(str(wall.v)).to_float64_array()
			var kept := {"k": int(wall.k), "down": bool(wall.down), "edge": Vector2(v[0], v[1]), "n": Vector2(v[2], v[3]), "column": Vector2(v[4], v[5]), "top": v[6], "in": v[7], "bottom": v[8]}
			if wall.has("step"): kept["step"] = true
			walls.append(kept)
		_links.append({"control": str(entry.control), "gate": str(entry.gate), "pts": line, "under": under, "length": length, "group": str(entry.group), "kind": str(entry.kind), "radius": radius, "row": str(entry.row), "walls": walls, "floors": floors, "style": str(entry.get("style", LinkChooser.GLOW)), "reason": str(entry.get("reason", ""))}.merged({"min_line": APART_LINE, "end_post_only": true} if bool(entry.get("apart", false)) else {}).merged({"ends": Marshalls.base64_to_variant(str(entry.ends))} if entry.has("ends") else {}))
	for gap: Dictionary in baked.skipped: _skipped.append(gap)
	if baked.has("tags"): _tags = Marshalls.base64_to_variant(str(baked.tags))

# --- Meshes -----------------------------------------------------------------

func _bake(look: Dictionary) -> void:
	var parts := {}
	for name: String in SURFACES: parts[name] = _Mesh.new()
	for link: Dictionary in _links:
		match str(link.style):
			"crank": _crank(parts, link)
			"pipe": _pipe(parts, link)
	var node := _mesh_node(parts, look, "Links")
	if node != null:
		_holder.add_child(node)
		for link: Dictionary in _links:
			if str(link.style) == "crank" and (link.get("follows", []) as Array).is_empty(): ContactShadows.rope(node, PackedVector3Array([link.dpts[0], link.dpts[1]]))

## `parts` (one _Mesh per SURFACES name) as one mesh node, a surface per material; null when empty.
static func _mesh_node(parts: Dictionary, look: Dictionary, called: String) -> MeshInstance3D:
	var mesh := _mesh_of(parts, look)
	if mesh == null: return null
	var node := MeshInstance3D.new()
	node.name = called
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

## `parts` as one mesh, a surface per material; null when empty.
static func _mesh_of(parts: Dictionary, look: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var named: Array[String] = []
	for name: String in SURFACES:
		var part: _Mesh = parts[name]
		if part.verts.is_empty(): continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = part.verts
		arrays[Mesh.ARRAY_NORMAL] = part.norms
		arrays[Mesh.ARRAY_INDEX] = part.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		named.append(name)
	if mesh.get_surface_count() == 0: return null
	for index in range(named.size()):
		mesh.surface_set_material(index, Primitives.shared_material(look[named[index]], 0.45 if named[index] in ["rope", "pipe"] else 0.6))
	return mesh

## Each end that follows a moving part (link.follows: a pad's sinking board at
## the control's end, a gangway or lift at the crossing's): its collar (a
## pipe's) or eye (a rope's or chain's) built on the part, so it rides it for free,
## and its last leg as a unit tube whose transform alone is set (_place_leg) while
## the part moves; a chain's leg is laid link by link again.
func _follow_build(look: Dictionary) -> void:
	var legs := {}
	for link: Dictionary in _links:
		for follow: Dictionary in link.get("follows", []):
			if not is_instance_valid(follow.node): continue
			var node: Node3D = follow.node
			var rope := str(link.style) == "crank"
			var radius := rope_of(link) if rope else float(link.radius)
			var pts: PackedVector3Array = link.dpts
			var last := pts.size() - 1
			var tip := pts[0] if follow.end == "a" else pts[last]
			var back := pts[1] if follow.end == "a" else pts[last - 1]
			var parts := {}
			for name: String in SURFACES: parts[name] = _Mesh.new()
			if rope: _eye(parts, tip, (pts[1] - pts[0]).normalized(), link.sockets.b.normal)
			else:
				_cap(parts.pipe, tip, (tip - back).normalized(), radius)
				_collar(parts.fitting, tip, back, radius)
			var end := _mesh_node(parts, look, "LinkEnd")
			node.add_child(end)
			end.global_transform = Transform3D.IDENTITY
			_made.append(end)
			if rope and str(link.get("line", "rope")) == "chain":
				var chain := MeshInstance3D.new()
				chain.name = "LinkLeg"
				chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_holder.add_child(chain)
				follow["leg"] = chain
				follow["chain"] = look
				_place_leg(follow)
				_followers.append(follow)
				continue
			var key := "%s:%s" % [rope, radius]
			if not legs.has(key):
				var unit := {"rope": _Mesh.new(), "pipe": _Mesh.new()}
				for name: String in SURFACES: if not unit.has(name): unit[name] = _Mesh.new()
				_tube(unit["rope" if rope else "pipe"], PackedVector3Array([Vector3.ZERO, Vector3.UP]), radius)
				legs[key] = _mesh_node(unit, look, "LinkLeg").mesh
			var leg := MeshInstance3D.new()
			leg.name = "LinkLeg"
			leg.mesh = legs[key]
			leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_holder.add_child(leg)
			follow["leg"] = leg
			if rope: ContactShadows.rope(leg, PackedVector3Array([Vector3.ZERO, Vector3.UP]))
			_place_leg(follow)
			_followers.append(follow)

## A following end's last leg, from its fixed point to where its part now holds its end.
static func _place_leg(follow: Dictionary) -> void:
	var from: Vector3 = follow.from
	if follow.has("chain"):
		var parts := {}
		for name: String in SURFACES: parts[name] = _Mesh.new()
		var holds: Array[Vector3] = [from, (follow.node as Node3D).global_transform * (follow.local as Vector3)]
		_chain(parts.iron, _sagged(holds))
		var leg := follow.leg as MeshInstance3D
		leg.mesh = _mesh_of(parts, follow.chain)
		leg.global_transform = Transform3D.IDENTITY
		follow["seen"] = (follow.node as Node3D).global_transform
		return
	var axis: Vector3 = (follow.node as Node3D).global_transform * (follow.local as Vector3) - from
	var side := axis.cross(Vector3.UP)
	if side.length_squared() < 0.000001: side = axis.cross(Vector3.RIGHT)
	side = side.normalized()
	(follow.leg as Node3D).global_transform = Transform3D(Basis(side, axis, side.cross(axis).normalized()), from)
	follow["seen"] = (follow.node as Node3D).global_transform

## Every following leg set to where its part stands now (a test moves a part).
func follow_now() -> void:
	for follow: Dictionary in _followers:
		if not is_instance_valid(follow.node) or not is_instance_valid(follow.leg): continue
		_place_leg(follow)

## Where `link`'s following leg at `end` ("a" or "b") ends now (a test reads
## it), or Vector3.INF when that end does not follow.
func follow_end(link: Dictionary, end := "b") -> Vector3:
	for follow: Dictionary in link.get("follows", []):
		if follow.end == end and follow.has("leg"): return (follow.leg as Node3D).global_transform * Vector3.UP
	return Vector3.INF

## A pipe: the tube along the way, a closed end (cap) at each end, a collar ring
## where it enters its control and where it meets what it moves, a strap every
## STRAP_EVERY along a run (not under a deck) and brackets down every wall.
func _pipe(parts: Dictionary, link: Dictionary) -> void:
	var pts: PackedVector3Array = link.get("dpts", link.pts)
	var under: PackedByteArray = link.get("dunder", link.under)
	var radius: float = link.radius
	var pipe: _Mesh = parts.pipe
	var fit: _Mesh = parts.fitting
	var last := pts.size() - 1
	# A collar clamps the pipe where it plugs into each socket. An end that follows a
	# moving part leaves its last leg and collar to _follow_build; a strap hides the joint.
	var ends := {}
	for follow: Dictionary in link.get("follows", []): ends[follow.end] = true
	_tube(pipe, pts.slice(1 if ends.has("a") else 0, last if ends.has("b") else last + 1), radius)
	if ends.has("a"): _band(fit, pts[1], pts[2] - pts[1], radius * 1.45, 0.035)
	else:
		_cap(pipe, pts[0], (pts[0] - pts[1]).normalized(), radius)
		_collar(fit, pts[0], pts[1], radius)
	if ends.has("b"): _band(fit, pts[last - 1], pts[last - 1] - pts[last - 2], radius * 1.45, 0.035)
	else:
		_cap(pipe, pts[last], (pts[last] - pts[last - 1]).normalized(), radius)
		_collar(fit, pts[last], pts[last - 1], radius)
	var run := 0.0
	var next := STRAP_EVERY * 0.5
	for index in range(1, pts.size()):
		run += pts[index - 1].distance_to(pts[index])
		if run >= next and absf((pts[index] - pts[index - 1]).normalized().y) < 0.5 and not bool(under[index]):
			next += STRAP_EVERY
			_band(fit, pts[index], pts[index] - pts[index - 1], radius * 1.45, 0.035)
	for wall: Dictionary in link.walls: _brackets(fit, link, wall)

## The collar where a pipe of `radius` coming from `back` plugs into its model at
## `tip`: it stands on the model's face, all of it outside the model.
static func _collar(into: _Mesh, tip: Vector3, back: Vector3, radius: float) -> void:
	var out := (back - tip).normalized()
	_band(into, tip + out * COLLAR_LONG * 0.5, out, radius * COLLAR, COLLAR_LONG)

## A closed end: a flat disc facing `out`.
static func _cap(into: _Mesh, at: Vector3, out: Vector3, radius: float) -> void:
	var base := into.verts.size()
	var frame := _frame(out, Vector3.UP)
	into.verts.append(at)
	into.norms.append(out)
	for k in range(SIDES):
		var angle := TAU * float(k) / float(SIDES)
		into.verts.append(at + (frame[0] * cos(angle) + frame[1] * sin(angle)) * radius)
		into.norms.append(out)
	for k in range(SIDES):
		into.idx.append_array([base, base + 1 + (k + 1) % SIDES, base + 1 + k])

## The brackets of one wall run: a strap round the pipe and an arm to the wall
## below the floor's lip, every BRACKET_EVERY down.
func _brackets(into: _Mesh, link: Dictionary, wall: Dictionary) -> void:
	var radius: float = link.radius
	var n: Vector2 = wall.n
	var top: float = wall.top
	var bottom: float = wall.bottom
	var y := top - 0.2
	var column: Vector2 = wall.column
	while y > bottom + 0.15:
		_band(into, Vector3(column.x, y, column.y), Vector3.UP, radius * 1.5, 0.035)
		var reach: float = (column - (wall.edge as Vector2)).length() - 0.012
		var arm_centre := Vector3(column.x, y, column.y) - Vector3(n.x, 0.0, n.y) * (reach * 0.5)
		_box(into, arm_centre, Vector3(n.x, 0.0, n.y), Vector3(n.y, 0.0, -n.x), reach, 0.018, 0.03)
		y -= BRACKET_EVERY

## A crank's rope or chain: the control is a winch (its own piece look), so its
## line (a chain off a chain drum, a rope off a rope one: link.line) comes off its
## own drum's coil or wheel rim (its socket) and runs on, sagging a little, to an
## iron eye fixed on the crossing it hauls (_eye, on its socket). An eye that
## rides a moving part, and the line to it, are _follow_build's.
static func _crank(parts: Dictionary, link: Dictionary) -> void:
	if not (link.get("follows", []) as Array).is_empty(): return
	var pts: PackedVector3Array = link.dpts
	var sockets: Dictionary = link.sockets
	_eye(parts, sockets.b.pos, (pts[1] - pts[0]).normalized(), sockets.b.normal)
	var holds: Array[Vector3] = [pts[0], pts[1]]
	if str(link.get("line", "rope")) == "chain": _chain(parts.iron, _sagged(holds))
	else: _tube(parts.rope, _sagged(holds), rope_of(link))

## A chain along `pts`: iron rings one every CHAIN_PITCH, each turned a quarter
## from the last, as the lever winch's own chain is drawn.
static func _chain(into: _Mesh, pts: PackedVector3Array) -> void:
	var total := 0.0
	for index in range(1, pts.size()): total += pts[index - 1].distance_to(pts[index])
	var count := maxi(1, int(roundf(total / CHAIN_PITCH)))
	var side := Vector3.ZERO
	for ring in range(count):
		var at: Array = _along(pts, total * (float(ring) + 0.5) / float(count))
		var p: Vector3 = at[0]
		var next := mini(int(at[1]), pts.size() - 1)
		var along := (pts[next] - pts[next - 1]).normalized()
		if side == Vector3.ZERO: side = _frame(along, Vector3.UP)[0]
		else:
			var carried := side - along * side.dot(along)
			side = carried.normalized() if carried.length() > 0.001 else _frame(along, Vector3.UP)[0]
		var up := along.cross(side).normalized()
		_ring(into, p, along, side if ring % 2 == 0 else up)

## One chain ring centred `at`, long along `along`, its hole facing `facing`.
static func _ring(into: _Mesh, at: Vector3, along: Vector3, facing: Vector3) -> void:
	var w := along.cross(facing).normalized()
	var base := into.verts.size()
	var around := 8
	var tube := 5
	for u in range(around):
		var angle := TAU * float(u) / float(around)
		var out := along * cos(angle) + w * sin(angle)
		var centre := at + along * cos(angle) * CHAIN_RING * CHAIN_LONG + w * sin(angle) * CHAIN_RING
		for v in range(tube):
			var turn := TAU * float(v) / float(tube)
			var d := out * cos(turn) + facing * sin(turn)
			into.verts.append(centre + d * CHAIN_WIRE)
			into.norms.append(d)
	for u in range(around):
		for v in range(tube):
			var a := base + u * tube + v
			var b := base + ((u + 1) % around) * tube + v
			var c := base + u * tube + (v + 1) % tube
			var d := base + ((u + 1) % around) * tube + (v + 1) % tube
			into.idx.append_array([a, b, c, c, b, d])

## The rope's centre line through `holds`, each leg hanging a little between its two ends.
static func _sagged(holds: Array[Vector3]) -> PackedVector3Array:
	var line := PackedVector3Array()
	for leg in range(1, holds.size()):
		var a: Vector3 = holds[leg - 1]
		var b: Vector3 = holds[leg]
		var sag := minf(SAG * a.distance_to(b) * 0.5, 0.06)
		for step in range(0, 7):
			if leg > 1 and step == 0: continue
			var t := float(step) / 6.0
			line.append(a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	return line

## An eye a line is made fast to, fixed on a surface at `foot` facing `up` (an
## iron plate with an upright tab and a ring): returns where the line ties (the
## ring's middle).
static func _eye(parts: Dictionary, foot: Vector3, along: Vector3, up: Vector3) -> Vector3:
	var across: Vector3 = along.cross(up).normalized() if absf(along.normalized().dot(up)) < 0.9 else _frame(up, Vector3.UP)[0]
	var flat := up.cross(across).normalized()
	_obox(parts.iron, foot + up * 0.012, flat, up, across, EYE_PLATE * 2.0, 0.024, EYE_PLATE * 2.0)
	_obox(parts.iron, foot + up * (EYE_Y * 0.5), flat, up, across, 0.03, EYE_Y, 0.05)
	_band(parts.brass, foot + up * EYE_Y, across, 0.06, 0.025)
	return foot + up * EYE_Y

## Growing mesh data.
class _Mesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()

static func _frame(tangent: Vector3, hint: Vector3) -> Array:
	var side := tangent.cross(hint)
	if side.length() < 0.001: side = tangent.cross(Vector3.RIGHT)
	side = side.normalized()
	return [side, tangent.cross(side).normalized()]

## A bare rope along `pts`, as one mesh with no gap or cut end at its bends.
static func rope_mesh(pts: PackedVector3Array, radius: float) -> ArrayMesh:
	var into := _Mesh.new()
	_tube(into, pts, radius)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = into.verts
	arrays[Mesh.ARRAY_NORMAL] = into.norms
	arrays[Mesh.ARRAY_INDEX] = into.idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _tube(into: _Mesh, pts: PackedVector3Array, radius: float) -> void:
	var base := into.verts.size()
	var side := Vector3.ZERO
	for index in range(pts.size()):
		var a := pts[maxi(0, index - 1)]
		var b := pts[mini(pts.size() - 1, index + 1)]
		var tangent := (b - a).normalized()
		# The ring's side is carried along the line, only turned to stay square
		# to the tangent, so the rings never twist between corners.
		if side == Vector3.ZERO: side = _frame(tangent, Vector3.UP)[0]
		else:
			var carried := side - tangent * side.dot(tangent)
			side = carried.normalized() if carried.length() > 0.001 else _frame(tangent, Vector3.UP)[0]
		var up := tangent.cross(side).normalized()
		for k in range(SIDES):
			var angle := TAU * float(k) / float(SIDES)
			var d := side * cos(angle) + up * sin(angle)
			into.verts.append(pts[index] + d * radius)
			into.norms.append(d)
	for index in range(pts.size() - 1):
		for k in range(SIDES):
			var a := base + index * SIDES + k
			var b := base + index * SIDES + (k + 1) % SIDES
			var c := base + (index + 1) * SIDES + k
			var d := base + (index + 1) * SIDES + (k + 1) % SIDES
			into.idx.append_array([a, c, b, b, c, d])

## A short ring (a cap or an eye) round a post or an eye at `at`, along `along`.
static func _band(into: _Mesh, at: Vector3, along: Vector3, radius: float, length: float) -> void:
	var tangent := along.normalized()
	var frame := _frame(tangent, Vector3.UP)
	var base := into.verts.size()
	var half := tangent * length * 0.5
	for end in [-1.0, 1.0]:
		for k in range(SIDES):
			var angle := TAU * float(k) / float(SIDES)
			var d: Vector3 = frame[0] * cos(angle) + frame[1] * sin(angle)
			into.verts.append(at + half * end + d * radius)
			into.norms.append(d)
	for k in range(SIDES):
		var a := base + k
		var b := base + (k + 1) % SIDES
		var c := base + SIDES + k
		var d := base + SIDES + (k + 1) % SIDES
		into.idx.append_array([a, c, b, b, c, d])
	for end in range(2):
		var centre := into.verts.size()
		into.verts.append(at + half * (-1.0 if end == 0 else 1.0))
		into.norms.append(-tangent if end == 0 else tangent)
		for k in range(SIDES):
			into.verts.append(into.verts[base + end * SIDES + k])
			into.norms.append(-tangent if end == 0 else tangent)
		for k in range(SIDES):
			if end == 0: into.idx.append_array([centre, centre + 1 + k, centre + 1 + (k + 1) % SIDES])
			else: into.idx.append_array([centre, centre + 1 + (k + 1) % SIDES, centre + 1 + k])

## A box centred `at`, `length` along `along`, `thick` up and `width` across.
static func _box(into: _Mesh, at: Vector3, along: Vector3, across: Vector3, length: float, thick: float, width: float) -> void:
	_obox(into, at, along, Vector3.UP, across, length, thick, width)

## A box centred `at` with its three sides along `a`, `b` and `c` (any square-on
## directions), `la`, `lb` and `lc` long.
static func _obox(into: _Mesh, at: Vector3, a: Vector3, b: Vector3, c: Vector3, la: float, lb: float, lc: float) -> void:
	var half := [a.normalized() * la * 0.5, b.normalized() * lb * 0.5, c.normalized() * lc * 0.5]
	for axis in range(3):
		var normal: Vector3 = half[axis]
		var v: Vector3 = half[(axis + 1) % 3]
		var w: Vector3 = half[(axis + 2) % 3]
		for sign in [-1.0, 1.0]:
			var out: Vector3 = normal * sign
			var first := into.verts.size()
			var order := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
			if v.cross(w).dot(out) < 0.0: order.reverse()
			for corner: Vector2 in order:
				into.verts.append(at + out + v * corner.x + w * corner.y)
				into.norms.append(out.normalized())
			into.idx.append_array([first, first + 1, first + 2, first, first + 2, first + 3])

# --- The bead ---------------------------------------------------------------

## How long a pipe's bead takes over `length` metres of pipe (s).
static func trip_seconds(length: float, still: bool) -> float:
	if still: return BEAD_STILL
	return clampf(length / BEAD_SPEED, BEAD_MIN, BEAD_MAX)

## A pipe's bead: a small glowing ball with a soft halo, which runs along the
## pipe from its control to what it moves while the control is used.
func _bead(look: Dictionary) -> MeshInstance3D:
	var bead := MeshInstance3D.new()
	bead.name = "Bead"
	var sphere := SphereMesh.new()
	sphere.radius = BEAD_RADIUS
	sphere.height = BEAD_RADIUS * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	bead.mesh = sphere
	bead.material_override = _bead_material(look.light, 1.0)
	bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo := MeshInstance3D.new()
	var shell := SphereMesh.new()
	shell.radius = BEAD_RADIUS * 2.0
	shell.height = BEAD_RADIUS * 4.0
	shell.radial_segments = 12
	shell.rings = 6
	halo.mesh = shell
	halo.material_override = _bead_material(look.light, 0.28)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bead.add_child(halo)
	bead.visible = false
	_holder.add_child(bead)
	return bead

static func _bead_material(colour: Color, alpha: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(colour.r, colour.g, colour.b, alpha)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.render_priority = BEAD_PRIORITY
	return material

## Puts pipe `index`'s bead `t` (0 to 1) of the way along, eased, hidden while it is
## under a deck; with reduced motion it rests at the crossing end for the whole trip.
func _place_bead(index: int, t: float) -> void:
	var link: Dictionary = _links[index]
	var bead: Node3D = link.get("strip")
	if bead == null: return
	var pts: PackedVector3Array = link.dpts
	var flags: PackedByteArray = link.dunder
	var want := float(link.dlength) * (1.0 if reduced_motion else t * t * (3.0 - 2.0 * t))
	var run := 0.0
	var at := pts[pts.size() - 1]
	var hide := false
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		if run + seg >= want and seg > 0.0:
			at = pts[i - 1].lerp(pts[i], (want - run) / seg)
			hide = bool(flags[i]) and bool(flags[i - 1])
			break
		run += seg
	bead.position = at
	bead.visible = not hide

## The pipe beads, which the static fold must leave whole.
func moving_nodes() -> Array:
	var found: Array = []
	for link: Dictionary in _links:
		if link.get("strip") is Node: found.append(link.strip)
	for follow: Dictionary in _followers: found.append(follow.leg)
	return found

func moving() -> bool:
	return not _trips.is_empty() or _follow_left > 0.0

## What a control is doing now, in the snapshot's terms: a lever's or pad's
## on, a selector's value, a receiver's light.
static func _state_of(link: Dictionary, state: Dictionary) -> String:
	var id := str(link.control)
	if str(link.group) == "receivers": return str(bool(state.get("optics", {}).get("signals", {}).get(id, false)))
	match str(link.kind):
		"lever": return str(bool(state.get("levers", {}).get(id, false)))
		"pad": return str(bool(state.get("hold_pads", {}).get(id, false)))
	return str(state.get("controls", {}).get(id, ""))

## Starts the bead along the pipe of a control whose state changed since the last snapshot.
## The first snapshot only notes where every control stands. A pair with no pipe or rope
## shows nothing: its letter marks (kit/pair_tags.gd) tie the control to what it moves.
func present(state: Dictionary) -> void:
	_ensure_built()
	if _links.is_empty(): return
	for index in range(_links.size()):
		var link: Dictionary = _links[index]
		if str(link.style) == LinkChooser.GLOW: continue
		var key := "%s>%s" % [link.control, link.gate]
		var now := _state_of(link, state)
		var had: Variant = _last.get(key)
		_last[key] = now
		# A following end is redrawn a while after its control changes or its part is seen moving.
		for follow: Dictionary in link.get("follows", []):
			if not follow.has("leg") or not is_instance_valid(follow.node): continue
			if had == null: _place_leg(follow)
			elif had != now or (follow.node as Node3D).global_transform != follow.seen: _follow_left = FOLLOW_TIME
		if str(link.style) != LinkChooser.PIPE or had == null or had == now: continue
		# A pad is used when it goes down, a lever either way.
		if str(link.kind) == "pad" and now != "true": continue
		_start(index)

func _start(index: int) -> void:
	var time := trip_seconds(float(_links[index].dlength), reduced_motion)
	for trip: Dictionary in _trips:
		if trip.link == index:
			trip.t = 0.0
			trip.time = time
			_place_bead(index, 0.0)
			return
	_trips.append({"link": index, "t": 0.0, "time": time})
	_place_bead(index, 0.0)

func advance(delta: float) -> void:
	if _follow_left > 0.0:
		for follow: Dictionary in _followers:
			# A part freed with its piece (the stage rebuilt) leaves its end be.
			if not is_instance_valid(follow.node) or not is_instance_valid(follow.get("leg")) or (follow.node as Node3D).global_transform == follow.seen: continue
			_place_leg(follow)
			_follow_left = maxf(_follow_left, FOLLOW_ON)
		_follow_left -= delta
	var keep: Array[Dictionary] = []
	for trip: Dictionary in _trips:
		trip.t = float(trip.t) + delta / float(trip.time)
		if float(trip.t) >= 1.0:
			var bead: Node3D = _links[trip.link].get("strip")
			if bead != null: bead.visible = false
			continue
		_place_bead(int(trip.link), float(trip.t))
		keep.append(trip)
	_trips = keep

## Every bead and the memory of every control's state let go.
func forget() -> void:
	_trips.clear()
	_last.clear()
	for link: Dictionary in _links:
		var strip: Node3D = link.get("strip")
		if strip != null: strip.visible = false
