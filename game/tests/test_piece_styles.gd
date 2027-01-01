extends SceneTree
## Piece styles (content/dressing/piece_styles.gd) and the piece kits
## (presentation/kit/pieces/). A piece's behaviour is its block's and its
## engine's, proved once per block in test_stage_blocks.gd; here each style is
## built once, and the resolver's order, the machines' motion and each kit's
## handles are checked, so a new level restyles its pieces without retesting
## its puzzles.
const PieceStyles = preload("res://content/dressing/piece_styles.gd")
const Styles = preload("res://content/dressing/prop_styles.gd")
const Themes = preload("res://content/dressing/themes.gd")
const DressingCatalog = preload("res://content/dressing/catalog.gd")
const Index = preload("res://content/chapters/index.gd")
const Lever = preload("res://presentation/kit/pieces/lever.gd")
const Selector = preload("res://presentation/kit/pieces/selector.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const PadChecks = preload("res://tests/pad_checks.gd")
const Goal = preload("res://presentation/kit/pieces/goal.gd")
const Squircle = preload("res://presentation/kit/squircle.gd")
const PropRules = preload("res://presentation/kit/prop_rules.gd")
const Lift = preload("res://presentation/kit/pieces/lift.gd")
const Pulley = preload("res://presentation/kit/pieces/pulley.gd")
const TautBridge = preload("res://presentation/kit/pieces/taut_bridge.gd")
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const BridgeTops = preload("res://tests/bridge_tops.gd")
const IslandWorld = preload("res://presentation/island_world.gd")
const HomeStage = preload("res://presentation/home_stage.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LevelStages = preload("res://tests/level_tools/level_stages.gd")
const Main = preload("res://main.gd")
const ClosingWarning = preload("res://presentation/kit/closing_warning.gd")
const Raft = preload("res://presentation/kit/pieces/raft.gd")
const Swing = preload("res://presentation/kit/pieces/swing.gd")
const NewPieces = preload("res://presentation/kit/new_pieces.gd")
const SwingSpan = preload("res://presentation/kit/pieces/swing_span.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")
const Socket = preload("res://presentation/kit/pieces/socket.gd")
const Motion = preload("res://presentation/kit/motion.gd")
## Frames (at 60 a second) that outlast any arrival's overshoot.
const SETTLE_FRAMES := int(Motion.ARRIVAL_SECONDS * 60.0) + 2
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const JourneyWorld = preload("res://presentation/journey_world.gd")
const AT := Vector3(1, 0.5, 2)
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	_check_resolver()
	_check_published()
	var holder := Node3D.new()
	root.add_child(holder)
	_check_every_style(holder)
	_check_machines(holder)
	_check_valve(holder)
	_check_selector_props(holder)
	_check_goal_light(holder)
	_check_goal_pads(holder)
	_check_squircle(holder)
	_check_arrivals(holder)
	_check_swings(holder)
	_check_swing_span(holder)
	_check_taut(holder)
	_check_roped_decks(holder)
	_check_taut_gate(holder)
	_check_taut_sway(holder)
	_check_taut_waterline(holder)
	await _check_bridge_clear()
	_check_closing_fade(holder)
	holder.free()
	print("PIECE STYLES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A pin, then the dressing's field, its picks, its theme's picks, then the
## plain default; a name the slot does not offer is passed over.
func _check_resolver() -> void:
	for slot: String in PieceStyles.SLOTS:
		_check(slot in Styles.LOOK_SLOTS and Styles.has_style(slot, str(Styles.DEFAULT_PICKS[slot])), "Piece slot %s is a look slot with a default style" % slot)
		for theme: String in Themes.THEMES: _check(Styles.has_style(slot, str(Themes.THEMES[theme].picks.get(slot, ""))), "Theme %s picks a %s style" % [theme, slot])
	var pinned := {PieceStyles.PINS: {"chain": "winch", "wheel": "winch"}}
	var dressed := DressingCatalog.resolve({"lever": "bolt", "picks": {"lever": "brass"}, "theme": "harbour"})
	_check(PieceStyles.style("lever", "chain", pinned, dressed) == "winch", "A pin wins")
	_check(PieceStyles.style("lever", "other", pinned, dressed) == "bolt", "The dressing's own field comes next")
	_check(PieceStyles.style("lever", "other", {}, DressingCatalog.resolve({"picks": {"lever": "winch"}, "theme": "harbour"})) == "winch", "Then the dressing's picks")
	_check(PieceStyles.style("pad", "step", {}, DressingCatalog.resolve({"theme": "harbour"})) == str(Themes.THEMES.harbour.picks.pad), "Then the theme's picks")
	_check(PieceStyles.style("goal", "bell", {}, {}) == "crest" and PieceStyles.style("lever", "x", {}, {}) == "plain", "Then the plain default")
	_check(PieceStyles.style("selector", "wheel", pinned, {}) == "plain", "A pin the slot does not offer falls through")
	_check(PieceStyles.control_slot({"kind": "selector"}) == "selector" and PieceStyles.control_slot({}) == "lever", "A control fills the selector or the lever slot")
	_check(PieceStyles.problems({PieceStyles.PINS: {"a": "winch", "b": "teapot"}}) == ["No piece style teapot for b"], "An unknown pin is named")
	# A resolved dressing carries each piece slot's pick, as every look slot.
	var resolved := DressingCatalog.resolve({"theme": "harbour"})
	for slot: String in PieceStyles.SLOTS: _check(str(resolved.get(slot, "")) == str(Themes.THEMES.harbour.picks[slot]), "A themed dressing carries its %s pick" % slot)

## Every chapter's pins name real styles, and its dressing's piece fields too.
func _check_published() -> void:
	for key: String in Index.keys():
		_check(PieceStyles.problems(Index.data(key)).is_empty(), "%s pins real piece styles: %s" % [key, PieceStyles.problems(Index.data(key))])
		var dressing := DressingCatalog.for_key(key)
		for slot: String in PieceStyles.SLOTS:
			if dressing.has(slot): _check(Styles.has_style(slot, str(dressing[slot])), "%s's dressing picks a real %s style" % [key, slot])

## One build per style: it stands on its spot under the parent, keeps the
## handles its world reads, and a name its kit does not know builds plain.
func _check_every_style(holder: Node3D) -> void:
	for style: String in Styles.SLOTS.lever:
		var piece: RefCounted = Lever.build(style, AT, holder, {"owner": "p1"})
		_check(piece.style == style and piece.root.get_parent() == holder and piece.root.position == AT and piece.anchor.get_parent() == holder, "Lever %s stands on its spot" % style)
		_check(not piece.moving_parts().is_empty() and _meshes(piece.root) > 0, "Lever %s builds and keeps its moving parts" % style)
	for style: String in Styles.SLOTS.selector:
		var piece: RefCounted = Selector.build(style, AT, holder, {"owner": "p0", "values": ["off", "rose", "moss"], "marks": [0, 1, 2], "id": "s"})
		_check(piece.style == style and piece.root.get_parent() == holder and piece.anchor.get_parent() == holder, "Selector %s stands on its spot" % style)
		_check(not piece.moving_parts().is_empty() and _meshes(piece.root) > 0, "Selector %s builds and keeps its moving parts" % style)
	for style: String in Styles.SLOTS.pad:
		var piece: RefCounted = Pad.build(style, AT, 0.32, holder, {"owner": "p0", "id": "step"})
		_check(piece.style == style and piece.rim is MeshInstance3D and piece.moving_parts().has(piece.rim), "Pad %s keeps the rim its world lights" % style)
		_check(PadChecks.outline_fits(piece) and piece.at == AT and is_equal_approx(piece.radius, 0.32), "Pad %s's outline is drawn at its radius: a board's square, a pan's round" % style)
	_check(Styles.DEFAULT_PICKS.pad == Pad.DEFAULT_STYLE and Pad.DEFAULT_STYLE == "board", "Every pad is the board that presses down unless a block names a crank board or a pan")
	_check(Pad.build("pan", AT, 0.36, holder, {"heavy": true}).style == "woven_mat" and Styles.DEFAULT_PICKS.ball_pad == "woven_mat", "A ball pad that is not given a ball style is the woven mat")
	for style: String in Styles.SLOTS.ball_pad:
		var ball_pad: RefCounted = Pad.build(style, AT, 0.36, holder, {"heavy": true, "id": "weight"})
		var top := 0.0
		var reach := 0.0
		for leaf: Node in ball_pad._dish.find_children("*", "MeshInstance3D", true, false):
			if leaf == ball_pad.rim: continue
			var box: AABB = (leaf as MeshInstance3D).mesh.get_aabb()
			top = maxf(top, box.end.y)
			reach = maxf(reach, maxf(maxf(absf(box.position.x), box.end.x), maxf(absf(box.position.z), box.end.z)))
		_check(ball_pad.style == style and style in Pad.BALL_STYLES and Pad.build(style, AT, 0.36, holder, {"id": "plate"}).style == "board", "Ball pad %s is a ball pad's style only" % style)
		_check(top > 0.01 and top <= 0.05 + 1e-4 and reach <= 0.36 + 1e-4, "Ball pad %s keeps its lip at 5 cm and its foot inside the 36 cm radius" % style)
		_check(ball_pad.rim is MeshInstance3D and ball_pad.moving_parts().has(ball_pad.rim) and ball_pad.rim.mesh.get_aabb().end.y + ball_pad.rim.position.y <= 0.05 + 1e-4, "Ball pad %s keeps a low lit rim on its lip" % style)
		ball_pad.set_held(true, true)
		_check(is_zero_approx(ball_pad._dish.position.y), "Ball pad %s does not sink under the ball" % style)
	# The board's top never sinks to the floor, even at the bottom of a press's
	# dip, so a pad never vanishes under a pip (owner, 2026-11-21).
	_check(Pad.BOARD_TOP - Pad.BOARD_SINK - Pad.DIP * 1.05 > 0.0, "A pressed board's top stays above the floor")
	for style: String in Styles.SLOTS.goal:
		var piece: RefCounted = Goal.build(style, AT, 0.28, holder)
		_check(piece.style == style and piece.bell is MeshInstance3D and piece.ring is MeshInstance3D and piece.light.get_parent() == holder and piece.root.is_ancestor_of(piece.bell), "Goal %s keeps its bell, ring and light" % style)
		_check((is_equal_approx((piece.ring.mesh as TorusMesh).outer_radius, 0.28 + 0.025) if style == "planter" else (piece.ring.mesh.get_aabb().end.x > Goal.plate_extent(0.28, style).x and piece.ring.mesh.get_aabb().end.x <= Goal.base_extent(0.28, style).x)) and piece.root.position == AT, "Goal %s rings the goal's exact spot, a squircle round its plate" % style)
		_check(is_zero_approx(piece.light.light_energy), "Goal %s is built unlit" % style)
	for style: String in Styles.SLOTS.lift:
		var piece: RefCounted = Lift.build(style, Rect2(-1.0, -0.9, 2.0, 1.8), 0.0, 1.6, holder, {"drive": Vector3(-3.0, 0, -1.3)})
		_check(piece.style == style and piece.root.get_parent() == holder and piece.moving_parts().has(piece.root) and _meshes(piece.root) > 0, "Lift %s builds its deck and keeps it moving" % style)
		piece.set_height(0.8)
		_check(is_equal_approx(piece.root.position.y, 0.8), "Lift %s's deck stands at the shown height" % style)
	_check(Lift.build("teapot", Rect2(0, 0, 1, 1), 0.0, 1.0, holder).style == "plain", "An unknown lift style builds plain")
	_check(Lever.build("teapot", AT, holder).style == "plain" and Selector.build("teapot", AT, holder).style == "plain" and Pad.build("teapot", AT, 0.3, holder).style == "board" and Goal.build("teapot", AT, 0.3, holder).style == "crest", "An unknown style builds the default")
	for style: String in Styles.SLOTS.pulley:
		var post: RefCounted = Pulley.build(style, AT, holder)
		_check(post.style == style and post.root.get_parent() == holder and post.root.position == AT and post.weight.get_parent() == post.root and is_equal_approx(post.weight.position.y, Pulley.REST_Y), "Pulley %s stands on its spot, its weight hung" % style)
		var rope: MeshInstance3D = post.moving_parts()[0]
		for laid: bool in [true, false]:
			post.weight.position.y = Pulley.REST_Y - (0.7 if laid else 0.0)
			post.set_laid(laid)
			_check(is_equal_approx(rope.position.y - rope.scale.y * 0.5, post.weight.position.y + post._hang) and rope.position.y + rope.scale.y * 0.5 <= post.anchor_lift() + 0.001, "Pulley %s's rope runs from its wheel to its weight (laid %s)" % [style, laid])
			var glass: MeshInstance3D = post._glass
			if glass != null: _check((glass.material_override as StandardMaterial3D).emission_enabled == laid, "Pulley %s's lantern glows only while laid" % style)
	_check(Pulley.build("teapot", AT, holder).style == Pulley.STYLES[0] and Pulley.build("lantern_hook", AT, holder)._glass != null and Pulley.build("little_roof", AT, holder)._glass == null, "An unknown pulley builds the first style; only the lantern has a glass")
	# A hanger lays its coil only wholly on a floor by its foot: a roomy floor, then one whose edge runs too close.
	var roomy: Array[Rect2] = [Rect2(-2.0, -2.0, 1.95, 2.5)]
	var narrow: Array[Rect2] = [Rect2(-2.0, -2.0, 1.95, 2.1)]
	var coils := func(ground: Array[Rect2]) -> Array: return Pulley.build("theme_hanger", AT, holder, ground).root.find_children("Coil*", "", false, false)
	_check(coils.call(roomy).size() == Pulley.COIL_RINGS.size() and coils.call(narrow).is_empty() and coils.call([] as Array[Rect2]).is_empty(), "A hanger lays its rope coil only where a floor at its foot holds it clear of the edges")
	# A wall built later in front of the coil (toward the camera) takes it away; one behind it does not.
	var kept := func(wall: AABB) -> int:
		var post: RefCounted = Pulley.build("theme_hanger", AT, holder, roomy)
		post.drop_unseen([wall] as Array[AABB])
		return post.root.find_children("Coil*", "", false, false).size()
	var spot := AT + Vector3(Pulley.COIL_AT.x, 0, Pulley.COIL_AT.y)
	_check(kept.call(AABB(spot + Vector3(-1.0, 0, 0.25), Vector3(2.0, 0.6, 0.1))) == 0 and kept.call(AABB(spot + Vector3(-1.0, 0, -0.45), Vector3(2.0, 0.6, 0.1))) == Pulley.COIL_RINGS.size(), "A wall in front hides a hanger's coil and leaves it out; a wall behind keeps it")

## A handle snaps; a machine stands inside its lever's reach, its anchor puts
## a bubble's tail on its top, and a pull eases over PULL_SECONDS to the pose
## a snapped pull shows (so a replay agrees) and comes back as built.
func _check_machines(holder: Node3D) -> void:
	_check(is_equal_approx(Lever.KNOB_REACH, JourneyWorld.KNOB.y + JourneyWorld.KNOB_RADIUS), "A machine's tail point is journey_world's knob point")
	for style: String in Lever.HANDLES:
		var handle: RefCounted = Lever.build(style, AT, holder)
		handle.set_pulled(true)
		_check(handle.moving() and is_equal_approx(handle.anchor.rotation.z, -Lever.TILT), "A %s handle snaps over when pulled, then settles" % style)
		var deepest := 0.0
		for frame in range(SETTLE_FRAMES):
			handle.advance(1.0 / 60.0)
			deepest = minf(deepest, handle.anchor.rotation.z + Lever.TILT)
		var thrown: RefCounted = Lever.build(style, AT, holder)
		thrown.set_pulled(true, true)
		_check(not handle.moving() and _pose(handle.root) == _pose(thrown.root) and deepest < -0.5 * Lever.HANDLE_OVER, "A thrown %s handle swings past its stop and rests exactly pulled (%.3f)" % [style, deepest])
		handle.set_value(1)
		_check(is_equal_approx(handle.anchor.rotation.z, Lever.TILT), "A %s selector handle stands back for any value but the first" % style)
		handle.set_value(0, true)
		_check(not handle.moving() and is_equal_approx(handle.anchor.rotation.z, -Lever.TILT), "A %s handle thrown at once (a seek, reduced motion) never swings" % style)
	for style: String in Lever.MACHINES:
		var look: RefCounted = Lever.build(style, AT, holder)
		var built := _pose(look.root)
		var top := _top(look.root)
		_check(_inside(look.root, Lever.EAST_SIDE), "The %s stays inside its lever's reach" % style)
		var tail: float = look.anchor.position.y + Lever.KNOB_REACH - look.root.position.y
		_check(absf(tail - top) < 0.03, "The %s's anchor puts a bubble's tail on its top (%.3f, %.3f)" % [style, tail, top])
		look.set_pulled(true)
		_check(look.moving() and look.shown() == 0.0, "A pull eases from where the %s stands" % style)
		for frame in range(int(ceil(Lever.PULL_SECONDS * 60.0)) + 1 + SETTLE_FRAMES): look.advance(1.0 / 60.0)
		var eased := _pose(look.root)
		_check(not look.moving() and look.shown() == 1.0 and eased != built, "The %s's pull plays out and rests pulled" % style)
		var snapped: RefCounted = Lever.build(style, AT, holder)
		snapped.set_pulled(true, true)
		_check(_pose(snapped.root) == eased and _inside(snapped.root, Lever.EAST_SIDE), "An eased and a snapped %s pull end in the same pose, inside its reach" % style)
		look.set_pulled(false, true)
		_check(_pose(look.root) == built, "Let go, the %s is back as it was built" % style)

## A valve: a dial mark per value, its arrow eased or snapped to the same turn,
## its first value snapped, its sign spot up behind it.
func _check_valve(holder: Node3D) -> void:
	var valve: RefCounted = Selector.build("valve", AT, holder, {"owner": "p0", "marks": [0, 1, 2, 3]})
	_check(_inside(valve.root, Selector.REACH), "The valve stays inside its selector's reach")
	var pointer: MeshInstance3D = valve.wheel().find_child("WheelPointer", false, false)
	var wheel_top: float = (valve.root.global_transform.affine_inverse() * pointer.global_transform * pointer.get_aabb()).end.y
	_check(absf(valve.anchor.position.y + Lever.KNOB_REACH - valve.root.position.y - wheel_top) < 0.03, "The valve's anchor puts a bubble's tail on its wheel")
	var ticks: Array = valve.root.find_children("*", "MeshInstance3D", false, false).filter(func(node: Node) -> bool: return ((node as MeshInstance3D).material_override as StandardMaterial3D).albedo_color == Parts.MARK)
	_check(ticks.size() == 0 + 1 + 2 + 3 + 1, "The dial marks a bar for the first value and one, two, three bands for the rest (%d)" % ticks.size())
	valve.set_value(1)
	_check(not valve.moving() and is_equal_approx(valve.wheel().rotation.y, Selector.value_angle(1, 4)), "A valve's first value snaps, never sweeping in")
	valve.set_value(3)
	_check(valve.moving(), "A later value eases")
	for frame in range(60 + SETTLE_FRAMES): valve.advance(1.0 / 60.0)
	var snapped: RefCounted = Selector.build("valve", AT, holder, {"marks": [0, 1, 2, 3]})
	snapped.set_value(0)
	snapped.set_value(3, true)
	_check(not valve.moving() and is_equal_approx(valve.wheel().rotation.y, -Selector.VALVE_SWEEP) and _pose(snapped.root) == _pose(valve.root), "The valve's arrow turns to the last value, eased or snapped alike")
	valve.set_pulled(true, true)
	_check(is_equal_approx(valve.wheel().rotation.y, -Selector.VALVE_SWEEP), "A pull leaves a valve as it is")
	var sign: Vector3 = valve.sign_point() - valve.root.position
	_check(sign.y > wheel_top and sign.z < -0.1, "The valve's sign stands up behind it, over its wheel")

## A lamp shows its value's colour, lit, and goes dark for a value it has no
## colour for; a shutter slides down for "down" and up otherwise.
func _check_selector_props(holder: Node3D) -> void:
	for style: String in ["lamp_post", "gate_arch"]:
		var lamp: RefCounted = Selector.build(style, AT, holder, {"values": ["off", "rose", "moss"], "id": "hall"})
		lamp.set_value(1)
		var mat := lamp.lamp().material_override as StandardMaterial3D
		_check(lamp.lamp().name == "Lamp_hall" and mat.albedo_color == Selector.LAMP_COLORS.rose and mat.emission_enabled and lamp.lamp().get_meta("value") == "rose", "A %s lights its value's colour" % style)
		lamp.set_value(0)
		mat = lamp.lamp().material_override as StandardMaterial3D
		_check(mat.albedo_color == Selector.LAMP_COLORS.off and not mat.emission_enabled, "A %s goes dark at a value with no colour" % style)
		var lean: float = lamp.anchor.rotation.z
		_check(is_equal_approx(absf(lean), Lever.TILT) and Selector.handle_side(Vector3(-sin(lean), cos(lean), 0), Basis.IDENTITY, Vector3(3, 13, 10)) < 0.0, "A %s's lever shows the first value leaning left on screen, over its first pill" % style)
	var shutter: RefCounted = Selector.build("shutter", AT, holder, {"values": ["up", "down"]})
	var board: Node3D = shutter.root.find_child("PorchShutterBoard", false, false)
	shutter.set_value(1)
	var down := board.position.y
	shutter.set_value(0)
	_check(board.get_meta("down") == false and is_equal_approx(down, Selector.SHUTTER_DOWN) and is_equal_approx(board.position.y, Selector.SHUTTER_UP), "The shutter slides down and back up with its value")

## A goal lights once its stage is done: ring and ornament glow, its light
## comes up, a window opens, a bell rings once (never on an immediate
## light, which a seek, a retry and a replay snap to); put out, all of it goes
## back.
func _check_goal_light(holder: Node3D) -> void:
	for style: String in Styles.SLOTS.goal:
		var goal: RefCounted = Goal.build(style, AT, 0.28, holder)
		goal.set_lit(true)
		var shutters: Array = goal.window.get("shutters", [])
		_check((goal.ring.material_override as StandardMaterial3D).emission_enabled and (goal.bell.material_override as StandardMaterial3D).emission_enabled and goal.light.light_energy > 0.0 and goal.bell.get_meta("lit"), "Goal %s lights" % style)
		_check(shutters.all(func(shutter: Node3D) -> bool: return not is_zero_approx(shutter.rotation.y)), "Goal %s opens any shutters it has" % style)
		if goal.chime != null:
			var swing: Node3D = goal.chime.swing
			_check(goal.moving() and goal.moving_parts().has(swing), "Goal %s rings as it lights, and keeps its swing whole" % style)
			goal.advance(Goal.Bell.STRIKE)
			_check(swing.rotation.x > 0.1, "Goal %s's bell swings out by its strike" % style)
			goal.set_lit(true)
			_check(goal.moving(), "Goal %s rings on while it stays lit" % style)
			goal.advance(Goal.Bell.RING_TIME)
			_check(not goal.moving() and is_zero_approx(swing.rotation.x), "Goal %s's bell comes back to rest" % style)
		goal.set_lit(false)
		_check(not (goal.ring.material_override as StandardMaterial3D).emission_enabled and is_zero_approx(goal.light.light_energy) and not goal.bell.get_meta("lit"), "Goal %s goes out" % style)
		goal.set_lit(true, true)
		_check(not goal.moving(), "Goal %s lit at once (a seek) stays still" % style)

func _meshes(node: Node) -> int:
	return node.find_children("*", "MeshInstance3D", true, false).size()

## Every mesh under `node` inside the 28 cm reach of its spot, east no further
## than `east`, and nothing below its floor.
func _inside(node: Node3D, east: float) -> bool:
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = node.global_transform.affine_inverse() * (mesh as MeshInstance3D).global_transform * (mesh as MeshInstance3D).get_aabb()
		if box.position.x < -Lever.REACH - 0.001 or box.end.x > east + 0.001 or absf(box.position.z) > Lever.REACH or absf(box.end.z) > Lever.REACH or box.position.y < -0.001: return false
	return true

func _top(node: Node3D) -> float:
	var top := -INF
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (node.global_transform.affine_inverse() * (mesh as MeshInstance3D).global_transform * (mesh as MeshInstance3D).get_aabb()).end.y)
	return top

## Every mesh's transform under `node`, rounded to 0.1 mm.
## Arrivals (Motion.arrival through piece.gd): a raft, a lift and a pressed
## pad run past their stop and settle back to exactly where a snap puts it,
## and with reduced motion never pass it, each resting exactly as before.
func _check_arrivals(holder: Node3D) -> void:
	var stops: Array[Vector3] = [Vector3(0, 0.3, 0), Vector3(1.5, 0.3, 0)]
	var raft: RefCounted = Raft.build("logs", stops, Vector2(0.8, 0.8), holder)
	raft.set_value(1)
	var furthest := 0.0
	for frame in range(120 + SETTLE_FRAMES):
		raft.advance(1.0 / 60.0)
		furthest = maxf(furthest, raft.root.position.x)
	_check(not raft.moving() and raft.root.position == stops[1] and furthest > stops[1].x, "A raft drifts past its stop (%.3f) and rests exactly on it" % furthest)
	var lift: RefCounted = Lift.build("plain", Rect2(0, 0, 1, 1), 0.0, 1.0, holder)
	lift.set_height(1.0)
	lift.arrive(1.0)
	var highest := 0.0
	while lift.moving():
		lift.advance(1.0 / 60.0)
		highest = maxf(highest, lift.root.position.y)
	_check(lift.root.position.y == 1.0 and highest > 1.0 and highest - 1.0 <= 1.5 * Lift.OVER, "A lift bobs a little past its stop (%.4f) and rests exactly on it" % highest)
	for style: String in Pad.STYLES:
		var pad: RefCounted = Pad.build(style, AT, 0.3, holder)
		var still: RefCounted = Pad.build(style, AT, 0.3, holder)
		still.set_held(true, true)
		pad.set_held(true)
		var dipped := 0.0
		var rest: float = pad._dish.position.y
		while pad.moving():
			pad.advance(1.0 / 60.0)
			dipped = minf(dipped, pad._dish.position.y - rest)
		_check(dipped < -0.5 * Pad.DIP and _pose(pad.root) == _pose(still.root), "A pressed %s pad dips (%.4f) and springs back to exactly its held place" % [style, dipped])
		pad.set_held(false)
		pad.set_held(true, true)
		_check(not pad.moving(), "A %s pad held at once never dips" % style)

## Every roped deck style (deck.gd ROPED: "rope" and the pale "plank_walk") is laid the same way, along either axis:
## planks over the open gap, one hand and foot rope rig the deck bends, four end posts from rope_ends, and the
## taut bridge hangs it slack while shut, its middle under its ends.
func _check_roped_decks(holder: Node3D) -> void:
	_check(Deck.ROPED.all(func(style: String) -> bool: return Deck.STYLES.has(style)), "Every roped deck style is a deck style")
	for style: String in Deck.ROPED:
		for across_x: bool in [true, false]:
			var where := "%s along %s" % [style, "x" if across_x else "z"]
			var deck := Node3D.new()
			holder.add_child(deck)
			Deck.lay(style, deck, 1.0 if across_x else 4.0, 4.0 if across_x else 1.0, across_x, -2.0, 2.0)
			var rig := deck.find_children("RopeRig", "MeshInstance3D", false, false)
			_check(rig.size() == 1 and rig[0].has_meta("rope_rig"), "A %s deck has one rope rig" % where)
			_check(_meshes(deck) >= 6, "A %s deck lays its planks (%d meshes)" % [where, _meshes(deck)])
			var ends := Deck.rope_ends(holder, Vector3.ZERO, 1.0 if across_x else 4.0, 4.0 if across_x else 1.0, across_x, -2.0, 2.0)
			_check(ends.get_child_count() == 4, "A %s deck stands on four end posts (%d)" % [where, ends.get_child_count()])
			var piece: RefCounted = TautBridge.build(deck, across_x, -2.0, 2.0)
			piece.set_open(false, true)
			_check(piece.slack() > 0.2 and piece.moving_parts().size() > 0, "A %s deck hangs slack while shut" % where)
			ends.free()
			# Posts set in from an end (a deck whose ends have no ground past them) stand on the deck, inside it.
			var inset := Deck.rope_ends(holder, Vector3.ZERO, 1.0 if across_x else 4.0, 4.0 if across_x else 1.0, across_x, -2.0, 2.0, Vector2(Deck.POST_OUT, -0.3))
			var set_in := inset.get_children().filter(func(post: Node) -> bool: return absf(((post as Node3D).position.x if across_x else (post as Node3D).position.z) - 1.7) < 0.001)
			_check(set_in.size() == 2, "A %s deck can set its high end's posts 0.3 m in from the end (%d)" % [where, set_in.size()])
			inset.free()
			deck.free()
	var walk := Node3D.new()
	holder.add_child(walk)
	Deck.lay("plank_walk", walk, 4.0, 1.0, true, -2.0, 2.0)
	var pale := walk.find_children("*", "MeshInstance3D", false, false).filter(func(mesh: Node) -> bool: return (mesh as MeshInstance3D).mesh is BoxMesh)
	_check(pale.size() >= 16, "The plank walk is pale boards a quarter metre along the walk and two lit edge strips (%d)" % pale.size())
	walk.free()

## A held crossing's deck is pulled taut (kit/pieces/taut_bridge.gd), along
## either axis: shut, it hangs slack, its middle plank its slack() under the
## banks and level, the planks toward the ends higher and tilted to the curve,
## and its long rail drawn as bent lengths along it; opening, the sag eases out
## over SECONDS, bows up a little past level and settles, after which every
## part stands exactly as laid and the rail is whole again; shutting sags it
## back; a part laid later is found; an immediate call or reduce motion snaps.
func _check_taut(holder: Node3D) -> void:
	for across_x: bool in [true, false]:
		var deck := Node3D.new()
		deck.position = Vector3(2.0, 0.0, -1.0)
		holder.add_child(deck)
		var planks: Array[MeshInstance3D] = []
		for index in range(8):
			var along := -0.875 + 0.25 * float(index)
			planks.append(Parts.box(Vector3(0.24, 0.1, 1.0) if across_x else Vector3(1.0, 0.1, 0.24), Parts.TIMBER, Vector3(along, -0.05, 0.0) if across_x else Vector3(0.0, -0.05, along), deck))
		var rail := Parts.box(Vector3(2.0, 0.03, 0.03) if across_x else Vector3(0.03, 0.03, 2.0), Parts.CREAM, Vector3(0.0, 0.5, 0.45) if across_x else Vector3(0.45, 0.5, 0.0), deck)
		var rests: Array = planks.map(func(plank: MeshInstance3D) -> Transform3D: return plank.transform)
		var piece: RefCounted = TautBridge.build(deck, across_x, -1.0, 1.0)
		var where := "along x" if across_x else "along z"
		var middle: MeshInstance3D = planks[4]
		var end: MeshInstance3D = planks[0]
		# The rail's bent lengths are the instances of one multimesh, not a node each.
		var bent: MultiMeshInstance3D = (piece.root as Node3D).get_node("Bend0")
		var lowest := func() -> float: return piece.bent_lengths(0).map(func(placed: Transform3D) -> float: return placed.origin.y).min()
		piece.set_open(false, true)
		# Standing still, the deck is a few merged meshes; its own parts come back to be read.
		var drawn := deck.find_children("*", "MeshInstance3D", true, false).filter(func(mesh: Node) -> bool: return (mesh as MeshInstance3D).is_visible_in_tree()).size()
		_check(drawn <= 2, "Shut %s: a deck standing still draws a mesh per look, not one per plank (%d)" % [where, drawn])
		var baked: ArrayMesh = ((piece.root as Node3D).get_node("Baked") as MeshInstance3D).mesh
		var tones: Dictionary = {}
		if baked.get_surface_count() == 1:
			for tone: Color in baked.surface_get_arrays(0)[Mesh.ARRAY_COLOR]: tones[tone.to_html(false)] = true
		_check(tones.size() == 2 and tones.has(Parts.TIMBER.to_html(false)) and tones.has(Parts.CREAM.to_html(false)), "Shut %s: its planks and rail, alike but for colour, share one surface coloured by vertex" % where)
		piece.unbake()
		var tilt: float = absf(end.basis.get_euler().z if across_x else end.basis.get_euler().x)
		_check(deck.visible and absf(middle.position.y - (-0.05 - piece.slack() * 0.984375)) < 0.01 and end.position.y > middle.position.y + 0.2 and tilt > 0.2 and absf(middle.basis.get_euler().length()) < 0.3, "Shut %s: the deck hangs slack, its middle under the banks (%.2f m) and its end planks higher and tilted to the curve" % [where, middle.position.y])
		_check(not rail.visible and bent.multimesh.instance_count == clampi(ceili(2.0 / TautBridge.BEND), 2, TautBridge.BENDS) and bent.visible and lowest.call() < 0.5 - piece.slack() * 0.8, "Shut %s: its rail bends along the curve in short lengths" % where)
		piece.set_open(true)
		var frames := 0
		var halfway := false
		var bowed := false
		while piece.moving() and frames < 600:
			piece.advance(1.0 / 60.0)
			frames += 1
			if frames == int(TautBridge.SECONDS * 30.0): halfway = middle.position.y < -0.1 and middle.position.y > -0.05 - piece.slack() + 0.05
			if middle.position.y > -0.05 + 0.005: bowed = true
		piece.unbake()
		var laid := range(8).all(func(index: int) -> bool: return planks[index].transform == rests[index])
		_check(halfway and bowed and absf(frames - (TautBridge.SECONDS + Motion.ARRIVAL_SECONDS) * 60.0) <= 2.0, "Opening %s: the sag eases out over %.1f s and the deck bows past level and settles (%d frames)" % [where, TautBridge.SECONDS, frames])
		_check(laid and rail.visible and not bent.visible, "Open %s: every part stands exactly as laid and the rail is whole" % where)
		piece.set_open(false)
		piece.advance(TautBridge.SECONDS * 0.5)
		_check(piece.moving() and middle.position.y < -0.1 and not rail.visible, "Shutting %s: the deck sags back down" % where)
		piece.set_open(true, true)
		var rope := Parts.box(Vector3(2.0, 0.02, 0.02) if across_x else Vector3(0.02, 0.02, 2.0), Parts.CREAM, Vector3(0.0, 0.5, -0.45) if across_x else Vector3(-0.45, 0.5, 0.0), deck)
		piece.set_open(false, true)
		piece.unbake()
		_check(not rope.visible and (piece.root as Node3D).has_node("Bend1"), "A rope laid on the deck %s later bends with it too" % where)
		piece.reduced_motion = true
		piece.set_open(true)
		piece.unbake()
		_check(not piece.moving() and range(8).all(func(index: int) -> bool: return planks[index].transform == rests[index]), "With reduce motion %s, the deck is pulled taut at once" % where)
		deck.free()

## A crossing over a spillway is a gate (TautBridge.raise_leaves), along either axis: shut, its two halves
## stand raised from their banks (every part as high as laid or higher, the planks nearest the middle the
## highest, the two sides mirrored), nothing hangs (slack() is 0); open, every part stands exactly as laid
## and the halves meet as one deck.
func _check_taut_gate(holder: Node3D) -> void:
	for across_x: bool in [true, false]:
		var deck := Node3D.new()
		holder.add_child(deck)
		var planks: Array[MeshInstance3D] = []
		for index in range(8):
			var along := -0.875 + 0.25 * float(index)
			planks.append(Parts.box(Vector3(0.24, 0.1, 1.0) if across_x else Vector3(1.0, 0.1, 0.24), Parts.TIMBER, Vector3(along, -0.05, 0.0) if across_x else Vector3(0.0, -0.05, along), deck))
		var rail := Parts.box(Vector3(2.0, 0.03, 0.03) if across_x else Vector3(0.03, 0.03, 2.0), Parts.CREAM, Vector3(0.0, 0.5, 0.45) if across_x else Vector3(0.45, 0.5, 0.0), deck)
		var rests: Array = planks.map(func(plank: MeshInstance3D) -> Transform3D: return plank.transform)
		var piece: RefCounted = TautBridge.build(deck, across_x, -1.0, 1.0)
		piece.raise_leaves()
		var where := "along x" if across_x else "along z"
		piece.set_open(false, true)
		piece.unbake()
		var height := func(index: int) -> float: return planks[index].position.y
		var never_lower := range(8).all(func(index: int) -> bool: return planks[index].position.y >= (rests[index] as Transform3D).origin.y - 0.001)
		var mirrored := absf(height.call(3) - height.call(4)) < 0.001 and absf(height.call(0) - height.call(7)) < 0.001
		_check(piece.raised() and is_zero_approx(piece.slack()) and is_zero_approx(piece.sag()) and never_lower and mirrored and height.call(3) > height.call(0) + 0.3 and height.call(3) > 0.4, "Shut gate %s: both halves stand raised from their banks, the middle planks highest (%.2f m)" % [where, height.call(3)])
		var tilted: float = absf(planks[3].basis.get_euler().z if across_x else planks[3].basis.get_euler().x)
		_check(absf(tilted - TautBridge.RAISED) < 0.01 and not rail.visible and piece.bent_lengths(0).all(func(placed: Transform3D) -> bool: return placed.origin.y >= 0.5 - 0.1), "Shut gate %s: each half is one stiff leaf turned up by RAISED, its rail with it" % where)
		piece.set_open(true)
		var frames := 0
		while piece.moving() and frames < 600:
			piece.advance(1.0 / 60.0)
			frames += 1
		piece.unbake()
		_check(range(8).all(func(index: int) -> bool: return planks[index].transform == rests[index]) and rail.visible, "Open gate %s: every part stands exactly as laid, one deck" % where)
		deck.free()

## A deck sunk into water sways (TautBridge.set_sunk, sway_to): its middle runs slide across the crossing from
## the clock they are given, the runs on the banks never move, the slide never exceeds SWAY and is the same at
## the same clock however it is reached; NAN, or lifting the deck out, puts them back as laid.
func _check_taut_sway(holder: Node3D) -> void:
	for across_x: bool in [true, false]:
		var deck := Node3D.new()
		holder.add_child(deck)
		for index in range(8):
			var along := -0.875 + 0.25 * float(index)
			Parts.box(Vector3(0.24, 0.1, 1.0) if across_x else Vector3(1.0, 0.1, 0.24), Parts.TIMBER, Vector3(along, -0.05, 0.0) if across_x else Vector3(0.0, -0.05, along), deck)
		var piece: RefCounted = TautBridge.build(deck, across_x, -1.0, 1.0)
		piece.set_open(false, true)
		var where := "along x" if across_x else "along z"
		var runs := func() -> Array: return (piece.root as Node3D).get_children().filter(func(node: Node) -> bool: return node is MeshInstance3D)
		_check(runs.call().size() == 1, "A shut deck not in water stays one baked mesh per look %s" % where)
		piece.set_sunk(true)
		_check(piece.is_sunk() and runs.call().size() == TautBridge.SWAY_EDGES.size() + 1, "A sunk deck %s is baked in runs of its gap (%d)" % [where, runs.call().size()])
		var slid := func() -> Array: return runs.call().map(func(node: Node3D) -> float: return node.position.z if across_x else node.position.x)
		piece.sway_to(1.7)
		var first: Array = slid.call()
		piece.sway_to(1.7 + TautBridge.SWAY_SECONDS)
		var again: Array = slid.call()
		var most := 0.0
		for value: float in first: most = maxf(most, absf(value))
		_check(most > 0.005 and most <= TautBridge.SWAY + 0.0001 and first[0] == 0.0 and first[first.size() - 1] == 0.0 and range(first.size()).all(func(index: int) -> bool: return absf(first[index] - again[index]) < 0.0001), "A sunk deck %s sways slowly within %.0f cm and a clock a turn later shows the same (%.1f cm)" % [where, TautBridge.SWAY * 100.0, most * 100.0])
		var foam := (piece.root as Node3D).get_node_or_null("Waterline") as MultiMeshInstance3D
		_check(foam == null or foam.multimesh.visible_instance_count == 0, "A deck told no water draws no foam %s" % where)
		piece.set_waterline(0.1)
		foam = (piece.root as Node3D).get_node_or_null("Waterline") as MultiMeshInstance3D
		_check(foam != null and foam.multimesh.visible_instance_count == 2 and foam.multimesh.mesh.material is ShaderMaterial, "A sunk deck %s cuts its water twice (down and up its curve), one shared material" % where)
		var cut_at: Vector3 = piece.waterline_cuts()[0]
		_check(absf(cut_at.y + 0.1 - 0.004) < 0.0001, "The foam lies just over the surface %s (%s)" % [where, cut_at])
		piece.set_waterline(NAN)
		_check(foam.multimesh.visible_instance_count == 0, "A deck told no water again draws no foam %s" % where)
		piece.set_waterline(0.1)
		piece.sway_to(NAN)
		_check((slid.call() as Array).all(func(value: float) -> bool: return value == 0.0), "A deck's runs go back where they were laid at NAN %s" % where)
		piece.set_sunk(false)
		_check(not piece.is_sunk() and runs.call().size() == 1, "A deck lifted out of the water is one mesh per look again %s" % where)
		deck.free()

## Where a sunk deck's foam stands against where its drawn planks cross the water: for every deck direction,
## bank-to-bank length, water height and moment of the sway, each end's cut lies on the point where the planks'
## tops (as they are drawn, tilted on the curve) meet the surface, within WATERLINE_SLACK.
const WATERLINE_SLACK := 0.02

func _check_taut_waterline(holder: Node3D) -> void:
	for across_x: bool in [true, false]:
		for gap: float in [3.0, 6.0]:
			var deck := Node3D.new()
			holder.add_child(deck)
			var count := int(gap / 0.25)
			for index in range(count):
				var along := -gap * 0.5 + 0.125 + 0.25 * float(index)
				Parts.box(Vector3(0.24, 0.1, 1.0) if across_x else Vector3(1.0, 0.1, 0.24), Parts.TIMBER, Vector3(along, -0.05, 0.0) if across_x else Vector3(0.0, -0.05, along), deck)
			for side: float in [-0.5, 0.5]:
				Parts.box(Vector3(gap, 0.05, 0.05) if across_x else Vector3(0.05, 0.05, gap), Parts.CREAM, Vector3(0.0, 0.5, side) if across_x else Vector3(side, 0.5, 0.0), deck)
			var piece: RefCounted = TautBridge.build(deck, across_x, -gap * 0.5, gap * 0.5)
			piece.set_open(false, true)
			piece.set_sunk(true)
			var worst := 0.0
			var cuts_seen := 0
			for drop: float in [0.15, 0.35, 0.6]:
				piece.set_waterline(drop)
				for seconds: float in [0.0, 1.3, 2.9, 5.1]:
					piece.sway_to(seconds)
					var truth := _plank_crossings(piece, across_x)
					var cuts: Array[Vector3] = piece.waterline_cuts()
					for side in range(2):
						if is_nan(truth[side][0]) or cuts.size() < 2: continue
						cuts_seen += 1
						var drawn := cuts[side].x if across_x else cuts[side].z
						worst = maxf(worst, maxf(maxf(truth[side][0] - drawn, drawn - truth[side][1]), 0.0))
			_check(cuts_seen == 24 and worst <= WATERLINE_SLACK, "The foam sits where the planks cross the water at both ends %s over %.0f m (worst %.1f cm off, of %d)" % ["along x" if across_x else "along z", gap, worst * 100.0, cuts_seen])
			var unrolled := 0
			var unroll_worst := 0.0
			var placing := 0
			var placing_usec := 0
			for drop: float in [0.15, 0.35, 0.6]:
				for opening: bool in [true, false]:
					piece.set_open(not opening, true)
					piece.set_waterline(drop)
					piece.set_open(opening)
					var frames := 0
					while piece.moving() and frames < 400:
						piece.advance(0.025)
						var began := Time.get_ticks_usec()
						piece._place_foam()
						placing_usec += Time.get_ticks_usec() - began
						placing += 1
						piece.sway_to(0.025 * float(frames))
						frames += 1
						var truth := _plank_crossings(piece, across_x)
						var cuts: Array[Vector3] = piece.waterline_cuts()
						for side in range(2):
							if is_nan(truth[side][0]): continue
							if cuts.size() < 2:
								# Under a centimetre of dip the foam isn't drawn yet; deeper, a missing cut is a miss.
								if _plank_dip(piece) > TautBridge.FOAM_FROM + 0.005: unroll_worst = INF
								continue
							unrolled += 1
							var drawn := cuts[side].x if across_x else cuts[side].z
							unroll_worst = maxf(unroll_worst, maxf(maxf(truth[side][0] - drawn, drawn - truth[side][1]), 0.0))
			_check(unrolled > 100 and unroll_worst <= WATERLINE_SLACK, "The foam keeps to the planks' crossing all through the unroll and the sag %s over %.0f m (worst %.1f cm off, of %d; %.2f ms a frame to place its foam, one multimesh draw)" % ["along x" if across_x else "along z", gap, unroll_worst * 100.0, unrolled, float(placing_usec) / 1000.0 / float(maxi(placing, 1))])
			deck.free()

## How far (m) the lowest of a taut piece's drawn planks' tops stands under the water now (0 when none does).
func _plank_dip(piece: RefCounted) -> float:
	var level := -float(piece._water_drop)
	var dip := 0.0
	for part: Dictionary in piece._parts:
		var node := part.node as MeshInstance3D
		var local := node.mesh.get_aabb()
		if local.size.y < 0.05: continue
		var top: Vector3 = (part.to_deck as Transform3D) * node.transform * Vector3(local.get_center().x, local.end.y, local.get_center().z)
		dip = maxf(dip, level - top.y)
	return dip

## Where a taut piece's planks, as drawn now, cross the water (deck-local m along the crossing, [low bank, high
## bank], each as [from, to]): from each bank inward, the first plank whose top is under the surface; where its
## tilted top meets it, or, when that falls in the gap between it and the plank before, the whole gap (a deck
## steep enough to leave gaps shows no plank there, so the surface may be cut anywhere across it).
func _plank_crossings(piece: RefCounted, across_x: bool) -> Array:
	var found: Array = [[NAN, NAN], [NAN, NAN]]
	var level := -float(piece._water_drop)
	var tops: Array = []
	for part: Dictionary in piece._parts:
		var node := part.node as MeshInstance3D
		var local := node.mesh.get_aabb()
		if local.size.y < 0.05: continue
		var placed: Transform3D = (part.to_deck as Transform3D) * node.transform
		var low_end: Vector3 = placed * Vector3(local.position.x if across_x else local.get_center().x, local.end.y, local.get_center().z if across_x else local.position.z)
		var high_end: Vector3 = placed * Vector3(local.end.x if across_x else local.get_center().x, local.end.y, local.get_center().z if across_x else local.end.z)
		tops.append([low_end.x if across_x else low_end.z, low_end.y, high_end.x if across_x else high_end.z, high_end.y])
	tops.sort_custom(func(left: Array, right: Array) -> bool: return left[0] < right[0])
	var middle: float = (float(piece._low) + float(piece._high)) * 0.5
	for side in range(2):
		var from_bank := tops.filter(func(plank: Array) -> bool: return (plank[0] < middle) == (side == 0))
		if side == 1: from_bank.reverse()
		var last := NAN
		for plank: Array in from_bank:
			var outer: float = plank[0] if side == 0 else plank[2]
			var outer_top: float = plank[1] if side == 0 else plank[3]
			var inner: float = plank[2] if side == 0 else plank[0]
			var inner_top: float = plank[3] if side == 0 else plank[1]
			if outer_top <= level:
				found[side] = [outer, outer] if is_nan(last) else [minf(last, outer), maxf(last, outer)]
				break
			if inner_top <= level:
				var at := outer + (inner - outer) * (outer_top - level) / (outer_top - inner_top)
				found[side] = [at, at]
				break
			last = inner
	return found

## A closing crossing (kit/closing_warning.gd) fades whole, every mesh the
## world's closing_parts() names: solid as its warning starts and as it shuts,
## out to FADED and back every BLINK * 2 ticks, a steady STEADY under Reduce
## motion, and every mesh back to its own look once it is held again.
func _check_closing_fade(holder: Node3D) -> void:
	var host := GDScript.new()
	host.source_code = "extends Node3D\nvar reduced_motion := false\nvar parts: Array = []\nfunc closing_parts(_id: String) -> Array:\n\treturn parts\n"
	host.reload()
	var world := Node3D.new()
	world.set_script(host)
	holder.add_child(world)
	var deck := Node3D.new()
	world.add_child(deck)
	var plank := Parts.box(Vector3.ONE * 0.2, Parts.TIMBER, Vector3.ZERO, deck)
	var rope := Parts.box(Vector3.ONE * 0.1, Parts.CREAM, Vector3.UP, deck)
	var rope_look := (rope.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	rope_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rope_look.albedo_color.a = 0.7
	rope.material_override = rope_look
	var shared_look: Material = plank.material_override
	var shared_alpha := (shared_look as StandardMaterial3D).albedo_color.a
	world.set("parts", [deck])
	var warning: RefCounted = ClosingWarning.new(world)
	var seen: Array = []
	var copied := false
	for ticks: int in [25, 24, 23, 22, 21, 20, 15, 10, 5, 1, 0]:
		warning.show({"bar": ticks})
		seen.append(1.0 - _alpha(plank))
		if ticks == 15: copied = plank.material_override != shared_look
	_check(seen[0] == 0.0 and seen[1] > 0.0 and is_equal_approx(seen[6], ClosingWarning.FADED) and is_zero_approx(seen[7]) and is_equal_approx(seen[8], ClosingWarning.FADED) and is_zero_approx(seen[10]), "A closing crossing fades from solid, out to %.1f and back each blink, and is solid as it shuts (%s)" % [ClosingWarning.FADED, seen])
	_check(_alpha(rope) <= 0.7 and copied and (shared_look as StandardMaterial3D).albedo_color.a == shared_alpha, "A mesh already see-through never comes back more solid while its crossing warns, and the shared look is never touched")
	warning.show({})
	_check(plank.material_override == shared_look and rope.material_override == rope_look and is_equal_approx(_alpha(rope), 0.7), "Held again, every mesh goes back to its own look")
	world.set("reduced_motion", true)
	warning.show({"bar": 15})
	var steady := 1.0 - _alpha(plank)
	warning.show({"bar": 10})
	_check(is_equal_approx(steady, ClosingWarning.STEADY) and is_equal_approx(1.0 - _alpha(plank), ClosingWarning.STEADY), "Under Reduce motion a closing crossing holds a steady half fade")
	world.free()

## How opaque a mesh draws now, through its look's alpha.
func _alpha(mesh: MeshInstance3D) -> float:
	return (mesh.material_override as StandardMaterial3D).albedo_color.a

## Every goal stands two pads, one per pip in its colour, wholly inside the
## goal. One pip at the goal presses only its own pad and nothing rings; with
## both there both press, and the goal lights and its bell rings once, as
## the stage is done.
func _check_goal_pads(holder: Node3D) -> void:
	for style: String in Styles.SLOTS.goal:
		var goal: RefCounted = Goal.build(style, Vector3.ZERO, 0.48, holder)
		_check(goal.pads.size() == 2 and goal.moving_parts().has(goal.pads.p0.rim), "Goal %s stands two pads and keeps them moving" % style)
		for slot: String in Goal.PAD_SLOTS:
			var pad: RefCounted = goal.pads[slot]
			# The two halves tile one squircle plate, west then east.
			var west := -1.0 if slot == "p0" else 1.0
			var tiles: bool = pad.half_size.is_equal_approx(Goal.pad_half(0.48, style)) and is_equal_approx(pad.half_size.y, Goal.plate_half(0.48, style)) and is_equal_approx(pad.at.x, west * pad.half_size.x) and is_zero_approx(pad.at.z) and not pad.shape.is_empty()
			_check(tiles and (pad.rim.material_override as StandardMaterial3D).albedo_color == Parts.owner_color(slot), "Goal %s's %s half is its own half of the plate in its pip's colour" % [style, slot])
			var lies := true
			for point: Vector2 in Squircle.outline(Goal.plate_extent(0.48, style)): lies = lies and point.length() <= Goal.base_radius(0.48, style) + 0.0001
			_check(lies and Goal.drawn_radius(style, 0.48) >= Goal.outer_radius(style, 0.48), "Goal %s's plate lies on its base (a planter's soil), inside what it draws" % style)
			_check(pad.at.y + Pad.BOARD_TOP - Pad.BOARD_SINK - Pad.DIP * 1.05 > Goal.disc_top(style), "Goal %s's %s pad, pressed, stays above the goal's disc" % [style, slot])
			_check(PadChecks.outline_fits(pad), "Goal %s's %s half draws its own outline" % [style, slot])
	_check(PadChecks.outline_fits(Pad.build("board", AT, 0.06, holder)) and PadChecks.outline_fits(Pad.build("board", AT, 0.4, holder, {"size": Vector2(0.3, 0.6)})), "A small board and a long one draw their outlines inside their edges")
	var goal: RefCounted = Goal.build("bell", Vector3.ZERO, 0.48, holder)
	var on_pad := func(slot: String) -> Dictionary:
		var at: Vector3 = goal.pads[slot].at * 100.0
		return {"x": at.x, "z": at.z, "height": 0}
	var away := {"x": 400, "z": 0, "height": 0}
	var rang := 0
	var one := {"players": {"p0": on_pad.call("p0"), "p1": away}, "objective_done": false, "complete": false}
	var both := {"players": {"p0": on_pad.call("p0"), "p1": on_pad.call("p1")}, "objective_done": true, "complete": true}
	for index in range(5):
		var state: Dictionary = one if index < 2 else both
		var was: bool = goal.chime.swing.get_meta("rung", false)
		goal.set_lit(Goal.lit(state))
		goal.present_pips(state.players)
		if goal.chime.swing.get_meta("rung", false) and not was: rang += 1
		if index < 2: _check(goal.pads.p0.held() and not goal.pads.p1.held() and not goal.chime.swing.get_meta("rung", false) and is_zero_approx(goal.light.light_energy), "One pip at the goal presses its own pad and nothing rings")
	_check(goal.pads.p0.held() and goal.pads.p1.held() and rang == 1, "Both pips at the goal press both pads and the bell rings once (%d)" % rang)
	_check(not Goal.lit({"objective_done": true, "complete": false}), "Both there before the stage is done: the goal waits to light")
	# What else the goal waits for: a token per need, dim until it is met.
	var needy: RefCounted = Goal.build("bell", Vector3.ZERO, 0.48, holder)
	needy.add_needs({"goal_policy": {"kind": "ring", "when": {"all": [{"item_id": "pipsport", "carried": true}, {"lever_id": "lamp"}]}}}, func(_id: String) -> String: return "pipsport")
	_check(needy.needs.needs.size() == 2 and Goal.GoalNeeds.icon({"item_id": "x"}) == "item" and Goal.GoalNeeds.icon({"lever_id": "x"}) == "lamp" and Goal.GoalNeeds.icon({"teapot": 1}) == Goal.GoalNeeds.DEFAULT_ICON, "A goal stands a token per need, each kind with its icon and a new kind with the default")
	var waiting := {"players": {}, "mechanisms": {"items": {"pipsport": {"holder": "", "spot": "post"}}, "levers": {"lamp": false}, "controls": {}}}
	needy.needs.present(waiting)
	var dim: bool = needy.needs.needs.all(func(need: Dictionary) -> bool: return not (need.disc.material_override as StandardMaterial3D).emission_enabled)
	_check(dim and not needy.needs.all_met(), "An unmet need's token stands dim")
	var met := {"players": {}, "mechanisms": {"items": {"pipsport": {"holder": "p1", "spot": ""}}, "levers": {"lamp": true}, "controls": {}}}
	needy.needs.present(met)
	var bright: bool = needy.needs.needs.all(func(need: Dictionary) -> bool: return (need.disc.material_override as StandardMaterial3D).emission_enabled)
	var done: bool = needy.needs.needs.all(func(need: Dictionary) -> bool: return need.tick.visible and not need.icon.visible)
	_check(bright and done and needy.needs.all_met() and needy.moving_parts().has(needy.needs.needs[0].disc), "Meeting a need lights its token and shows a tick in place of its icon")
	var finished := {"players": {"p0": on_pad.call("p0"), "p1": on_pad.call("p1")}, "objective_done": true, "complete": true}
	needy.present_pips(finished.players)
	needy.set_lit(Goal.lit(finished))
	_check(needy.pads.p0.held() and needy.pads.p1.held() and needy.needs.all_met() and needy.light.light_energy > 0.0, "Both pads pressed and every need lit: the goal lights as the stage is done")
	var on_other := {"players": {"p0": on_pad.call("p1"), "p1": away}}
	goal.present_pips(on_other.players, true)
	_check(not goal.pads.p0.held() and not goal.pads.p1.held(), "A pip on its friend's pad presses neither")
	_check_goal_missing(holder)

## While a pip stands on the goal's plate and the goal is not lit, what is
## still missing (the empty half, an unmet need's token) blinks red on the
## closing warning's beat, steady under Reduce motion; done or nobody on the
## plate, no red.
func _check_goal_missing(holder: Node3D) -> void:
	var goal: RefCounted = Goal.build("crest", Vector3.ZERO, 0.28, holder)
	goal.add_needs({"goal_policy": {"kind": "ring", "when": {"item_id": "pipsport", "carried": true}}}, func(_id: String) -> String: return "pipsport")
	var token: MeshInstance3D = goal.needs.needs[0].disc
	var red := func(node: MeshInstance3D) -> float:
		var look := node.material_override as StandardMaterial3D
		return look.emission_energy_multiplier if look.emission_enabled and look.emission == Parts.MISSING else 0.0
	var at := func(slot: String) -> Dictionary:
		var spot: Vector3 = goal.pads[slot].at * 100.0
		return {"x": spot.x + 3.0, "z": spot.z - 20.0, "height": 0}
	var away := {"x": 400, "z": 0, "height": 0}
	var waiting := {"items": {"pipsport": {"holder": "", "spot": "post"}}, "levers": {}, "controls": {}}
	var alone := {"tick": 0, "players": {"p0": at.call("p0"), "p1": away}, "mechanisms": waiting}
	goal.set_lit(false)
	goal.present(alone, false, false)
	var lit: float = red.call(goal.pads.p1.rim)
	_check(goal.missing() and lit > 0.0 and red.call(token) == lit and red.call(goal.pads.p0.rim) == 0.0 and goal.pads.p0.held(), "One pip on its half: the empty half and the unmet token blink red, its own half lit")
	alone.tick = Goal.ClosingWarning.BLINK
	goal.present(alone, false, false)
	_check(red.call(goal.pads.p1.rim) > 0.0 and red.call(goal.pads.p1.rim) < lit and red.call(token) < lit, "They blink on the closing warning's beat")
	goal.present(alone, false, true)
	_check(is_equal_approx(red.call(goal.pads.p1.rim), Goal.MISSING_STEADY) and is_equal_approx(red.call(token), Goal.MISSING_STEADY), "Reduce motion holds the red steady")
	var both := {"tick": 0, "players": {"p0": at.call("p0"), "p1": at.call("p1")}, "mechanisms": waiting}
	goal.present(both, false, false)
	_check(red.call(goal.pads.p1.rim) == 0.0 and red.call(token) > 0.0, "Its pip there, a half stops blinking; the token still waits")
	var carried := {"tick": 0, "players": {"p0": at.call("p0"), "p1": at.call("p1")}, "mechanisms": {"items": {"pipsport": {"holder": "p1", "spot": ""}}, "levers": {}, "controls": {}}, "objective_done": true, "complete": true}
	goal.set_lit(Goal.lit(carried))
	goal.present(carried, false, false)
	_check(not goal.missing() and red.call(goal.pads.p0.rim) == 0.0 and red.call(goal.pads.p1.rim) == 0.0 and red.call(token) == 0.0 and goal.needs.all_met(), "All done: nothing blinks red")
	goal.set_lit(false)
	goal.present({"tick": 0, "players": {"p0": away, "p1": away}, "mechanisms": waiting}, false, false)
	_check(not goal.missing() and red.call(goal.pads.p1.rim) == 0.0 and red.call(token) == 0.0, "Nobody on the plate: no red")
	# The token stands big on a sign over the goal's stand (a crest's own post),
	# above a pip's head, and the sign leans toward the camera.
	var sign := goal.root.find_child("GoalNeedSign", true, false) as Node3D
	var face: Vector3 = (token.global_transform.basis.y).normalized()
	var toward: Vector3 = Goal.GoalNeeds.ViewFit.CAMERA_FROM.normalized()
	_check(Goal.GoalNeeds.TOKEN >= 0.175 and sign != null and sign.position.y - Goal.GoalNeeds.TOKEN * 2.0 > PropRules.STEP_HEAD and face.dot(toward) > 0.99 and sign.position.y == Goal.GoalStyles.ROWS.crest.sign.y, "The need token stands big on a sign over the goal, above a pip's head, facing the camera")
	_check(not goal.needs.needs[0].tick.visible and goal.needs.needs[0].icon.visible, "An unmet need shows its icon, no tick")
	_check(Goal.drawn_radius("crest", 0.28) == Goal.outer_radius("crest", 0.28), "The overhead sign adds nothing to the goal's drawn footprint")
	for style: String in Goal.GoalStyles.ROWS:
		var other: RefCounted = Goal.build(style, Vector3.ZERO, 0.48, holder)
		other.add_needs({"goal_policy": {"kind": "ring", "when": {"all": [{"lever_id": "a"}, {"lever_id": "b"}, {"lever_id": "c"}]}}}, func(_id: String) -> String: return "")
		var row: Node3D = other.root.find_child("GoalNeedSign", true, false)
		_check(row != null and other.needs.needs.size() == 3 and row.position.y - Goal.GoalNeeds.TOKEN * 2.0 > PropRules.STEP_HEAD and row.position.z <= 0.0, "Goal %s hangs its three need tokens on a sign above a pip's head, behind the plate" % style)

## The squircle (kit/squircle.gd): one outline for the base, plate, ring and
## hit test; a half's hit test is its drawn half; meshes are built once per
## size; a goal from GROWN_FROM up has two regular pad boards side by side.
func _check_squircle(holder: Node3D) -> void:
	var half := Vector2(0.58, 0.29)
	_check(Squircle.inside(Vector2(0.57, 0.0), half) and Squircle.inside(Vector2(0.0, -0.28), half) and not Squircle.inside(Vector2(0.58, 0.29), half) and not Squircle.inside(Vector2(0.59, 0.0), half), "The squircle holds its axes' ends and cuts its corners")
	_check(Squircle.inside_half(Vector2(0.3, 0.1), half, 1) and not Squircle.inside_half(Vector2(-0.1, 0.0), half, 1) and Squircle.inside_half(Vector2(-0.1, 0.0), half, -1), "A half holds only its own side of the centre line")
	var outline := Squircle.outline(half)
	var wide := 0.0
	for point: Vector2 in outline: wide = maxf(wide, absf(point.x))
	_check(outline.size() == Squircle.SEGMENTS and is_equal_approx(wide, half.x), "The outline spans the squircle's width")
	_check(Squircle.slab(half, 0.05) == Squircle.slab(half, 0.05) and Squircle.half_slab(half, 0.05, 1) != Squircle.half_slab(half, 0.05, -1) and Squircle.frame(half, 0.025, 0.01) == Squircle.frame(half, 0.025, 0.01), "Each squircle mesh is built once per size and shared")
	var slab := Squircle.half_slab(half, 0.05, 1).get_aabb()
	_check(is_zero_approx(slab.position.x) and is_equal_approx(slab.end.x, half.x) and is_equal_approx(slab.size.y, 0.05), "A half slab runs from the centre line out to the curve")
	var big: Vector2 = Goal.plate_extent(0.65, "bell")
	var reach := 0.0
	for point: Vector2 in Squircle.outline(big): reach = maxf(reach, point.length())
	_check(Goal.plate_extent(0.28, "bell") == Vector2.ONE * Pad.board_half(0.28) and big.x > big.y * 1.99 and big.y >= Pad.board_half(0.36) - 0.0001 and reach <= 0.65 + 0.0001, "A grown goal's halves are each a regular pad board, the whole inside its radius; an older one keeps its square plate")
	var goal: RefCounted = Goal.build("bell", Vector3.ZERO, 0.65, holder)
	var east: RefCounted = goal.pads.p1
	var spot: Vector3 = east.at
	var corner := spot + Vector3(east.half_size.x - 0.005, 0, east.half_size.y - 0.005)
	_check(Pad.covers(spot, east.radius, east.half_size, corner, 0.0, 1.0) and not Pad.covers(spot, east.radius, east.half_size, corner, 0.0, 1.0, east.shape) and Pad.covers(spot, east.radius, east.half_size, spot, 0.0, 1.0, east.shape) and not Pad.covers(spot, east.radius, east.half_size, spot - Vector3(east.half_size.x + 0.02, 0, 0), 0.0, 1.0, east.shape), "A half's hit test is its drawn squircle half, not its bounding rectangle")

func _pose(node: Node3D) -> Array:
	var pose: Array = []
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = (mesh as MeshInstance3D).global_transform
		for v: Vector3 in [t.basis.x, t.basis.y, t.basis.z, t.origin]: pose.append(Vector3i((v * 10000.0).round()))
	return pose

## Every swing style stands on its pivot with its jib along the axis it
## crosses its lane on, starts each pass still on one side and ends it still
## on the other (each pass the other way), crosses the lane's middle halfway
## through its sweep, follows the snapshot's time without running ahead of
## it, and snaps on an immediate call (test_swing_piece checks it tick for
## tick against the simulation). The winch spot and the winch handle build.
func _check_swings(holder: Node3D) -> void:
	var swing := {"id": "crane", "pivot_cm": [200, 40], "lane": {"surface_id": "plank", "rect_cm": [150, 188, 250, 252]},
		"period_ticks": 90, "sweep_ticks": 30, "warn_ticks": 30, "offset_ticks": 0, "outcome": "drowned"}
	for style: String in Styles.SLOTS.swing:
		var piece: RefCounted = Swing.build(style, swing, 0.0, 0.0, holder)
		_check(piece.style == style and piece.root.get_parent() == holder and piece.root.position.is_equal_approx(Vector3(2.0, 0, 0.4)) and is_zero_approx(piece.root.rotation.y), "Swing %s stands on its pivot, its jib toward the lane" % style)
		_check(piece.moving_parts().size() == 1 and piece.moving_parts()[0] == piece.hanger and _meshes(piece.root) > 0, "Swing %s keeps its bucket moving" % style)
		_check(holder.find_children("SwingShadow*", "", true, false).is_empty(), "Swing %s lays no shadow on the lane" % style)
		var start: float = piece.pose(0.0)
		_check(start < -0.1 and piece.pose(10.0) > start and piece.pose(90.0) > 0.1 and is_equal_approx(piece.pose(180.0), start), "Swing %s starts a pass still on the near side and ends it on the far side, the next pass back" % style)
		_check(absf(piece.along(45.0) - 1.8) < 0.001 and piece.pose(135.0) > piece.pose(140.0), "Swing %s is over the lane's middle halfway through its sweep, each way" % style)
		var from: float = piece.time_of({"phase": 10, "pass": 0})
		piece.set_beat({"phase": 10, "pass": 0, "held": false}, true)
		for frame in range(60): piece.advance(1.0 / 60.0)
		_check(is_equal_approx(piece._shown, from + Swing.LEAD) and not piece.moving(), "Swing %s runs on at most LEAD ticks past the last snapshot" % style)
		piece.set_beat({"phase": 12, "pass": 0, "held": false})
		_check(is_equal_approx(piece._shown, from + Swing.LEAD), "A nearby snapshot does not snap it")
		piece.set_beat({"phase": 40, "pass": 0, "held": true})
		_check(is_equal_approx(piece._shown, piece.time_of({"phase": 40, "pass": 0})), "A snapshot far off snaps it")
		piece.set_beat({"phase": 29, "pass": 1, "held": true}, true)
		for frame in range(30): piece.advance(1.0 / 60.0)
		_check(is_equal_approx(piece._shown, piece.time_of({"phase": 29, "pass": 1})) and not piece.moving(), "Held, it stays parked")
	_check(Swing.build("teapot", swing, 0.0, 0.0, holder).style == Swing.STYLES[0], "An unknown swing style builds the first")
	var spot := Node3D.new()
	holder.add_child(spot)
	Socket.item_spot("winch", spot, {"radius_cm": 30})
	_check(_meshes(spot) > 0 and is_equal_approx(Socket.rest_height("winch"), Socket.WINCH_AXLE), "The winch spot builds, its handle resting at the socket")
	var handle: RefCounted = CarriedItem.build("winch_handle", AT, holder, {"id": "handle"})
	_check(handle.style == "winch_handle" and _meshes(handle.root) > 0 and handle.radius > 0.1, "The winch handle builds")

## A crossing's deck never lies within BridgeTops.CLEAR of a floor top it overlaps, at any step of
## its pull (shut, tightening, the bounce, settled): the z-fight guard. Home's four rope bridges
## over their islands' shells and one level's bridge over its banks.
func _check_bridge_clear() -> void:
	HomeStage._retained_view.clear()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(800, 600)
	root.add_child(viewport)
	var home := IslandWorld.new()
	viewport.add_child(home)
	home.load_level(HomeLayout.LEVEL)
	home.set_process(false)
	var stage := HomeStage.new()
	var theme_source := Main.new()
	theme_source._build_theme()
	stage.theme = theme_source.ui_theme
	theme_source.free()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var none: Array[Dictionary] = []
	stage.configure(home, func() -> bool: return true, none, false)
	viewport.add_child(stage)
	stage.set_process(false)
	for frame in range(6):
		await process_frame
		stage._process(0)
	_check(home.crossing_pieces.size() >= 4, "Home lays its bridges (%d)" % home.crossing_pieces.size())
	for id: String in home.crossing_pieces: _bridge_clear(home, id, "Home bridge %s" % id)
	stage.free()
	home.free()
	var key := "relay-isles@3"
	var level := Registry.definition(key)
	var world: Node3D = Registry.world_script(key).new()
	viewport.add_child(world)
	world.set_process(false)
	await world.load_level(level)
	var seen := 0
	for item: Dictionary in LevelStages.stages(key, level):
		await world.show_stage(item.stage)
		world.present_history(item.opening)
		for id: String in world.crossing_pieces:
			if world.crossing_pieces[id].style != "taut": continue
			seen += 1
			_bridge_clear(world, id, "%s bridge %s" % [key, id])
		if seen > 0: break
	_check(seen > 0, "%s has a bridge that hangs slack" % key)
	world.free()
	viewport.free()

## Every step (a twentieth of a second) of `id`'s deck pulled taut from slack: its tops stay
## BridgeTops.CLEAR off the floors they overlap.
func _bridge_clear(world: Node3D, id: String, where: String) -> void:
	var piece: RefCounted = world.crossing_pieces[id]
	var decks: Array = []
	for other: String in world.crossing_pieces: decks.append(world.crossing_pieces[other].deck)
	var floors := BridgeTops.tops(world, decks)
	piece.set_open(false, true)
	piece.set_open(true)
	var worst := {"gap": INF, "deck": "", "floor": "", "at": Vector3.ZERO}
	var steps := 0
	while steps < 80:
		var found := BridgeTops.tightest(BridgeTops.tops(piece.deck), floors)
		if float(found.gap) < float(worst.gap): worst = found
		steps += 1
		if not piece.moving(): break
		piece.advance(0.05)
	_check(not piece.moving() and steps > 10, "%s pulls taut over %d steps" % [where, steps])
	_check(float(worst.gap) >= BridgeTops.CLEAR, "%s: the deck stays %.1f mm off every floor top it overlaps (%s over %s at %s)" % [where, minf(float(worst.gap), 1.0) * 1000.0, worst.deck, worst.floor, worst.at])

## The swing span (kit/pieces/swing_span.gd, built by new_pieces.gd for a platform with a pivot): its
## deck lies exactly over each stop's rect at rest and nowhere else, in planks at the model's
## own pitch, the turntable filling the ground from the post to the deck's heel; it turns at the engine's pace the
## way swing_way says, a snapped and an eased turn end alike, a rider is turned about the post with it,
## the capstan's knobs stay inside the drum (clear of the ring a pip works it from), and the tiller
## draws nothing of its own; a span with no tiller has no capstan.
func _check_swing_span(holder: Node3D) -> void:
	var pivot := [-304, 112]
	var rects := [[-256, 64, -64, 160], [-352, 160, -256, 352], [-544, 64, -352, 160]]
	var floors := [[-640, -352, -256, 160]]
	var spec := {"pivot_cm": pivot, "height": 0.0, "stops": rects, "floors": floors}
	var span: RefCounted = SwingSpan.build("plank", spec, holder)
	_check(span.style == "plank" and span.root.position.is_equal_approx(Vector3(-3.04, 0.0, 1.12)), "A span's root stands at its post")
	var lengths: Array[Node] = span.root.find_children("span_planks_*", "MeshInstance3D", true, false)
	_check(lengths.size() == 2 and lengths.all(func(length: Node) -> bool: return absf(length.scale.x - 0.96) < 0.01), "The walkway is laid in model lengths at the model's own plank pitch: %s" % [lengths.map(func(length: Node) -> float: return length.scale.x)])
	var plate: MeshInstance3D = span.root.find_child("span_plate", true, false)
	for index in range(rects.size()):
		span.set_value(index, true)
		var box := Rect2()
		for length: MeshInstance3D in lengths: box = _deck_box(length) if box.size == Vector2.ZERO else box.merge(_deck_box(length))
		var rect: Array = rects[index]
		# The walkway covers the stop's rect exactly, never the ground at its heel.
		var stop := Rect2(float(rect[0]) / 100.0, float(rect[1]) / 100.0, float(rect[2] - rect[0]) / 100.0, float(rect[3] - rect[1]) / 100.0)
		_check(absf(box.position.x - stop.position.x) < 0.02 and absf(box.end.x - stop.end.x) < 0.02 and absf(box.position.y - stop.position.y) < 0.02 and absf(box.end.y - stop.end.y) < 0.02, "The span lies over stop %d and nowhere else: deck %s, stop %s" % [index, box, stop])
	var turntable := _deck_box(plate)
	_check(turntable.size.x > 0.9 and turntable.size.x < 1.0 and absf(turntable.get_center().x + 3.04) < 0.02, "The turntable fills the ground from the post to the deck's heel (%s)" % [turntable])
	span.set_value(0, true)
	span.set_value(1)
	_check(span.moving(), "A later stop turns the span")
	# A rider at the second stop's centre is drawn on the deck, still at the first, as the turn starts.
	var second := Vector3(-3.04, 0.0, 2.56)
	var first_centre := Vector3(-1.6, 0.0, 1.12)
	_check((second + span.shift(second)).distance_to(first_centre) < 0.01, "A rider is drawn turned about the post by what the turn has left (%s)" % [second + span.shift(second)])
	span.advance(1.0)
	_check(not span.moving() and is_equal_approx(span.root.rotation.y, -PI / 2.0), "A quarter turn takes a second at 90 degrees a second")
	_check(span.shift(second).length() < 0.0001, "At rest nobody is shifted")
	# The one rider rule: a frame later a rider on the deck is turned with it, a lift's slides.
	var before: Transform3D = Transform3D(Basis.IDENTITY, span.root.position)
	_check(NewPieces.carried(span.root, before, first_centre).distance_to(second) < 0.001, "A rider on a turning span is carried about the post with it")
	var slid := Node3D.new()
	holder.add_child(slid)
	var slid_was := NewPieces.pose_of(slid)
	slid.position = Vector3(0, 0.5, 0)
	_check(NewPieces.carried(slid, slid_was, Vector3(1, 0, 1)).is_equal_approx(Vector3(1, 0.5, 1)), "A rider on a lift or raft is slid by it, as before")
	var snapped: RefCounted = SwingSpan.build("plank", spec, holder)
	snapped.set_value(0)
	snapped.set_value(1, true)
	_check(_pose(snapped.root) == _pose(span.root), "A turned and a snapped span end in the same pose")
	# A half turn goes round the side swing_way picks, in the engine's ticks.
	var half: RefCounted = SwingSpan.build("plank", spec, holder)
	half.set_value(2)
	var seconds := 0.0
	while half.moving():
		half.advance(1.0 / 30.0)
		seconds += 1.0 / 30.0
	var way := PiecesRules.swing_way(pivot, rects[0], rects[2], floors)
	_check(is_equal_approx(absf(half.root.rotation.y), PI) and (half.root.rotation.y < 0.0) == (way > 0), "A half turn goes the way swing_way says (%d)" % way)
	_check(absf(seconds - float(PiecesRules.swing_ticks(2)) / float(PiecesRules.TICKS_A_SECOND)) < 0.05, "The span turns at the engine's pace: a half turn in %.2f s" % seconds)
	# The capstan: knobs inside the drum, so they never sweep the ring a pip stands in to work it.
	var head: MeshInstance3D = span.root.find_child("span_head", true, false)
	var bounds := head.get_aabb()
	var out := maxf(maxf(absf(bounds.position.x), absf(bounds.end.x)), maxf(absf(bounds.position.z), absf(bounds.end.z)))
	_check(out <= 0.2001 and out > 0.12, "The capstan's knobs stay inside the drum's radius (%.3f m) and within a pip's reach" % out)
	var resting: RefCounted = SwingSpan.build("plank", spec.merged({"tiller": false}), holder)
	_check(resting.root.find_child("span_head", true, false) == null and resting.root.find_child("span_plate", true, false) != null, "A span with no tiller has no capstan, only its turntable")
	var tiller: RefCounted = Selector.build(Selector.TILLER, Vector3(-3.04, 0.0, 1.12), holder, {"values": ["landing", "middle"]})
	_check(tiller.root.get_child_count() == 0 and tiller._lever == null and tiller.anchor.position.y > 0.1, "A tiller draws no model of its own: the span's capstan is it")
## The walkway's footprint on the ground (terrain x, z) from its part's mesh and its world transform.
func _deck_box(planks: MeshInstance3D) -> Rect2:
	var bounds: AABB = planks.get_aabb()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for corner in range(8):
		var at: Vector3 = planks.global_transform * (bounds.position + bounds.size * Vector3(corner & 1, (corner >> 1) & 1, (corner >> 2) & 1))
		low = low.min(Vector2(at.x, at.z))
		high = high.max(Vector2(at.x, at.z))
	return Rect2(low, high - low)
