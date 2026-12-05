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
const Motion = preload("res://presentation/kit/motion.gd")
const HopRow = preload("res://presentation/kit/hop_row.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const PUNT := "res://assets/models/punt.glb"
## How far a raised ramp stands up (radians), and how fast it swings (radians a second).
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
## sill under the floor's top (over half tide, so its water falls at half) and its lintel over it; how far off the floor's face it stands; its
## sheave's radius; and how far out of the gate's line the chain drops to the plank's eye.
const SLUICE_LIFT := 0.42
const SLUICE_WIDTH := 0.28
const SLUICE_SILL := -0.12
const SLUICE_TOP := 0.80
const SLUICE_OFF := 0.06
const SLUICE_SHEAVE := 0.06
const SLUICE_EYE_Z := 0.07
## A deck's chain eye (_deck_eye): how far in from the deck's end it sits (m), and its size.
const DECK_EYE_IN := 0.28
const DECK_EYE_SIZE := 1.5
const STONE := Parts.STONE
const STONE_DARK := Color("7d6d58")
const TIMBER := Parts.TIMBER
const PILE := Parts.TIMBER_DARK
const SAND := Color("e3cf9f")
const BRASS := Parts.BRASS
const COPING := Color("dccaa4")
## The aqueduct's water channel: its width, its curbs' height, its water.
const CHANNEL_WIDTH := 0.16
const CHANNEL_CURB := 0.03
const CHANNEL_WATER := Color(0.42, 0.68, 0.76, 0.9)
const ROPE := Color("d1b98c")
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
## Winches tied to what they haul: [{piece (the lever), eye (Node3D)}]; each frame the chain follows its eye.
var _ties: Array = []
## A sluice a winch hauls (_build_sluice): {lever id: {plank, rest (its y), water}}.
var _sluices: Dictionary = {}
## The stage view the winches are tied from, once the walls they keep clear of stand (_build_water_scenery).
var _tie_view: Dictionary = {}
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
	_ramp_on.clear()
	_whole_decks.clear()
	_ties.clear()
	_sluices.clear()
	_tie_view = {}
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
	_build_spout()
	await _build_step()
	_build_foreshore()
	await _build_step()
	_build_ramps()
	await _build_step()
	_build_lamplight()
	# The winches chain to what they haul once every wall stands, so a chain keeps clear of them.
	_tie_winches(_tie_view)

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
## towpath stones or a punt, over the whole crossing. The long edges glow while
## the crossing is open, in gold where the tide opens it.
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
			# The shared hop row (kit/hop_row.gd): stones close enough to hop, each its own width
			# and tone, seeded from the deck's place. Neighbouring stones, the end ones and the
			# terraces never overlap: their tops share one height.
			var row := HopRow.plan(length, lane, HopPath.seed_of(route.rect_cm), 36, true)
			# Each stone is one column from its top down under the channel's bed,
			# built once at the length that holds for every level and every height
			# it stands at (water_world.stone_drop: its open height, STONE_TALL
			# over it left high, its foot always STONE_FOOT under the bed): the
			# water only covers more or less of it, and it only moves whole.
			var column := stone_drop(route)
			for stone: Dictionary in row:
				var radius := float(stone.width) * 0.5
				var along := float(stone.along) - length * 0.5
				var at := Vector3(along, -column * 0.5, 0.0) if across_x else Vector3(0.0, -column * 0.5, along)
				var stone_node := cylinder(radius, column, HopRow.tint(STONE, stone).darkened(0.02), at, deck)
				stone_node.name = "SteppingStone"
				# A pip hops from this stone to the next (kit/stone_hops.gd).
				StoneHops.mark(stone_node, "stone", radius)
				cylinder(radius * 0.8, 0.012, HopRow.tint(STONE, stone).lightened(0.10), Vector3(at.x, 0.002, at.z), deck)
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
	var tide := not _tide_marks(_gate_for(id).get("when", {})).is_empty()
	# Stepping stones stand in the channel with no edge to light: a strip across the water
	# would hang in the air over the sunk stones.
	for side in ([] if kind == "stones" else [-1, 1]):
		var trim := box(Vector3(width, 0.025, 0.035) if across_x else Vector3(0.035, 0.025, depth), GOLD if tide else LIGHT_COLOR, Vector3(0, 0.015, side * (depth / 2.0 - 0.025)) if across_x else Vector3(side * (width / 2.0 - 0.025), 0.015, 0), deck)
		trim.name = "OpenEdge"
		_glow(trim, GOLD if tide else LIGHT_COLOR, 0.9 if tide else 0.65)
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
	var post := Props.build({"kind": "lamp_post", "size": size}, terrain, 0.0, false)
	post.remove_meta("dressing_kind")
	post.position = at
	var glass := post.find_child("LampGlass", false, false) as MeshInstance3D
	glass.name = lamp_name
	return glass

# --- Gate links: crests and the catwalks' slack marks ---

func _build_gate_links(view: Dictionary) -> void:
	_skip_water_links()
	# A ramp's winch is joined to its ramp by the drum's own rope (_build_ramps): no pipe, no tag.
	var ramps := _ramp_routes()
	for ramp_id: String in ramps: pair_tags.skip(str(ramps[ramp_id][0]), ramp_id)
	# A winch chained to the deck it hauls (_tie_winches) needs no pipe or tag either.
	var tied := _tie_targets(view)
	for lever_id: String in tied: pair_tags.skip(lever_id, str(tied[lever_id]))
	for gate: Dictionary in view.get("gates", []):
		var route: Dictionary = {}
		for candidate: Dictionary in view.bridges + view.get("stairs", []):
			if candidate.id == gate.route_id: route = candidate
		if route.is_empty(): continue
		var when: Dictionary = gate.get("when", {})
		var references := PairTags.predicate_references(when)
		# A crossing over the water needs no tag from the tide's wheel: the water itself shows
		# when the tide opens it (stones above it, a jetty floated up, the sand bar dry). Only a
		# step off a floor that no water reaches shares the wheel's letter.
		if not (_is_stub(route) and waters.body_of(route.rect_cm).is_empty()): pair_tags.skip("tide", str(route.id))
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
			pair_tags.skip("", str(route.id))
			continue
		# The sea gate out waits on the key from the mill: a large key sign over
		# the gate, facing the chamber and the gate in.
		if str(route.id) == "sea-gate-out" and "sea-key" in references: _key_sign(route)
	_tie_view = view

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
## the route barriers and the crossings' glowing deck edges.
func _pair_keep_clear() -> Array:
	var found: Array = super._pair_keep_clear()
	var marks: Array = _slack_marks.duplicate()
	for entry: Dictionary in _post_marks.values(): marks.append_array(entry.bands)
	for planks: Array in _dry_marks.values(): marks.append_array(planks)
	for mark: Node3D in marks: found.append({"centre": Vector2(mark.position.x, mark.position.z), "radius": 0.16, "y": mark.position.y, "what": str(mark.name)})
	found.append_array(_deck_edge_strips())
	return found

## The two glowing edges each crossing's deck lays (_lay_deck "OpenEdge"), as
## things to keep clear of: where they meet a floor, a tile beside them would
## lie under them.
func _deck_edge_strips() -> Array:
	var found: Array = []
	for route: Dictionary in current_level.get("bridges", []):
		if not _decks.has(str(route.id)) or str(_decks_data().get(str(route.id), "timber")) == "stones": continue
		# As _lay_deck lays them: the drawn width, over the open span.
		var r := drawn_rect(route)
		var across_x := WalkReach.run_axis(route, WalkReach.walkable(current_level)) == 0
		var span := open_span(route)
		var width := (float(span[1]) - float(span[0])) / 100.0 if across_x else float(r[2] - r[0]) / 100.0
		var depth := float(r[3] - r[1]) / 100.0 if across_x else (float(span[1]) - float(span[0])) / 100.0
		var centre := Vector2((float(span[0]) + float(span[1])) * 0.005, float(r[1] + r[3]) * 0.005) if across_x else Vector2(float(r[0] + r[2]) * 0.005, (float(span[0]) + float(span[1])) * 0.005)
		var half := Vector2(width * 0.5, 0.0175) if across_x else Vector2(0.0175, depth * 0.5)
		for side in [-1, 1]:
			var at := centre + (Vector2(0, side * (depth / 2.0 - 0.025)) if across_x else Vector2(side * (width / 2.0 - 0.025), 0))
			found.append({"rect": Rect2(at - half, half * 2.0), "y": float(route.get("height_cm", 0)) / 100.0, "what": "the edge of " + str(route.id)})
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

# --- Winches tied to what they haul ---

## Every winch is joined to what it moves by its own chain (kit/pieces/lever.gd tie_to): a winch that
## works one crossing runs its chain to an iron eye on that crossing's deck (on the end stone of a row
## of stones), so the eye sinks and rises with it (_advance_ties, for a deck that sinks whole). A winch
## the dressing lists in "water_driven" moves water, not a deck: it hauls the plank of a sluice gate
## built by it, in its own floor's edge (_build_sluice), and the water does the rest. A deck's
## chain leaves the winch's floor through the crossing's own mouth (where no wall stands) over a small
## iron roller on the lip (_chain_lip), and its eye sits on the deck just past that lip, so a deck let
## down below the lip hangs on its chain over the edge, never through the stone. The winch turns to
## face where its chain goes. Zero per-level code.
func _tie_winches(view: Dictionary) -> void:
	var tied := _tie_targets(view)
	for lever: Dictionary in view.get("levers", []):
		var id := str(lever.id)
		var piece: RefCounted = _lever_pieces.get(id)
		if piece == null or piece.style != "winch": continue
		var eye: Node3D = null
		var lip := Vector3.INF
		if id in dressing.get("water_driven", []):
			var sluice := _build_sluice(lever, piece)
			if sluice.is_empty(): continue
			eye = sluice.eye
			lip = sluice.lip
		elif tied.has(id):
			lip = _chain_lip(lever, _route(str(tied[id])))
			eye = _deck_eye(_decks[tied[id]], piece.root.global_position if lip == Vector3.INF else lip)
		if eye == null: continue
		var facing: Vector3 = (eye.global_position if lip == Vector3.INF else lip) - piece.root.global_position
		piece.root.rotation.y = atan2(facing.x, facing.z)
		var tie := {"piece": piece, "eye": eye, "lip": lip}
		# A deck that sinks whole lays its parts lower, not its node: the eye goes down with them.
		var deck_piece: RefCounted = crossing_pieces.get(str(tied.get(id, "")))
		if deck_piece != null and deck_piece.sinks_whole(): tie.merge({"deck": deck_piece, "rest": eye.position.y})
		_ties.append(tie)
		piece.tie_to(piece.root.get_parent().to_local(eye.global_position), piece.root.get_parent().to_local(lip) if lip != Vector3.INF else Vector3.INF)

## Where a winch's chain leaves its own floor for `route`: on the floor's drawn edge the crossing meets,
## inside the crossing's mouth, as near the winch as its run there clears every wall and parapet,
## just above the floor, with a small iron roller laid along that edge. INF when the crossing does
## not meet the winch's floor.
func _chain_lip(lever: Dictionary, route: Dictionary) -> Vector3:
	var rect: Array = []
	var drawn: Array = []
	for island: Dictionary in chapter_definition.get("islands", []):
		if str(island.id) != str(lever.get("surface_id", "")): continue
		rect = island.rect_cm
		# The floor is drawn past its walkable edge, up to the crossing's deck (kit/walk_reach.gd).
		drawn = WalkReach.rect(chapter_definition, island)
	var mouth: Array = route.get("rect_cm", [])
	if rect.is_empty() or mouth.is_empty(): return Vector3.INF
	var at := Vector2(float(lever.position_cm[0]), float(lever.position_cm[1]))
	var along := -1
	for axis in range(2):
		for side: int in [0, 2]:
			# The crossing's far side lies on this edge of the floor.
			if along >= 0 or absf(float(mouth[axis + 2 - side]) - float(rect[axis + side])) > 1.0: continue
			along = 1 - axis
			at[axis] = float(drawn[axis + side]) - (2.0 if side == 2 else -2.0)
	if along < 0: return Vector3.INF
	var height := float(lever.get("height_cm", 0)) / 100.0
	var low := maxf(float(mouth[along]), float(rect[along])) + 12.0
	var high := minf(float(mouth[along + 2]), float(rect[along + 2])) - 12.0
	var winch := Vector2(float(lever.position_cm[0]), float(lever.position_cm[1]))
	var spots: Array[float] = []
	for step in range(17): spots.append(lerpf(low, high, float(step) / 16.0))
	spots.sort_custom(func(a: float, b: float) -> bool: return absf(a - winch[along]) < absf(b - winch[along]))
	var walls := _wall_boxes(height + 0.03)
	at[along] = spots[0]
	for spot: float in spots:
		var tried := at
		tried[along] = spot
		if _run_clear(winch / 100.0, tried / 100.0, walls):
			at = tried
			break
	var lip := point([at.x, at.y]) + Vector3(0, height + 0.02, 0)
	var roller := Node3D.new()
	roller.name = "ChainRoller_" + str(lever.id)
	roller.position = lip
	# Laid along the edge, under the chain.
	roller.rotation.y = 0.0 if along == 0 else PI / 2.0
	terrain.add_child(roller)
	Parts.rod(0.016, 0.09, Parts.IRON, Vector3.ZERO, roller)
	return lip + Vector3(0, 0.016, 0)

## The plan boxes (xz, m, grown 4 cm) of the walls, parapets and fenders round the floors whose
## tops stand above `above` (m), which a chain must not run through.
func _wall_boxes(above: float) -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	for name: String in ["Parapets", "SeaWalls", "WalledCrossings"]:
		var root: Node = terrain.get_node_or_null(name)
		if root == null: continue
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.mesh == null: continue
			var box_at: AABB = mesh.global_transform * mesh.get_aabb()
			if box_at.end.y > above: boxes.append(Rect2(box_at.position.x, box_at.position.z, box_at.size.x, box_at.size.z).grow(0.04))
	return boxes

## Whether the straight plan run from `from` to `to` (m) misses every box.
static func _run_clear(from: Vector2, to: Vector2, boxes: Array[Rect2]) -> bool:
	for step in range(25):
		var at := from.lerp(to, float(step) / 24.0)
		for box_at: Rect2 in boxes:
			if box_at.has_point(at): return false
	return true

## The deck each winch that works exactly one crossing is chained to: {lever id: route id}.
func _tie_targets(view: Dictionary) -> Dictionary:
	var found := {}
	for lever: Dictionary in view.get("levers", []):
		var id := str(lever.id)
		var piece: RefCounted = _lever_pieces.get(id)
		if piece == null or piece.style != "winch" or id in dressing.get("water_driven", []): continue
		var routes: Array = []
		for gate: Dictionary in view.get("gates", []):
			if id in PairTags.predicate_references(gate.get("when", {})) and str(gate.route_id) not in routes: routes.append(str(gate.route_id))
		if routes.size() == 1 and _decks.has(routes[0]): found[id] = routes[0]
	return found

## An iron eye on `deck` at its edge nearest `toward` (global): on the nearest stone's top for a row
## of stones, else on the top of the deck's board at its laid outline's nearest point. A child of
## that stone or board's deck (of the board itself on a deck of boards), so it moves with it.
func _deck_eye(deck: Node3D, toward: Vector3) -> Node3D:
	var local := deck.to_local(toward)
	var at := Vector3.ZERO
	var stones := deck.find_children("SteppingStone*", "MeshInstance3D", false, false)
	if not stones.is_empty():
		var best: Node3D = null
		for stone: Node in stones:
			if best == null or Vector2((stone as Node3D).position.x - local.x, (stone as Node3D).position.z - local.z).length() < Vector2(best.position.x - local.x, best.position.z - local.z).length(): best = stone
		var radius := (best as MeshInstance3D).get_aabb().size.x * 0.5
		var out := Vector2(local.x - best.position.x, local.z - best.position.z).normalized() * radius * 0.7
		at = Vector3(best.position.x + out.x, 0.0, best.position.z + out.y)
	else:
		# The laid parts' own outline (a deck need not be centred on its node).
		var outline := AABB()
		var found := false
		for child: Node in deck.get_children():
			var mesh := child as MeshInstance3D
			if mesh == null or mesh.mesh == null: continue
			var box_at: AABB = mesh.transform * mesh.get_aabb()
			outline = box_at if not found else outline.merge(box_at)
			found = true
		# DECK_EYE_IN onto the deck, clear of the lip roller, so it shows from above.
		var inset := Vector3(minf(DECK_EYE_IN, outline.size.x * 0.5), 0.0, minf(DECK_EYE_IN, outline.size.z * 0.5))
		at = Vector3(clampf(local.x, outline.position.x + inset.x, outline.end.x - inset.x), 0.0, clampf(local.z, outline.position.z + inset.z, outline.end.z - inset.z))
		# On top of the board under it (the widest part there; rails and posts are thin), not in it,
		# and a child of that board, so it rides with it when the boards move on the deck.
		var widest := 0.0
		var board: MeshInstance3D = null
		for child: Node in deck.get_children():
			var mesh := child as MeshInstance3D
			if mesh == null or mesh.mesh == null: continue
			var box_at: AABB = mesh.transform * mesh.get_aabb()
			if at.x < box_at.position.x or at.x > box_at.end.x or at.z < box_at.position.z or at.z > box_at.end.z: continue
			if box_at.size.x * box_at.size.z > widest:
				widest = box_at.size.x * box_at.size.z
				at.y = box_at.end.y
				board = mesh
		if board != null:
			var facing := board.transform.basis.inverse() * Vector3(local.x - at.x, 0.0, local.z - at.z)
			return _eye(board.transform.affine_inverse() * at, board, Vector2(facing.x, facing.z), DECK_EYE_SIZE)
	return _eye(at, deck, Vector2(local.x - at.x, local.z - at.z), DECK_EYE_SIZE if stones.is_empty() else 1.0)

## An iron eye standing up on a plate at `at` (parent space), its ring turned to face `facing` (xz),
## `size` times the plain one.
func _eye(at: Vector3, parent: Node3D, facing: Vector2, size: float = 1.0) -> Node3D:
	var eye := Node3D.new()
	eye.name = "ChainEye"
	eye.position = at + Vector3(0, 0.045 * size, 0)
	eye.scale = Vector3.ONE * size
	parent.add_child(eye)
	box(Vector3(0.07, 0.012, 0.07), Parts.IRON, Vector3(0, -0.039, 0), eye)
	var ring_node := Parts.torus(0.03, 0.008, Parts.IRON, Vector3.ZERO, eye, 12, 5)
	# Stood on edge, its hole along the chain.
	ring_node.rotation = Vector3(PI / 2.0, atan2(facing.x, facing.y), 0)
	return eye

## A sluice gate at a water winch's foot, in its floor's edge straight in front of it, on the edge
## nearest it (the winch stands so that edge looks over the water and no crossing's mouth): two tall
## posts down the floor's face and a lintel with an iron sheave on top. The winch's chain runs up
## over the sheave and drops straight down to an eye on the plank, so a pull lifts the plank
## SLUICE_LIFT, and the water held behind it pours out under it into the water below while it is up
## (_advance_ties): a falling sheet down to the surface and a white boil where it meets it.
## Returns {eye, lip (the sheave's top, the chain's lip)}, empty when no gate fits.
func _build_sluice(lever: Dictionary, piece: RefCounted) -> Dictionary:
	var floor: Array = []
	for island: Dictionary in chapter_definition.get("islands", []):
		if str(island.id) == str(lever.get("surface_id", "")): floor = island.rect_cm
	if floor.is_empty(): return {}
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
			return {}
	var height := float(lever.get("height_cm", 0)) / 100.0
	var gate := Node3D.new()
	gate.name = "Sluice_" + str(lever.id)
	# Just off the floor's face, its plank facing out over the water (local +z is out).
	gate.position = point(spot) + Vector3(out.x * SLUICE_OFF, height, out.y * SLUICE_OFF)
	gate.rotation.y = atan2(out.x, out.y)
	terrain.add_child(gate)
	var plank := Parts.sluice_gate(SLUICE_WIDTH, Vector3(0, SLUICE_SILL, 0), gate, SLUICE_TOP - SLUICE_SILL)
	# The sheave on the lintel, turning across the gate between two iron cheeks; the chain leaves its
	# outer rim straight down over the plank's eye.
	var hub := Vector3(0, SLUICE_TOP + 0.045 + SLUICE_SHEAVE, SLUICE_EYE_Z - SLUICE_SHEAVE)
	var sheave := Parts.disc(SLUICE_SHEAVE, 0.03, Parts.IRON_LIGHT, hub, gate)
	sheave.name = "SluiceSheave"
	sheave.rotation.z = PI / 2.0
	for side: float in [-1.0, 1.0]:
		Parts.box(Vector3(0.012, SLUICE_SHEAVE + 0.05, 0.044), Parts.IRON, Vector3(side * 0.03, SLUICE_TOP + 0.045 + SLUICE_SHEAVE * 0.5, hub.z), gate)
	# Set on the plank's lip, clear of its faces.
	var eye := _eye(Vector3(0, 0.076, SLUICE_EYE_Z - 0.045), plank, Vector2(0, 1), 1.3)
	# The water held behind the plank: a sheet falling from the sill to the surface below, and its boil.
	var fall := Primitives.mesh_node(Primitives.box_mesh(Vector3(SLUICE_WIDTH - 0.12, 1.0, 0.03)), Primitives.fresh_material(Color(SPOUT, 0.8), 0.2), Vector3(0, SLUICE_SILL, 0.04), gate)
	fall.name = "SluiceWater"
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow(fall, SPOUT, 0.5)
	var boil := Parts.disc(0.22, 0.012, Color("eef7f4"), Vector3(0, 0, 0.20), gate)
	boil.name = "SluiceBoil"
	boil.scale = Vector3(1.0, 1.0, 0.7)
	boil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow(boil, Color("eef7f4"), 0.3)
	fall.visible = false
	boil.visible = false
	var sluice := {"plank": plank, "rest": plank.position.y, "fall": fall, "boil": boil, "piece": piece, "sill": gate.position.y + SLUICE_SILL, "level": NAN}
	_sluices[str(lever.id)] = sluice
	var below := Vector2(float(spot[0]), float(spot[1])) + out * 40.0
	var body := waters.body_of([below.x - 4, below.y - 4, below.x + 4, below.y + 4])
	if not body.is_empty(): waters.ride(body, func(level: float) -> void: sluice.level = level)
	return {"eye": eye, "lip": gate.to_global(hub + Vector3(0, SLUICE_SHEAVE * 0.71, SLUICE_SHEAVE * 0.71))}

## Each frame: every tied chain follows its eye, every sluice plank rides its winch.
func _advance_ties() -> void:
	for id: String in _sluices:
		var sluice: Dictionary = _sluices[id]
		var pulled: float = (sluice.piece as RefCounted).shown()
		(sluice.plank as Node3D).position.y = float(sluice.rest) + SLUICE_LIFT * smoothstep(0.0, 1.0, clampf(pulled, 0.0, 1.0))
		var fall: Node3D = sluice.fall
		var boil: Node3D = sluice.boil
		var level := float(sluice.level)
		var open := pulled > 0.35 and not is_nan(level)
		# The sheet falls from the sill to the surface, none while the surface stands over the sill.
		var drop := float(sluice.sill) - level
		fall.visible = open and drop > 0.03
		if fall.visible:
			fall.scale.y = drop
			fall.position.y = SLUICE_SILL - drop * 0.5
		boil.visible = open
		if open: boil.position.y = level - (float(sluice.sill) - SLUICE_SILL) + 0.01
	for tie: Dictionary in _ties:
		var piece: RefCounted = tie.piece
		var eye: Node3D = tie.eye
		var lip: Vector3 = tie.lip
		if tie.has("deck"): eye.position.y = float(tie.rest) - maxf((tie.deck as RefCounted).sag(), 0.0)
		if is_instance_valid(eye) and eye.is_inside_tree(): piece.tie_to(piece.root.get_parent().to_local(eye.global_position), piece.root.get_parent().to_local(lip) if lip != Vector3.INF else Vector3.INF)

# --- Water, chamber, sea gates, mouth lamps and spout ---

func _advance_water(delta: float) -> void:
	super._advance_water(delta)
	_swing_ramps(delta)
	_advance_ties()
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
		for band in range(_water_mark(value)):
			cylinder(0.05, 0.03, TEAL, at + Vector3(0, top - 0.24 - float(band) * 0.07, 0), terrain)
		_mouth_lamps[value] = _status_lamp(at + Vector3(0, foot, 0), MOUTH_LAMP, "MouthLamp_" + value)

## A box `run` long along x (or z when not `along_x`), `across` wide and `tall` high.
static func _along(along_x: bool, run: float, across: float, tall: float) -> Vector3:
	return Vector3(run, tall, across) if along_x else Vector3(across, tall, run)

## The spout: a pale ribbon of falling water from the aqueduct to the beach,
## with streaks running down it and a wet pool and splash ring where it lands,
## fed by the aqueduct's channel while the sluice runs.
func _build_spout() -> void:
	for drop: Dictionary in current_level.get("drops", []):
		var r: Array = drop.rect_cm
		var top := _surface_height(str(drop.surface_id))
		var bottom := float(drop.get("height_cm", 0)) / 100.0
		_spout = Node3D.new()
		_spout.name = "SpoutWater"
		_spout.position = point([(r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5])
		terrain.add_child(_spout)
		var width := float(r[2] - r[0]) / 100.0 - 0.08
		var fall := Primitives.mesh_node(Primitives.box_mesh(Vector3(width, top - bottom + 0.06, 0.10)), Primitives.fresh_material(Color(SPOUT, 0.80), 0.2), Vector3(0, (top + bottom) * 0.5 + 0.03, 0.04), _spout)
		fall.name = "SpoutRibbon"
		fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glow(fall, SPOUT, 0.6)
		var core := Primitives.mesh_node(Primitives.box_mesh(Vector3(width * 0.55, top - bottom, 0.14)), Primitives.fresh_material(Color(1, 1, 1, 0.55), 0.2), Vector3(0, (top + bottom) * 0.5, 0.04), _spout)
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glow(core, Color("eaf8fa"), 0.5)
		# Streaks run down the front of the falling water.
		for index in range(4):
			var streak := box(Vector3(0.03, 0.14, 0.012), CREAM, Vector3((float(index) - 1.5) * 0.08, top - 0.10, 0.10), _spout)
			streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_glow(streak, CREAM, 0.6)
			streak.set_meta("top", top - 0.08)
			streak.set_meta("span", top - bottom - 0.16)
			streak.set_meta("phase", float(index) * 0.27)
			streak.position.y = top - 0.08 - fmod(float(index) * 0.27, 1.0) * (top - bottom - 0.16)
			_spout_streaks.append(streak)
		# It lands in a wet pool on the beach, ringed where it splashes.
		var foam := cylinder(0.46, 0.012, CHANNEL_WATER, Vector3(0, bottom + 0.012, 0.10), _spout)
		foam.name = "SpoutPool"
		var splash := ring(0.52, Color("d7ecec"), Vector3(0, bottom + 0.03, 0.10), _spout)
		splash.scale.y = 0.5
		for index in range(5):
			var spray := sphere(0.05, Color("f4fbfb"), Vector3((float(index) - 2.0) * 0.12, bottom + 0.10 + 0.05 * float(index % 2), 0.40), _spout)
			spray.name = "SpoutSpray"
			_glow(spray, Color("f4fbfb"), 0.4)
		# The aqueduct carries its water in a stone channel down the middle of the feeder and
		# the span to the opening: the channel always, its water only while the sluice runs.
		var rill := Primitives.fresh_material(CHANNEL_WATER, 0.2)
		rill.render_priority = 1
		for island: Dictionary in chapter_definition.get("islands", []):
			if str(island.id) not in waters.water.get("piers", []): continue
			var a: Array = island.rect_cm
			var along_x: bool = int(a[2] - a[0]) >= int(a[3] - a[1])
			var from := Vector3(float(a[0]) / 100.0 + 0.04, top + 0.008, float(a[1] + a[3]) / 200.0) if along_x else Vector3(float(a[0] + a[2]) / 200.0, top + 0.008, float(a[1]) / 100.0 + 0.04)
			var to := Vector3(float(r[0]) / 100.0, top + 0.008, from.z) if along_x else Vector3(from.x, top + 0.008, float(a[3]) / 100.0 - 0.04)
			var run := absf(to.x - from.x) if along_x else absf(to.z - from.z)
			var middle := (from + to) * 0.5 - Vector3(0, 0.008, 0)
			box(_along(along_x, run, CHANNEL_WIDTH, 0.009), STONE_DARK, middle + Vector3(0, 0.0045, 0), terrain).name = "AqueductChannel"
			for side in [-1, 1]:
				var across: float = side * (CHANNEL_WIDTH + 0.04) * 0.5
				var curb_at := Vector3(0, CHANNEL_CURB * 0.5, across) if along_x else Vector3(across, CHANNEL_CURB * 0.5, 0)
				box(_along(along_x, run, 0.04, CHANNEL_CURB), COPING, middle + curb_at, terrain).name = "AqueductCurb"
			var flow := Primitives.mesh_node(Primitives.box_mesh(_along(along_x, run, CHANNEL_WIDTH - 0.01, 0.008)), rill, middle + Vector3(0, CHANNEL_CURB * 0.6, 0) - _spout.position, _spout)
			flow.name = "AqueductRill"
			flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for side in [-1, 1]:
			box(Vector3(float(r[2] - r[0]) / 100.0 - 0.014, 0.03, 0.03), COPING, Vector3(0, top + 0.02, side * float(r[3] - r[1]) / 200.0), _spout)
		_spout.set_meta("lever", str(drop.get("requires_lever", "")))
		_spout.visible = false
		# The lip only the second spirit may cross, at the access zone's edge.
		for zone: Dictionary in current_level.get("access_zones", []):
			if zone.surface_id != drop.surface_id: continue
			var z: Array = zone.rect_cm
			box(Vector3(0.05, 0.04, float(z[3] - z[1]) / 100.0 - 0.04), TEAL, Vector3(float(z[0]) / 100.0 - 0.03, top + 0.02, float(z[1] + z[3]) / 200.0), terrain).name = "SpoutLip"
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
		var frame_z := drum_z + DRUM_LENGTH * 0.5 + 0.05
		box(Vector3(0.34, 0.04, 0.16), TIMBER.darkened(0.3), Vector3(wheel.x, 0.02, frame_z) + hinge.position, terrain).name = "RampFrameFoot"
		box(Vector3(0.08, RAMP_AXLE + 0.08, 0.08), PILE, Vector3(wheel.x, (RAMP_AXLE + 0.08) * 0.5, frame_z) + hinge.position, terrain).name = "RampFrame"
		for lean in [-1, 1]:
			var brace := box(Vector3(0.05, 0.40, 0.05), PILE, Vector3(wheel.x + lean * 0.10, 0.20, frame_z) + hinge.position, terrain)
			brace.rotation.z = -lean * 0.45
			brace.name = "RampBrace"
		var rope := Primitives.mesh_node(Primitives.cached_box(Vector3(0.03, 0.03, 1.0)), Primitives.shared_material(ROPE.darkened(0.05)), hinge.position, terrain)
		rope.name = "RampRope"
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
		var was := float(hinge.get_meta("target"))
		hinge.set_meta("target", target)
		if not is_equal_approx(was, target):
			hinge.set_meta("from", hinge.rotation.z)
			hinge.set_meta("age", 0.0)
			if not immediate: note_big_change("ramp", absf(target - hinge.rotation.z) / RAMP_RATE)
		if immediate or reduced_motion:
			hinge.rotation.z = target
			_place_ramp_rope(hinge)

func _swing_ramps(delta: float) -> void:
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
		if str(spec.get("kind", "")) != "lamp_post" or not spec.has("bunting"): continue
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
	for hinge: Node3D in _sea_gates:
		# Open leaves swing in along the mouth, staying in the water.
		hinge.rotation.y = 0.0 if basin == "shut" else -float(hinge.get_meta("side")) * float(hinge.get_meta("outward")) * 1.35
		hinge.set_meta("open", basin != "shut")
	var pouring := false
	if is_instance_valid(_spout):
		_spout.visible = bool(levers.get(str(_spout.get_meta("lever")), false))
		pouring = _spout.visible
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
	for hinge: Node3D in _ramps.values():
		if is_instance_valid(hinge) and hinge.has_meta("rope"): keep.append_array([hinge.get_meta("rope"), hinge.get_meta("drum_node")])
	keep.append_array(_spout_streaks)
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
