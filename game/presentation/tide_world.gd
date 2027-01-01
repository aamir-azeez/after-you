extends "res://presentation/water_world.gd"
## Turn of the Tide at dusk: a harbour of beaches, terraces and quays between
## channels whose water follows the tide wheel, an outer sea past the mole that
## follows the basin wheel, and a sea chamber between them. Water, wheels and
## kept-crossing marks only read the snapshot; nothing here feeds
## back into the simulation, a recording or a checkpoint.

## The water (its bodies, the walls that hold it, its floods and its locks,
## from the chapter's water block, content/water/turn_of_the_tide.gd) is the
## water world's (presentation/water_world.gd); Tide adds its chamber, sea
## gates, spout, foreshore, ramps and lamps through its hooks (its
## moored boats and a drowning are the water world's).
const RampRules = preload("res://presentation/kit/ramp_rules.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Runtime = preload("res://core/physical/runtime.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const PUNT := "res://assets/models/punt.glb"
## How far a raised ramp stands up (radians), and how fast it swings (radians a second).
## How far a mooring post stands over its deck (m).
const MOORING_RISE := 0.55
const RAMP_RAISED := 0.95
const RAMP_RATE := 0.73
## How high the ramp's drum and its winch wheel's axle stand over the hinge (m).
const RAMP_AXLE := 0.66
## The ramp's winch drum: where it starts south of the wheel's own spot, how long and how thick it is (m), and its pegs' colour.
const DRUM_FROM := 0.08
const DRUM_LENGTH := 0.50
const DRUM_RADIUS := 0.11
const BRASS_PEG := Color("c9a24a")
## How far the ramp's side rails stop short of each end (m).
const RAIL_INSET := 0.30
## A ramp the water spoils (kit/ramp_rules.gd hindrance) shows its deck as a dotted outline this far (m) over where
## the deck lies, and a little inside the walls it spans.
const GHOST_LIFT := 0.03
const GHOST_INSET := Vector2(0.06, 0.04)
## How far the drum turns for each radian the ramp swings.
const DRUM_TURNS := 8.0
## A closing crossing's warning and a drowning are every world's
## (kit/closing_warning.gd, kit/drowning.gd).
## The sea gates' leaves stand across both ends of the harbour mouth: from the
## mole's east edge to the west terrace's west edge (cm).
const MOUTH_X := [-704, -512]
const SEA_GATE_Z := 5.20
## The sea chamber (the water block's "chamber" body) stands in walls to here.
const CHAMBER_WALL_TOP := 0.74
## The status lamps' sizes (kit/props.gd lamp_post, 1.45 m at size 1): on the
## chamber's inner corners and at each harbour mouth. A lever, winch or bolt
## shows its own state, so none stands beside one.
const CHAMBER_LAMP := 0.45
const MOUTH_LAMP := 0.9
const SPOUT := Color(0.80, 0.93, 0.95, 0.86)
## A sluice gate (_build_sluice), m: how far its plank rises when its winch is pulled; its width; its
## sill under the floor's top and its lintel over it; how far off the floor's face it stands; its
## sheave's radius; and how big the eye on the plank's top is (times a plain one).
const SLUICE_LIFT := 0.42
const SLUICE_WIDTH := 0.28
const SLUICE_SILL := -0.12
const SLUICE_TOP := 0.80
const SLUICE_OFF := 0.06
const SLUICE_SHEAVE := 0.06
const SLUICE_EYE := 1.6
## About one chain link every SLUICE_LINK m on the sluice's lift chain, SLUICE_LINKS at most a run.
const SLUICE_LINK := 0.04
const SLUICE_LINKS := 40
const STONE := Parts.STONE
const STONE_DARK := Color("7d6d58")
const TIMBER := Parts.TIMBER
const PILE := Parts.TIMBER_DARK
const SAND := Color("e3cf9f")
const BRASS := Parts.BRASS
const COPING := Color("dccaa4")
## The flume a sluice pours into (_build_flume), m: its water's width, its walls' height over the
## water, its water under the sill at its head, how far out of the
## floor's face it runs, how fast its water runs (m a second) and its water.
const FLUME_WIDTH := 0.16
const FLUME_CURB := 0.03
const FLUME_UNDER_SILL := 0.08
const FLUME_OUT := 0.10
const FLUME_SPEED := 1.2
const FLUME_WATER := Color(0.42, 0.68, 0.76, 0.9)
const ROPE := Parts.ROPE_PALE
## Walls under each tier, by deck height in cm: pale sand, terracotta, honey.
const WALLS := {0: Color("bca681"), 48: Color("a3705a"), 96: Color("8e6d48")}
## Ground when the dressing names none, by deck height in cm.
const DEFAULT_GROUND := {0: "sand", 48: "terracotta", 96: "honey_cobble"}
const CAMERA_X := Vector2(-9.6, 17.28)
const CAMERA_Z := Vector2(-5.44, 5.44)
## Dark sign plates: the water signs and the key sign.
const CHIP_DARK := Color("102133")
## A valve's water sign, scaled from the full-size sign (a 0.34 m plate).
const VALVE_SIGN_SCALE := 0.8
## A valve's mark for bubbles (_mark_scenery): half its dial's width (m).
const VALVE_MARK_REACH := 0.275
## Every selector's speech bubble points at its lever, like every chapter's.
## A wheel's bubble sits this far sideways on screen (metres; the kit clamps a
## shift to the farthest its tail still meets the body), clear of its valve's
## sign: the tide's and the chamber's to the left. The sea's keeps one spot on
## screen wherever its valve stands (BASIN_BUBBLE_CM), so once it has risen over
## the gate-bar and sea-bar levers it stays clear of the
## tide's bubble, with or without a spirit at its lever. Whatever a bubble would
## still cover, it rises over (_clear_scenery); its tail stays on its lever.
const BUBBLE_SHIFTS := {"tide": -4.0, "chamber": -4.0}
## Where the sea's bubble stands, east to west (cm): 10 cm east of its valve's
## first spot.
const BASIN_BUBBLE_CM := -302
## A bubble rises over another control's valve, another
## lever's knob or a pad once it covers more than this share of it (the share the journey worlds
## allow over a spirit).
const SCENERY_COVER := 0.10
## Each water wheel's tint, for its rim, dial and water sign.
const WHEEL_WATER := {"tide": Color("6fb3c2"), "basin": Color("4f8fb5"), "chamber": Color("7cc4b0")}
## Which mouth crossing each sea value serves.
const MOUTHS := {"half": "boom-jetty", "low": "sea-gate-out", "high": "punt-ferry"}

## The stage keeps its control pipes off open floor (kit/control_links.gd asks): its terraces are wide and bare.
var link_open_floor := true
var _wheels: Dictionary = {}
var _mouth_lamps: Dictionary = {}
var _catwalks: Array[String] = []
var _slack_marks: Array[MeshInstance3D] = []
## Catwalks that read the sea alone: id -> marks lit while that catwalk is dry.
var _dry_marks: Dictionary = {}
var _post_marks: Dictionary = {}
var _sea_gates: Array[Node3D] = []
var _chamber_lamps: Array[MeshInstance3D] = []
var _spout: Node3D
var _spout_streaks: Array[MeshInstance3D] = []
var _history_tide := ""
## Ramps built for the shown stage: crossing id -> its hinge (Node3D, meta
## "target"), and what lowers each: crossing id -> [selector id, value,
## the water selector its gate names].
var _ramps: Dictionary = {}
## Decks that sink whole while shut (the dressing's "sunk_whole"): {route id: {piece, depth, body, height}}.
var _whole_decks: Dictionary = {}
## A sluice a winch hauls (_build_sluice): {lever id: {plank, rest (its y), fall, boil, piece, sill,
## chain (its links), drum (the winch's coil), over (the sheave's top), down (where the chain leaves
## the sheave for the eye), eye}}.
var _sluices: Dictionary = {}
## The flume from a sluice to the spout (_build_flume): {lever, rills [{node, length}], length, fall
## (the spout's height), front and back (how far along the water's head and tail are), on}.
var _flume: Dictionary = {}
var _ramp_on: Dictionary = {}
## How far a kept crossing's pennant stands over the highest water over it.
const MAST_CLEARANCE := 0.25
## View-plane boxes of bubbles already placed this frame by _clear_scenery: the
## first _scenery_placed_count entries; and the scenery marks it clears, the
## first _scenery_mark_count entries, with the control each belongs to. The
## arrays only grow, so a frame allocates nothing.
var _scenery_placed: Array[Rect2] = []
var _scenery_placed_count := 0
var _scenery_marks: Array[Rect2] = []
var _scenery_owners: Array[String] = []
var _scenery_mark_count := 0
## The most _clear_scenery had to climb any bubble this frame (metres): the
## shared placement already clears the scenery, so normally 0.
var scenery_backstop := 0.0

## Builds only the stage shown first. Controllers call show_stage straight
## after load_level, so opening on the second stage no longer builds the first
## stage's harbour just to tear it down. A caller that shows no stage still gets
## the first one: before its first history, or at the end of the frame.
## A staged open (build_budget_usec) builds its opening stage here instead,
## over frames behind the chapter card, and returns once it is whole.
## Otherwise as cooperative_world.load_level.
func load_level(definition: Dictionary) -> void:
	chapter_definition = definition.duplicate(true)
	displayed_stage_id = ""
	if build_budget_usec > 0:
		var first := _opening_stage(chapter_definition.get("stages", []))
		if not first.is_empty(): await show_stage(first)
		return
	_show_first_stage.call_deferred()

func _show_first_stage() -> void:
	if displayed_stage_id.is_empty() and not chapter_definition.get("stages", []).is_empty(): show_stage(chapter_definition.stages[0])

func _forget_stage() -> void:
	_wheels.clear()
	_mouth_lamps.clear()
	_catwalks.clear()
	_slack_marks.clear()
	_dry_marks.clear()
	_post_marks.clear()
	_sea_gates.clear()
	_chamber_lamps.clear()
	_spout = null
	_spout_streaks.clear()
	_history_tide = ""
	_ramps.clear()
	_ramp_ghosts.clear()
	_ramp_hindered.clear()
	_ramp_on.clear()
	_whole_decks.clear()
	_sluices.clear()
	_flume = {}
	_bubbles_placed = false

func _terrain_name() -> String:
	return "TurnOfTheTide"

func _build_water_walls() -> void:
	_build_chamber()
	await _build_step()
	_build_sea_gates()

func _build_water_scenery() -> void:
	await _build_step()
	_build_mouth_lamps()
	await _build_step()
	_build_sluices()
	_build_spout()
	await _build_step()
	_build_foreshore()
	await _build_step()
	_build_ramps()
	await _build_step()
	_build_lamplight()

## How each crossing is built: the dressing's "decks" (route id -> kind).
## Read from the catalog, as a stage's own dressing loads after its floors.
func _decks_data() -> Dictionary:
	return DressingCatalog.for_key(_chapter_key()).get("decks", {})

## The dressing's "stones" decks, with any a new piece lays.
func _stepping_stones() -> Array:
	var found: Array = super._stepping_stones()
	var decks := _decks_data()
	for id: String in decks:
		if str(decks[id]) == "stones" and id not in found: found.append(id)
	found.sort()
	return found

# --- Floors: the water world's walled decks, in Tide's ground and walls ---

func _default_ground(height_cm: int) -> String:
	return str(DEFAULT_GROUND.get(height_cm, "harbour"))

func _wall_color(height_cm: int) -> Color:
	return WALLS.get(height_cm, STONE)

func _piers(island: Dictionary, raised: Node3D) -> void:
	_aqueduct_piers(island, raised)

func _aqueduct_piers(island: Dictionary, raised: Node3D) -> void:
	var r: Array = island.rect_cm
	var bottom := waters.seabed() - raised.position.y
	var piers: Array = []
	if island.id == "aq-span": piers = [[300, 288], [470, 288], [560, 288]]
	else: piers = [[320, 200]]
	# How far east the aqueduct stands from its base spot (cm).
	var along := 0
	for other: Dictionary in chapter_definition.islands:
		if other.id == "aq-span": along = int(other.rect_cm[0]) - 288
	for at: Array in piers:
		at = [at[0] + along, at[1]]
		var size := Vector3(0.18 if island.id == "aq-span" else float(r[2] - r[0]) / 100.0 - 0.04, -0.20 - bottom, 0.50 if island.id == "aq-span" else 0.18)
		box(size, STONE, Vector3(float(at[0]) / 100.0, (bottom - 0.20) * 0.5, float(at[1]) / 100.0), raised).name = "AqueductPier"

## The crossings drawn as ramps (kit/ramp_rules.gd), worked out once per chapter.
func _ramp_routes() -> Dictionary:
	if _ramp_on.is_empty(): _ramp_on = RampRules.ramps(chapter_definition, waters.water)
	return _ramp_on

func _route(id: String) -> Dictionary:
	for route: Dictionary in chapter_definition.get("bridges", []) + chapter_definition.get("stairs", []):
		if route.id == id: return route
	return {}

# --- Crossings: decks at their own height ---

## Every crossing hangs slack, sinking into its water, while the tide or a gate
## shuts it and is pulled taut as it opens (kit/pieces/taut_bridge.gd, the
## shared rule: cooperative_world _pulls_deck). The stepping stones sink and
## rise on their own (_present_stones). A catwalk opens by the remembered tide
## (_present_water), the rest by the snapshot (_present_crossings).

func _build_bridge(definition: Dictionary) -> void:
	# The water world lifts the deck to its height.
	super._build_bridge(definition)
	var id := str(definition.id)
	_kept_pennant(definition)
	if id.begins_with("jetty") or id == "boom-jetty": _piles(definition)
	_moorings(definition)
	if _is_stub(definition): _stub_frame(definition)
	_sink_whole(definition)

## A deck the dressing's "sunk_whole" lists never sags while shut: it drops whole, level, that many
## metres under the water over it (so a railed gangway goes under rails and all, never leaving its
## end planks and rails standing out of the water).
func _sink_whole(definition: Dictionary) -> void:
	var id := str(definition.id)
	var under: Variant = dressing.get("sunk_whole", {}).get(id)
	var piece: RefCounted = crossing_pieces.get(id)
	var body := waters.body_of(definition.rect_cm)
	if under == null or piece == null or piece.style != "taut" or body.is_empty(): return
	var entry := {"piece": piece, "depth": float(under), "body": body, "height": float(definition.get("height_cm", 0)) / 100.0, "level": NAN}
	_whole_decks[id] = entry
	waters.ride(body, func(level: float) -> void: _follow_water(entry, level))

## How deep a deck sinking whole lies under the water's `level` (its top `depth` under the surface, on
## the bed at most), settling while the water still moves.
func _follow_water(entry: Dictionary, level: float) -> void:
	var root: Node3D = waters.bodies.get(str(entry.body))
	var target := float(root.get_meta("target", level)) if is_instance_valid(root) else level
	var deepest := float(entry.height) - waters.seabed() - 0.12
	(entry.piece as RefCounted).set_whole(clampf(float(entry.height) - level + float(entry.depth), 0.0, deepest), not is_equal_approx(level, target))

## A stub shows its owner on its own pads and levers; a route this stage never
## gates needs no ownership mark at all.
func _marks_route_owner(route: Dictionary) -> bool:
	return not (_is_stub(route) or _gate_for(str(route.id)).is_empty())

## Tide crossings show their water and stubs their own marks instead of a pulley.
func _hangs_pulley(route: Dictionary) -> bool:
	return super._hangs_pulley(route) and not _quiet_route(route)

## A ramp (_build_ramps) is its crossing's only deck: never a slack deck hung under it.
func _pulls_deck(definition: Dictionary) -> bool:
	return not _ramp_routes().has(str(definition.id)) and super._pulls_deck(definition)

## A route that never needs the pulley: a stub, a tide crossing, or one this
## stage leaves closed or always open.
func _quiet_route(route: Dictionary) -> bool:
	if _is_stub(route): return true
	var gate := _gate_for(str(route.id))
	return gate.is_empty() or gate.get("when", {}).is_empty() or not _tide_marks(gate.when).is_empty()

func _is_stub(route: Dictionary) -> bool:
	return WaterBodies.is_stub(route)

func _gate_for(route_id: String) -> Dictionary:
	for gate: Dictionary in current_level.get("gates", []):
		if gate.route_id == route_id: return gate
	return {}

## Each crossing in its own build, by the dressing's "decks": a rippled sand
## hump, round stepping stones, piled timber, a rope-railed gangway, flagged
## towpath stones or a punt, over the whole crossing.
func _lay_deck(route: Dictionary, deck: Node3D, full_width: float, full_depth: float, across_x: bool, low: float, high: float) -> void:
	var id := str(route.id)
	# A ramp lays its own planks on its hinge (_build_ramps).
	if _ramp_routes().has(id): return
	# Laid over the open span only (low..high along the crossing): where a
	# floor at the deck's height reaches over its end (kit/walk_reach.gd),
	# that floor is already drawn there.
	var before := deck.get_child_count()
	var width := high - low if across_x else full_width
	var depth := full_depth if across_x else high - low
	var length := width if across_x else depth
	var lane := depth if across_x else width
	var kind := str(_decks_data().get(id, "timber"))
	match kind:
		"sand":
			box(Vector3(width, 0.10, depth), SAND, Vector3(0, -0.05, 0), deck)
			box(Vector3(width * (0.86 if across_x else 0.7), 0.02, depth * (0.7 if across_x else 0.86)), SAND.lightened(0.06), Vector3(0, -0.006, 0), deck)
			for index in range(6):
				var along := (float(index) + 0.5) / 6.0 * length - length * 0.5
				box(Vector3(0.016, 0.006, lane - 0.12) if across_x else Vector3(lane - 0.12, 0.006, 0.016), SAND.darkened(0.12), Vector3(along, 0.005, 0) if across_x else Vector3(0, 0.005, along), deck)
		"stones":
			# The shared hop row (kit/pieces/deck.gd over kit/hop_row.gd): the very stones the
			# simulation keeps a pip to (core/physical/hop_path.gd), each filling the lane, in the
			# dressing's hop look (stones or logs), so there is no walking beside one.
			# Neighbouring stones, the end ones and the terraces never overlap: their tops
			# share one height. Each is one column from its top down under the channel's bed,
			# built once at the length that holds for every level and every height
			# it stands at (water_world.stone_drop: its open height, STONE_TALL
			# over it left high, its foot always STONE_FOOT under the bed): the
			# water only covers more or less of it, and it only moves whole.
			Deck.lay("stones", deck, width, depth, across_x, -length * 0.5, length * 0.5, stone_drop(route), 0.0, route.rect_cm, str(route.get("hop", HopRow.DEFAULT_LOOK)))
			# The water's edge round each stone's top is drawn from its body's box (its one mesh, or its first slot's).
			for holder: Node in deck.get_children():
				if not str(holder.name).begins_with("HopStone"): continue
				var body: Node = holder.get_child(0)
				(body if body is MeshInstance3D else body.get_child(0)).set_meta(WaterLook.STONE, true)
		"towpath":
			box(Vector3(width, 0.10, depth), COPING.darkened(0.08), Vector3(0, -0.05, 0), deck)
			var flags := int(length / 0.48)
			for index in range(1, flags):
				var along := float(index) / float(flags) * length - length * 0.5
				box(Vector3(0.014, 0.006, lane - 0.04) if across_x else Vector3(lane - 0.04, 0.006, 0.014), COPING.darkened(0.25), Vector3(along, 0.003, 0) if across_x else Vector3(0, 0.003, along), deck)
		"punt":
			# The punt model, its deck top at 0, stretched to the crossing.
			var punt := Models.moving(PUNT, "punt", {"hull": TIMBER.darkened(0.2), "deck": TIMBER.lightened(0.15), "side": TIMBER.darkened(0.1), "pole": null}, deck)
			punt.scale = Vector3(length / 1.92, 1.0, lane / 1.28)
			if not across_x: punt.rotation.y = PI / 2.0
		_:
			# Planks about a quarter metre wide, as the world's own decks.
			var count := maxi(1, roundi(length / 0.25))
			for index in range(count):
				var offset := -length / 2.0 + (index + 0.5) * length / float(count)
				var size := Vector3(width / float(count), 0.10, depth) if across_x else Vector3(width, 0.10, depth / float(count))
				box(size, Props.TIMBER_LIGHT.darkened(0.05 * float(index % 2)), Vector3(offset, -0.05, 0) if across_x else Vector3(0, -0.05, offset), deck)
			if kind == "gangway":
				for side in [-1, 1]:
					var posts: Array[Vector3] = []
					for t: float in [-0.5, 0.0, 0.5]:
						var at := Vector3(t * (length - 0.08), 0, side * (lane * 0.5 - 0.04)) if across_x else Vector3(side * (lane * 0.5 - 0.04), 0, t * (length - 0.08))
						cylinder(0.025, 0.50, TIMBER.darkened(0.2), at + Vector3(0, 0.25, 0), deck)
						posts.append(at + Vector3(0, 0.46, 0))
					_bar_between(posts[0], posts[2], 0.022, ROPE, deck)
	var shift := Vector3((low + high) * 0.5, 0, 0) if across_x else Vector3(0, 0, (low + high) * 0.5)
	for index in range(before, deck.get_child_count()): (deck.get_child(index) as Node3D).position += shift

## A mooring post with a pennant, and a gold edge along both sides of the deck,
## show a crossing kept for good. They belong to the deck's kept-crossing
## marks, so they show only while kept. The post and its knob cast no shadow,
## so nothing dims the pennant. The post is built once, tall enough that the
## pennant stands MAST_CLEARANCE over the highest water over its crossing, and
## never changes size (water: fixed-size pieces, never stretched).
func _kept_pennant(route: Dictionary) -> void:
	var memories: Node3D = _memory_markers.get(route.id)
	if memories == null: return
	# On the deck as laid: its drawn width over the open span (open_span),
	# never on a floor reaching over its end.
	var r := drawn_rect(route)
	var across_x := WalkReach.run_axis(route, WalkReach.walkable(current_level)) == 0
	var span := open_span(route)
	var centre := Vector2(float(r[0] + r[2]), float(r[1] + r[3])) / 200.0
	var middle := (float(span[0]) + float(span[1])) / 200.0 - (centre.x if across_x else centre.y)
	var length := (float(span[1]) - float(span[0])) / 100.0
	var width := length if across_x else float(r[2] - r[0]) / 100.0
	var depth := float(r[3] - r[1]) / 100.0 if across_x else length
	var shift := Vector3(middle, 0, 0) if across_x else Vector3(0, 0, middle)
	# Ten and a half centimetres in from the deck's west end, clear of the seam.
	var at := Vector3(-width / 2.0 + 0.105, 0, depth / 2.0 - 0.10) + shift
	# The water over its crossing (the first body's off the water) at its highest.
	var body := waters.body_of(route.rect_cm)
	if body.is_empty(): body = waters.first_body()
	var highest := -INF
	for level: float in waters.levels_of(body).values(): highest = maxf(highest, level)
	var tall := maxf(0.50, highest + MAST_CLEARANCE - float(route.get("height_cm", 0)) / 100.0)
	var post := box(Vector3(0.06, tall, 0.06), CREAM, at + Vector3(0, tall * 0.5, 0), memories)
	post.name = "KeptPost"
	post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var knob := sphere(0.05, GOLD, at + Vector3(0, tall + 0.02, 0), memories)
	knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flag := box(Vector3(0.36, 0.22, 0.015), GOLD, at + Vector3(0.19, tall - 0.12, 0), memories)
	flag.name = "KeptPennant"
	_glow(flag, GOLD, 1.0)
	for side in [-1, 1]:
		var edge := box(Vector3(width - 0.05, 0.02, 0.08) if across_x else Vector3(0.08, 0.02, depth - 0.05), GOLD, shift + (Vector3(0, 0.035, side * (depth / 2.0 - 0.075)) if across_x else Vector3(side * (width / 2.0 - 0.075), 0.035, 0)), memories)
		edge.name = "KeptEdge"
		_glow(edge, GOLD, 1.4)

## A stub's timber frame stays in view while its boards are up, so its pads
## and levers never float; posts carry it down to the harbour floor.
func _stub_frame(route: Dictionary) -> void:
	var r := drawn_rect(route)
	var y := float(route.height_cm) / 100.0 - 0.07
	var frame := Node3D.new()
	frame.name = "StubFrame_" + str(route.id)
	terrain.add_child(frame)
	var x0 := float(r[0]) / 100.0
	var x1 := float(r[2]) / 100.0
	var z0 := float(r[1]) / 100.0
	var z1 := float(r[3]) / 100.0
	for x: float in [x0 + 0.03, x1 - 0.03]:
		box(Vector3(0.05, 0.08, z1 - z0 - 0.014), PILE, Vector3(x, y, (z0 + z1) * 0.5), frame)
	var tip := z0 + 0.03 if _route_anchor(route).z > z1 else z1 - 0.03
	box(Vector3(x1 - x0 - 0.014, 0.08, 0.05), PILE, Vector3((x0 + x1) * 0.5, y, tip), frame)
	for x: float in [x0 + 0.03, x1 - 0.03]:
		cylinder(0.035, y - waters.seabed(), PILE, Vector3(x, (y + waters.seabed()) * 0.5, tip), frame)

func _piles(route: Dictionary) -> void:
	var r := drawn_rect(route)
	var top := float(route.height_cm) / 100.0 - 0.10
	for x: int in [r[0] + 10, r[2] - 10]:
		for z: int in [r[1] + 8, r[3] - 8]:
			cylinder(0.05, top - waters.seabed(), PILE, Vector3(float(x) / 100.0, (top + waters.seabed()) * 0.5, float(z) / 100.0), terrain).name = "JettyPile"

## The mooring posts the dressing's "moorings" lists for a crossing ([x, z] cm): slim timber
## posts with a cap, standing on the bank beside the deck's end (kit/crossing_anchors.gd takes
## them for its end posts), which the winch that hauls the crossing ties its rope to.
func _moorings(route: Dictionary) -> void:
	var top := float(route.height_cm) / 100.0 + MOORING_RISE
	for at: Array in (dressing.get("moorings", {}) as Dictionary).get(str(route.id), []):
		var x := float(at[0]) / 100.0
		var z := float(at[1]) / 100.0
		cylinder(0.05, top - waters.seabed(), PILE, Vector3(x, (top + waters.seabed()) * 0.5, z), terrain).name = "Mooring_" + str(route.id)
		# On the bank it meets the floor at the crossing's height.
		ContactShadows.post(terrain, Vector3(x, top - MOORING_RISE, z), 0.05, MOORING_RISE)
		foam_round(Vector3(x, 0.0, z), 0.10, top, waters.seabed())
		cylinder(0.065, 0.04, TIMBER, Vector3(x, top - 0.015, z), terrain).name = "MooringCap_" + str(route.id)

# --- Wheels and levers ---

## Every selector names its values in the shared speech bubble over its lever
## (journey_world). The three- and four-way water wheels are valves (pinned
## in the descriptor's "piece_styles"), the control itself.
func _build_selector(control: Dictionary) -> void:
	super._build_selector(control)
	if control.values.size() >= 3 and _lever_pieces[control.id].style == "valve": _register_valve(control)

## A water wheel drawn as a valve: the valve is the control, on its own spot,
## and turns itself; it carries the water's sign on the post behind it, small
## enough to stay clear of a spirit at the wheel.
func _register_valve(control: Dictionary) -> void:
	var look: RefCounted = _lever_pieces[control.id]
	_wheels[control.id] = {"wheel": look.wheel(), "values": control.values.duplicate()}
	if WHEEL_WATER.has(control.id):
		var sign := _water_icon(str(control.id), look.sign_point(), WHEEL_WATER[control.id])
		sign.scale = Vector3.ONE * VALVE_SIGN_SCALE

## A valve's dial: one band for low, two for half, three for high, a bar for
## a shut sea (the steps' marks).
func _look_marks(control: Dictionary) -> Array:
	return control.get("values", []).map(func(value: Variant) -> int: return _water_mark(str(value)))

func _selector_bubble_shift(control: Dictionary) -> float:
	if control.id == "basin": return float(BASIN_BUBBLE_CM - int(control.position_cm[0])) / 100.0
	return float(BUBBLE_SHIFTS.get(control.id, 0.0))

## A small upright sign on a valve's post: a wave for the harbour tide, a
## pair of gate leaves for the sea, a walled basin for the chamber.
func _water_icon(id: String, at: Vector3, tint: Color) -> Node3D:
	var icon := Node3D.new()
	icon.name = "WaterIcon_" + id
	icon.position = at
	terrain.add_child(icon)
	box(Vector3(0.34, 0.34, 0.02), CHIP_DARK, Vector3(0, 0, -0.01), icon)
	match id:
		"tide":
			for index in range(4):
				box(Vector3(0.09, 0.03, 0.02), tint, Vector3(-0.11 + float(index) * 0.075, 0.0, 0.0), icon).rotation.z = 0.55 if index % 2 == 0 else -0.55
		"basin":
			for side in [-1, 1]: box(Vector3(0.07, 0.20, 0.02), tint, Vector3(side * 0.06, -0.01, 0.0), icon)
			box(Vector3(0.24, 0.03, 0.02), tint, Vector3(0, 0.11, 0.0), icon)
		_:
			for side in [-1, 1]: box(Vector3(0.03, 0.20, 0.02), tint, Vector3(side * 0.10, 0.0, 0.0), icon)
			box(Vector3(0.23, 0.03, 0.02), tint, Vector3(0, -0.10, 0.0), icon)
			box(Vector3(0.17, 0.07, 0.02), tint.lightened(0.2), Vector3(0, -0.05, 0.005), icon)
	return icon

## A lamp that says a state (_lamp() lights it): the kit lamp post
## (kit/props.gd) at `at`, `size` times its height, standing on its own
## rather than in the chapter's dressing. Returns its glass, named `lamp_name`.
func _status_lamp(at: Vector3, size: float, lamp_name: String) -> MeshInstance3D:
	var post := Props.build({"kind": "pile_lamp", "size": size}, terrain, 0.0, false)
	post.remove_meta("dressing_kind")
	post.position = at
	# The lamp hangs on the side away from the pipes that pass these posts.
	post.rotation.y = PI
	var glass := post.find_child("LampGlass", false, false) as MeshInstance3D
	glass.name = lamp_name
	return glass

# --- Gate links: crests and the catwalks' slack marks ---

func _build_gate_links(view: Dictionary) -> void:
	_skip_water_links()
	# A ramp's winch is joined to its ramp by the drum's own rope (_build_ramps): no pipe.
	var ramps := _ramp_routes()
	for ramp_id: String in ramps: control_links.skip(str(ramps[ramp_id][0]), ramp_id)
	for gate: Dictionary in view.get("gates", []):
		var route: Dictionary = {}
		for candidate: Dictionary in view.bridges + view.get("stairs", []):
			if candidate.id == gate.route_id: route = candidate
		if route.is_empty(): continue
		var when: Dictionary = gate.get("when", {})
		var references := PairTags.predicate_references(when)
		# A crossing over the water needs no pipe or letter from the tide's wheel: the water itself
		# shows what opens it (stones above it, a jetty floated up, the sand bar dry).
		if not (_is_stub(route) and waters.body_of(route.rect_cm).is_empty()):
			control_links.skip("tide", str(route.id))
			pair_tags.skip("tide", str(route.id))
		if when.has("any") and "basin" in references and "tide" in references:
			_catwalks.append(str(route.id))
			_build_slack_mark(route)
		if _is_stub(route) and route.get("owner_slot", "") == "p1":
			# The second spirit's stubs say all at their mouths: a post's sea bands,
			# the gate catwalk's slack mark, or the shut-sea mark of a catwalk that
			# reads the sea alone, with its chain or bar right beside it.
			if _carries_pad(view, str(route.id)):
				var sea := _sea_value(when)
				if not sea.is_empty(): _build_post_mark(route, sea)
			elif str(route.id) not in _catwalks and "basin" in references and "tide" not in references:
				_build_dry_mark(route)
			control_links.skip("", str(route.id))
			continue
		# The sea gate out waits on the key from the mill: a large key sign over
		# the gate, facing the chamber and the gate in.
		if str(route.id) == "sea-gate-out" and "sea-key" in references: _key_sign(route)

func _key_sign(route: Dictionary) -> void:
	var r: Array = route.rect_cm
	var sign := Node3D.new()
	sign.name = "KeySign_" + str(route.id)
	sign.position = point([r[2] - 6, r[1] - 10]) + Vector3(0, float(route.height_cm) / 100.0, 0)
	terrain.add_child(sign)
	cylinder(0.03, 1.10, TIMBER.darkened(0.2), Vector3(0, 0.55, 0), sign)
	box(Vector3(0.50, 0.42, 0.03), CHIP_DARK, Vector3(0, 1.20, 0), sign)
	box(Vector3(0.54, 0.46, 0.02), GOLD.darkened(0.2), Vector3(0, 1.20, -0.012), sign)
	var glyph := Node3D.new()
	glyph.position = Vector3(0, 1.20, 0.025)
	# Turned up to face the camera: the tile's face toward it, the letter upright.
	glyph.rotation.x = PI / 2.0
	glyph.scale = Vector3.ONE * 1.4
	sign.add_child(glyph)
	# The key's pair tag, standing on the sign.
	ContactShadows.raised(sign)
	pair_tags.tag("sea-key", PairTags.SIGN, Vector3.ZERO, glyph)

## Tide values a gate needs outright (through "all" only), low to high.
func _tide_marks(predicate: Dictionary) -> Array:
	return WaterBodies.control_marks(predicate, "tide")

## How many bands mark a water value: 1 for low, 2 for half, 3 for high, none
## for any other (a shut sea).
func _water_mark(value: String) -> int:
	return waters.mark_levels().keys().find(value) + 1

## Where a route's marks and pair tags sit: a stub's mouth on its own floor,
## or just before a crossing's west end, at the route's own height.
func _route_anchor(route: Dictionary) -> Vector3:
	var r := drawn_rect(route)
	var height := float(route.get("height_cm", route.get("from_height_cm", 0))) / 100.0 + 0.025
	if _is_stub(route):
		for island: Dictionary in chapter_definition.islands:
			if island.id != route.get("from_surface", ""): continue
			var floor: Array = island.rect_cm
			if int(r[3]) <= int(floor[1]): return point([(r[0] + r[2]) * 0.5, r[3] + 16]) + Vector3(0, height, 0)
			if int(r[1]) >= int(floor[3]): return point([(r[0] + r[2]) * 0.5, r[1] - 16]) + Vector3(0, height, 0)
	return point([r[0] - 18, (r[1] + r[3]) * 0.5]) + Vector3(0, height, 0)

## A gate's pair tags start at its route's anchor, on the floor (a stub's
## mouth, else before its west end), else by its far end.
func _pair_gate_anchors(route: Dictionary) -> Array:
	var ends := super._pair_gate_anchors(route)
	return [_route_anchor(route) - Vector3(0, 0.025, 0), ends[1]]

## Pair tags keep clear of the mouth marks built at the routes,
## and the route barriers.
func _pair_keep_clear() -> Array:
	var found: Array = super._pair_keep_clear()
	var marks: Array = _slack_marks.duplicate()
	for entry: Dictionary in _post_marks.values(): marks.append_array(entry.bands)
	for planks: Array in _dry_marks.values(): marks.append_array(planks)
	for mark: Node3D in marks: found.append({"centre": Vector2(mark.position.x, mark.position.z), "radius": 0.16, "y": mark.position.y, "what": str(mark.name)})
	return found

func _carries_pad(view: Dictionary, surface_id: String) -> bool:
	for pad: Dictionary in view.get("pressure_pads", []):
		if pad.get("surface_id", "") == surface_id: return true
	return false

## The sea value a gate needs outright, or "" when it needs none.
func _sea_value(predicate: Dictionary) -> String:
	var marks := WaterBodies.control_marks(predicate, "basin")
	return "" if marks.is_empty() else str(marks[0])

## A post's mouth shows the sea value it rises at: 1, 2 or 3 teal bands.
func _build_post_mark(route: Dictionary, value: String) -> void:
	var at := _route_anchor(route)
	var bands: Array[MeshInstance3D] = []
	var count := _water_mark(value)
	for index in range(count):
		var band := box(Vector3(0.05, 0.014, 0.20), TEAL.darkened(0.2), at + Vector3((float(index) - float(count - 1) * 0.5) * 0.10, 0.002, 0), terrain)
		band.name = "PostMark_" + str(route.id)
		bands.append(band)
	_post_marks[route.id] = {"value": value, "bands": bands}

## A catwalk that reads the sea alone: a plank across its mouth glows while
## the sea leaves it dry (the same for both spirits, as the sea is copied).
func _build_dry_mark(route: Dictionary) -> void:
	var plank := box(Vector3(0.26, 0.014, 0.06), TEAL.darkened(0.2), _route_anchor(route) + Vector3(0, 0.002, 0), terrain)
	plank.name = "DryMark_" + str(route.id)
	_dry_marks[route.id] = [plank]

## The catwalk mouth's slack mark glows while the catwalk is dry.
func _build_slack_mark(route: Dictionary) -> void:
	var at := _route_anchor(route)
	for side: int in [-1, 1]:
		var wave := box(Vector3(0.24, 0.014, 0.04), TEAL.darkened(0.2), at + Vector3(0.0, 0.002, float(side) * 0.06), terrain)
		wave.name = "SlackMark_" + str(route.id)
		_slack_marks.append(wave)

## The spout's water falling down the drop's opening shows why it opens: no teal rails or ring.
func _marks_drops() -> bool:
	return false

## The sluice gates the water winches haul (the dressing's "water_driven"), one at each one's foot.
func _build_sluices() -> void:
	for lever: Dictionary in current_level.get("levers", []):
		var id := str(lever.id)
		var piece: RefCounted = _lever_pieces.get(id)
		if piece == null or piece.style != "winch" or not (id in dressing.get("water_driven", [])): continue
		_build_sluice(lever, piece)

## A sluice gate at a water winch's foot, in its floor's edge straight in front of it, on the edge
## nearest it (the winch stands so that edge looks over the water and no crossing's mouth): two tall
## posts down the floor's face and a lintel with an iron sheave on top. The winch's chain runs up
## over the sheave and drops straight down to an eye on the plank's top, so a pull lifts the plank
## SLUICE_LIFT, and the water held behind it pours out under it into the flume below while it is up
## (_advance_sluices): a short falling sheet and a white boil in the flume's head. The winch turns to
## face its gate. The gate is its winch's own: the water it lets out is the visible cause of what it
## opens, so no other link is drawn for it (water_world._skip_water_links).
func _build_sluice(lever: Dictionary, piece: RefCounted) -> void:
	var floor: Array = []
	for island: Dictionary in chapter_definition.get("islands", []):
		if str(island.id) == str(lever.get("surface_id", "")): floor = island.rect_cm
	if floor.is_empty(): return
	var x := int(lever.position_cm[0])
	var z := int(lever.position_cm[1])
	# [distance, the gate's spot, out]: the nearest edge, the gate straight across from the winch.
	var edges: Array = [[x - int(floor[0]), [floor[0], z], Vector2(-1, 0)], [int(floor[2]) - x, [floor[2], z], Vector2(1, 0)],
		[z - int(floor[1]), [x, floor[1]], Vector2(0, -1)], [int(floor[3]) - z, [x, floor[3]], Vector2(0, 1)]]
	edges.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var spot: Array = edges[0][1]
	var out: Vector2 = edges[0][2]
	for route: Dictionary in chapter_definition.get("bridges", []) + chapter_definition.get("stairs", []):
		var r: Array = route.rect_cm
		if spot[0] >= r[0] - 20 and spot[0] <= r[2] + 20 and spot[1] >= r[1] - 20 and spot[1] <= r[3] + 20:
			push_warning("sluice %s: its gate would stand in %s's mouth" % [lever.id, route.id])
			return
	var height := float(lever.get("height_cm", 0)) / 100.0
	var gate := Node3D.new()
	gate.name = "Sluice_" + str(lever.id)
	# Just off the floor's face, its plank facing out over the water (local +z is out).
	gate.position = point(spot) + Vector3(out.x * SLUICE_OFF, height, out.y * SLUICE_OFF)
	gate.rotation.y = atan2(out.x, out.y)
	terrain.add_child(gate)
	var plank := Parts.sluice_gate(SLUICE_WIDTH, Vector3(0, SLUICE_SILL, 0), gate, SLUICE_TOP - SLUICE_SILL)
	# The sheave on the lintel, turning across the gate between two iron cheeks; its front rim stands
	# straight over the plank's eye.
	var hub := Vector3(0, SLUICE_TOP + 0.045 + SLUICE_SHEAVE, -SLUICE_SHEAVE)
	var sheave := Parts.disc(SLUICE_SHEAVE, 0.03, Parts.IRON_LIGHT, hub, gate)
	sheave.name = "SluiceSheave"
	sheave.rotation.z = PI / 2.0
	for side: float in [-1.0, 1.0]:
		Parts.box(Vector3(0.012, SLUICE_SHEAVE + 0.05, 0.044), Parts.IRON, Vector3(side * 0.03, SLUICE_TOP + 0.045 + SLUICE_SHEAVE * 0.5, hub.z), gate)
	# A big iron eye standing on the plank's top on its plate, its hole facing out, so it shows at rest.
	var eye := Node3D.new()
	eye.name = "SluiceEye"
	eye.position = Vector3(0, 0.15 + 0.012 * SLUICE_EYE, 0)
	eye.scale = Vector3.ONE * SLUICE_EYE
	plank.add_child(eye)
	Parts.box(Vector3(0.07, 0.012, 0.05), Parts.IRON, Vector3(0, -0.006, 0), eye)
	Parts.torus(0.03, 0.008, Parts.IRON, Vector3(0, 0.03, 0), eye, 12, 5).rotation.x = PI / 2.0
	# Its lift chain: up off the winch's drum to the sheave's top, over it and down to the eye. Two
	# runs of links, each one draw (_chain_run).
	var chain: Array[MultiMeshInstance3D] = [_chain_run(), _chain_run()]
	# The water let out under the plank: a sheet falling from the sill into the flume and its boil there.
	var fall := Primitives.mesh_node(Primitives.box_mesh(Vector3(SLUICE_WIDTH - 0.12, 1.0, 0.03)), Primitives.fresh_material(Color(SPOUT, 0.8), 0.2), Vector3(0, SLUICE_SILL, FLUME_OUT - SLUICE_OFF), gate)
	fall.name = "SluiceWater"
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow(fall, SPOUT, 0.5)
	var boil := Parts.disc(FLUME_WIDTH * 0.5 - 0.01, 0.01, Color("eef7f4"), Vector3(0, SLUICE_SILL - FLUME_UNDER_SILL + 0.006, FLUME_OUT - SLUICE_OFF), gate)
	boil.name = "SluiceBoil"
	boil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow(boil, Color("eef7f4"), 0.3)
	fall.visible = false
	boil.visible = false
	var over := gate.to_global(hub + Vector3(0, SLUICE_SHEAVE * 0.71, -SLUICE_SHEAVE * 0.71))
	var facing: Vector3 = over - piece.root.global_position
	piece.root.rotation.y = atan2(facing.x, facing.z)
	_sluices[str(lever.id)] = {"plank": plank, "rest": plank.position.y, "fall": fall, "boil": boil, "piece": piece, "chain": chain,
		"over": over, "down": gate.to_global(hub + Vector3(0, 0, SLUICE_SHEAVE)), "eye": eye,
		"spot": Vector2(float(spot[0]), float(spot[1])) / 100.0, "out": out, "sill": height + SLUICE_SILL}
	_pose_sluice(_sluices[str(lever.id)])
	ContactShadows.raised(gate)

## A sluice's plank where its winch has it, its chain from the drum over the sheave to the eye, and its
## water falling while it is up and its flume has somewhere to take it.
func _pose_sluice(sluice: Dictionary) -> void:
	var piece: RefCounted = sluice.piece
	var pulled := clampf(float(piece.shown()), 0.0, 1.0)
	(sluice.plank as Node3D).position.y = float(sluice.rest) + SLUICE_LIFT * smoothstep(0.0, 1.0, pulled)
	var coil: Node3D = piece.pull_part()
	var over: Vector3 = sluice.over
	var from := coil.global_position + (over - coil.global_position).normalized() * coil.scale.y
	var eye: Node3D = sluice.eye
	var chain: Array[MultiMeshInstance3D] = sluice.chain
	_lay_chain(chain[0], from, over)
	sluice["chain_end"] = _lay_chain(chain[1], sluice.down, eye.global_position + Vector3(0, 0.055 * SLUICE_EYE, 0))
	var open := pulled > 0.35 and not _flume.is_empty()
	(sluice.fall as Node3D).visible = open
	(sluice.boil as Node3D).visible = open
	if open:
		(sluice.fall as Node3D).scale.y = FLUME_UNDER_SILL
		(sluice.fall as Node3D).position.y = SLUICE_SILL - FLUME_UNDER_SILL * 0.5

## One straight run of a lift chain: SLUICE_LINKS links in one multimesh, laid by _lay_chain.
func _chain_run() -> MultiMeshInstance3D:
	var ring := Parts.torus(0.0175, 0.0065, Parts.IRON, Vector3.ZERO, terrain, 8, 5)
	var links := MultiMesh.new()
	links.transform_format = MultiMesh.TRANSFORM_3D
	links.mesh = _long_link(ring.mesh)
	links.instance_count = SLUICE_LINKS
	var run := MultiMeshInstance3D.new()
	run.name = "SluiceChain"
	run.multimesh = links
	run.material_override = ring.material_override
	run.cast_shadow = ring.cast_shadow
	ring.free()
	terrain.add_child(run)
	return run

## A chain link is half again as long as it is wide, along x: stretched in the mesh itself (its
## normals by the inverse), so every link's own transform is a plain turn and lights right.
static func _long_link(ring: Mesh) -> ArrayMesh:
	var arrays := ring.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for index in range(points.size()):
		points[index] = points[index] * Vector3(1.5, 1, 1)
		normals[index] = (normals[index] / Vector3(1.5, 1, 1)).normalized()
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = null
	var link := ArrayMesh.new()
	link.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return link

## Lays `run`'s links straight from `from` to `to` (global), about one every SLUICE_LINK m, every other
## one turned a quarter; the spare ones hide. Returns where the last link shown stands (global).
func _lay_chain(links: MultiMeshInstance3D, from: Vector3, to: Vector3) -> Vector3:
	var run := to - from
	var count := clampi(roundi(run.length() / SLUICE_LINK), 2, links.multimesh.instance_count)
	var along := run.normalized()
	var axis := Vector3(1, 0, 0) if absf(along.x) < 0.9 else Vector3(0, 1, 0)
	var flat := (axis - along * along.dot(axis)).normalized()
	var to_links := links.global_transform.affine_inverse()
	links.multimesh.visible_instance_count = count
	var last := from
	var rest := Transform3D.IDENTITY
	for index in range(count):
		var across := flat if index % 2 == 0 else along.cross(flat).normalized()
		last = from.lerp(to, (float(index) + 0.5) / float(count))
		rest = Transform3D(Basis(along, across, along.cross(across).normalized()), to_links * last)
		links.multimesh.set_instance_transform(index, rest)
	# The spare ones wait on the last link, so the run's box (culling, its lamps) stays on the chain.
	for index in range(count, links.multimesh.instance_count): links.multimesh.set_instance_transform(index, rest)
	return last

## The stone flume a sluice pours into, from under its gate to the pier the drop it feeds lies in:
## along the floor's face to the drop, then straight out to that pier's face, where it runs in under
## the deck through a dark culvert mouth and spills down the opening. Both ends are closed (a cap
## behind the gate, the pier's face at the far end), and two piers carry the run out over the water.
## Its water runs in from the gate over time while the sluice is up (_advance_flume) and runs out
## when it shuts. Returns {at (where the spill falls), top (its water's height)}.
func _build_flume(lever_id: String, sluice: Dictionary, drop: Dictionary) -> Dictionary:
	var out: Vector2 = sluice.out
	var line: Vector2 = sluice.spot + out * FLUME_OUT
	var dr: Array = drop.rect_cm
	var corners: Array[Vector2] = [Vector2(dr[0], dr[1]) / 100.0, Vector2(dr[2], dr[1]) / 100.0, Vector2(dr[0], dr[3]) / 100.0, Vector2(dr[2], dr[3]) / 100.0]
	var middle: Vector2 = (corners[0] + corners[3]) * 0.5
	var side := Vector2(-out.y, out.x)
	if (middle - line).dot(side) < 0.0: side = -side
	var half := FLUME_WIDTH * 0.5
	var thick := 0.04
	var near := INF
	for corner: Vector2 in corners: near = minf(near, (corner - line).dot(side))
	var turn := line + side * maxf(near + half + thick, 0.0)
	# Out to the face of the pier the drop lies in (else to the drop's own edge).
	var pier: Array = dr
	for island: Dictionary in chapter_definition.get("islands", []):
		if str(island.id) == str(drop.surface_id): pier = island.rect_cm
	var reach := INF
	for corner: Vector2 in [Vector2(pier[0], pier[1]) / 100.0, Vector2(pier[2], pier[3]) / 100.0]: reach = minf(reach, (corner - turn).dot(out))
	if reach <= half: return {}
	var end := turn + out * reach
	var start: Vector2 = line - side * (SLUICE_WIDTH * 0.5 + 0.02)
	var water := float(sluice.sill) - FLUME_UNDER_SILL
	var base := water - 0.05
	var top := water + FLUME_CURB
	var root := Node3D.new()
	root.name = "Flume_" + lever_id
	terrain.add_child(root)
	# Along the face: its floor, the wall against the face, the outer wall up to the turn, the cap behind the gate.
	_flume_box(root, start - side * thick, turn + side * (half + thick), Vector2.ZERO, FLUME_WIDTH + thick * 2.0, base - thick, base)
	_flume_box(root, start - side * thick, turn + side * (half + thick), -out * (half + thick * 0.5), thick, base, top)
	_flume_box(root, start - side * thick, turn - side * half, out * (half + thick * 0.5), thick, base, top)
	_flume_box(root, start - side * thick, start, Vector2.ZERO, FLUME_WIDTH + thick * 2.0, base, top)
	# Out to the pier: its floor and two walls, the far one closing the turn's corner.
	_flume_box(root, turn + out * half, end, Vector2.ZERO, FLUME_WIDTH + thick * 2.0, base - thick, base)
	_flume_box(root, turn + out * half, end, -side * (half + thick * 0.5), thick, base, top)
	_flume_box(root, turn - out * (half + thick), end, side * (half + thick * 0.5), thick, base, top)
	# The culvert mouth in the pier's face it runs into.
	_flume_box(root, end - out * 0.008, end, Vector2.ZERO, FLUME_WIDTH + 0.02, base, top + 0.06, Color("3d362d"))
	# Two stone piers carry it out over the water.
	var seabed := waters.seabed()
	for share: float in [0.3, 0.75]:
		var at := (turn + out * (half + thick)).lerp(end, share)
		box(Vector3(0.08, base - thick - seabed, 0.08), STONE_DARK, Vector3(at.x, (base - thick + seabed) * 0.5, at.y), root)
	var material := Primitives.fresh_material(FLUME_WATER, 0.2)
	material.render_priority = 1
	var rills: Array = []
	var from := 0.0
	for leg: Array in [[start, turn + side * half, side], [turn + out * half, end, out]]:
		var length: float = (leg[1] as Vector2).distance_to(leg[0])
		var rill := Primitives.mesh_node(Primitives.box_mesh(Vector3(1.0, 0.008, FLUME_WIDTH - 0.01)), material, Vector3.ZERO, root)
		rill.name = "FlumeWater"
		rill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rill.rotation.y = atan2(-(leg[2] as Vector2).y, (leg[2] as Vector2).x)
		rill.visible = false
		rills.append({"node": rill, "from": Vector3(leg[0].x, water, leg[0].y), "way": Vector3(leg[2].x, 0, leg[2].y), "start": from, "length": length})
		from += length
	# It spills just inside the opening's near edge.
	var inside := INF
	for corner: Vector2 in corners: inside = minf(inside, (corner - end).dot(out))
	var spill := end + out * (maxf(inside, 0.0) + 0.06)
	_flume = {"lever": lever_id, "piece": sluice.piece, "rills": rills, "length": from, "front": 0.0, "back": 0.0, "root": root}
	return {"at": Vector3(spill.x, 0, spill.y), "top": water}

## A level box from `a` to `b` (plan, m), moved by `shift`, `across` wide, from `low` up to `high`.
func _flume_box(parent: Node3D, a: Vector2, b: Vector2, shift: Vector2, across: float, low: float, high: float, color: Color = STONE_DARK) -> MeshInstance3D:
	var way := b - a
	var middle := (a + b) * 0.5 + shift
	# Walls and floors end a hair short, so their end faces never share a plane with the deck or the culvert mouth.
	var trim := 0.01 if color == STONE_DARK else 0.0
	var node := box(Vector3(way.length() - trim, high - low, across - trim), color, Vector3(middle.x, (low + high) * 0.5, middle.y), parent)
	node.rotation.y = atan2(-way.y, way.x)
	node.name = "Flume"
	return node

## Each frame: the flume's water runs in from the gate while its sluice is up, at FLUME_SPEED, and
## out from the gate end when it shuts; the spout falls once the water reaches the opening.
func _advance_flume(delta: float) -> void:
	if _flume.is_empty(): return
	var running := float((_flume.piece as RefCounted).shown()) > 0.35
	var whole := float(_flume.length) + float(_flume.get("fall", 0.0))
	var step := INF if reduced_motion else delta * FLUME_SPEED
	if running:
		_flume.back = 0.0
		_flume.front = minf(float(_flume.front) + step, whole)
	else:
		_flume.back = minf(float(_flume.back) + step, float(_flume.front))
		if float(_flume.back) >= float(_flume.front): _flume.merge({"front": 0.0, "back": 0.0}, true)
	_pose_flume()

## The water standing in the flume and falling down the spout, from `back` to `front` along the way.
func _pose_flume() -> void:
	var front := float(_flume.front)
	var back := float(_flume.back)
	for rill: Dictionary in _flume.rills:
		var low := clampf(back - float(rill.start), 0.0, float(rill.length))
		var high := clampf(front - float(rill.start), 0.0, float(rill.length))
		var node: MeshInstance3D = rill.node
		node.visible = high - low > 0.005
		if not node.visible: continue
		node.scale.x = high - low
		node.position = (rill.from as Vector3) + (rill.way as Vector3) * ((low + high) * 0.5)
	if not is_instance_valid(_spout): return
	var fall := float(_flume.get("fall", 0.0))
	var top := float(_flume.get("top", 0.0))
	var low := clampf(back - float(_flume.length), 0.0, fall)
	var high := clampf(front - float(_flume.length), 0.0, fall)
	_spout.visible = high - low > 0.005
	for sheet: MeshInstance3D in _flume.get("sheets", []):
		sheet.scale.y = maxf(high - low, 0.001)
		sheet.position.y = top - (low + high) * 0.5
	var landed := high >= fall - 0.001 and low <= 0.001
	for part: Node3D in _flume.get("landing", []): part.visible = landed

# --- Water, chamber, sea gates, mouth lamps and spout ---

func _advance_water(delta: float) -> void:
	super._advance_water(delta)
	_swing_ramps(delta)
	for sluice: Dictionary in _sluices.values(): _pose_sluice(sluice)
	_advance_flume(delta)
	if not reduced_motion:
		# Pale streaks run down the falling water.
		if is_instance_valid(_spout) and _spout.visible:
			for streak: MeshInstance3D in _spout_streaks:
				var span := float(streak.get_meta("span"))
				var phase := fmod(_clock * 0.9 + float(streak.get_meta("phase")), 1.0)
				streak.position.y = float(streak.get_meta("top")) - phase * span

func _build_chamber() -> void:
	var pit: Array = waters.body_data("chamber").rects[0]
	var west := float(pit[0]) / 100.0
	var east := float(pit[2]) / 100.0
	var seabed := waters.seabed()
	var height := CHAMBER_WALL_TOP - seabed
	for z_side: Array in [[pit[1], -96], [96, pit[3]]]:
		var middle := float(z_side[0] + z_side[1]) / 200.0
		var depth := float(z_side[1] - z_side[0]) / 100.0
		for x: float in [west, east]:
			var side := box(Vector3(0.06, height, depth), STONE_DARK, Vector3(x, seabed + height * 0.5, middle), terrain)
			side.name = "ChamberWall"
			waters.holds_water(side)
	for z: float in [float(pit[1]) / 100.0, float(pit[3]) / 100.0]:
		var end := box(Vector3(east - west + 0.06, height, 0.06), STONE_DARK, Vector3((west + east) * 0.5, seabed + height * 0.5, z), terrain)
		end.name = "ChamberWall"
		waters.holds_water(end)
		# A lamp on each inner corner glows while the chamber matches the harbour.
		_chamber_lamps.append(_status_lamp(Vector3(east, CHAMBER_WALL_TOP, z), CHAMBER_LAMP, "ChamberMatched"))

## The harbour mouth's two ends, read off the floors on either side of it.
func _mouth_x() -> Array:
	var mole := MOUTH_X[0]
	var west := MOUTH_X[1]
	for island: Dictionary in chapter_definition.islands:
		if island.id == "mole-terrace": mole = int(island.rect_cm[2])
		elif island.id == "w-terrace": west = int(island.rect_cm[0])
	return [mole, west]

func _build_sea_gates() -> void:
	# Leaves across both ends of the harbour mouth: closed while the sea is shut.
	var mouth := _mouth_x()
	var west := float(mouth[0]) / 100.0
	var east := float(mouth[1]) / 100.0
	var span := (east - west) * 0.5
	for z: float in [-SEA_GATE_Z, SEA_GATE_Z]:
		for side: int in [-1, 1]:
			var hinge := Node3D.new()
			hinge.name = "SeaGateLeaf"
			hinge.position = Vector3(west if side < 0 else east, 0, z)
			terrain.add_child(hinge)
			# The leaf stops 2 cm under high water, inside its cap.
			box(Vector3(span - 0.02, 1.28, 0.12), TIMBER, Vector3(-side * (span * 0.5), waters.seabed() + 0.74, 0), hinge)
			# A chunky pale coping beam with a short post every half metre or so reads as a gate, never a thin line.
			box(Vector3(span - 0.034, 0.07, 0.20), COPING.darkened(0.05), Vector3(-side * (span * 0.5), 0.715, 0), hinge)
			var posts := maxi(2, roundi(span / 0.55))
			for post in range(posts):
				var along := (float(post) + 0.5) / float(posts) * (span - 0.1) + 0.05
				box(Vector3(0.10, 0.16, 0.18), TIMBER.darkened(0.2), Vector3(-side * along, 0.82, 0), hinge)
			hinge.set_meta("side", side)
			hinge.set_meta("outward", 1.0 if z > 0 else -1.0)
			_sea_gates.append(hinge)

func _build_mouth_lamps() -> void:
	# A teal lamp at each mouth crossing lights for the sea value it serves.
	for value: String in MOUTHS:
		var route: Dictionary = {}
		for candidate: Dictionary in chapter_definition.get("bridges", []):
			if candidate.id == MOUTHS[value]: route = candidate
		if route.is_empty(): continue
		var r := drawn_rect(route)
		var at := point([r[0] + 40, r[3] + 12])
		var top := 1.20
		# The lamp post's glass stands where the lamp always has, its foot on a
		# timber pile down to the seabed; the teal bands mark the water value.
		var foot := top + 0.06 - MOUTH_LAMP * 1.3
		cylinder(0.035, foot - waters.seabed(), TIMBER.darkened(0.1), at + Vector3(0, (foot + waters.seabed()) * 0.5, 0), terrain)
		foam_round(at, 0.07, foot, waters.seabed())
		for band in range(_water_mark(value)):
			cylinder(0.05, 0.03, TEAL, at + Vector3(0, top - 0.24 - float(band) * 0.07, 0), terrain)
		_mouth_lamps[value] = _status_lamp(at + Vector3(0, foot, 0), MOUTH_LAMP, "MouthLamp_" + value)

## The spout: a pale ribbon of water falling down the opening of a drop its sluice feeds, with
## streaks running down it and a wet pool and splash ring where it lands. Fed by the sluice's
## flume (_build_flume), it falls from the flume's water once that water reaches the opening.
func _build_spout() -> void:
	for drop: Dictionary in current_level.get("drops", []):
		var r: Array = drop.rect_cm
		var lever_id := str(drop.get("requires_lever", ""))
		var sluice: Dictionary = _sluices.get(lever_id, {})
		if sluice.is_empty(): continue
		var spill := _build_flume(lever_id, sluice, drop)
		if spill.is_empty(): continue
		var top := float(spill.top)
		var bottom := float(drop.get("height_cm", 0)) / 100.0
		_spout = Node3D.new()
		_spout.name = "SpoutWater"
		_spout.position = spill.at
		terrain.add_child(_spout)
		mark_sound("motion:spout", _spout)
		var width := FLUME_WIDTH + 0.02
		var fall := Primitives.mesh_node(Primitives.box_mesh(Vector3(width, 1.0, 0.10)), Primitives.fresh_material(Color(SPOUT, 0.80), 0.2), Vector3.ZERO, _spout)
		fall.name = "SpoutRibbon"
		fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glow(fall, SPOUT, 0.6)
		var core := Primitives.mesh_node(Primitives.box_mesh(Vector3(width * 0.55, 1.0, 0.14)), Primitives.fresh_material(Color(1, 1, 1, 0.55), 0.2), Vector3.ZERO, _spout)
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glow(core, Color("eaf8fa"), 0.5)
		var landing: Array[Node3D] = []
		# Streaks run down the front of the falling water.
		for index in range(3):
			var streak := box(Vector3(0.03, 0.10, 0.012), CREAM, Vector3((float(index) - 1.0) * 0.05, top - 0.08, 0.06), _spout)
			streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_glow(streak, CREAM, 0.6)
			streak.set_meta("top", top - 0.06)
			streak.set_meta("span", top - bottom - 0.12)
			streak.set_meta("phase", float(index) * 0.33)
			streak.position.y = top - 0.06 - fmod(float(index) * 0.33, 1.0) * (top - bottom - 0.12)
			_spout_streaks.append(streak)
			landing.append(streak)
		# It lands in a wet pool on the beach, ringed where it splashes.
		var foam := cylinder(0.30, 0.012, FLUME_WATER, Vector3(0, bottom + 0.012, 0.04), _spout)
		foam.name = "SpoutPool"
		var splash := ring(0.34, Color("d7ecec"), Vector3(0, bottom + 0.03, 0.04), _spout)
		splash.scale.y = 0.5
		landing.append_array([foam, splash])
		for index in range(4):
			var spray := sphere(0.04, Color("f4fbfb"), Vector3((float(index) - 1.5) * 0.10, bottom + 0.08 + 0.04 * float(index % 2), 0.20), _spout)
			spray.name = "SpoutSpray"
			_glow(spray, Color("f4fbfb"), 0.4)
			landing.append(spray)
		for side in [-1, 1]:
			box(Vector3(float(r[2] - r[0]) / 100.0 - 0.014, 0.03, 0.03), COPING, point([(r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5]) + Vector3(0, _surface_height(str(drop.surface_id)) + 0.02, side * float(r[3] - r[1]) / 200.0), terrain)
		_spout.set_meta("lever", lever_id)
		_spout.visible = false
		_flume.merge({"fall": top - bottom, "top": top, "sheets": [fall, core], "landing": landing}, true)
		_pose_flume()
		return

# --- The harbour's edges: foreshore, moored boats, lamplight ---

## South of the beaches a fixed foreshore of wet sand runs out to shallow
## water; it never follows the tide, and it carries the beach catwalk's piles.
func _build_foreshore() -> void:
	var root := Node3D.new()
	root.name = "Foreshore"
	terrain.add_child(root)
	# The water block's "foreshore" ground, 40 cm deep under its top.
	for ground: Dictionary in _water_block().get("grounds", []):
		if str(ground.id) != "foreshore": continue
		var r: Array = ground.rect_cm
		var top := float(ground.height_cm) / 100.0
		box(Vector3(float(r[2] - r[0]) / 100.0, 0.40, float(r[3] - r[1]) / 100.0), Color("b7a27a"), Vector3(float(r[0] + r[2]) / 200.0, top - 0.20, float(r[1] + r[3]) / 200.0), root).name = "WetSand"
	# The base foreshore runs from -976 to 1744 cm; a wider one stretches its sea line and shells.
	var shore_width := 27.2
	var shore_middle := 3.84
	var shore_start := -9.2
	for ground: Dictionary in _water_block().get("grounds", []):
		if str(ground.id) != "foreshore": continue
		shore_width = float(ground.rect_cm[2] - ground.rect_cm[0]) / 100.0
		shore_middle = float(ground.rect_cm[0] + ground.rect_cm[2]) / 200.0
		shore_start = -9.2 + (float(ground.rect_cm[0]) + 976.0) / 100.0
	var shore_stretch := shore_width / 27.2
	var shallow := Primitives.mesh_node(Primitives.box_mesh(Vector3(shore_width, 0.06, 0.80)), Primitives.fresh_material(Color(0.36, 0.55, 0.58, 0.55), 0.3), Vector3(shore_middle, -0.27, 6.00), root)
	shallow.name = "Shallows"
	shallow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box(Vector3(shore_width, 0.012, 0.05), Color("eef2e6"), Vector3(shore_middle, -0.235, 5.62), root).name = "SurfLine"
	# Shells and a darker wet edge along the sand.
	for index in range(18):
		var x := shore_start + float(index) * 1.49 * shore_stretch
		cylinder(0.035, 0.01, Color("f1e4d0") if index % 3 else Color("e7c0b0"), Vector3(x, -0.295, 5.05 + 0.18 * float(index % 4)), root)

## Each ramp crossing (kit/ramp_rules.gd) gets a timber ramp on a hinge at its
## west end, with a winch drum on two posts beside the hinge. It starts raised;
## present() sets where it heads. Its sounds come from its hinge.
func _build_ramps() -> void:
	for id: String in _ramp_routes():
		var route := _route(id)
		var r := drawn_rect(route)
		var length := float(r[2] - r[0]) / 100.0
		var lane := float(r[3] - r[1]) / 100.0
		var hinge := Node3D.new()
		hinge.name = "SlipRamp_" + id
		hinge.position = point([r[0], (r[1] + r[3]) / 2.0]) + Vector3(0, float(route.height_cm) / 100.0 - 0.035, 0)
		terrain.add_child(hinge)
		for index in range(6):
			var along := (float(index) + 0.5) / 6.0 * length
			box(Vector3(length / 6.0 - 0.012, 0.05, lane - 0.06), TIMBER.lightened(0.08 * float(index % 2)), Vector3(along, 0, 0), hinge)
		# The side rails stop inside the walls that hold the water at each end, never poking out of them.
		for side in [-1, 1]:
			box(Vector3(length - 2.0 * RAIL_INSET, 0.06, 0.05), TIMBER.darkened(0.2), Vector3(length * 0.5, 0.02, side * (lane * 0.5 - 0.03)), hinge)
		# The winch drum stands on its own frame at the hinge, on the winch wheel's axle: the
		# wheel's post holds its north end, a frame post its south end, and the rope winds
		# from the drum's coil to a cleat on the ramp's lip, where the rails end inside the far wall.
		var wheel := _wheel_offset(str(_ramp_on[id][0]), hinge.position, lane)
		var drum_z := wheel.y + DRUM_FROM + DRUM_LENGTH * 0.5
		var axle_at := hinge.position + Vector3(wheel.x, RAMP_AXLE, 0)
		var turner := Node3D.new()
		turner.name = "RampDrum"
		turner.position = axle_at + Vector3(0, 0, drum_z)
		terrain.add_child(turner)
		var barrel := cylinder(DRUM_RADIUS, DRUM_LENGTH - 0.02, ROPE.darkened(0.25), Vector3.ZERO, turner)
		barrel.rotation.x = PI / 2.0
		for end in [-1, 1]:
			var flange := cylinder(DRUM_RADIUS + 0.05, 0.03, TIMBER, Vector3(0, 0, end * (DRUM_LENGTH * 0.5 - 0.015)), turner)
			flange.rotation.x = PI / 2.0
			box(Vector3(0.05, 0.05, 0.06), BRASS_PEG, Vector3(0, DRUM_RADIUS + 0.04, end * (DRUM_LENGTH * 0.5 - 0.015)), turner)
		# A dark slat along the barrel, so its turning reads at a glance.
		box(Vector3(0.05, 0.03, DRUM_LENGTH - 0.10), PILE, Vector3(0, DRUM_RADIUS + 0.01, 0), turner)
		for band in range(3):
			var coil := cylinder(DRUM_RADIUS + 0.012, 0.025, ROPE, Vector3(0, 0, (float(band) - 1.0) * 0.12), turner)
			coil.rotation.x = PI / 2.0
		var axle := cylinder(0.03, DRUM_LENGTH + 0.12, PILE, Vector3.ZERO, turner)
		axle.rotation.x = PI / 2.0
		ContactShadows.raised(turner)
		var frame_z := drum_z + DRUM_LENGTH * 0.5 + 0.05
		var stand := Node3D.new()
		stand.name = "RampStand"
		terrain.add_child(stand)
		box(Vector3(0.34, 0.04, 0.16), TIMBER.darkened(0.3), Vector3(wheel.x, 0.02, frame_z) + hinge.position, stand).name = "RampFrameFoot"
		box(Vector3(0.08, RAMP_AXLE + 0.08, 0.08), PILE, Vector3(wheel.x, (RAMP_AXLE + 0.08) * 0.5, frame_z) + hinge.position, stand).name = "RampFrame"
		for lean in [-1, 1]:
			var brace := box(Vector3(0.05, 0.40, 0.05), PILE, Vector3(wheel.x + lean * 0.10, 0.20, frame_z) + hinge.position, stand)
			brace.rotation.z = -lean * 0.45
			brace.name = "RampBrace"
		ContactShadows.raised(stand)
		var rope := Primitives.mesh_node(Primitives.cached_box(Vector3(0.03, 0.03, 1.0)), Primitives.shared_material(ROPE.darkened(0.05)), hinge.position, terrain)
		rope.name = "RampRope"
		ContactShadows.rope(rope, PackedVector3Array([Vector3(0, 0, -0.5), Vector3(0, 0, 0.5)]))
		rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lip := length - RAIL_INSET - 0.05
		var cleat := box(Vector3(0.10, 0.07, 0.12), PILE, Vector3(lip, 0.07, drum_z), hinge)
		cleat.name = "RampCleat"
		hinge.set_meta("rope", rope)
		hinge.set_meta("drum_node", turner)
		hinge.set_meta("drum", turner.position + Vector3(0, DRUM_RADIUS + 0.02, 0))
		hinge.set_meta("lip", Vector3(lip, 0.12, drum_z))
		hinge.rotation.z = RAMP_RAISED
		hinge.set_meta("target", RAMP_RAISED)
		_ramps[id] = hinge
		# Its deck's dotted outline, shown while the water spoils the crossing (_aim_ramps), flat where the deck lies down.
		var ghost := Node3D.new()
		ghost.name = "RampGhost_" + id
		ghost.position = hinge.position + Vector3(length * 0.5, 0.035, 0)
		ghost.visible = false
		terrain.add_child(ghost)
		ghost.set_meta("outline", SocketKit.rect_outline(ghost, Vector2(length, lane) - GHOST_INSET * 2.0, GHOST_LIFT, true))
		_ramp_ghosts[id] = ghost
		# While its crossing closes, the ramp blinks with it (kit/closing_warning.gd).
		closing_with[id] = [hinge]
		_place_ramp_rope(hinge)
		mark_sound("bridge:%s" % id, hinge)
	# A ramp built after the first snapshot was shown heads where that snapshot says.
	_aim_ramps(_ramp_controls, _ramp_held, _ramp_bridges, true)

## The controls, held pads and open crossings the last snapshot showed, for ramps built after it.
var _ramp_controls: Dictionary = {}
var _ramp_held: Dictionary = {}
var _ramp_bridges: Dictionary = {}
## Each ramp's dotted deck outline (a Node3D holding it, meta "outline"), and each ramp's RampRules hindrance
## in the last snapshot shown: what a push into its deck says (refusal_note).
var _ramp_ghosts: Dictionary = {}
var _ramp_hindered: Dictionary = {}

## Where each ramp heads from the snapshot's controls and held pads, by the
## shared ramp rules (kit/ramp_rules.gd), which the sound map hears too. A ramp
## that starts to move is a big change (island_world note_big_change) for as
## long as it swings.
func _aim_ramps(controls: Dictionary, held: Dictionary, bridges: Dictionary, immediate: bool) -> void:
	_ramp_controls = controls
	_ramp_held = held
	_ramp_bridges = bridges
	for id: String in _ramps:
		var hinge: Node3D = _ramps[id]
		var lowered := RampRules.lowered(id, _ramp_on[id], chapter_definition, current_level, waters.water, controls, held, bridges)
		var target := 0.0 if lowered else RAMP_RAISED
		var spoiled := RampRules.hindrance(id, _ramp_on[id], chapter_definition, current_level, waters.water, controls, held, bridges)
		_ramp_hindered[id] = spoiled
		if _ramp_ghosts.has(id):
			var ghost: Node3D = _ramp_ghosts[id]
			ghost.visible = spoiled != RampRules.CLEAR
			SocketKit.pulse(ghost.get_meta("outline"), time, reduced_motion)
		var was := float(hinge.get_meta("target"))
		hinge.set_meta("target", target)
		if not is_equal_approx(was, target):
			hinge.set_meta("from", hinge.rotation.z)
			hinge.set_meta("age", 0.0)
			if not immediate: note_big_change("ramp", absf(target - hinge.rotation.z) / RAMP_RATE, id, 1 if lowered else -1, "", 0.0, [hinge.global_position] if hinge.is_inside_tree() else [])
		if immediate or reduced_motion:
			hinge.rotation.z = target
			_place_ramp_rope(hinge)

## What a push into a ramp the water spoils says, as a line to show: `event` is a "refused" edge of `state` (the
## pip's step was cut at a drop) and its pip pushes into the deck of a lowered ramp whose water is wrong. "" otherwise.
func refusal_note(state: Dictionary, event: Dictionary) -> String:
	if str(event.get("kind", "")) != str(RouteBarriers.EDGE): return ""
	var player: Variant = state.get("players", {}).get(str(event.get("slot", "")))
	if not player is Dictionary: return ""
	for id: String in _ramp_hindered:
		var why: StringName = _ramp_hindered[id]
		if why == RampRules.CLEAR or not RampRules.faces(_route(id), player, event.get("push", Vector2.ZERO), Runtime.PLAYER_RADIUS, Runtime.MOVE_PER_TICK): continue
		return PlayerCopy.RAMP_FLOODED if why == RampRules.FLOODED else PlayerCopy.RAMP_TOO_HIGH
	return ""

func _swing_ramps(delta: float) -> void:
	for ghost: Node3D in _ramp_ghosts.values():
		if is_instance_valid(ghost) and ghost.visible: SocketKit.pulse(ghost.get_meta("outline"), time, reduced_motion)
	for hinge: Node3D in _ramps.values():
		if not is_instance_valid(hinge): continue
		var target := float(hinge.get_meta("target"))
		if not is_equal_approx(hinge.rotation.z, target):
			# Eased over its swing's seconds (Motion "inout"), the drum turning in step.
			var from := float(hinge.get_meta("from", hinge.rotation.z))
			var seconds := maxf(absf(target - from) / RAMP_RATE, 0.001)
			var age := minf(float(hinge.get_meta("age", 0.0)) + maxf(delta, 0.0), seconds)
			hinge.set_meta("age", age)
			hinge.rotation.z = lerpf(from, target, Motion.ease("inout", age / seconds)) if age < seconds else target
			_place_ramp_rope(hinge)

## Where the winch wheel `control` stands against a ramp's hinge at `hinge_at` (x, and z along the lane, m);
## at the lane's north edge when the chapter has no such control.
func _wheel_offset(control: String, hinge_at: Vector3, lane: float) -> Vector2:
	for spot: Dictionary in current_level.get("controls", []):
		if str(spot.id) == control:
			var at := point(spot.position_cm)
			return Vector2(at.x - hinge_at.x, at.z - hinge_at.z)
	return Vector2(-0.06, -lane * 0.5 - 0.04)

## The rope runs straight from the drum to the ramp's lip, wherever the ramp heads; the drum winds it.
func _place_ramp_rope(hinge: Node3D) -> void:
	var turner: Variant = hinge.get_meta("drum_node", null)
	if is_instance_valid(turner): (turner as Node3D).rotation.z = (RAMP_RAISED - hinge.rotation.z) * DRUM_TURNS
	var rope: Variant = hinge.get_meta("rope", null)
	if not is_instance_valid(rope): return
	var from: Vector3 = hinge.get_meta("drum")
	var to: Vector3 = hinge.position + hinge.basis * (hinge.get_meta("lip") as Vector3)
	(rope as Node3D).position = (from + to) * 0.5
	(rope as Node3D).basis = Basis.looking_at(to - from, Vector3.UP) * Basis.from_scale(Vector3(1, 1, from.distance_to(to)))

## Warm pools of light under the bank lamps that name "bunting" in the
## dressing, and bunting strung from each to that point along its bank.
func _build_lamplight() -> void:
	var bunting := [Color("e9a3a0"), Color("f1c27d"), Color("91d6c6"), Color("f4ecd0")]
	for spec: Dictionary in DressingCatalog.stage_props(dressing, displayed_stage_id):
		if not spec.has("bunting"): continue
		var ground := _surface_height(str(spec.get("surface", ""))) + float(spec.get("y", 0)) / 100.0 + 0.01
		var foot := point(spec.at) + Vector3(0, ground, 0)
		var pool := cylinder(0.62, 0.006, Color(1.0, 0.82, 0.5, 0.30), foot + Vector3(0, 0.005, 0), terrain)
		pool.name = "LampPool"
		Primitives.own_material(pool).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var from := foot + Vector3(0, 1.30, 0)
		var to := point(spec.bunting) + Vector3(0, ground + 0.95, 0)
		cylinder(0.025, 0.95, TIMBER.darkened(0.2), point(spec.bunting) + Vector3(0, ground + 0.475, 0), terrain)
		_bar_between(from, to, 0.012, ROPE, terrain)
		for index in range(1, 8):
			var t := float(index) / 8.0
			var at := from.lerp(to, t) + Vector3(0, -0.10 * sin(t * PI), 0)
			var flag := box(Vector3(0.10, 0.12, 0.01), bunting[index % bunting.size()], at + Vector3(0, -0.07, 0), terrain)
			flag.name = "Bunting"
			flag.rotation.z = PI / 4.0
			flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# --- History, presentation and camera ---

func present_history(checkpoint: Dictionary) -> void:
	_show_first_stage()
	super.present_history(checkpoint)
	_history_tide = str(checkpoint.get("mechanisms", {}).get("controls", {}).get("tide", ""))

## A catwalk opens by the remembered tide, not the snapshot's bridges
## (_present_water): left as it stands here.
func _present_crossings(bridges: Dictionary, immediate: bool) -> void:
	var held := bridges.duplicate()
	for id: String in _catwalks:
		if crossing_pieces.has(id): held[id] = crossing_pieces[id].is_open()
	super._present_crossings(held, immediate)

func _present_water(state: Dictionary, immediate: bool) -> void:
	var controls: Dictionary = state.get("controls", {})
	var levers: Dictionary = state.get("levers", {})
	var tide := str(controls.get("tide", "low"))
	var basin := str(controls.get("basin", "shut"))
	# Both worlds of a stage open from the same checkpoint, so its first tick
	# shows the remembered tide when no history was supplied.
	if _history_tide.is_empty() and int(state.get("tick", -1)) == 0: _history_tide = tide
	for id: String in _wheels:
		var wheel: Dictionary = _wheels[id]
		var chosen: int = wheel.values.find(controls.get(id, ""))
		if chosen < 0: continue
		# The valve turned itself with the journey switches.
		wheel.wheel.set_meta("value", str(controls.get(id, "")))
	_follow_knobs()
	_aim_ramps(controls, state.get("hold_pads", {}), state.get("bridges", {}), immediate)
	_present_drain_pools(levers, immediate)
	waters.present_controls(controls, immediate)
	for value: String in _mouth_lamps: _lamp(_mouth_lamps[value], TEAL, basin == value)
	var matched := controls.has("chamber") and str(controls.get("chamber")) == tide
	for lamp: MeshInstance3D in _chamber_lamps: _lamp(lamp, GOLD, matched)
	var gate_open := basin != "shut"
	if not immediate and _sea_gates.size() > 0 and gate_open != bool(_sea_gates[0].get_meta("open", gate_open)): note_big_change("gate", BigChange.SECONDS, "sea-gate", 1 if gate_open else -1, "", 0.0, _sea_gates.map(func(hinge: Node3D) -> Vector3: return hinge.global_position) if is_inside_tree() else [])
	for hinge: Node3D in _sea_gates:
		# Open leaves swing in along the mouth, staying in the water.
		hinge.rotation.y = 0.0 if basin == "shut" else -float(hinge.get_meta("side")) * float(hinge.get_meta("outward")) * 1.35
		hinge.set_meta("open", basin != "shut")
	var pouring := false
	if not _flume.is_empty():
		pouring = bool(levers.get(str(_flume.lever), false))
		# Shown at once, the flume is already full or dry.
		if immediate or reduced_motion:
			_flume.merge({"front": float(_flume.length) + float(_flume.get("fall", 0.0)) if pouring else 0.0, "back": 0.0}, true)
			_pose_flume()
	# Every stage reports it, so a stage without a spout silences the last one.
	note_motion("spout", "spout", 1 if pouring else 0, false)
	# Catwalks read "dry at slack" from the remembered tide: the second spirit
	# walks them under that tide even after the first has turned the wheel.
	var slack_tide := _history_tide if not _history_tide.is_empty() else tide
	var dry := basin == slack_tide
	var kept_now: Array = state.get("route_progress", {}).get("entered_routes", [])
	for id: String in _catwalks:
		if not _decks.has(id): continue
		if crossing_pieces.has(id): _open_crossing(id, dry or id in _latched_bridge_ids, immediate)
		_memory_markers[id].visible = _crossing_shown(id) and (id in _latched_bridge_ids or id in kept_now)
	for mark: MeshInstance3D in _slack_marks: _glow(mark, TEAL, 0.9 if dry else 0.0)
	var routes: Dictionary = state.get("bridges", {})
	for id: String in _dry_marks:
		var open := bool(routes.get(id, false))
		for mark: MeshInstance3D in _dry_marks[id]:
			_glow(mark, TEAL, 0.9 if open else 0.0)
			mark.set_meta("lit", open)
	for id: String in _post_marks:
		var at_value: bool = basin == _post_marks[id].value
		for band: MeshInstance3D in _post_marks[id].bands: _glow(band, TEAL, 0.9 if at_value else 0.0)
	waters.show_floods(_crossing_shown)
	# Water rising past a closing crossing's deck reaches it as the crossing
	# shuts, then goes on at its usual rate (it blinks: kit/closing_warning.gd).
	waters.pace_closing(state.get("route_progress", {}).get("closing", {}))
	_occupy_water(state, immediate)
	if is_instance_valid(_bell) and bool(state.get("complete", false)): _glow(_bell, LIGHT_COLOR, 1.6)

func _lamp(lamp: MeshInstance3D, color: Color, lit: bool) -> void:
	Primitives.own_material(lamp).albedo_color = color if lit else Color("4a4038")
	_glow(lamp, color, 1.2 if lit else 0.0)
	lamp.set_meta("lit", lit)

func _place_bubbles() -> void:
	super._place_bubbles()
	_clear_scenery()

## The shared placement (journey_world) sees this frame's scenery marks.
func _lift_bubbles() -> void:
	_mark_scenery()
	super._lift_bubbles()
	_bubbles_placed = true

# --- Static fold (kit/static_batch.gd, island_world._fold_static_scenery) ---

## Set once the stage's bubbles have been placed: the fold waits for it.
var _bubbles_placed := false

## Everything that moves, shows, hides or glows with the tide stays whole
## (_static_keep): crossing decks, water, walled stubs' floods, kept marks and masts, sea gates, the
## spout, wheels, levers and lamps, and the remembered routes (found by
## index). The island floors fold like every world's (cooperative_world).
func _folds_static_scenery() -> bool:
	return _bubbles_placed and super._folds_static_scenery()

func _static_keep() -> Array:
	var keep := super._static_keep()
	for group: Dictionary in [_decks, _memory_markers]: keep.append_array(group.values())
	for wheel: Dictionary in _wheels.values(): keep.append(wheel.wheel)
	keep.append_array(_mouth_lamps.values())
	keep.append_array(_chamber_lamps)
	keep.append_array(_sea_gates)
	keep.append_array(_ramps.values())
	keep.append_array(_ramp_ghosts.values())
	for hinge: Node3D in _ramps.values():
		if is_instance_valid(hinge) and hinge.has_meta("rope"): keep.append_array([hinge.get_meta("rope"), hinge.get_meta("drum_node")])
	keep.append_array(_spout_streaks)
	for sluice: Dictionary in _sluices.values(): keep.append_array([sluice.plank, sluice.fall, sluice.boil] + (sluice.chain as Array))
	for rill: Dictionary in _flume.get("rills", []): keep.append(rill.node)
	keep.append_array(_slack_marks)
	for marks: Array in _dry_marks.values(): keep.append_array(marks)
	for mark: Dictionary in _post_marks.values(): keep.append_array(mark.get("bands", []))
	keep.append_array(_physical_levers.values())
	keep.append_array([_spout, _remembered])
	# Validity first: `is` on a freed node is an error (as in StaticBatch.start).
	return keep.filter(func(node: Variant) -> bool: return is_instance_valid(node) and node is Node)

## The shared placement's scenery rule (journey_world._scenery_need), counted
## in every place it tries for a bubble, straight up or leaning aside: how much
## further a bubble at `rect` climbs to leave every valve,
## other lever's knob and pad in view.
func _scenery_need(rect: Rect2, bubble: LabelBubble) -> float:
	var rise := LabelBubble.screen_up().y
	var own := _bubble_owner(bubble)
	var climb := 0.0
	for _pass in range(4):
		var after := _mark_climb(rect, climb, own, rise)
		if after <= climb: break
		climb = after
	return climb

## One pass over the scenery marks: from `climb`, how far a bubble at `rect`
## (plane_rect, raised by climb) climbs to clear each mark but its own lever's.
func _mark_climb(rect: Rect2, climb: float, own: String, rise: float) -> float:
	for index in range(_scenery_mark_count):
		if _scenery_owners[index] == own: continue
		var mark := _scenery_marks[index]
		# The body only: the tail is a thin point that may pass in front.
		var body := Rect2(rect.position - Vector2(0, climb * rise), rect.size - Vector2(0, LabelBubble.TAIL))
		if body.intersection(mark).get_area() > mark.get_area() * SCENERY_COVER:
			climb += (body.end.y - mark.position.y) / rise + BUBBLE_CLEARANCE
	return climb

## The backstop: every bubble, as the shared placement left it, keeps
## climbing by the same rule over what it would still cover (another control's valve, another lever's knob or a pad) and the
## bubbles placed below it; scenery_backstop records the most it climbed. Its
## tail stays on its lever. Lowest on screen first, from the current state
## alone, so a frame never depends on the last; like the journey lift it is
## worked out on the fixed journey view plane in metres and rounded up to
## whole centimetres, so every platform places bubbles alike.
func _clear_scenery() -> void:
	scenery_backstop = 0.0
	if _bubbles.is_empty(): return
	_mark_scenery()
	var rise := LabelBubble.screen_up().y
	if _scenery_placed.size() < _bubbles.size(): _scenery_placed.resize(_bubbles.size())
	_scenery_placed_count = 0
	for bubble: LabelBubble in _bubbles:
		if not is_instance_valid(bubble) or not bubble.visible: continue
		var own := _bubble_owner(bubble)
		# Where the shared placement stood it (its lean and lift), without the bob.
		var rect := bubble.plane_rect(true)
		rect.position += Vector2(bubble.lean, -bubble.lift * rise)
		var climb := 0.0
		for _pass in range(4):
			var moved := false
			var after := _mark_climb(rect, climb, own, rise)
			if after > climb:
				climb = after
				moved = true
			for index in range(_scenery_placed_count):
				var raised := Rect2(rect.position - Vector2(0, climb * rise), rect.size)
				if raised.intersects(_scenery_placed[index]):
					climb += (raised.end.y - _scenery_placed[index].position.y) / rise + BUBBLE_CLEARANCE
					moved = true
			if not moved: break
		climb = ceilf(climb * 100.0) / 100.0
		_scenery_placed[_scenery_placed_count] = Rect2(rect.position - Vector2(0, climb * rise), rect.size)
		_scenery_placed_count += 1
		scenery_backstop = maxf(scenery_backstop, climb)
		if climb > 0.0: bubble.set_lift(bubble.lift + climb)

## The selector a bubble names, or "" for any other bubble.
func _bubble_owner(bubble: LabelBubble) -> String:
	for id: String in _journey_switches:
		if _journey_switches[id].bubble == bubble: return id
	return ""

## What a bubble must not cover, on the journey view plane (metres, y down),
## with the control each belongs to: every valve (its
## own bubble may stand over it), every lever's knob and every pad.
func _mark_scenery() -> void:
	_scenery_mark_count = 0
	for id: String in _wheels:
		var hub := LabelBubble.plane_point((_wheels[id].wheel as Node3D).global_position)
		var reach := Vector2(VALVE_MARK_REACH, VALVE_MARK_REACH * LabelBubble.screen_up().y)
		_add_mark(Rect2(hub - reach, reach * 2.0), id)
	for id: String in _physical_levers:
		# Where the knob rests at the shown value, not where its throw has got to.
		var knob := LabelBubble.plane_point((_physical_levers[id] as Node3D).get_parent().global_transform * _lever_rest(id) * Vector3(0, 0.4, 0))
		_add_mark(Rect2(knob - Vector2.ONE * 0.09, Vector2.ONE * 0.18), id)
	for id: String in _physical_pads:
		var pad := _physical_pads[id] as MeshInstance3D
		var radius: float = (pad.mesh as TorusMesh).outer_radius if pad.mesh is TorusMesh else 0.2
		# A pad sinks while held; its mark is where its rim stands free.
		var at := LabelBubble.plane_point(pad_pieces[id].rest_rim() if pad_pieces.has(id) else pad.global_position)
		_add_mark(Rect2(at - Vector2(radius, radius * 0.8), Vector2(radius * 2.0, radius * 1.6)), "")

func _add_mark(mark: Rect2, owner: String) -> void:
	if _scenery_marks.size() <= _scenery_mark_count:
		_scenery_marks.resize(_scenery_mark_count + 8)
		_scenery_owners.resize(_scenery_mark_count + 8)
	_scenery_marks[_scenery_mark_count] = mark
	_scenery_owners[_scenery_mark_count] = owner
	_scenery_mark_count += 1

## Only the aqueduct ever stands over another floor. Fade it while it hides a
## spirit from the camera; the stepped tiers rise away from the camera and
## never hide anyone, so they never fade.
func _should_cutaway(raised: Node3D, state: Dictionary) -> bool:
	if not raised.has_meta("tide_occluder"): return false
	var players: Array = state.players.values() if _completion_view else [state.players[_active_player]]
	for player: Dictionary in players:
		if _hidden_under(raised, player): return true
	return false

static func _hidden_under(raised: Node3D, player: Dictionary) -> bool:
	var r: Array = raised.get_meta("bounds")
	var floor := Rect2(Vector2(float(r[0]), float(r[1])) / 100.0, Vector2(float(r[2] - r[0]), float(r[3] - r[1])) / 100.0).grow(0.12)
	var top := raised.position.y
	for lift: float in [0.1, 0.5, 0.95]:
		var y := float(player.height) / 100.0 + lift
		if y >= top: continue
		# Follow the view ray from this point of the spirit up to the floor's height.
		var rise := top - y
		if floor.has_point(Vector2(float(player.x) / 100.0 + rise * 3.0 / 13.0, float(player.z) / 100.0 + rise * 10.0 / 13.0)): return true
	return false

func _camera_center() -> Vector3:
	var target := super._camera_center()
	if not _completion_view and actors.has(_camera_slot(_active_player)):
		var at := _focus_point()
		target.x = clampf(at.x, CAMERA_X.x, CAMERA_X.y)
		target.z = clampf(at.z, CAMERA_Z.x, CAMERA_Z.y)
	return target
