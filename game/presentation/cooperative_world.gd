extends "res://presentation/light_world.gd"
## Physical chapter scenery reuses Lighthouse terrain, bridges, bells and spirits.
## All movement, ownership and gate decisions come from the simulation snapshot.
const CooperativeCatalog = preload("res://core/cooperative/stage_catalog.gd")
const CarriedHands = preload("res://core/physical/carried_items.gd")
const PushBall = preload("res://presentation/kit/push_ball.gd")
const Cutaway = preload("res://presentation/kit/cutaway.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const Navigation = preload("res://core/cooperative/navigation.gd")
const GoalBeacon = preload("res://presentation/kit/goal_beacon.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
## Pads, levers and selectors in their styles (content/dressing/piece_styles.gd).
const PadPiece = preload("res://presentation/kit/pieces/pad.gd")
const LeverPiece = preload("res://presentation/kit/pieces/lever.gd")
const SelectorPiece = preload("res://presentation/kit/pieces/selector.gd")
## The pulley post by a missing crossing, in its style (_hang_pulleys).
const PulleyPiece = preload("res://presentation/kit/pieces/pulley.gd")
const Sets = preload("res://content/space/sets.gd")
const FoldTable = preload("res://presentation/kit/pieces/fold_table.gd")
## The new pieces' looks (rules 20): decks, platforms, ladders and fog.
const NewPieces = preload("res://presentation/kit/new_pieces.gd")
const Drowning = preload("res://presentation/kit/drowning.gd")
const ClosingWarning = preload("res://presentation/kit/closing_warning.gd")
const FallsCurtain = preload("res://presentation/kit/pieces/falls_curtain.gd")
## The deck style that is a path behind a waterfall (kit/pieces/deck.gd).
const FALLS_PATH := "falls_path"
## The opening glance at the goal (glance_at_goal): this long easing there and
## looking, then this long easing back to the spirit.
const GLANCE_TO := 1.6
const GLANCE_BACK := 0.6
## The opening wide view of a stage (open_wide): this long easing out and looking, then this long easing back.
const WIDE_OUT := 2.8
const WIDE_BACK := 1.0
## The drift follow (follow_drift): the camera follows an item a current has
## set drifting for at most DRIFT_FOLLOW seconds (the one number to tune), or
## until it rests, then eases back to the spirit. It eases over at DRIFT_EASE
## and back at DRIFT_BACK_EASE for DRIFT_BACK seconds, before settling at the
## usual follow rate. An item is at rest once it has moved less than
## DRIFT_REST_SPEED (m/s) for DRIFT_REST_HOLD seconds, after DRIFT_START_GRACE
## seconds for the drift to get going.
const DRIFT_FOLLOW := 3.5
const DRIFT_EASE := 3.5
const DRIFT_BACK_EASE := 4.0
const DRIFT_BACK := 1.2
const DRIFT_REST_SPEED := 0.05
const DRIFT_REST_HOLD := 0.4
const DRIFT_START_GRACE := 0.3
## The simulation's event for an item a current set drifting ("item_drifted:<id>").
const DRIFT_EVENT := "item_drifted:"
var chapter_definition: Dictionary = {}
var _physical_pads: Dictionary = {}
## Cables and ropes laid on the floors this stage (_floor_cable).
var _floor_cables: Array = []
var _physical_levers: Dictionary = {}
## Lever and selector id -> its piece (kit/pieces/lever.gd, selector.gd);
## _physical_levers holds its anchor.
var _lever_pieces: Dictionary = {}
var _physical_balls: Dictionary = {}

## The drawn ball `id`, for a film to move ("placed", presentation/ending_player.gd).
func ball_node(id: String) -> Node3D:
	return _physical_balls.get(id)

var _weights: Dictionary = {}
## Crossing id -> its pulley post (kit/pieces/pulley.gd); its weight is in _weights.
var _pulleys: Dictionary = {}
## Crossings a gate link's cable or rope runs to this stage: the cable shows
## why they open, so they hang no pulley (_hangs_pulley).
var _cabled: Dictionary = {}
var _hatches: Dictionary = {}
var _upper_islands: Array[Node3D] = []
## Where the live spirit's turn ends (the open turns guide), or null.
var _goal_beacon: GoalBeacon
## Who the fog is open round: whoever speaks, and the lit goal (_present_celebration). GOAL_HEART: how far under its light the
## goal's own middle is (m).
var _heard := {}
var _goal_spot := {}
const GOAL_HEART := 1.7
var _glance_left := 0.0
var _glance_target := Vector3.ZERO
## The wide view being shown ({"at", "size"}), {} for none: it runs on the glance's clock.
var _wide_spot: Dictionary = {}
var _drift_id := ""
var _drift_longest := DRIFT_FOLLOW
var _drift_age := 0.0
var _drift_still := 0.0
var _drift_back_left := 0.0
var _drift_last: Variant = null
## Tests may stand in a descriptor; otherwise the chapter's own.
var descriptor_override: Dictionary = {}
## Ball id -> radius (m), for the barriers' lock rings (_build_barrier_extras).
var _ball_radii: Dictionary = {}
## Holder id -> {"node": the dotted ghost of the ball it waits for, "holder": the
## ball pad or cradle, "prop": the ball's id}: shown while the holder is empty (_build_ball_outlines).
var _ball_outlines: Dictionary = {}
## This stage's new pieces' looks (kit/new_pieces.gd), or null before a stage.
var new_pieces: RefCounted
## Where the stage's pips have been (kit/turn_paths.gd), for a fog cover that
## stays open where they walked; it outlives a stage's rebuilt pieces.
const TurnPaths = preload("res://presentation/kit/turn_paths.gd")
var turn_paths := TurnPaths.new()
## Spirit slot -> the floor the snapshot has it on, and [the deck that carried
## it, that deck's pose (new_pieces.gd pose_of)] as of the last frame it rode (kit/new_pieces.gd ride).
var _floors: Dictionary = {}
var _rode: Dictionary = {}
## The spirits whose roll a rocking deck set (_tilt_rider), by role.
var _rolled: Dictionary = {}
## How far inside a deck's edge (m) a pip that stepped off it waits (_carry).
const DECK_EDGE := 0.2
## A drowning or a fall, shown from the snapshot (kit/drowning.gd): the one
## every chapter world shows.
var drowning := Drowning.new(self)
## Two pips bonking (kit/pip_bonk.gd): the one every world shows (kit/pip_life.gd).
var pip_bonk: RefCounted:
	get: return pip_life.bonk
## A closing crossing's blinking fade (kit/closing_warning.gd): the one every
## chapter world shows.
var closing_warning := ClosingWarning.new(self)
## Stair id -> its root, for the stairs that shut once let go (_hold_stair).
var _stairs_that_shut: Dictionary = {}

func load_level(definition: Dictionary) -> void:
	chapter_definition = definition.duplicate(true)
	displayed_stage_id = ""
	var first := _opening_stage(chapter_definition.get("stages", []))
	if not first.is_empty(): await show_stage(first)

func show_stage(stage: Dictionary) -> void:
	var stage_id := str(stage.get("id", ""))
	if stage_id.is_empty() or stage_id == displayed_stage_id: return
	var view := CooperativeCatalog.stage_definition(chapter_definition, stage_id)
	if view.is_empty(): return
	NewPieces.drop_other_carts(view, chapter_definition.get("stages", []))
	displayed_stage_id = stage_id
	_completion_view = false
	drowning.forget()
	pip_bonk.forget()
	closing_warning.forget()
	_stairs_that_shut.clear()
	_goal_beacon = null
	_glance_left = 0.0
	_wide_spot = {}
	end_drift()
	_drift_back_left = 0.0
	_physical_pads.clear()
	pad_pieces.clear()
	_floor_cables.clear()
	_physical_levers.clear()
	_lever_pieces.clear()
	_hand_controls.clear()
	_hand_values.clear()
	_physical_balls.clear()
	_weights.clear()
	_pulleys.clear()
	_cabled.clear()
	_hatches.clear()
	_upper_islands.clear()
	_ball_radii.clear()
	_ball_outlines.clear()
	_clear_stage_marks()
	var cart_from := NewPieces.cart_before(chapter_definition.get("stages", []), chapter_definition.get("bridges", []), stage_id, new_pieces) if not reduced_motion else {}
	# These are presentation defaults for the shared Lighthouse builder.
	_configure_shared_view(view)
	_heard = {}
	_goal_spot = {}
	new_pieces = NewPieces.new(self, view)
	var physical_props: Array = view.get("props", []).duplicate(true)
	view["props"] = []
	var goal: Dictionary = view.goal.duplicate(true)
	# A ball home stage draws no goal of its own (the cradle is built below), unless it has a bell
	# beside the cradle ("bell": both pips stand on its plate), which is then the world's goal.
	if view.goal_policy.kind == "ball_home":
		if view.has("bell"): view["goal"] = view.bell.duplicate(true)
		else: view.erase("goal")
	await super.load_level(view)
	terrain.name = "CooperativeIslands"
	if is_instance_valid(_bell):
		_goal_piece.root.position.y = _surface_height(str(goal.surface_id))
		_court_light.position.y += _surface_height(str(goal.surface_id))
	await _build_step()
	for stair: Dictionary in view.get("stairs", []):
		var from := _model_from()
		_build_stair(stair)
		_model_note(str(stair.id), from)
		if _lets_go(stair, view): _hold_stair(str(stair.id), int(from[terrain]))
		await _build_step()
	for pad: Dictionary in view.get("pressure_pads", []):
		var from := _model_from()
		_build_physical_pad(pad, false)
		_model_note(str(pad.id), from)
		await _build_step()
	for pad: Dictionary in view.get("ball_pads", []):
		var from := _model_from()
		_build_physical_pad(pad, true)
		_model_note(str(pad.id), from)
		await _build_step()
	for lever: Dictionary in view.get("levers", []):
		var from := _model_from()
		_build_lever(lever)
		_model_note(str(lever.id), from)
		await _build_step()
	var lanterns: Dictionary = {}
	for lever: Dictionary in view.get("levers", []):
		if _piece_style("lever", str(lever.id)) == "lantern": lanterns[str(lever.id)] = _at(lever)
	new_pieces.build(lanterns)
	await new_pieces.build_track(chapter_definition)
	new_pieces.roll_in(cart_from)
	hang_letters(new_pieces.letter_posts())
	new_pieces.set_quality(graphics_quality())
	new_pieces.show_paths(turn_paths)
	for obstacle: Dictionary in view.get("obstacles", []):
		_build_obstacle(obstacle)
	await _build_step()
	for prop: Dictionary in physical_props:
		_physical_balls[prop.id] = PushBall.build(str(prop.id), float(prop.radius_cm) / 100.0, _at(prop), terrain)
	if view.has("handoff"):
		var mark: Dictionary = view.handoff
		ring(0.42, CREAM, _at(mark) + Vector3(0, 0.03, 0), terrain)
	if view.goal_policy.kind == "ball_home":
		var at := _at(goal)
		cylinder(0.4, 0.07, Color("6b8984"), at + Vector3(0, 0.035, 0), terrain)
		ring(0.32, GOLD, at + Vector3(0, 0.085, 0), terrain)
		for side in [-1, 1]: sphere(0.08, CREAM, at + Vector3(side * 0.34, 0.13, 0), terrain)
	_build_ball_outlines(view, goal, physical_props)
	for drop: Dictionary in view.get("drops", []):
		var rect: Array = drop.rect_cm
		var center := point([(rect[0] + rect[2]) * 0.5, (rect[1] + rect[3]) * 0.5])
		var height := _surface_height(str(drop.surface_id))
		var marked := _marks_drops()
		for side in ([-1, 1] if marked else []):
			box(Vector3(0.045, 0.04, float(rect[3] - rect[1]) / 100.0), TEAL, center + Vector3(side * float(rect[2] - rect[0]) / 200.0, height + 0.02, 0), terrain)
		# The hatch's rungs fold shut or open about the opening's middle (_set_hatch).
		var hatch := Node3D.new()
		hatch.position = center + Vector3(0, height, 0)
		terrain.add_child(hatch)
		for index in range(4):
			box(Vector3(float(rect[2] - rect[0]) / 100.0, 0.035, 0.035), CREAM, Vector3(0, 0, (float(index) - 1.5) * float(rect[3] - rect[1]) / 400.0), hatch)
		if str(drop.get("requires_lever", "")).is_empty(): hatch.visible = false
		else: _hatches[drop] = hatch
		if marked: ring(0.32, TEAL, center + Vector3(0, 0.025, 0), terrain)
		if not _dots_drops(): continue
		# Dashes inside the open shaft make its landing legible from above.
		for index in range(3): sphere(0.035, CREAM, center + Vector3(0, height * float(index + 1) / 4.0, 0), terrain)
	_tie_tables(view)
	_build_gate_links(view)
	await _hang_pulleys(view)
	_build_goal_beacon(view)
	# Gates, chains, zone edges and locks, before the marks, which keep clear
	# of them (_pair_keep_clear). A chapter whose world draws every closed
	# stair itself says so in its descriptor ("stair_gates": false).
	if not bool(_descriptor().get("stair_gates", true)):
		for stair: Dictionary in view.get("stairs", []): route_barriers.skip(str(stair.id), "the descriptor's stair_gates is false")
	for prop: Dictionary in physical_props: _ball_radii[str(prop.id)] = float(prop.radius_cm) / 100.0
	# The tags lay themselves out when first shown, after every world's own
	# building is done, clear of all of it (the ball's cradle included).
	var tag_view := view.duplicate()
	tag_view["goal"] = goal
	_build_stage_marks(view, tag_view)
	await _build_step()
	if _has_completion_garden(stage_id):
		garden = Node3D.new()
		garden.name = "HomeGarden"
		garden.scale = _completion_garden_scale_vector()
		garden.position = _garden_on_floor(_completion_garden_position(goal), garden.scale, goal)
		garden.set_meta("celebration_clear_point", Vector2(_at(goal).x, _at(goal).z))
		terrain.add_child(garden)
		_completion_bed()
		goal_ring = null
		_create_garden()
	if is_instance_valid(camera_exploration): camera_exploration.maximum_pan = Vector2(1.2, 0.4)

## The bed the completion garden grows in: the round stone planter, or, where
## the garden is stretched long and shallow (its stones would be squashed
## flat), the kit's boxed bed of that size.
func _completion_bed() -> void:
	var stretch := _completion_garden_scale_vector()
	if stretch.x > stretch.z * 1.5:
		var unstretched := Node3D.new()
		unstretched.scale = Vector3.ONE / garden.scale
		garden.add_child(unstretched)
		Props.planter_box(unstretched, Vector3.ZERO, 2.9 * garden.scale.x, 2.9 * garden.scale.z, 0.07)
		return
	# A warm planted bed in dressed chapters; the plain look keeps its slate disc.
	SocketKit.planter(garden, 1.45, 1.30, 0.0375,
		Color("a5845f") if not dressing.is_empty() else Color("617769"), Color("6b5240") if not dressing.is_empty() else Color("435b50"))

## This chapter's descriptor (content/chapters/index.gd), or the test's.
func _descriptor() -> Dictionary:
	return descriptor_override if not descriptor_override.is_empty() else ChapterIndex.data(_chapter_key())

## A piece's style, its descriptor's pin first (content/dressing/piece_styles.gd).
func _piece_style(slot: String, id: String) -> String:
	return PieceStyles.style(slot, id, _descriptor(), dressing)

## Marks where each turn of the stage ends (kit/goal_beacon.gd), built hidden:
## the screen shows it in live play. Every open turns chapter gets it as a
## late guide.
func _build_goal_beacon(view: Dictionary) -> void:
	if not OpenTurns.pinned(chapter_definition): return
	var spots: Dictionary = {}
	for role: String in ["a", "b"]:
		var slot := str(view.first_player_slot) if role == "a" else ("p0" if str(view.first_player_slot) == "p1" else "p1")
		spots[role] = GoalBeacon.spots_of(view, role).map(func(entity: Dictionary) -> Dictionary:
			var spot := {"at": _at(entity), "surface": str(entity.get("surface_id", "")), "slot": str(entity.get("owner_slot", slot))}
			# On a pad the beacon's ring breathes on the pad's board, inside its
			# outline; a seat on the pad leaves it no room, and the pad and seat mark it.
			if _is_pad(view, entity):
				spot["inside"] = PadPiece.rim_inside(_piece_style("pad", str(entity.id)), float(entity.radius_cm) / 100.0)
				if _seated(str(entity.id)): spot["ring"] = false
			# At the goal it lies on the floor round the goal's disc, which the
			# plate fills (kit/pieces/goal.gd).
			elif role == "b" and _goal_piece != null:
				var goal_radius := float(entity.radius_cm) / 100.0
				spot["around"] = GoalPiece.outer_radius(_goal_piece.style, goal_radius)
				if _goal_piece.style != "planter": spot["around_half"] = GoalPiece.base_extent(goal_radius, _goal_piece.style)
			return spot)
	_goal_beacon = GoalBeacon.new()
	terrain.add_child(_goal_beacon)
	_goal_beacon.build(spots, {"p0": GOLD, "p1": TEAL})
	_goal_beacon.set_reduced_motion(reduced_motion)

## The screen shows the beacon only while a live turn plays; the open turns
## guide never shows in a hard run.
func set_goal_beacon_live(on: bool, hard: bool = false) -> void:
	if is_instance_valid(_goal_beacon): _goal_beacon.set_live(on and not hard)

## Starts the turn's opening glance when the goal is off screen: the follow
## camera eases to the nearest end spot, looks, and eases back, on this
## world's clock (glancing()). The guide is still hidden then, so the spot is
## the beacon's own (glance_point), not a shown one. Returns its length in
## seconds, or 0 when there is nothing to glance at, the camera does not
## follow, or motion is reduced.
func glance_at_goal() -> float:
	if reduced_motion or not _uses_scrolling_camera() or not is_instance_valid(_goal_beacon) or not is_instance_valid(camera) or not actors.has(_active_player): return 0.0
	if _goal_beacon.on_screen(camera): return 0.0
	_glance_target = to_local(_goal_beacon.glance_point(actors[_active_player].global_position))
	_glance_left = GLANCE_TO + GLANCE_BACK
	return _glance_left

## A stage's very first turn opens on the whole stage: the dressing's "opening": {stage id: {"at": [x, z] cm, "y" cm,
## "size": metres of view height}}. The view eases out to it, looks, and eases back to the spirit, on the glance's clock and
## ended by whatever ends a glance. Returns its seconds, 0 for a stage without one.
func open_wide() -> float:
	var spot: Dictionary = dressing.get("opening", {}).get(displayed_stage_id, {})
	if spot.is_empty() or reduced_motion or not _uses_scrolling_camera() or not is_instance_valid(camera): return 0.0
	_wide_spot = {"at": Vector3(float(spot.at[0]), float(spot.get("y", 0)), float(spot.at[1])) / 100.0, "size": float(spot.size)}
	_glance_left = WIDE_OUT + WIDE_BACK
	return _glance_left

func glancing() -> bool:
	return _glance_left > 0.0

func end_glance() -> void:
	_glance_left = 0.0
	_wide_spot = {}

## The goal while the opening glance looks at it, the drifting item while it
## is followed, else the live spirit.
func _focus_point() -> Vector3:
	if _glance_left > GLANCE_BACK and _wide_spot.is_empty(): return _glance_target
	if not _drift_id.is_empty():
		var at: Variant = _drift_point(_drift_id)
		if at is Vector3: return at
	return super._focus_point()

## Where item `id` is now in this world's space (its drawn body), or null when
## it has no body to follow or none is shown. A world with items overrides it.
func _drift_point(_id: String) -> Variant:
	return null

## A current has set item `id` drifting: the camera follows it (eased over;
## Reduce motion cuts to it, as the follow camera cuts to the spirit) until it
## rests, DRIFT_FOLLOW passes, or end_drift (any input from the player), then
## eases back. Returns whether it started: not over a finished stage, not
## while the opening glance runs, only where the camera follows and the item
## has a body shown. `longest`: seconds it may take, for what is known to stop (a cart on its way).
func follow_drift(id: String, longest: float = DRIFT_FOLLOW) -> bool:
	if _completion_view or _glance_left > 0.0 or not _uses_scrolling_camera() or not is_instance_valid(camera): return false
	var at: Variant = _drift_point(id)
	if not at is Vector3: return false
	_drift_id = id
	_drift_longest = longest
	_drift_age = 0.0
	_drift_still = 0.0
	_drift_last = at
	return true

## The item being followed ("" when none).
func drift_following() -> String:
	return _drift_id

func drifting() -> bool:
	return not _drift_id.is_empty()

## The empty holders' ball outlines pulse gently, as an item pedestal's do.
func _advance_ambient(delta: float) -> void:
	super._advance_ambient(delta)
	for id: String in _ball_outlines:
		var node: Node3D = _ball_outlines[id].node
		if node.visible: SocketKit.pulse(node, time, reduced_motion)

## Hands the camera back to the spirit (it eases back at DRIFT_BACK_EASE).
func end_drift() -> void:
	if _drift_id.is_empty(): return
	_drift_id = ""
	_drift_last = null
	_drift_back_left = DRIFT_BACK

## One rendered frame of the follow: runs out at DRIFT_FOLLOW, or once the item
## rests, is gone, or the stage changed under it.
func _advance_drift(delta: float) -> void:
	_drift_back_left = maxf(_drift_back_left - delta, 0.0)
	if _drift_id.is_empty(): return
	var at: Variant = _drift_point(_drift_id)
	if not at is Vector3 or _completion_view:
		end_drift()
		return
	_drift_age += delta
	if delta > 0.0 and _drift_last is Vector3:
		if (at as Vector3).distance_to(_drift_last) / delta < DRIFT_REST_SPEED: _drift_still += delta
		else: _drift_still = 0.0
	_drift_last = at
	if _drift_age >= _drift_longest or (_drift_age >= DRIFT_START_GRACE and _drift_still >= DRIFT_REST_HOLD): end_drift()

## The beacon shows and hides with play and changes nothing, so it never folds.
func _piece_models() -> Dictionary:
	return new_pieces.models() if new_pieces != null else {}

## A fixed ladder's rails and rungs fold, yet a link counts them with the parts that move: it plugs into them last.
func link_models() -> Dictionary:
	var found := super.link_models()
	if new_pieces == null: return found
	for id: String in new_pieces.fixed_ladders():
		if found.has(id): found[id].moving = found[id].nodes
	return found

## A lever's or selector's line leaves its piece's pull part.
func _pull_piece(id: String) -> Variant:
	return _lever_pieces[id] if _lever_pieces.has(id) else super._pull_piece(id)

func _static_keep() -> Array:
	var keep := super._static_keep()
	if is_instance_valid(_goal_beacon): keep.append(_goal_beacon)
	# The parts of a piece that move, light or change stay whole; the rest folds.
	for piece: RefCounted in _lever_pieces.values(): keep.append_array(piece.moving_parts())
	for piece: RefCounted in _pulleys.values(): keep.append_array(piece.moving_parts())
	if new_pieces != null: keep.append_array(new_pieces.moving_nodes())
	keep.append_array(drowning.moving_nodes())
	return keep

func _configure_shared_view(view: Dictionary) -> void:
	view["optics"] = {"emitters": [], "receivers": []}
	view["controls"] = []

func _completion_garden_position(goal: Dictionary) -> Vector3:
	return _at(goal) + Vector3(0, 0, -0.7)

func _completion_garden_scale() -> float:
	return 0.85

func _completion_garden_scale_vector() -> Vector3:
	return Vector3.ONE * _completion_garden_scale()

## The completion garden's bed is a disc 1.45 m out at scale 1, so its centre
## stays that far (times its scale) inside the floor under its goal. A spot
## that would hang past the floor's edge is pulled in to it, for any level.
func _garden_on_floor(at: Vector3, scale: Vector3, goal: Dictionary) -> Vector3:
	var goal_at := _at(goal)
	for island: Dictionary in current_level.get("islands", []):
		var r: Array = drawn_rect(island)
		var low_x := float(r[0]) / 100.0
		var low_z := float(r[1]) / 100.0
		var high_x := float(r[2]) / 100.0
		var high_z := float(r[3]) / 100.0
		if goal_at.x < low_x or goal_at.x > high_x or goal_at.z < low_z or goal_at.z > high_z: continue
		var half_x := 1.45 * scale.x
		var half_z := 1.45 * scale.z
		return Vector3(_fit_between(at.x, low_x + half_x, high_x - half_x), at.y, _fit_between(at.z, low_z + half_z, high_z - half_z))
	return at

func _fit_between(value: float, low: float, high: float) -> float:
	return (low + high) * 0.5 if low > high else clampf(value, low, high)

func _has_completion_garden(stage_id: String) -> bool:
	return stage_id in ["down-and-around", "bring-it-home"]

func _uses_lower_cutaway() -> bool:
	return displayed_stage_id == "down-and-around"

## Every physical chapter scrolls with the follow camera (island_world's; in
## the Lighthouse's fit-all frame the spirits were tiny).
func _uses_scrolling_camera() -> bool:
	return true

## The physical chapters scroll their camera's centre between x -3.2 and 12,
## on the z axis; a level whose follow data follows across and in depth
## ("axes": "xz") keeps inside its own floors.
func _follow_limits() -> Array[Vector2]:
	if str(_follow_data().get("axes", "x")) == "xz": return _floors_follow_limits()
	return [Vector2(-3.2, 0.0), Vector2(12.0, 0.0)]

func _shore(island: Dictionary, color: Color) -> void:
	var original := terrain
	var raised := Node3D.new()
	raised.position.y = float(island.get("height_cm", 0)) / 100.0
	original.add_child(raised)
	_surface_nodes[str(island.id)] = raised
	if raised.position.y > 0.5: _upper_islands.append(raised)
	terrain = raised
	var hole: Dictionary = {}
	for drop: Dictionary in current_level.get("drops", []):
		if drop.surface_id == island.id: hole = drop
	if hole.is_empty():
		super._shore(island, color)
	else:
		# The floor drawn round an actual opening, one shape, its trims along
		# the opening's edges; its rock under the walkable pieces round it. No
		# dark decal.
		var shape: Array = []
		for piece: Array in drawn_pieces(island): shape.append_array(WalkReach.minus(piece, hole.rect_cm))
		super._shore(island.merged({"drawn_shape": shape, "rocks_cm": WalkReach.minus(island.rect_cm, hole.rect_cm)}, true), color)
	terrain = original
	raised.set_meta("bounds", island.rect_cm.duplicate())
	_surface_built(island, raised)

## How long a hatch takes to fold open or shut (s).
const HATCH_TIME := 0.3

## Folds the hatch's rungs open (`open`) or shut, or sets them at once when `still`.
func _set_hatch(hatch: Node3D, open: bool, still: bool) -> void:
	if hatch.has_meta("open") and bool(hatch.get_meta("open")) == open: return
	hatch.set_meta("open", open)
	if hatch.has_meta("fold") and (hatch.get_meta("fold") as Tween).is_valid(): (hatch.get_meta("fold") as Tween).kill()
	if still or not hatch.is_inside_tree():
		hatch.scale.z = 1.0
		hatch.visible = not open
		return
	hatch.visible = true
	var fold := hatch.create_tween()
	hatch.set_meta("fold", fold)
	fold.tween_property(hatch, "scale:z", 0.02 if open else 1.0, HATCH_TIME).from(hatch.scale.z).set_trans(Tween.TRANS_SINE)
	if open: fold.tween_callback(func() -> void: hatch.visible = false)

func _surface_built(_island: Dictionary, _surface: Node3D) -> void:
	pass

## Floors are held to build their markers and pieces on (_surface_nodes) and
## never move; only a raised floor fades (_upper_islands, the cutaway). Every
## other floor's plain pieces fold with the scenery around them.
func _still_held() -> Array:
	return super._still_held() + _surface_nodes.values().filter(func(surface: Variant) -> bool: return is_instance_valid(surface) and surface not in _upper_islands)

## Physical chapters celebrate a completed stage in present(), not the
## Lighthouse objective. The thick fog opens round a goal as it lights.
func _present_celebration(_immediate: bool) -> void:
	if _goal_piece == null or _goal_piece.is_lit() != _goal_spot.is_empty(): return
	_goal_spot = {"goal": _goal_piece.light.global_position + Vector3.DOWN * GOAL_HEART} if _goal_piece.is_lit() else {}
	open_fog_round(_heard)

func _chapter_key() -> String:
	return "%s@%d" % [str(chapter_definition.get("id", "")), int(chapter_definition.get("version", 1))]

func _dressing_stage_id() -> String:
	return displayed_stage_id

func _surface_base(surface_id: String) -> float:
	return _surface_height(surface_id)

func _set_cutaway(node: Node, faded: bool) -> void:
	# Recurses through this method so leaves can extend each mesh (glass).
	if Cutaway.hides(node, faded): return
	if node is MeshInstance3D and node.material_override is StandardMaterial3D:
		if not Cutaway.fade_mesh(node, faded): return
	for child: Node in node.get_children(): _set_cutaway(child, faded)

func _build_obstacle(obstacle: Dictionary) -> void:
	var r: Array = obstacle.rect_cm
	var at := point([(r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5])
	at.y = _surface_height(str(obstacle.surface_id))
	if str(dressing.get("obstacles", "")) == "post":
		_post(r, at)
		return
	# The dressing's own props stand on it.
	if str(dressing.get("obstacles", "")) == "props": return
	var first := terrain.get_child_count()
	if str(dressing.get("obstacles", "")) == "flowerbed":
		_flowerbed(r, at)
	else:
		box(Vector3(float(r[2] - r[0]) / 100.0, 0.35, float(r[3] - r[1]) / 100.0), Color("718b79"), at + Vector3(0, 0.175, 0), terrain)
		for x in range(int(r[0]) + 18, int(r[2]), 35):
			var tuft := sphere(0.21, Color("8dad95"), Vector3(float(x) / 100.0, at.y + 0.4, at.z), terrain)
			tuft.scale = Vector3(0.7, 0.6, 1)
	_stands(first, at)

## Gathers what was added to the terrain from child `first` on under one node at `at`, its floor point, that
## stands there and casts its shadow (kit/contact_shadows.gd).
func _stands(first: int, at: Vector3) -> void:
	var parts := terrain.get_children().slice(first)
	var holder := Node3D.new()
	holder.name = "Obstacle"
	holder.position = at
	terrain.add_child(holder)
	for part: Node3D in parts:
		part.reparent(holder, false)
		part.position -= at
	ContactShadows.mark(holder)

## A timber post exactly on the obstacle's collision rectangle, standing up to
## the underside of the raised floor over it (its 20 cm deep planks), else
## 1.2 m: the solid leg of a balcony.
func _post(r: Array, at: Vector3) -> void:
	var top := INF
	for island: Dictionary in current_level.get("islands", []):
		var o: Array = island.rect_cm
		var height := float(island.get("height_cm", 0)) / 100.0
		if height > at.y + 0.5 and o[0] <= r[0] and o[2] >= r[2] and o[1] <= r[1] and o[3] >= r[3]: top = minf(top, height - 0.20)
	if top == INF: top = at.y + 1.2
	var size := float(mini(int(r[2] - r[0]), int(r[3] - r[1]))) / 11.0
	var post := Props.build({"kind": "post", "size": size, "height": int(round((top - at.y) * 100.0))}, terrain, at.y, bool(dressing.get("lit", true)))
	post.position = Vector3(at.x, at.y, at.z)
	# An obstacle, not dressing: the dressing lint counts props by this mark.
	post.remove_meta("dressing_kind")

## A raised timber flower bed exactly on the obstacle's collision rectangle.
func _flowerbed(r: Array, at: Vector3) -> void:
	var width := float(r[2] - r[0]) / 100.0
	var depth := float(r[3] - r[1]) / 100.0
	Props.planter_box(terrain, at, width, depth, 0.32)
	Props.plant_bed(terrain, at + Vector3(0, 0.305, 0), width - 0.14, depth - 0.14)

## A pulley post by each crossing that needs one (_hangs_pulley), in its style
## (kit/pieces/pulley.gd), at its west end on the camera's side and at its
## deck's height. Its weight hangs while the crossing is gone and drops while
## it is laid, so the post shows where a missing crossing goes. Built after
## the gate links, which say which crossings a cable already explains. The
## post is told the floors at its foot, so what lies there stays on them.
func _hang_pulleys(view: Dictionary) -> void:
	var floors: Array = RouteBarriers.floors_of(view).filter(func(f: Dictionary) -> bool: return not f.crossing)
	for definition: Dictionary in view.get("bridges", []):
		if not _hangs_pulley(definition): continue
		var id := str(definition.id)
		var rect := drawn_rect(definition)
		var deck: Node3D = _decks.get(definition.id)
		var post := point([rect[0], rect[3]]) + Vector3(0.05, deck.position.y if deck != null else 0.0, 0.15)
		var ground: Array[Rect2] = []
		for f: Dictionary in floors:
			if absf(float(f.y) - post.y) < 0.02: ground.append(Rect2((f.rect as Rect2).position - Vector2(post.x, post.z), (f.rect as Rect2).size))
		var piece: RefCounted = PulleyPiece.build(_piece_style("pulley", id), post, terrain, ground)
		_pulleys[id] = piece
		_weights[id] = piece.weight
		piece.weight.set_meta("rest_y", piece.weight.position.y)
		piece.weight.set_meta("drop", piece.drop())
		await _build_step()

## A world that builds walls in front of its pulley posts after them gives
## them here (terrain space, kit/water_bodies.gd standing_walls): a post's coil the
## camera cannot see past them is left out (kit/pieces/pulley.gd).
func drop_unseen_coils(blockers: Array[AABB]) -> void:
	for piece: RefCounted in _pulleys.values(): piece.drop_unseen(blockers)

## Whether a crossing gets a pulley post: only where nothing else shows why
## it comes and goes. One rule for every world; a world that shows it some
## other way (Tide's gauges) says no as well.
func _hangs_pulley(definition: Dictionary) -> bool:
	# A new piece's deck (a rope, stones, the path behind the falls, a platform) is its own cause.
	if new_pieces != null and new_pieces.lays(definition) and new_pieces.deck_style(str(definition.get("id", ""))) != "ladder": return false
	# A cable or rope runs to it from the pad or lever that opens it.
	if _cabled.has(str(definition.get("id", ""))): return false
	# A crossing only one pip may use has a little gate in its colour at its ends.
	var owner := str(definition.get("owner_slot", ""))
	if owner in ["p0", "p1"] and not RouteBarriers.mouths_of(definition, RouteBarriers.floors_of(current_level)).is_empty(): return false
	return true

## A new piece's stones deck (kit/new_pieces.gd).
func _stepping_stones() -> Array:
	if new_pieces == null: return []
	var found: Array = current_level.get("bridges", []).map(func(route: Dictionary) -> String: return str(route.id)).filter(func(id: String) -> bool: return new_pieces.deck_style(id) == "stones")
	if not found.is_empty() and bool(dressing.get("banks_to_stones", false)): found.append(WalkReach.BANKS_TO_STONES)
	return found

## Every plank or rope crossing hangs slack while shut and is pulled taut as
## it opens (kit/pieces/taut_bridge.gd), gated on the shown stage or not: a
## crossing this stage never opens still hangs in view, never missing. Stones,
## the path behind the falls and a platform's stops show their own cause.
func _pulls_deck(definition: Dictionary) -> bool:
	var style: String = new_pieces.deck_style(str(definition.id)) if new_pieces != null else "plank"
	return style in ["plank", "rope", "plank_walk"] or Sets.fits("deck", style)

## A set's table folds down off the higher floor it hangs on (kit/pieces/fold_table.gd).
func _crossing_piece(definition: Dictionary, across_x: bool, low: float, high: float) -> RefCounted:
	var style: String = new_pieces.deck_style(str(definition.id)) if new_pieces != null else ""
	if not Sets.fits("deck", style): return super._crossing_piece(definition, across_x, low, high)
	var hung: Array = FoldTable.hung_from(definition, chapter_definition.get("islands", []))
	if hung.is_empty(): return super._crossing_piece(definition, across_x, low, high)
	var out: Vector3 = hung[1]
	var lies: Array = drawn_rect(definition)
	var cliff: Array = drawn_rect(hung[0])
	# From the higher floor's drawn face out to the crossing's far edge.
	var side := 0 if out.x != 0.0 else 1
	var face := float(cliff[side + 2] if out.x + out.z > 0.0 else cliff[side])
	var reach := absf(float(lies[side + 2] if out.x + out.z > 0.0 else lies[side]) - face)
	var hinge := point([(lies[0] + lies[2]) * 0.5 if side == 1 else face, face if side == 1 else (lies[1] + lies[3]) * 0.5]) - point([(lies[0] + lies[2]) * 0.5, (lies[1] + lies[3]) * 0.5])
	return FoldTable.build(style, _deck, hinge, out, Vector2(float(lies[3 - side] - lies[1 - side]), reach) / 100.0, across_x, low, high)

## A new piece lays its own deck (kit/new_pieces.gd); every other crossing
## keeps the Lighthouse planks.
func _finish_bridge(definition: Dictionary) -> void:
	var deck: Node3D = _decks.get(definition.id)
	if new_pieces == null or deck == null or new_pieces.deck_style(str(definition.id)) != FALLS_PATH: return
	new_pieces.build_curtain(definition, deck)
	await _build_step()

## The path behind a waterfall brings its rock and its falling water (kit/pieces/falls_curtain.gd).
func line_blocks() -> Dictionary:
	var blocks := super.line_blocks()
	if new_pieces == null: return blocks
	for route: Dictionary in current_level.get("bridges", []):
		if new_pieces.deck_style(str(route.id)) != FALLS_PATH: continue
		var top := WalkReach.highest(route) / 100.0 + FallsCurtain.LIP_TOP
		blocks.solids.append({"rect": FallsCurtain.stands(PropRules.rect(drawn_rect(route))), "low": -INF, "high": top})
	return blocks

func _lay_deck(definition: Dictionary, deck: Node3D, width: float, depth: float, across_x: bool, low: float, high: float) -> void:
	if new_pieces != null and new_pieces.lays(definition): new_pieces.lay_deck(definition, deck, width, depth, across_x, low, high)
	else: super._lay_deck(definition, deck, width, depth, across_x, low, high)

func _build_stair(stair: Dictionary) -> void:
	# A one way stair is a pull-up rope ladder (rules 20); a stair that needs
	# both hands (nothing carried up it) is a fixed timber ladder.
	if (stair.has("one_way") or CarriedHands.hands_routes({"stairs": [stair]}).has(str(stair.id))) and new_pieces != null:
		new_pieces.build_ladder(stair)
		return
	var r := drawn_rect(stair)
	var from_height := float(stair.from_height_cm) / 100.0
	var rise := float(stair.to_height_cm - stair.from_height_cm) / 100.0
	var width := float(r[2] - r[0]) / 100.0
	var depth := float(r[3] - r[1]) / 100.0
	var center := point([(r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5])
	var along_x: bool = stair.axis == "x"
	for index in range(10):
		# The lowest tread stands just over the floor at its foot, which may
		# reach under it (kit/walk_reach.gd): never in that floor's plane.
		var height := maxf(from_height + rise * float(index + 1) / 10.0, minf(from_height, from_height + rise) + Surfaces.DECAL_TOP)
		var at := center + Vector3((float(index) - 4.5) * width / 10.0 if along_x else 0, height - 0.06, (float(index) - 4.5) * depth / 10.0 if not along_x else 0)
		var timber := str(dressing.get("stairs", "")) == "timber"
		var tread := (Props.TIMBER_LIGHT if index % 2 == 0 else Props.TIMBER_LIGHT.darkened(0.06)) if timber else Color("b4c5bd")
		# A centimetre and a half short of each side, so a tread's side never
		# lies on the side of a floor reaching under its foot, a floor trim's
		# end or a wall's coping beside it.
		box(Vector3(width / 10.0 if along_x else width - 0.03, 0.12, depth - 0.03 if along_x else depth / 10.0), tread, at, terrain)
		box(Vector3(0.025 if along_x else width - 0.03, 0.014, depth - 0.03 if along_x else 0.025), Props.TIMBER_DARK if timber else TEAL, at + Vector3(0, 0.065, 0), terrain)
	if str(dressing.get("stairs", "")) == "timber" and _framed_stairs(): _stair_frame(r, from_height, rise, along_x, stair.rect_cm)
	# A closed stair's gate (posts, bar and chain at its foot and head) is the
	# route barriers' (kit/route_barriers.gd).

## Wooden stringers under both sides and a handrail along the far side, or,
## when the dressing asks for "stair_rail": "open", along the near side where
## a raised floor stands against the far one (its side is the wall there;
## the rail goes on the open drop), along the sides of `r`, the treads' drawn
## rectangle; `authored` is the walkable one.
func _stair_frame(r: Array, from_height: float, rise: float, along_x: bool, authored: Array) -> void:
	# Stringers stand half a centimetre off the whole centimetres the floors
	# beside them end on.
	var frame := Node3D.new()
	frame.name = "StairFrame"
	terrain.add_child(frame)
	for side: float in ([float(r[1]) / 100.0 - 0.04, float(r[3]) / 100.0 + 0.04] if along_x else [float(r[0]) / 100.0 - 0.04, float(r[2]) / 100.0 + 0.04]):
		var start := Vector3(float(r[0]) / 100.0, from_height - 0.10, side) if along_x else Vector3(side, from_height - 0.10, float(r[1]) / 100.0)
		var finish := Vector3(float(r[2]) / 100.0, from_height + rise - 0.10, side) if along_x else Vector3(side, from_height + rise - 0.10, float(r[3]) / 100.0)
		Primitives.bar_between(start, finish, 0.07, Primitives.shared_material(Props.TIMBER), frame)
	var walled := str(dressing.get("stair_rail", "")) == "open" and _floor_against_far_side(authored, maxf(from_height, from_height + rise), along_x)
	var rail := (float(r[3]) / 100.0 + 0.055 if walled else float(r[1]) / 100.0 - 0.055) if along_x else (float(r[2]) / 100.0 + 0.055 if walled else float(r[0]) / 100.0 - 0.055)
	var foot := Vector3(float(r[0]) / 100.0, from_height + 0.62, rail) if along_x else Vector3(rail, from_height + 0.62, float(r[1]) / 100.0)
	var head := Vector3(float(r[2]) / 100.0, from_height + rise + 0.62, rail) if along_x else Vector3(rail, from_height + rise + 0.62, float(r[3]) / 100.0)
	Primitives.bar_between(foot, head, 0.04, Primitives.shared_material(Props.TIMBER_DARK), frame)
	for t: float in [0.0, 0.5, 1.0]:
		var top := foot.lerp(head, t)
		Primitives.mesh_node(Primitives.shared_mesh("box", 0.04, 0.62, 0.04), Primitives.shared_material(Props.TIMBER_DARK), top - Vector3(0, 0.31, 0), frame)
	ContactShadows.raised(frame)

## Whether a timber stair has a frame (stringers and a rail): a water
## world's stairs stand between its walls, parapets and fenders instead.
func _framed_stairs() -> bool:
	return true

## Whether a floor at the stair's top height runs along its far side (north
## of an x stair, west of a z one) within 40 cm, overlapping its length.
func _floor_against_far_side(r: Array, top: float, along_x: bool) -> bool:
	for island: Dictionary in current_level.get("islands", []):
		var o: Array = island.rect_cm
		if float(island.get("height_cm", 0)) / 100.0 < top - 0.1 or top < 0.5: continue
		if along_x and o[0] < r[2] and o[2] > r[0] and o[3] <= r[1] and o[3] >= r[1] - 40: return true
		if not along_x and o[1] < r[3] and o[3] > r[1] and o[2] <= r[0] and o[2] >= r[0] - 40: return true
	return false

## Whether `entity` is one of the stage's pressure pads.
func _is_pad(view: Dictionary, entity: Dictionary) -> bool:
	return view.get("pressure_pads", []).any(func(pad: Dictionary) -> bool: return pad.id == entity.get("id"))

## Whether a seat prop stands on pad `pad_id` (journey_world's "seats").
func _seated(_pad_id: String) -> bool:
	return false

## A pressure pad ("pad" slot) or a ball pad (heavy, "ball_pad" slot) in its style
## (kit/pieces/pad.gd), in pad_pieces (island_world's).
func _build_physical_pad(pad: Dictionary, heavy: bool) -> void:
	var style := _piece_style("ball_pad" if heavy else "pad", str(pad.id))
	var piece: RefCounted = PadPiece.build(style, _at(pad), float(pad.radius_cm) / 100.0, terrain, {"owner": str(pad.get("owner_slot", "")), "heavy": heavy, "id": str(pad.id)})
	pad_pieces[pad.id] = piece
	_physical_pads[pad.id] = piece.rim
	mark_sound("pad:%s" % pad.id, piece.rim)

## Every ball holder (each ball pad and a ball home stage's cradle, as the rules hold
## them: runtime.gd _ball_holders) shows a dotted ghost of the ball it waits for,
## standing where the ball will rest and facing the camera, in the look of an item
## pedestal's outline (kit/pieces/socket.gd ghost_outline). Its size and centre come
## from the drawn ball (_physical_balls), so it follows the ball's model. present()
## hides it while the ball is in.
func _build_ball_outlines(view: Dictionary, goal: Dictionary, balls: Array) -> void:
	var holders: Array = view.get("ball_pads", []).duplicate()
	if view.goal_policy.kind == "ball_home": holders.append(goal.merged({"prop_id": str(view.goal_policy.prop_id)}))
	for holder: Dictionary in holders:
		var id := str(holder.prop_id)
		if not _physical_balls.has(id) or not balls.any(func(prop: Dictionary) -> bool: return str(prop.id) == id): continue
		var drawn := _drawn_box(_physical_balls[id])
		var root := Node3D.new()
		root.name = "BallOutline_" + str(holder.id)
		root.position = _at(holder)
		terrain.add_child(root)
		var node: Node3D = SocketKit.ghost_outline(root, maxf(drawn.size.x, drawn.size.z) * 0.5, Vector3(0, RouteBarriers.BALL_LIFT, 0) + drawn.get_center())
		_ball_outlines[str(holder.id)] = {"node": node, "holder": holder, "prop": id}

## The box `node` is drawn in, in its own space: its mesh, else its meshes below it.
func _drawn_box(node: Node3D) -> AABB:
	if node is VisualInstance3D: return (node as VisualInstance3D).get_aabb()
	var box := AABB()
	for child: Node in node.find_children("*", "VisualInstance3D", true, false):
		var part := (child as VisualInstance3D)
		var placed: AABB = node.global_transform.affine_inverse() * part.global_transform * part.get_aabb() if node.is_inside_tree() else part.get_aabb()
		box = placed if box.size == Vector3.ZERO else box.merge(placed)
	return box

## A valve's dial marks for a selector (kit/pieces/selector.gd): per value,
## how many bands; one each by default.
func _look_marks(control: Dictionary) -> Array:
	return Array(control.get("values", [])).map(func(_value: Variant) -> int: return 1)

## What a world adds to a lever's or selector's build options for itself (kit/pieces/selector.gd).
func _lever_options(_lever: Dictionary) -> Dictionary:
	return {}

## A lever or a selector in its style (kit/pieces/lever.gd, selector.gd).
func _build_lever(lever: Dictionary) -> void:
	var slot := PieceStyles.control_slot(lever)
	var options := {"owner": str(lever.get("owner_slot", "")), "id": str(lever.id), "values": Array(lever.get("values", [])), "marks": _look_marks(lever)}
	options.merge(_lever_options(lever))
	var tiller: bool = new_pieces != null and new_pieces.is_tiller(str(lever.id))
	if tiller:
		# A swing span's tiller is fixed on the span, which draws it: no model of its own,
		# and it stands on the very thing it turns: no pipe and no letter.
		control_links.skip(str(lever.id))
		pair_tags.skip(str(lever.id))
	# A pull stands by the track its cart rolls on and shows which way it goes: no pipe, and no letter while its rope and
	# every other pull's run to the one cart.
	var pull: int = new_pieces.pull_way(lever) if new_pieces != null else 0
	if pull != 0:
		options.merge({"way": pull, "post": new_pieces.pull_post(lever), "drop": _surface_height(str(lever.surface_id)) - NewPieces.Cart.BED, "sinks": new_pieces.track_sinks()})
		control_links.skip(str(lever.id))
		if new_pieces.roped_alone(str(lever.id)): pair_tags.skip(str(lever.id))
	var kit: Script = SelectorPiece if slot == "selector" else LeverPiece
	var piece: RefCounted = kit.build(SelectorPiece.TILLER if tiller else SelectorPiece.PULL if pull != 0 else _piece_style(slot, str(lever.id)), _at(lever), terrain, options)
	_lever_pieces[lever.id] = piece
	_hand_controls[lever.id] = lever
	_physical_levers[lever.id] = piece.anchor
	mark_sound("control:%s" % lever.id, piece.anchor)

## How high a link's ends sit over the floor (m).
const LINK_LIFT := 0.03

## Notes which crossings a control's link serves, so no pulley hangs over one
## (_hangs_pulley). The links themselves are the stage's pipes
## (kit/control_links.gd); a theme with "cables": "floor" notes only a crossing
## whose control stands on the same floor as its near end.
## Whether a drop's opening gets teal rails along its sides and a teal ring at its foot. A world
## whose water already shows why the drop opens (tide_world's spout) draws neither.
func _marks_drops() -> bool:
	return true

## Whether a drop's shaft has its three pale dots down to the landing. A world whose drawn well shows where it lands has none.
func _dots_drops() -> bool:
	return true

func _build_gate_links(view: Dictionary) -> void:
	var on_floor := str(dressing.get("cables", "")) == "floor"
	for gate: Dictionary in view.get("gates", []):
		var route: Dictionary = {}
		for candidate: Dictionary in view.bridges + view.get("stairs", []):
			if candidate.id == gate.route_id: route = candidate
		if route.is_empty(): continue
		var rect: Array = route.rect_cm
		var height := float(route.get("height_cm", route.get("from_height_cm", 0))) / 100.0
		var end := (OwnerMark.route_ends_of(route, chapter_definition.get("islands", []))[0] if on_floor else point([rect[0], (rect[1] + rect[3]) * 0.5])) + Vector3(0, height + LINK_LIFT, 0)
		for mechanism: Dictionary in view.get("pressure_pads", []) + view.get("ball_pads", []) + view.get("levers", []):
			if str(mechanism.id) not in PairTags.references(gate): continue
			var start := _at(mechanism) + Vector3(0, LINK_LIFT, 0)
			if not on_floor or (_shares_floor(start, Vector3(end.x, start.y, start.z)) and _shares_floor(Vector3(end.x, start.y, start.z), end)): _cabled[str(route.id)] = true

## The [lever, crossing] pairs a fold table ties with its own rope (kit/pieces/fold_table.gd stay).
var _tied: Array = []

func _tie_tables(view: Dictionary) -> void:
	_tied.clear()
	for gate: Dictionary in view.get("gates", []):
		var table: Variant = crossing_pieces.get(str(gate.route_id))
		if not table is FoldTable: continue
		for lever: Dictionary in view.get("levers", []):
			if str(lever.id) not in PairTags.references(gate): continue
			var to_deck := (_decks[str(gate.route_id)] as Node3D).transform.affine_inverse()
			table.stay(to_deck * _at(lever), to_deck * _way_on(view, str(gate.route_id)))
			_tied.append([str(lever.id), str(gate.route_id)])

## The middle of the floor crossing `id` is walked onto from.
func _way_on(view: Dictionary, id: String) -> Vector3:
	for route: Dictionary in view.bridges:
		if str(route.id) != id: continue
		for island: Dictionary in _route_islands():
			var r: Array = island.rect_cm
			if str(island.id) == str(route.from_surface): return point([(r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5])
	return Vector3.ZERO

## What this world's own pieces already link, so no pipe is laid (kit/control_links.gd shown_by).
func shown_links() -> Array:
	return _tied

## Both points lie on one walkable island at the same height.
func _shares_floor(a: Vector3, b: Vector3) -> bool:
	if absf(a.y-b.y)>0.05: return false
	for island: Dictionary in chapter_definition.islands:
		var r: Array = island.rect_cm
		if absf(float(island.get("height_cm", 0)) / 100.0 - (a.y - 0.03)) > 0.06 and absf(float(island.get("height_cm", 0)) / 100.0 - (a.y - 0.025)) > 0.06: continue
		if a.x*100>=r[0] and a.x*100<=r[2] and a.z*100>=r[1] and a.z*100<=r[3] and b.x*100>=r[0] and b.x*100<=r[2] and b.z*100>=r[1] and b.z*100<=r[3]: return true
	return false

## The chapter's floors, whichever stage is shown.
func _route_islands() -> Array:
	return chapter_definition.get("islands", [])

## The push ring round each rolling ball, beside the stage's barriers.
func _build_barrier_extras() -> void:
	route_barriers.build_rings(_physical_balls, _ball_radii, terrain, {"p0": GOLD, "p1": TEAL})

func _at(value: Dictionary) -> Vector3:
	return point(value.position_cm) + Vector3(0, _surface_height(str(value.get("surface_id", ""))), 0)

## The cables and ropes this stage lays on its floors: {rect, y, what} each
## (_floor_cable). Ownership marks keep off them.
func floor_cables() -> Array:
	return _floor_cables

## A cable or rope lying along a floor from `from` to `to` (terrain space),
## kept in floor_cables() when it runs level.
func _floor_cable(from: Vector3, to: Vector3, width: float, color: Color) -> MeshInstance3D:
	if absf(from.y - to.y) < 0.05:
		var low := Vector2(minf(from.x, to.x), minf(from.z, to.z))
		var high := Vector2(maxf(from.x, to.x), maxf(from.z, to.z))
		_floor_cables.append({"rect": Rect2(low, high - low).grow(width * 0.5), "y": minf(from.y, to.y), "what": "a cable"})
	return _bar_between(from, to, width, color, terrain)

## Only the kept crossings (island_world's).
func present_history(checkpoint: Dictionary) -> void:
	_latched_bridge_ids = kept_crossings(checkpoint)

## Whether this world keeps where the stage's pips have been (its look has a
## fog cover): the screen then hands it each turn's history.
func wants_turn_paths() -> bool:
	return not Look.preset(str(DressingCatalog.for_key(_chapter_key()).get("look", ""))).get("cover", {}).is_empty()

## A turn's history (TurnPaths.of, at its reset): the cover opens where the
## stage has been, all of it at once.
func present_turn_paths(history: Dictionary) -> void:
	turn_paths.set_history(history)
	if new_pieces != null: new_pieces.show_paths(turn_paths)

## One tick of the turn shown, presented or stepped silently (memory_wait.gd).
func note_tick(state: Dictionary) -> void:
	if not state.has("players") or new_pieces == null or new_pieces.cover == null: return
	var change := turn_paths.note(state)
	if new_pieces != null and (change.rewound or change.from_points < turn_paths.live_points.size()):
		new_pieces.paths_changed(change)

func apply_graphics_quality(quality: String) -> void:
	super.apply_graphics_quality(quality)
	if new_pieces != null: new_pieces.set_quality(graphics_quality())

func present(state: Dictionary, immediate: bool = false) -> void:
	impacts.begin(immediate)
	if state.get("stage_id", "") != displayed_stage_id:
		for authored: Dictionary in chapter_definition.get("stages", []):
			if authored.id == state.get("stage_id", ""): show_stage(authored)
	if not state.has("players"): return
	note_tick(state)
	if not _unseated.is_empty(): _seat_riders()
	if not _moves_on.is_empty(): _reseat(state, immediate)
	_active_player = str(state.active_slot)
	for slot: String in state.players: _floors[slot] = str(state.players[slot].get("surface_id", ""))
	# Placed at once, a spirit is where its deck is: nothing to take along.
	if immediate: _rode.clear()
	var solved := bool(state.get("complete", false)) and not _completion_view
	_completion_view = bool(state.get("complete", false))
	for raised: Node3D in _upper_islands:
		_set_cutaway(raised, _should_cutaway(raised,state))
	# This adapter adds missing top-level fields; nested simulation values are
	# read-only throughout the shared renderer.
	var visual := state.duplicate()
	visual.merge({"mirror_orientation": "slash", "emitter_powered": false, "objective_done": bool(state.get("complete", false)), "optics": {"segments": [], "signals": {}}, "bridges": {}, "mirrors": {}, "selectors": {}, "props": {}}, false)
	super.present(visual, immediate)
	control_links.reduced_motion = reduced_motion
	control_links.present(state)
	pair_tags.present(state)
	for actor: SpiritVisual in actors.values(): actor.set_celebration(_completion_view, immediate, reduced_motion)
	if solved: _cheer(str(state.get("stage_id", "")))
	if is_instance_valid(garden): _present_garden(false, bool(state.get("complete", false)), immediate)
	for id: String in _physical_balls:
		var prop: Dictionary = state.get("props", {}).get(id, {})
		if prop.is_empty(): continue
		var target := Vector3(float(prop.x) / 100.0, float(prop.get("height", 0)) / 100.0 + RouteBarriers.BALL_LIFT, float(prop.z) / 100.0)
		if not immediate:
			var displacement: Vector3 = target - _physical_balls[id].position
			_physical_balls[id].rotate_x(displacement.z / 0.2)
			_physical_balls[id].rotate_z(-displacement.x / 0.2)
		_physical_balls[id].position = target
	var held: Dictionary = {}
	for id: String in _ball_outlines:
		var entry: Dictionary = _ball_outlines[id]
		var ball: Dictionary = state.get("props", {}).get(entry.prop, {})
		var holder: Dictionary = entry.holder
		var inside := not ball.is_empty() and str(ball.get("surface_id", "")) == str(holder.surface_id) and Vector2(float(ball.x), float(ball.z)).distance_to(Vector2(float(holder.position_cm[0]), float(holder.position_cm[1]))) <= float(holder.radius_cm)
		# The heavy ball drops into its holder.
		if inside and entry.node.visible: impacts.play(&"thud", _physical_balls[entry.prop].global_position if _physical_balls[entry.prop].is_inside_tree() else null, 0.8)
		entry.node.visible = not inside
		if inside: held[str(entry.prop)] = true
	# The ring round a ball, in its pusher's colour: only while a pip pushes it, never at rest or in a holder.
	for id: String in _physical_balls:
		var prop: Dictionary = state.get("props", {}).get(id, {})
		var pusher := "" if held.has(id) or prop.is_empty() else str(prop.get("controller_slot", ""))
		route_barriers.show_ring(id, pusher, _physical_balls[id].position)
	for id: String in _lever_pieces: _lever_pieces[id].set_pulled(bool(state.get("levers", {}).get(id, false)), immediate or reduced_motion)
	if _routes_moved: _present_route_works(state, immediate)
	for id: String in _physical_pads:
		var pressed: bool = state.get("hold_pads", {}).get(id, false)
		_glow(_physical_pads[id], LIGHT_COLOR, 1.0 if pressed else 0.0)
		if pad_pieces.has(id): pad_pieces[id].set_held(pressed, immediate or reduced_motion)
	_present_barriers(state)
	if is_instance_valid(_goal_beacon): _goal_beacon.present(state)
	if new_pieces != null: new_pieces.present(state, immediate or reduced_motion)
	if immediate: _snap_follow()
	closing_warning.show(state.get("route_progress", {}).get("closing", {}))
	for id: String in _stairs_that_shut:
		_stairs_that_shut[id].visible = str(state.get("drowned", {}).get("route", "")) != id or bool(state.get("bridges", {}).get(id, false))
	pip_bonk.present(state, immediate)
	_present_drowned(state)

## What opens and shuts with a crossing beside its deck: the hatches, weights and pulleys, only when a crossing or a
## lever changed (light_world _note_routes).
func _present_route_works(state: Dictionary, immediate: bool) -> void:
	for drop: Dictionary in _hatches: _set_hatch(_hatches[drop], Navigation.drop_open(drop, state.get("bridges", {}), state.get("levers", {})), immediate or reduced_motion)
	for id: String in _weights:
		_weights[id].position.y = float(_weights[id].get_meta("rest_y")) - (float(_weights[id].get_meta("drop")) if state.get("bridges", {}).get(id, false) else 0.0)
	for id: String in _pulleys: _pulleys[id].set_laid(bool(state.get("bridges", {}).get(id, false)))

func _route_parts() -> int:
	return super._route_parts() + _hatches.size() + _weights.size() + _pulleys.size()

## Both pips made it: the stage's end lands under both, the chapter's whole (kit/impacts.gd). They hop for joy by
## themselves (set_celebration); a squash too would let the goal's lamp, inside their heads, shine out.
func _cheer(stage_id: String) -> void:
	var stages: Array = chapter_definition.get("stages", [])
	var pips: Array = actors.values().filter(func(pip: Node3D) -> bool: return pip.is_inside_tree())
	impacts.play(&"cheer", pips.map(func(pip: Node3D) -> Vector3: return pip.global_position), 1.0 if not stages.is_empty() and str(stages.back().id) == stage_id else 0.7, {"both": true})

## What of crossing `id` goes when it shuts, for the closing warning to fade
## (kit/closing_warning.gd): its deck, with everything laid on it (planks,
## stones, rails and ropes), and whatever else the world lays as its deck (closing_with, a ramp).
## Posts and banks that stay are not in it.
func closing_parts(id: String) -> Array:
	var parts: Array = []
	var deck: Variant = _decks.get(id)
	if deck is Node3D and is_instance_valid(deck): parts.append(deck)
	for node: Variant in closing_with.get(id, []):
		if node is Node3D and is_instance_valid(node): parts.append(node)
	return parts

## Whether a pip can be on stair `stair` as it shuts: the shared ball's rules
## (rules 21) and a level that lets go (OpenTurns.let_go), where a crossing is
## open only while its control holds it.
func _lets_go(stair: Dictionary, view: Dictionary) -> bool:
	return (chapter_definition.has(OpenTurns.LET_GO) or int(chapter_definition.get("simulation_version", 0)) >= OpenControls.SHARED_BALL_RULES_VERSION) and view.get("gates", []).any(func(gate: Dictionary) -> bool: return gate.route_id == stair.id)

## Puts what stair `id` was built of (the terrain's children from `first` on)
## under one root, so the closing warning fades it whole and it goes from under
## a pip that falls as it shuts. A shut stair stands behind its gates again.
func _hold_stair(id: String, first: int) -> void:
	var root := Node3D.new()
	root.name = "Stair_" + id
	var parts := terrain.get_children().slice(first)
	terrain.add_child(root)
	for part: Node in parts: part.reparent(root, false)
	closing_with[id] = [root]
	_stairs_that_shut[id] = root

## Who drowned or fell, from the snapshot (kit/drowning.gd), shoved over the
## edge first when something knocked it off (_knock_shove). The water world
## shows it once its water stands.
func _present_drowned(state: Dictionary) -> void:
	var drowned: Dictionary = state.get("drowned", {})
	drowning.show(drowned, _knock_shove(drowned))

## The soft ground a fall at `at` (terrain space) ends in: {"y", "sinks" (m), "color"}, {} for none (kit/drowning.gd).
func soft_ground(at: Vector3) -> Dictionary:
	return new_pieces.soft_ground(at) if new_pieces != null else {}

## Where the pip the snapshot's drowned record `knocked` names is shoved to
## before it falls (terrain space), null when nothing knocked it off: where the
## friend that walked into it sent it (core/physical/runtime.gd _knock_off); a world
## whose pieces knock pips off says for those (journey_world's swings).
func _knock_shove(knocked: Dictionary) -> Variant:
	return point(knocked.bonked) if knocked.has("bonked") else null

func _should_cutaway(raised: Node3D, state: Dictionary) -> bool:
	return _uses_lower_cutaway() and _below_raised(raised,state.players[_active_player])

func _below_raised(raised: Node3D, player: Dictionary) -> bool:
	return Cutaway.below_raised(raised, player)

## The platforms move before the spirits, so a rider is drawn on its deck as
## it is this frame.
func _advance_carriers(delta: float) -> void:
	if new_pieces != null and new_pieces.moving(): new_pieces.advance(delta)

## The one rider rule (kit/new_pieces.gd ride): a spirit on a platform's stop,
## the live pip or a memory, goes along with its deck's movement since the last
## frame and is drawn as far from its snapshot place as the deck stands from
## that stop; one that stepped off before its deck got there waits on it until
## it is (ride_off). A deck that rocks or tips takes its rider with it: the
## spirit is drawn where the turned deck has it and rolled the deck's way
## (new_pieces.tilt).
func _carry(role: String, actor: Node3D) -> Vector3:
	if drowning.falling_away(role):
		_rode.erase(role)
		return Vector3.ZERO
	var deck: Array = new_pieces.ride(str(_floors.get(role, "")), actor_targets.get(role, Vector3.ZERO)) if new_pieces != null else []
	var was: Array = _rode.get(role, [])
	var riding := not was.is_empty() and is_instance_valid(was[0])
	# Stepped off a deck still on its way: it waits on the deck until the deck
	# is there, then walks on to catch up (never through the floor's edge).
	var off := deck.is_empty() and riding
	if off: deck = new_pieces.ride_off(was[0])
	if deck.is_empty():
		_rode.erase(role)
		_tilt_rider(role, actor, Vector3.ZERO, false)
		return Vector3.ZERO
	var root: Node3D = deck[0]
	if riding and was[0] == root: actor.position = NewPieces.carried(root, was[1] as Transform3D, actor.position)
	_rode[role] = [root, NewPieces.pose_of(root)]
	if not off: return (deck[1] as Vector3) + _tilt_rider(role, actor, (actor_targets[role] as Vector3) + (deck[1] as Vector3))
	# Off: its walk goes on only as far as the deck's edge (DECK_EDGE in), at
	# the deck's height, until the deck is there.
	var target: Vector3 = (actor_targets[role] as Vector3) + (deck[1] as Vector3)
	var room: Vector2 = ((deck[2] as Vector2) - Vector2.ONE * DECK_EDGE).max(Vector2.ZERO)
	target.x = clampf(target.x, root.position.x - room.x, root.position.x + room.x)
	target.z = clampf(target.z, root.position.z - room.y, root.position.z + room.y)
	return target - (actor_targets[role] as Vector3)

## The rider's roll on a rocking deck, written to the spirit; how far the
## deck's turn moves the point `at` (new_pieces.tilt). A spirit that was rolled
## and no longer rides is set level again.
func _tilt_rider(role: String, actor: Node3D, at: Vector3, riding: bool = true) -> Vector3:
	var turn: Array = new_pieces.tilt(str(_floors.get(role, "")), at) if riding and not reduced_motion else [Vector3.ZERO, 0.0]
	var roll := float(turn[1])
	if not is_zero_approx(roll) or _rolled.get(role, false):
		_rolled[role] = not is_zero_approx(roll)
		actor.rotation.z = roll
	return turn[0]

## All the level's fog faded by `share` (0 whole, 1 gone); an ending's player
## sets it from the scene's clock (ending_player.gd FOG_FADE).
func set_fog_clear(share: float) -> void:
	if new_pieces != null: new_pieces.set_fog_clear(share)

## The level's thick fog opened round whoever speaks in a talk (id -> global m), nobody any more with {}.
func open_fog_round(spots: Dictionary) -> void:
	_heard = spots
	if new_pieces != null: new_pieces.open_fog_round(spots.merged(_goal_spot))

## The fog's drift and the levers' swing: what keeps moving under an ending scene too.
func _advance_drifting_pieces(delta: float) -> void:
	if new_pieces != null and not reduced_motion: new_pieces.drift(time)
	for id: String in _lever_pieces:
		if _lever_pieces[id].moving(): _lever_pieces[id].advance(delta)

func advance_ambient(delta: float) -> void:
	super.advance_ambient(delta)
	_advance_drifting_pieces(delta)

func _advance_camera(delta: float) -> void:
	drowning.advance(delta)
	_advance_drifting_pieces(delta)
	if new_pieces != null and actors.has(_active_player): new_pieces.follow((actors[_active_player] as Node3D).global_position + Vector3(0, 0.25, 0))
	if new_pieces != null: new_pieces.advance_cover(delta, time)
	if _uses_scrolling_camera():
		# Authored framing advances once per rendered frame. Snapshot delivery
		# and pinch zoom must never feed back into the follow state.
		var rate := FOLLOW_RATE
		if _glance_left > 0.0:
			_glance_left = maxf(_glance_left - delta, 0.0)
			rate = 3.5 if _glance_left > GLANCE_BACK or not _wide_spot.is_empty() else 6.0
			if not _wide_spot.is_empty() and _glance_left > WIDE_BACK:
				var weight := 1.0 - exp(-rate * maxf(delta, 0.0))
				_follow_center = _follow_center.lerp(_wide_spot.at, weight)
				_follow_size = lerpf(_follow_size, _wide_spot.size, weight)
				rate = 0.0
			elif _glance_left <= 0.0: _wide_spot = {}
		_advance_drift(delta)
		if not _drift_id.is_empty(): rate = DRIFT_EASE
		elif _drift_back_left > 0.0: rate = DRIFT_BACK_EASE
		_ease_follow(delta, rate)
	_frame_camera()
	if is_instance_valid(_goal_beacon): _goal_beacon.follow(camera)

func _frame_camera() -> void:
	if not _uses_scrolling_camera():
		super._frame_camera()
		return
	_frame_follow()

## The flight of a throw or a squirt (simulation.gd throw_path, runtime.gd squirt_path) where this world draws it, in
## global space: "points", each tick's place by the same _item_point a flying item is drawn at, the last one where a
## landed item will be drawn (_landed_point); a lost flight ends where it meets the drawn water (water_face), as the item
## does; the first ticks ease off the held item (_eased_launch); "feet", where the pip stands in the rules (never its
## drawn body, which eases after it); "touch" and "lost" as the path has them. The aim (throw_aim.gd) draws exactly
## these, so its arc is the flight and its marker the rest.
func throw_path_points(path: Dictionary) -> Dictionary:
	var local: Array[Vector3] = []
	var states: Array = path.get("points", [])
	var rest: Dictionary = path.get("rest", {})
	var touch := int(path.get("touch", 0))
	for index in range(states.size()):
		local.append(_landed_point(rest) if index == states.size() - 1 and not rest.is_empty() else _item_point(states[index]))
	if bool(path.get("lost", false)):
		for index in range(1, local.size()):
			var face := water_face(local[index])
			if is_nan(face) or local[index].y >= face: continue
			var above := local[index - 1]
			var fraction := clampf((above.y - face) / maxf(above.y - local[index].y, 0.0001), 0.0, 1.0)
			local.resize(index)
			local.append(above.lerp(_item_point(states[index]), fraction))
			touch = mini(touch, index)
			break
	var points := PackedVector3Array()
	for at: Vector3 in local: points.append(terrain.global_transform * at)
	points = _eased_launch(points, str(path.get("item", "")))
	var feet: Dictionary = path.get("feet", {"x": 0, "z": 0, "height": 0})
	var stands := terrain.global_transform * (Vector3(float(feet.x), float(feet.height), float(feet.z)) / 100.0)
	return {"points": points, "feet": stands, "touch": mini(touch, points.size() - 1), "lost": bool(path.get("lost", false))}

## Where a thing in the air is drawn (terrain m); a world with items draws its resting ones too (journey_world.gd).
func _item_point(state: Dictionary) -> Vector3:
	return Vector3(float(state.x), float(state.height), float(state.z)) / 100.0

func _landed_point(rest: Dictionary) -> Vector3:
	return _item_point(rest)

func _eased_launch(points: PackedVector3Array, _item: String) -> PackedVector3Array:
	return points
