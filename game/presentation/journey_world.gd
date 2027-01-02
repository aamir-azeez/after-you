extends "res://presentation/cooperative_world.gd"
## View adapter for the sealed simulation7 snapshot. The physical renderer and
## optical geometry remain shared; this file adds no game state.
const LabelBubble = preload("res://presentation/kit/label_bubble.gd")
const Fade = preload("res://presentation/kit/fade.gd")
const Seven = preload("res://core/journey/seven_mechanisms.gd")
const GoalNeeds = preload("res://presentation/kit/goal_needs.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")
const CurrentKit = preload("res://presentation/kit/pieces/current.gd")
const HandsSigns = preload("res://presentation/kit/hands_signs.gd")
const ItemParts = preload("res://presentation/kit/pieces/parts.gd")
const LightPieces = preload("res://core/physical/light_pieces.gd")
## A selector's bubble body stands as if its tail ended here, just over the
## lever's knob; the tail's tip itself lands on the knob's top (_knob_top).
const LEVER_TOP := Vector3(0,0.80,0)
## A lever's knob (kit/pieces/lever.gd): its centre in the pivot's space, and
## its radius.
const KNOB := Vector3(0,LeverPiece.KNOB_CENTRE,0)
const KNOB_RADIUS := LeverPiece.KNOB_RADIUS
## A spirit's height on screen with its badge, and half its width, in metres.
const SPIRIT_TOP := 1.75
const SPIRIT_HALF_WIDTH := 0.42
## A badge's letters (kit/badges.gd) stand from this height up to SPIRIT_TOP, and
## "Waiting" runs wider than the spirit: its width is read from the badge's text
## on a view this tall (metres), so it never depends on the window or the zoom.
const BADGE_BASE := 1.42
const BADGE_VIEW := 9.2
## A spirit's head and torso, without the badge (spirit_look.gd): the
## height of each part's centre over its feet and a radius that covers it
## (metres, kept from the older, rounder spirit, so a little generous). On
## screen each is a disc; a tail must never be seen across either.
const SPIRIT_HEAD := Vector2(0.57,0.34)
const SPIRIT_TORSO := Vector2(0.24,0.29)
## Where a control itself lies over a spirit on screen, the last this much of
## its tail (metres) may run over the spirit too, to reach it.
const TIP_OVER_SPIRIT := 0.4
## How much of a spirit's screen box a bubble may cover before it rises.
const SPIRIT_COVER := 0.10
## A raised bubble clears a badge or another bubble by this much (metres).
const BUBBLE_CLEARANCE := 0.06
## A spirit no further than this behind a tail's card (metres along the view)
## hides the tail where they meet on screen (its body is wider than this).
const SPIRIT_HIDES := 0.12
## A leaning tail runs at most this far sideways from its root to its tip
## (metres on screen).
const LEAN_MAX := 1.6
## What a metre of lift costs against a metre of lean when a bubble picks
## where to stand: a lean keeps the tail short.
const LIFT_COST := 2.0
## How much further out than just beside a spirit a bubble may try (metres), and how much further again where none of
## those will do and a straight lift's tail would be seen across a spirit.
const LEAN_STEPS: Array[float] = [0.0,0.3,0.6]
const LEAN_FURTHER: Array[float] = [0.9,1.2]
var _journey_switches: Dictionary = {}
## The controls of the last snapshot, for the frames between snapshots.
var _shown_controls: Dictionary = {}
var _bubbles: Array = []
## () -> the rects of the play screen's controls (screen pixels), which a label bubble rises clear of; unset off that screen.
var hud_in_the_way := Callable()
## Its rects as last read, and lowest first (LabelBubble.keep_above): sorted again only when they change.
var _in_way_read: Array = []
var _in_way: Array = []
## The view bubbles are laid out on: the world's camera_from() (kit/view_fit.gd).
var _view_from: Vector3:
	get: return camera_from()
## Screen boxes of bubbles already placed this frame: the first _placed_count
## entries. The array only grows, so a frame allocates nothing.
var _placed: Array[Rect2] = []
var _placed_count := 0
## This frame's spirits on the view plane: their boxes with badges, their
## bodies, and where they stand (world). The first _spirit_count entries; the
## arrays only grow.
var _spirit_boxes: Array[Rect2] = []
var _spirit_badges: Array[Rect2] = []
var _spirit_heads: Array[Rect2] = []
var _spirit_torsos: Array[Rect2] = []
var _spirit_feet: Array[Vector3] = []
var _spirit_count := 0
## Scenery that could hide a leaning bubble's body from the camera: per bubble,
## the world boxes of the stage's meshes near where it may stand, the first time
## it leans in a stage ("boxes" and "rects": all of them, _gather_scenery).
var _sceneries: Dictionary = {}
var _journey_handles: Dictionary = {}
## Placement (_place_bubbles) reads only what a snapshot, a stage or a history
## sets: the spirits' targets, the levers, wheels and pads, the bubbles' pills
## and the fixed view plane, never the live camera or any animation. So it runs
## once after one of those changes, not on every rendered frame.
var _placement_due := true
## Placement passes run so far (tests and profiling read it).
var placement_passes := 0
var _remembered: Node3D
## The stage on show, and whether its build is done.
var _shown_stage: Dictionary = {}
var _stage_built := false
## Step seats (descriptor "seats"): [{"pad", "params"}], params being the
## sit pose's ({"seat": global point, "seat_radius"}); and each seat holder's
## last snapshot position, so it sits only while still.
var _seats: Array = []
var _seat_last: Dictionary = {}
## Rules 20's carried items and floats by id, and the stage's current
## (kit/pieces/carried_item.gd, current.gd); none on other rules.
var _item_pieces: Dictionary = {}
## The ids of those that lie on a floor.
var _lying: Dictionary = {}
## Those of them inside something a character holds (content/story/seats.gd "wraps").
var _in_wrap := {}
## Those a scene lost for good (lose_item()).
var _lost_items := {}
## The items something else draws for a moment (hold_item).
var _held_items := {}
## Who may start the drift follow (_note_drifts), set by the screen each tick.
var drift_own_only := false
var drift_own_tick := false
var _drift_seen_tick := -1
var _tugged_tick := -1
## The simulation's event for a selector turned ("selector:<id>"), and the longest (s) the camera goes with a cart it pulls.
const TURNED_EVENT := "selector:"
const PULL_FOLLOW := 8.0
## Item id -> [where it rests, the platform stop it rests on]: it rides that
## stop's deck (kit/new_pieces.gd ride).
var _item_decks: Dictionary = {}
## The items in the air, and each that came down on a deck on its way: [where it was last drawn, seconds left]. The deck is
## drawn along an arc of its own, so the item eases onto it over SETTLE seconds.
const SETTLE := 0.2
var _in_air: Dictionary = {}
var _settling: Dictionary = {}
## Thrown items held at the water's face they met (_thrown_point): item id to terrain point.
var _sinking: Dictionary = {}
var _current_piece: RefCounted
## Items drawn faded into the fog (_fade_item): id -> its kit/fade.gd Fade.
var _fogged_items: Dictionary = {}
## The both-hands signs at the feet of the stage's ladders and rope bridges.
var hands_signs := HandsSigns.new()
## Light pieces (core/physical/light_pieces.gd): the ring of each item spot in
## the "cradle" style a lamp's lit_when names, by spot id, lit while a lens
## rests there, and the cables from each lamp's light pads and cradles (lamp id
## -> cables), lit while the lamp shines.
var _cradles: Dictionary = {}
var _lamp_cables: Dictionary = {}

func show_stage(stage: Dictionary) -> void:
	_lost_items.clear()
	_held_items.clear()
	if str(stage.get("id", "")) == displayed_stage_id: return
	_journey_switches.clear()
	_bubbles.clear()
	_sceneries.clear()
	_journey_handles.clear()
	_seats.clear()
	_seat_last.clear()
	for piece: RefCounted in _item_pieces.values():
		if piece.throw_look != null: drop_throw_look(piece.throw_look)
	_item_pieces.clear()
	_lying.clear()
	_racked.clear()
	_in_wrap.clear()
	_spot_outlines.clear()
	_solid_spots.clear()
	_throw_targets.clear()
	throw_view = null
	_item_decks.clear()
	_in_air.clear()
	_settling.clear()
	_current_piece = null
	_fogged_items.clear()
	hands_signs = HandsSigns.new()
	_cradles.clear()
	_lamp_cables.clear()
	_shown_stage = stage
	_stage_built = false
	await super.show_stage(stage)
	_build_seats(stage)
	await _build_step()
	await _build_items(stage)
	_build_light(stage)
	_stage_built = true
	_sort_bubbles()
	_placement_due = true
	var endpoint: Dictionary = stage.get("source_policy", {}).get("endpoint", {})
	if not endpoint.is_empty():
		var at := _at(endpoint)
		ring(float(endpoint.radius_cm)/100.0,CREAM,at+Vector3(0,0.018,0),terrain).name = "SourceWaitingRegion"

## Lowest on screen first: see _lift_bubbles.
func _sort_bubbles() -> void:
	var up := LabelBubble.screen_up(_view_from)
	_bubbles.sort_custom(func(a: LabelBubble, b: LabelBubble) -> bool: return a.anchor.dot(up) < b.anchor.dot(up))

func _configure_shared_view(view: Dictionary) -> void:
	# The renderer receives a detached stage view. Native optical dictionaries
	# and their exact canonical keys never gain presentation-only metadata.
	view["optics"] = view.get("optical_field", {"emitters":[],"receivers":[]}).duplicate(true)
	for slot: String in view.starts:
		if view.starts[slot] is Dictionary: view.starts[slot] = view.starts[slot].position_cm.duplicate()

func _uses_lower_cutaway() -> bool: return true

## A control without a floor of its own stands on the highest island under it.
func _pair_control_anchor(entity: Dictionary) -> Vector3:
	return point(entity.position_cm)+Vector3(0,_control_base_height(entity),0)

func _control_base_height(entity: Dictionary) -> float:
	if entity.has("surface_id"): return _surface_height(str(entity.surface_id))
	var position: Array = entity.position_cm
	var height := 0.0
	for island: Dictionary in chapter_definition.islands:
		var rect: Array = island.rect_cm
		if position[0] >= rect[0] and position[0] <= rect[2] and position[1] >= rect[1] and position[1] <= rect[3]:
			height = maxf(height,float(island.get("height_cm",0))/100.0)
	return height

## A journey's ray runs over the pips' heads.
func _beam_height() -> float: return 2.4

func _build_mirror(control: Dictionary) -> void:
	super._build_mirror(control)
	# The optical face stays on the common ray plane. A hand wheel at the
	# authored interaction position shows that a ground player can turn it.
	var at := _at(control)
	var hand := Node3D.new()
	hand.name = "MirrorHandControl_"+str(control.id)
	hand.position = at+MirrorKit.HAND_AT
	terrain.add_child(hand)
	var owner := str(control.get("owner_slot", ""))
	var grip := CREAM if owner.is_empty() else GOLD if owner == "p0" else TEAL
	var wheel := ring(0.14,grip,Vector3.ZERO,hand)
	wheel.rotation.x = PI/2.0
	box(Vector3(0.035,0.26,0.035),CREAM,Vector3.ZERO,hand)
	ContactShadows.raised(hand)
	_journey_handles[control.id] = hand
	_hand_controls[control.id] = control
	mark_sound("control:%s" % control.id, hand)

## One speech bubble per selector, over the lever and pointing down at it,
## with one pill per value under its name from the descriptor's
## "selector_names" (else the value). `labels` keeps one Label3D per value
## (meta "backing" is its pill) for worlds that restyle a single value.
func _build_selector(control: Dictionary) -> void:
	_build_lever(control)
	# A pull's own arrow says what it does (kit/new_pieces.gd pull_way): no bubble of values.
	if new_pieces != null and new_pieces.pull_way(control) != 0: return
	var named: Dictionary = _descriptor().get("selector_names",{}).get(str(control.id),{})
	# A swing span's tiller lists its values in the order its stops lie on screen.
	var values: Array = control.values
	if new_pieces != null and new_pieces.is_tiller(str(control.id)): values = new_pieces.tiller_values(str(control.id),LabelBubble.world_view(self))
	var names: Array = values.map(func(value: Variant) -> String: return str(named.get(str(value),value)))
	var bubble := _label_bubble(values,_selector_anchor(control),terrain,_selector_bubble_shift(control),names)
	_journey_switches[control.id] = {"values":values.duplicate(),"labels":bubble.labels,"bubble":bubble}
	_physical_levers[control.id].name = "RouteSwitch_"+str(control.id)
	bubble.set_anchor(_knob_top(str(control.id)))

## An ending scene puts the selectors' bubbles and the goal's need sign (kit/goal_needs.gd) away while it plays, a talk
## (`all`) every label bubble, and brings back the ones it hid.
var _quieted: Array[Node3D] = []
## A talk inside a scene, or a film inside a talk: whoever asked first keeps it quiet until the last is done.
func set_ending_quiet(quiet: bool, all := false) -> void:
	super.set_ending_quiet(quiet, all)
	if quiet and (all or _quiet_for == 1):
		var shown: Array = find_children("GoalNeedSign", "Node3D", true, false)
		shown.append_array(_bubbles if all else _journey_switches.values().map(func(selector: Dictionary) -> Variant: return selector.bubble))
		for node: Variant in shown:
			if is_instance_valid(node) and node.visible:
				node.visible = false
				ContactShadows.came_or_went(node)
				_quieted.append(node)
	elif _quiet_for == 0:
		for node: Node3D in _quieted:
			if not is_instance_valid(node): continue
			node.visible = true
			ContactShadows.came_or_went(node)
		_quieted.clear()

## Every selector's tail to its knob's top, as the levers now tilt: after a
## world sets its levers (present) and before bubbles are placed.
func _follow_knobs() -> void:
	for id: String in _journey_switches:
		var bubble: LabelBubble = _journey_switches[id].bubble
		if is_instance_valid(bubble) and _physical_levers.has(id): bubble.set_anchor(_knob_top(id))

## The top of a selector lever's knob (terrain space), as the lever now tilts:
## where its bubble's tail lands.
func _knob_top(id: String) -> Vector3:
	return _lever_rest(id)*KNOB+Vector3(0,KNOB_RADIUS,0)

## A lever's anchor (its parent's space) as it stands at the shown value,
## never mid-throw or overshooting its stop: what placement reads.
func _lever_rest(id: String) -> Transform3D:
	var piece: RefCounted = _lever_pieces.get(id)
	return piece.anchor_rest() if piece != null else (_physical_levers[id] as Node3D).transform

## A named place (a pad, a door): the same bubble with one word, its tail
## pointing down at `at`.
func _world_label(value: String, at: Vector3, parent: Node3D) -> Label3D:
	return _label_bubble([value],at,parent).labels[0]

## Where a selector's bubble is built to point (terrain space): just over its
## lever's knob, which places its body; the tip then follows the knob's top.
func _selector_anchor(control: Dictionary) -> Vector3:
	return _at(control)+LEVER_TOP

## Sideways screen offset (metres) of a selector's bubble body, for a world
## whose prop stands where the bubble would float. Its tail stays on its anchor.
func _selector_bubble_shift(_control: Dictionary) -> float:
	return 0.0

func _label_bubble(values: Array, at: Vector3, parent: Node3D, shift: float = 0.0, names: Array = []) -> LabelBubble:
	var bubble := LabelBubble.new()
	bubble.build(parent,at,values,shift,names)
	bubble.glide = not reduced_motion
	if not reduced_motion: bubble.set_bob(true)
	_bubbles.append(bubble)
	return bubble

## Bubbles bob on the world's clock: they hold still whenever the world does
## (pause, review, a card), and settle under Reduce motion.
func _process(delta: float) -> void:
	super._process(delta)
	delta *= pace.now()
	_press_swings(delta)
	_advance_bubbles(delta)
	_advance_items(delta)

## An ending scene keeps the items' pulse and hoists moving.
func advance_ambient(delta: float) -> void:
	super.advance_ambient(delta)
	_advance_items(delta)

## A card holds the bob, but Reduce motion turned on still settles it.
func _idle_card_frame() -> void:
	super._idle_card_frame()
	_advance_bubbles(0.0)
	_advance_items(0.0)

## After the spirits have moved: a carried item follows its carrier's head, a
## float bobs (not with Reduce motion), a pick-up or set-down eases on.
func _advance_items(delta: float) -> void:
	# The dotted outlines of the items the stage still wants pulse gently.
	for spot_id: String in _spot_outlines:
		var outline: Node3D = _spot_outlines[spot_id]
		if outline.visible: SocketKit.pulse(outline, time, reduced_motion)
	# A hoist's bucket runs on first, and an item in it rides along.
	if _current_piece != null and _current_piece.moving():
		_current_piece.advance(delta)
		for id: String in _item_pieces:
			var seat: Variant = _current_piece.seat(id)
			if seat is Vector3: _item_pieces[id].place(seat)
			_fade_item(id)
	for piece: RefCounted in _item_pieces.values():
		piece.reduced_motion = reduced_motion
		if piece.moving(): piece.advance(delta)

## The index of the value a selector's bubble lights: its control's, except a swing span's tiller
## lights the stop its deck has arrived at (kit/new_pieces.gd landed_value).
func _lit(id: String, switch: Dictionary, controls: Dictionary) -> int:
	var value: Variant = controls.get(id,"")
	if new_pieces != null: value = new_pieces.landed_value(id,value)
	return switch.values.find(value)

## A tiller's lit word follows its deck, each frame after the platforms have moved.
func _light_tillers() -> void:
	if new_pieces == null or _shown_controls.is_empty(): return
	for id: String in _journey_switches:
		if new_pieces.is_tiller(id): (_journey_switches[id].bubble as LabelBubble).highlight(_lit(id,_journey_switches[id],_shown_controls))

func _advance_bubbles(delta: float) -> void:
	for bubble: LabelBubble in _bubbles:
		if not is_instance_valid(bubble) or not bubble.visible: continue
		if bubble.is_bobbing() == reduced_motion: bubble.set_bob(not reduced_motion)
		bubble.glide = not reduced_motion
		bubble.advance_bob(delta)

## A world shown again (a staged build stays hidden until it is whole) gathers
## its scenery again and places its bubbles: while hidden, every mesh read as
## no scenery at all.
## A staged reveal shows the world before its parts (island_world.reveal_staged):
## its end counts as shown again too.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree() and is_visible_in_tree(): _regather_scenery()

func _regather_scenery() -> void:
	_sceneries.clear()
	_placement_due = true

func _advance_camera(delta: float) -> void:
	super._advance_camera(delta)
	if not hud_in_the_way.is_valid() or not is_instance_valid(camera) or not _uses_scrolling_camera(): return
	var rects: Array = hud_in_the_way.call()
	if rects != _in_way_read:
		_in_way_read = rects
		_in_way = LabelBubble.lowest_first(rects)
	var weight := 1.0 if reduced_motion else 1.0 - exp(-LabelBubble.GLIDE * delta)
	for bubble: LabelBubble in _bubbles:
		if is_instance_valid(bubble) and bubble.visible: bubble.keep_above(_in_way, camera, weight)

func _frame_camera() -> void:
	super._frame_camera()
	if not _placement_due: return
	_placement_due = false
	_place_bubbles()

## One placement pass: each bubble refitted to its pills first (as its own
## frame would refit it), then placed. A world that clears its own scenery
## after the shared placement extends this.
func _place_bubbles() -> void:
	placement_passes += 1
	for bubble: LabelBubble in _bubbles:
		if is_instance_valid(bubble) and bubble.visible: bubble.sync()
	_lift_bubbles()

## A bubble rises straight up, tail still over its control, while a spirit or
## its badge shares its place on screen, so a label never hides anyone and
## no badge sits on a label; it settles back once they move away. When that
## straight lift would run its tail across a spirit, the bubble slides aside
## instead (lifting only as much as still needed), so its tail leans past the
## spirit to the control; a spirit standing at the control hides the tail
## that runs behind it (LabelBubble draws a tail on its anchor's card), and
## no tail is ever seen across a spirit standing behind its control.
## Selector tails first follow their knobs as the levers tilt. Decided from
## the current state alone, so a frame never depends on the last. Bubbles a
## world draws over scenery are left to that world's own clearing. Worked out
## on the fixed journey view plane in metres (LabelBubble.plane_rect) from the
## bubbles and the snapshot's spirit positions, never the live viewport or
## animation, and rounded to whole centimetres, so every platform, window size
## and frame rate places bubbles alike.
func _lift_bubbles() -> void:
	if _bubbles.is_empty(): return
	_follow_knobs()
	var rise := LabelBubble.screen_up(_view_from).y
	if _placed.size() < _bubbles.size(): _placed.resize(_bubbles.size())
	_placed_count = 0
	_find_spirits()
	for bubble: LabelBubble in _bubbles:
		if not is_instance_valid(bubble) or not bubble.visible or bubble.labels[0].no_depth_test: continue
		var rect := bubble.plane_rect(true)
		var anchor := (bubble.get_parent() as Node3D).to_global(bubble.anchor)
		var tip := LabelBubble.plane_point(anchor, _view_from)
		var best_lean := 0.0
		var best_need := _need(rect,rise,bubble)
		if _tail_meets_spirit(Rect2(rect.position-Vector2(0,best_need*rise),rect.size),tip,anchor,false):
			# Beside each spirit, the side the world already shifted the body to
			# (else the left) first: stepping out a little further each time.
			# A straight lift whose tail only runs behind a spirit at the control
			# still competes; one seen across a spirit never does.
			var straight := Rect2(rect.position-Vector2(0,best_need*rise),rect.size)
			var cost := INF if _tail_meets_spirit(straight,tip,anchor,true) else best_need*LIFT_COST
			var first := 1.0 if rect.get_center().x > tip.x+0.01 else -1.0
			for steps: Array[float] in [LEAN_STEPS,LEAN_FURTHER]:
				if steps == LEAN_FURTHER and cost < INF: break
				for index in range(_spirit_count):
					var box := _spirit_boxes[index].merge(_spirit_badges[index])
					for turn in range(2):
						var side := first if turn == 0 else -first
						var beside := box.position.x-BUBBLE_CLEARANCE-rect.end.x if side < 0.0 else box.end.x+BUBBLE_CLEARANCE-rect.position.x
						for step: float in steps:
							var lean := roundf((beside+side*step)*100.0)/100.0
							var moved := Rect2(rect.position+Vector2(lean,0),rect.size)
							if absf(LabelBubble.tail_root(moved,tip).x-tip.x) > LEAN_MAX: continue
							var need := _need(moved,rise,bubble)
							var placed := Rect2(moved.position-Vector2(0,need*rise),moved.size)
							if absf(lean)+need*LIFT_COST >= cost or _tail_meets_spirit(placed,tip,anchor,true) or _tail_meets_bubble(placed,tip) or _behind_scenery(bubble,lean,need): continue
							cost = absf(lean)+need*LIFT_COST
							best_lean = lean
							best_need = need
		_placed[_placed_count] = Rect2(rect.position+Vector2(best_lean,-best_need*rise),rect.size)
		_placed_count += 1
		bubble.set_lean(best_lean)
		bubble.set_lift(best_need)

## How far a bubble whose settled box is `rect` must rise: clear of every
## spirit it covers and of the world's own scenery (_scenery_need), then
## straight up over any bubble already placed (they are placed from the lowest
## on screen up), in whole centimetres. A climb over scenery that carries it
## onto a spirit it cleared below climbs over that spirit too.
func _need(rect: Rect2, rise: float, bubble: LabelBubble) -> float:
	# A tail that leans far past the body's edge must still point down at its
	# control: that lift is the floor the clearing starts from, so scenery and
	# spirits are judged where the bubble really stands.
	var tip := LabelBubble.plane_point((bubble.get_parent() as Node3D).to_global(bubble.anchor),_view_from)
	var flat := LabelBubble.flat_lift(rect,tip)/rise
	var need := _spirit_need(rect,rise,flat)
	for _pass in range(4):
		var climb := _scenery_need(Rect2(rect.position-Vector2(0,need*rise),rect.size),bubble)
		need += climb
		for index in range(_placed_count):
			var other := _placed[index]
			var raised := Rect2(rect.position-Vector2(0,need*rise),rect.size)
			if raised.intersects(other): need += (raised.end.y-other.position.y)/rise+BUBBLE_CLEARANCE
		if climb <= 0.0: break
		need = _spirit_need(rect,rise,need)
	return ceilf(need*100.0)/100.0

## `need`, or more where the bubble at `rect` raised by it still covers a spirit.
func _spirit_need(rect: Rect2, rise: float, need: float) -> float:
	var raised := Rect2(rect.position-Vector2(0,need*rise),rect.size)
	for index in range(_spirit_count):
		var spirit := _spirit_boxes[index]
		if raised.intersection(spirit).get_area() > spirit.get_area()*SPIRIT_COVER:
			need = maxf(need,(rect.end.y-spirit.position.y)/rise+BUBBLE_CLEARANCE)
	return need

## How much further (metres) a bubble whose box is `rect` (as plane_rect, on
## the view plane) must climb to clear what the world keeps in view, for a
## world with scenery a bubble must not cover; none by default.
func _scenery_need(_rect: Rect2, _bubble: LabelBubble) -> float:
	return 0.0

## Whether the tail of a bubble standing at `placed` runs across a spirit's
## head or torso. visible_only: only where it would be seen. A spirit no
## further than SPIRIT_HIDES behind the tail's card hides it; where the
## control itself lies over a spirit on screen, the tail's last
## TIP_OVER_SPIRIT may run over it.
func _tail_meets_spirit(placed: Rect2, tip: Vector2, anchor: Vector3, visible_only: bool) -> bool:
	# Everything the tail can reach: a spirit clear of it needs no closer look.
	var reach := placed.expand(tip).grow(LabelBubble.TAIL)
	for index in range(_spirit_count):
		var head := _spirit_heads[index]
		var torso := _spirit_torsos[index]
		if not reach.intersects(head) and not reach.intersects(torso): continue
		var trim := 0.0
		if visible_only:
			if LabelBubble.behind_card(_spirit_feet[index],anchor,_view_from) <= SPIRIT_HIDES: continue
			if head.has_point(tip) or torso.has_point(tip): trim = TIP_OVER_SPIRIT
		if LabelBubble.tail_crosses(placed,tip,head,trim) or LabelBubble.tail_crosses(placed,tip,torso,trim): return true
	return false

## Whether that tail runs across the body of a bubble already placed.
func _tail_meets_bubble(placed: Rect2, tip: Vector2) -> bool:
	for index in range(_placed_count):
		var other := _placed[index]
		if LabelBubble.tail_crosses(placed,tip,Rect2(other.position,other.size-Vector2(0,LabelBubble.TAIL))): return true
	return false

## Whether scenery would hide a bubble leaning `lean` and lifted `need`
## (metres) from the camera: at least two of nine points across its body
## (a 3 by 3 grid) seen through a box of the stage's scenery.
func _behind_scenery(bubble: LabelBubble, lean: float, need: float) -> bool:
	if _sceneries.is_empty(): _gather_scenery()
	if not _sceneries.has(bubble): _sceneries[bubble] = _scenery_near(bubble)
	var boxes: Array[AABB] = _sceneries[bubble]
	if boxes.is_empty(): return false
	var up := LabelBubble.screen_up(_view_from)
	var toward := _view_from.normalized()
	var right := up.cross(toward)
	var center: Vector3 = bubble.body.global_position-bubble.position+right*lean+Vector3(0,need,0)
	var half := Vector2(bubble.body.scale.x*0.5,(bubble.body.scale.y-LabelBubble.TAIL)*0.5)
	var seen_through := 0
	for point in range(9):
		var at := center+right*(half.x*0.9*(float(point%3)-1.0))+up*(half.y*0.8*(floorf(float(point)/3.0)-1.0))
		for box: AABB in boxes:
			if box.intersects_ray(at,toward):
				seen_through += 1
				break
		if seen_through >= 2: return true
	return false

## Gathers the boxes of the stage's meshes (not spirits, not bubbles, nothing flat) and what each covers
## of the view plane.
func _gather_scenery() -> void:
	var boxes: Array[AABB] = []
	var rects: Array[Rect2] = []
	# The one view for them all: a big stage has thousands of boxes, and asking for it at every corner was most of
	# the stage's longest frame.
	var view := _view_from
	var playing := actors.values()
	for node: Node in terrain.find_children("*","MeshInstance3D",true,false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree() or _moves_with_play(mesh, playing): continue
		# A folded batch counts as the pieces it draws (kit/static_batch.gd).
		for box: AABB in StaticBatch.part_boxes(mesh):
			if box.size.y < 0.1: continue
			boxes.append(box)
			rects.append(LabelBubble.plane_box(box, view))
	_sceneries[&"boxes"] = boxes
	_sceneries[&"rects"] = rects

## Those boxes on screen where `bubble` may lean or rise to.
func _scenery_near(bubble: LabelBubble) -> Array[AABB]:
	var boxes: Array[AABB] = _sceneries[&"boxes"]
	var rects: Array[Rect2] = _sceneries[&"rects"]
	var rect := bubble.plane_rect(true)
	var reach := Rect2(rect.position-Vector2(LEAN_MAX,LabelBubble.MAX_TAIL+1.0),rect.size+Vector2(LEAN_MAX*2.0,LabelBubble.MAX_TAIL+1.0))
	var near: Array[AABB] = []
	for index in range(boxes.size()):
		if rects[index].intersects(reach): near.append(boxes[index])
	return near

## A spirit's or a bubble's own mesh, which never hides a bubble for good.
func _moves_with_play(node: Node, playing: Array) -> bool:
	while node != null and node != terrain:
		if node is LabelBubble or node in playing or node.has_meta(GoalNeeds.BUBBLE_CLEAR_META): return true
		node = node.get_parent()
	return false

## Half the width (metres on the view plane) of the letters of a spirit's badge,
## never less than the spirit itself.
func _badge_half_width(badge: Label3D) -> float:
	if badge == null or badge.text.is_empty() or badge.font == null: return SPIRIT_HALF_WIDTH
	var letters := badge.font.get_string_size(badge.text, HORIZONTAL_ALIGNMENT_LEFT, -1, badge.font_size).x
	return maxf(SPIRIT_HALF_WIDTH, letters * badge.pixel_size * 0.5 * BADGE_VIEW * 0.5)

## Every visible spirit on the view plane this frame, where the snapshot puts
## it, not where its walk animation has got to: the same on every platform
## and frame rate.
func _find_spirits() -> void:
	_spirit_count = 0
	for slot: String in actors:
		var actor: Node3D = actors[slot]
		if not actor.visible or not actor_targets.has(slot) or not actor.get_parent() is Node3D: continue
		var at: Vector3 = (actor.get_parent() as Node3D).global_transform*(actor_targets[slot] as Vector3)
		var feet := LabelBubble.plane_point(at, _view_from)
		var top := LabelBubble.plane_point(at+Vector3(0,SPIRIT_TOP,0), _view_from)
		var head := LabelBubble.plane_point(at+Vector3(0,SPIRIT_HEAD.x,0), _view_from)
		var torso := LabelBubble.plane_point(at+Vector3(0,SPIRIT_TORSO.x,0), _view_from)
		if _spirit_boxes.size() <= _spirit_count:
			_spirit_boxes.resize(_spirit_count+2)
			_spirit_badges.resize(_spirit_count+2)
			_spirit_heads.resize(_spirit_count+2)
			_spirit_torsos.resize(_spirit_count+2)
			_spirit_feet.resize(_spirit_count+2)
		_spirit_boxes[_spirit_count] = Rect2(feet.x-SPIRIT_HALF_WIDTH,top.y,SPIRIT_HALF_WIDTH*2.0,feet.y-top.y)
		var words: Label3D = _badges.get(slot)
		var half := _badge_half_width(words)
		var base := LabelBubble.plane_point(at+Vector3(0,BADGE_BASE,0), _view_from)
		_spirit_badges[_spirit_count] = Rect2(feet.x-half,top.y,half*2.0,base.y-top.y)
		_spirit_heads[_spirit_count] = Rect2(head-Vector2.ONE*SPIRIT_HEAD.y,Vector2.ONE*SPIRIT_HEAD.y*2.0)
		_spirit_torsos[_spirit_count] = Rect2(torso-Vector2.ONE*SPIRIT_TORSO.y,Vector2.ONE*SPIRIT_TORSO.y*2.0)
		_spirit_feet[_spirit_count] = at
		_spirit_count += 1

## Notes which crossings a control's link serves, so no pulley hangs over one
## (_hangs_pulley): a control on the same floor as its crossing's west end.
## The links themselves are the stage's pipes (kit/control_links.gd).
func _build_gate_links(view: Dictionary) -> void:
	for gate: Dictionary in view.get("gates",[]):
		var route: Dictionary = {}
		for candidate: Dictionary in view.bridges+view.get("stairs",[]):
			if candidate.id == gate.route_id: route = candidate
		if route.is_empty(): continue
		var references := PairTags.predicate_references(gate.get("when",{}))
		var end := OwnerMark.route_end_points(route.rect_cm)[0]+Vector3(0,float(route.get("from_height_cm",0))/100.0+OwnerMark.ROUTE_LIFT,0)
		for id: String in references:
			var entity: Dictionary = {}
			for item: Dictionary in view.get("controls",[])+view.get("levers",[])+view.get("pressure_pads",[])+view.optics.receivers:
				if item.id == id: entity = item
			if entity.is_empty(): continue
			if _shares_floor(point(entity.position_cm)+Vector3(0,_control_base_height(entity)+0.025,0),end): _cabled[str(route.id)] = true

func _shares_floor(a: Vector3, b: Vector3) -> bool:
	if absf(a.y-b.y)>0.05: return false
	for island: Dictionary in chapter_definition.islands:
		var r: Array = island.rect_cm
		if a.x*100>=r[0] and a.x*100<=r[2] and a.z*100>=r[1] and a.z*100<=r[3] and b.x*100>=r[0] and b.x*100<=r[2] and b.z*100>=r[1] and b.z*100<=r[3]: return true
	return false

func present_history(checkpoint: Dictionary) -> void:
	_lost_items.clear()
	_held_items.clear()
	super.present_history(checkpoint)
	_placement_due = true
	if is_instance_valid(_remembered):
		_remembered.get_parent().remove_child(_remembered)
		_remembered.queue_free()
	_remembered = Node3D.new()
	_remembered.name = "RememberedJourneyRoutes"
	terrain.add_child(_remembered)
	for route: Dictionary in chapter_definition.bridges:
		if route.id not in _latched_bridge_ids: continue
		var r: Array = route.rect_cm
		# On the crossing at its own height (a raised one's floor stands up there).
		var at := point([r[0]+12,r[3]-12])+Vector3(0,float(route.get("height_cm",0))/100.0+0.02,0)
		box(Vector3(0.20,0.035,0.14),CREAM,at,_remembered)
		box(Vector3(0.04,0.035,0.20),GOLD,at+Vector3(0,0.02,0),_remembered)

## A pip standing in a swing's lane hears that swing as its own.
func sound_is_own(anchor: String) -> bool:
	if not anchor.begins_with("swing:"): return super.sound_is_own(anchor)
	return new_pieces != null and new_pieces.stands_in_lane(anchor.trim_prefix("swing:"), _ears_pip())

func present(state: Dictionary, immediate: bool = false) -> void:
	_placement_due = true
	throw_view = _throw_target(state)
	var visual := state.duplicate()
	visual["mirrors"] = state.get("controls",{}).duplicate()
	# A mirror a selector steers turns as the light runs (light_pieces.gd).
	if str(_shown_stage.get("id","")) == str(state.get("stage_id","")): visual.mirrors.merge(LightPieces.orientations(_shown_stage,state.get("controls",{})),false)
	visual["emitter_powered"] = not state.get("optics",{}).get("segments",[]).is_empty()
	# Detach the one nested dictionary this adapter extends. Every other
	# snapshot branch is consumed without mutation by the physical renderer.
	visual["route_progress"] = state.get("route_progress",{}).duplicate()
	visual.route_progress["kept_bridges"] = state.get("route_progress",{}).get("entered_routes",[])
	super.present(visual,immediate)
	for id: String in _journey_handles:
		_journey_handles[id].rotation.z = PI/4.0 if state.get("controls",{}).get(id,"backslash") == "slash" else -PI/4.0
	_shown_controls = state.get("controls",{})
	for id: String in _journey_switches:
		var switch: Dictionary = _journey_switches[id]
		var chosen: int = switch.values.find(state.get("controls",{}).get(id,""))
		# Each style shows the value itself (kit/pieces/selector.gd).
		_lever_pieces[id].set_value(chosen, immediate or reduced_motion)
		(switch.bubble as LabelBubble).highlight(_lit(id,switch,state.get("controls",{})))
	_follow_knobs()
	_present_seats(state, immediate)
	_present_items(state, immediate)
	_note_drifts(state, immediate)
	_tug_pulls(state, immediate or reduced_motion)
	hands_signs.present(state)
	_present_light(state, immediate)
	# What a world sets after this (its own levers and wheels) is read by the
	# next pass, not by the one an immediate present already ran.
	_placement_due = true

func _should_cutaway(raised: Node3D, state: Dictionary) -> bool:
	if not _completion_view: return super._should_cutaway(raised,state)
	return Cutaway.anyone_below(raised,state)

func _camera_center() -> Vector3:
	var target := super._camera_center()
	# A level with its own follow data (island_world._follow_data) follows
	# across and up as that data says.
	if str(_follow_data().get("axes", "x")) == "xz": return target
	if not _completion_view: target.z = clampf(_focus_point().z,-1.1,2.0)
	target.y = 0.45
	return target

func _static_keep() -> Array:
	var keep := super._static_keep()
	for piece: RefCounted in _item_pieces.values(): keep.append_array(piece.moving_parts())
	if _current_piece != null: keep.append_array(_current_piece.moving_parts())
	return keep

# --- Step seats ---

func _seated(pad_id: String) -> bool:
	return _descriptor().get("seats", {}).has(pad_id)

## A seat prop on each pad the descriptor's "seats" names
## ({pad id: a kit/props.gd spec without "at"}).
func _build_seats(stage: Dictionary) -> void:
	var seats: Dictionary = _descriptor().get("seats", {})
	if seats.is_empty(): return
	for pad: Dictionary in stage.get("pressure_pads", []):
		if not seats.has(str(pad.id)): continue
		var spec: Dictionary = seats[pad.id].duplicate()
		spec["at"] = pad.position_cm
		var base := _at(pad).y
		var prop := Props.build(spec, terrain, base, false)
		if prop == null: continue
		# A seat is the pad's, not the chapter's dressing.
		prop.name = "Seat_"+str(pad.id)
		prop.remove_meta("dressing_kind")
		var extent := Props.extent(spec)
		var top := terrain.to_global(Vector3(prop.position.x, base+float(extent.height), prop.position.z))
		_seats.append({"pad": pad, "params": {"seat": top, "seat_radius": (extent.rect as Rect2).size.x*0.5}})

## Whoever holds a seat's pad sits on it while standing still, and stands
## the moment its snapshot moves. A dozing spirit (memory wait) keeps its
## doze: only the live spirit dozes, so a chapter whose seats are all the
## first spirit's never sees a seat holder doze. A chapter that seats the
## live spirit would see it doze inside its seat.
func _present_seats(state: Dictionary, immediate: bool) -> void:
	if _seats.is_empty() or not state.has("players"): return
	for seat: Dictionary in _seats:
		# A pad either pip holds (open controls) seats either.
		var owner := str(seat.pad.get("owner_slot", ""))
		for slot: String in ([owner] if not owner.is_empty() else ["p0", "p1"]):
			if not actors.has(slot) or not state.players.has(slot): continue
			var player: Dictionary = state.players[slot]
			var here := Vector3i(int(player.x), int(player.height), int(player.z))
			var still: bool = immediate or _seat_last.get(slot) == here
			_seat_last[slot] = here
			var actor: SpiritVisual = actors[slot]
			var pose := actor.pose()
			if still and Seven.near(player, seat.pad):
				if pose != SpiritVisual.SpiritIdle.DOZE: actor.set_pose(SpiritVisual.SpiritIdle.SIT, seat.params, immediate)
			elif pose == SpiritVisual.SpiritIdle.SIT: actor.set_pose(SpiritVisual.SpiritIdle.REST, {}, true)

## After the spirits have moved: a swinging bucket is drawn stopped by the pips
## in its lane, and a pip it touches leans away from it and strains
## (kit/new_pieces.gd press). Not the pip it has knocked off: its fall plays.
func _press_swings(delta: float) -> void:
	if new_pieces == null or not new_pieces.has_swings(): return
	var pips: Array = []
	for slot: String in actors:
		var actor: Node3D = actors[slot]
		if actor.visible: pips.append({"slot": slot, "at": terrain.to_local(actor.global_position)})
	var pressed: Dictionary = new_pieces.press(pips, delta)
	for slot: String in actors:
		var actor: SpiritVisual = actors[slot]
		if not pressed.has(slot) or slot == drowning.slot:
			if not pip_bonk.leans(): actor.set_pressed(0.0)
			continue
		var push: Vector2 = pressed[slot].away
		var local := (actor.get_parent() as Node3D).global_basis.inverse() * (terrain.global_basis * Vector3(push.x, 0.0, push.y))
		actor.set_pressed(float(pressed[slot].amount), Vector2(local.x, local.z))

## A pip a swing knocked off is shoved past the lane's edge the bucket heads
## for (kit/new_pieces.gd shove), from where the snapshot has it; one a wheel
## ride's car tipped off, past the car's end (tip_shove).
func _knock_shove(knocked: Dictionary) -> Variant:
	if knocked.has("bonked"): return super._knock_shove(knocked)
	var slot := str(knocked.get("slot", ""))
	if new_pieces == null or not actor_targets.has(slot): return null
	if knocked.has("tipped"): return new_pieces.tip_shove(str(knocked.tipped), actor_targets[slot])
	if not knocked.has("swing"): return null
	return new_pieces.shove(str(knocked.swing), actor_targets[slot])

# --- Light pieces (core/physical/light_pieces.gd) ---

## The stage's light beyond its mirror controls (light_world draws those,
## its lamps and receivers): each optical mirror no hand turns (a selector
## steers it, or it stands fixed), and a cable from each lamp's light pad and
## item spot (its cradle: _build_items draws it in its item_spot style) to the
## lamp's foot where they share a floor. Plain scenery: the snapshot lights it.
func _build_light(stage: Dictionary) -> void:
	var field: Dictionary = stage.get("optical_field", {})
	if field.is_empty(): return
	var turned: Dictionary = {}
	for control: Dictionary in stage.get("controls", []):
		if str(control.get("kind", "")) == "mirror": turned[str(control.id)] = true
	var set := LightPieces.orientations(stage, {})
	for mirror: Dictionary in field.get("mirrors", []):
		if turned.has(str(mirror.id)): continue
		var pivot := _mirror_body(point(mirror.position_cm), _control_base_height(mirror), terrain, false, str(mirror.id))
		pivot.rotation.y = PI / 4.0 if set.get(str(mirror.id), "") == "slash" else -PI / 4.0
		_mirror_nodes[str(mirror.id)] = pivot
	var lit: Dictionary = stage.get("lit_when", {})
	var powered: Array = []
	for id: String in lit:
		var lamp: Dictionary = {}
		for emitter: Dictionary in field.get("emitters", []):
			if str(emitter.id) == id: lamp = emitter
		if lamp.is_empty(): continue
		var foot := point(lamp.position_cm) + Vector3(0, _control_base_height(lamp) + LIGHT_LINK_LIFT, 0)
		var cables: Array[MeshInstance3D] = []
		var powers: Array = []
		_lamp_powers(lit[id], powers)
		for power: Dictionary in powers:
			var at := Vector3.INF
			var built: Node3D = null
			if power.has("pad_id"):
				for pad: Dictionary in stage.get("pressure_pads", []):
					if str(pad.id) == str(power.pad_id): at = _at(pad)
			else:
				var spot := CarriedItems.spot(chapter_definition, str(power.spot_id))
				if spot.is_empty(): continue
				at = _at(spot)
				built = terrain.get_node_or_null("ItemSpot_" + str(spot.id))
				var ring: Node = built.find_child("CradleRing", false, false) if built != null else null
				if ring is MeshInstance3D: _cradles[str(spot.id)] = ring
			if at == Vector3.INF: continue
			var start := at + Vector3(0, LIGHT_LINK_LIFT, 0)
			# One short straight run, never an L round the props. Lamps standing together on
			# one source (the lens's three) share the first one's cable.
			var end := Vector3(foot.x, start.y, foot.z)
			if not _shares_floor(start, end) or start.distance_to(end) > LIGHT_LINK_MAX: continue
			if powered.any(func(taken: Array) -> bool: return (taken[0] as Vector3).distance_to(start) < 0.01 and (taken[1] as Vector3).distance_to(end) < LIGHT_LINK_SHARE): continue
			powered.append([start, end])
			if start.distance_to(end) > 0.01:
				cables.append(_floor_cable(start, end, 0.025, LIGHT_LINK))
		_lamp_cables[id] = cables

## A cable's lift off its floor (clear of a throw landing's ticks it may
## cross, kit/pieces/socket.gd landing()), and its colour while its lamp is
## dark (m).
const LIGHT_LINK_LIFT := 0.04
## The longest cable (m) and how close (m) two lamps' feet on one source share one.
const LIGHT_LINK_MAX := 1.5
const LIGHT_LINK_SHARE := 0.3
const LIGHT_LINK := Color("8a8f86")

## What powers a lamp in its lit_when: each light pad ({"pad_id"}) and each
## cradle ({"spot_id"} of an item term), appended to `found`.
static func _lamp_powers(when: Dictionary, found: Array) -> void:
	if when.has("pad_id"): found.append({"pad_id": str(when.pad_id)})
	if CarriedItems.is_term(when) and when.has("spot_id"): found.append({"spot_id": str(when.spot_id)})
	for key: String in ["all", "any"]:
		for child: Variant in when.get(key, []):
			if child is Dictionary: _lamp_powers(child, found)

## Each cradle glows while its lens rests there, each lamp's cables while it shines.
func _present_light(state: Dictionary, immediate: bool = false) -> void:
	if _cradles.is_empty() and _lamp_cables.is_empty(): return
	var items: Dictionary = state.get("mechanisms", {}).get("items", {})
	for id: String in _cradles:
		var resting := false
		for item: Dictionary in items.values():
			if str(item.get("holder", "")).is_empty() and str(item.get("spot", "")) == id: resting = true
		_glow(_cradles[id], LIGHT_COLOR, 1.0 if resting else 0.0)
	var shining: Dictionary = {}
	for segment: Dictionary in state.get("optics", {}).get("segments", []): shining[str(segment.get("emitter_id", ""))] = true
	for id: String in _lamp_cables:
		for cable: MeshInstance3D in _lamp_cables[id]: _glow(cable, LIGHT_COLOR if shining.has(id) else LIGHT_LINK, 0.7 if shining.has(id) else 0.0)

# --- Rules 20: carried items, floats, currents and both-hands crossings ---

## Where Throw would send what the live pip carries (world space, m), or null while the button shows no throw.
func _throw_target(state: Dictionary) -> Variant:
	var player: Dictionary = state.get("players", {}).get(str(state.get("active_slot", "")), {})
	if str(player.get("carrying", "")).is_empty(): return null
	var thrown := CarriedItems.throw_at({"throws": _throw_targets.keys()}, player)
	return null if thrown.is_empty() else _throw_targets[thrown]

## Every item of the level in its style (a pin by id, else the dressing's
## "carried_item" pick; a float nobody carries is a raft unless pinned), every
## item spot in its "item_spot" style (a pedestal, a planter, a nest or none:
## kit/pieces/socket.gd item_spot), the stage's current legs, and the rungs
## that mark a crossing needing both hands (core/physical/carried_items.gd): a
## carrier that steps on drops what it carries. A rope bridge (kit/pieces/
## deck.gd) needs no rungs. Each foot gets its two hands sign (kit/hands_signs.gd).
func _build_items(stage: Dictionary) -> void:
	var view: Dictionary = CooperativeCatalog.stage_definition(chapter_definition, str(stage.get("id", "")))
	if view.get("items", []).is_empty(): return
	for spot: Dictionary in Solid.solids(chapter_definition.get("item_spots", [])): _solid_spots[str(spot.id)] = true
	for spot: Dictionary in view.get("item_spots", []):
		var look := _piece_style("item_spot", str(spot.id))
		if look == "none": continue
		var root := Node3D.new()
		root.name = "ItemSpot_" + str(spot.id)
		root.position = _at(spot)
		terrain.add_child(root)
		var wanted := CarriedItems.wanted(view, str(spot.id))
		var wanted_style := "" if wanted.is_empty() else _item_style(wanted)
		var outline := SocketKit.item_spot(look, root, spot, wanted_style)
		if outline != null:
			outline.rotation.y = SocketKit.rest_turn(look)
			_spot_outlines[str(spot.id)] = outline
	var start: Dictionary = CarriedItems.initial(view)
	for item: Dictionary in view.items:
		var id := str(item.id)
		var look := _item_style(id)
		var at := _item_point(start.get(id, {})) if str(start.get(id, {}).get("holder", "")).is_empty() else Vector3.ZERO
		_item_pieces[id] = CarriedItemKit.build(look, at, terrain, {"id": id})
		pip_life.enliven(_item_pieces[id].root)
		# Where it can be thrown it flies with the one throw look, at its own size.
		var piece: RefCounted = _item_pieces[id]
		if not view.get("throws", []).is_empty() and CarriedItems.carriable(item): piece.throw_look = throw_look(piece.root, piece.throw_radius(), piece.middle)
		await _build_step()
	var legs: Array = []
	for leg: Dictionary in view.get("current_legs", []):
		var from_spot: Dictionary = CarriedItems.spot(view, str(leg.from))
		legs.append({"from": _item_point(CarriedItems.at_spot(from_spot)), "to": _item_point(CarriedItems.at_spot(CarriedItems.spot(view, str(leg.to)))), "control_id": str(leg.get("control_id", "")), "value": str(leg.get("value", "")),
			"from_id": str(leg.from), "to_id": str(leg.to), "when": leg.get("when", {}), "stop": leg.get("stop", {}), "loses": bool(leg.get("loses", false)), "radius": float(from_spot.get("radius_cm", CarriedItems.SPOT_RADIUS_CM)) / 100.0,
			"ticks": CarriedItems.hoist_ticks(view, leg) if CarriedItems.wound(leg) else 0})
	if not legs.is_empty():
		# A pin by the first leg's start spot (a hoist's bucket), else by its wheel.
		var first: Dictionary = view.current_legs[0]
		var look := PieceStyles.pinned_style("current", str(first.from), _descriptor())
		_current_piece = CurrentKit.build(look if not look.is_empty() else _piece_style("current", str(first.get("control_id", ""))), legs, terrain, _current_water.bind(view), view)
		_current_piece.tie_winders(pad_pieces)
		if new_pieces != null: new_pieces.tie_drives(_current_piece)
		hang_letters(_current_piece.letter_posts())
		_ride_current(legs)
		_current_piece.add_rafts(_item_pieces.keys(), terrain)
	await _build_step()
	var hands := CarriedItems.hands_routes(view)
	for route: Dictionary in view.get("bridges", []) + view.get("stairs", []):
		# A rope bridge's slats and hand ropes, and a plank leap's laid ladder, are the deck's own
		# look; rungs that stay would draw over its gap while it is shut. Stepping stones have no rungs.
		var rope: bool = new_pieces != null and view.get("bridges", []).has(route) and (new_pieces.roped(str(route.id)) or new_pieces.deck_style(str(route.id)) == "ladder")
		# A wheel ride's bucket is its own look: no rungs over it.
		var wheel: bool = new_pieces != null and new_pieces.is_wheel_stop(str(route.id))
		# A two way stair that needs both hands is the ladder piece (kit/pieces/ladder.gd), rungs and all.
		if hands.has(str(route.id)) and not rope and not route.has("hop") and not wheel and not _is_ladder_piece(str(route.id)):
			_ladder_rungs(route)
			await _build_step()
	# Each foot's crossed-out item sign, shown while a carrier stands near it.
	for bubble: LabelBubble in hands_signs.build(view, terrain, _item_style):
		bubble.glide = not reduced_motion
		if not reduced_motion: bubble.set_bob(true)
		_bubbles.append(bubble)
	# A throw's mark is a cream ring with the throw icon where the thrower
	# stands, unless it lies wholly inside a pad, which is then the throw spot
	# and carries the icon (LevelLayout.mark_pad, kit/throw_mark.gd); its
	# landing the seed landing's ring of ticks the landing spot's size
	# (kit/pieces/socket.gd).
	for thrown: Dictionary in view.get("throws", []):
		var target: Dictionary = CarriedItems.spot(view, str(thrown.to))
		var lands := _at(target)
		# One that lands on a platform's deck has its ring on the deck, and rides with it.
		var deck: Array = new_pieces.ride(str(target.surface_id)) if new_pieces != null else []
		if not deck.is_empty(): lands.y = float(target.height_cm) / 100.0
		_throw_targets[thrown] = lands
		var pad := LevelLayout.mark_pad(view, thrown.mark)
		var radius := float(thrown.mark.get("radius_cm", CarriedItems.SPOT_RADIUS_CM)) / 100.0
		if not pad.is_empty() and pad_pieces.has(pad.id): ThrowMark.on_pad(pad_pieces[pad.id], lands, str(thrown.id))
		else: ThrowMark.mark(radius, _at(thrown.mark), lands, terrain, str(thrown.id))
		var landing := Node3D.new()
		landing.name = "ThrowLanding_" + str(thrown.id)
		landing.position = lands if deck.is_empty() else lands - ((deck[0] as Node3D).position - (deck[1] as Vector3))
		(terrain if deck.is_empty() else deck[0]).add_child(landing)
		SocketKit.landing(landing, float(target.get("radius_cm", CarriedItems.SPOT_RADIUS_CM)) / 100.0)

## Whether stair `id` is drawn as the shared ladder piece (kit/pieces/ladder.gd): a
## stair that needs both hands, which draws its own rungs, standing or (one way) pulled up.
## A one way stair the dressing's "leap" slot makes a rope-walk is a rope ladder instead.
func _is_ladder_piece(id: String) -> bool:
	if new_pieces == null: return false
	for stair: Dictionary in chapter_definition.get("stairs", []):
		if str(stair.id) == id: return CarriedItems.hands_routes(chapter_definition).has(id) and (not stair.has("one_way") or new_pieces.leap_look(id) == "ladder")
	return false
## What crossing `id` needing both hands looks like, as the dropped card
## names it (PlayerCopy.HANDS_CROSSING_NAMES): a one way stair's rope ladder (a "rope_walk"
## leap look) is a "rope_ladder", a stop of a platform drawn as a wheel ride (kit/pieces/lift.gd)
## the "wheel", a rope deck a "rope_bridge", a hop row "stones", and anything
## else with rungs a "ladder".
func hands_crossing(id: String) -> String:
	for stair: Dictionary in chapter_definition.get("stairs", []):
		if str(stair.id) == id and stair.has("one_way") and (new_pieces == null or new_pieces.leap_look(id) != "ladder"): return "rope_ladder"
	for route: Dictionary in chapter_definition.get("bridges", []):
		if str(route.id) == id and route.has("hop"): return "stones"
	if new_pieces != null and new_pieces.is_wheel_stop(id): return "wheel"
	if new_pieces != null and chapter_definition.get("bridges", []).any(func(route: Dictionary) -> bool: return str(route.id) == id) and new_pieces.roped(id): return "rope_bridge"
	return "ladder"

## The node drawing item `id` (over its carrier's head or where it rests), or
## null: an ending scene hides it while its own stands in for it.
func item_node(id: String) -> Node3D:
	return _item_pieces[id].root if _item_pieces.has(id) else null

## Where each item that shows is drawn now (global), by id.
func item_places() -> Dictionary:
	var places := {}
	for id: String in _item_pieces:
		var item: Node3D = _item_pieces[id].root
		if item.is_visible_in_tree(): places[id] = item.global_position
	return places

## Where an item state rests in the terrain's space (on the water when its
## floor is none).
## Whether a current's mark may lie at `at` (terrain m): off every floor and
## crossing of the stage, so no mark ever draws on dry ground; a water world
## also wants water there.
func _current_water(at: Vector3, view: Dictionary) -> bool:
	var point := Vector2(at.x, at.z) * 100.0
	for surface: Dictionary in view.get("islands", []) + view.get("bridges", []) + view.get("stairs", []):
		var r: Array = surface.rect_cm
		if point.x >= float(r[0]) and point.x <= float(r[2]) and point.y >= float(r[1]) and point.y <= float(r[3]): return false
	return true

## A world with water rides each leg's marks on its body (water_world).
func _ride_current(_legs: Array) -> void:
	pass

## Where something this world draws holds an item resting at `spot` up off the floor (terrain space, m), or null: it
## stands there as in a solid spot, and nobody goes round it.
func _item_rack(_spot: String) -> Variant:
	return null

## Item id -> the rack spot it rests at; each goes where its rack is now (a bucket that sinks takes it along).
var _racked: Dictionary = {}

func rest_on_racks() -> void:
	for id: String in _racked:
		var rack: Variant = _item_rack(_racked[id])
		if rack is Transform3D: _item_pieces[id].stand(rack)

## A pad counts as under an item only on the item's own floor (m apart at most).
const PAD_FLOOR_M := 0.02
func _item_point(state: Dictionary) -> Vector3:
	if state.is_empty(): return Vector3.ZERO
	# Thrown: where its arc has it.
	if CarriedItems.in_flight(state): return Vector3(float(state.x), float(state.height), float(state.z)) / 100.0
	# On a platform's stop: at that stop's height (its deck carries it there).
	if new_pieces != null and not new_pieces.ride(str(state.surface_id)).is_empty(): return Vector3(float(state.x), float(state.height), float(state.z)) / 100.0
	var at := _at({"position_cm": [int(state.x), int(state.z)], "surface_id": str(state.surface_id)})
	# At a drawn item spot: on its pedestal, in its planter's soil or its nest.
	var spot := str(state.get("spot", ""))
	var rack: Variant = _item_rack(spot)
	if rack is Transform3D: return rack.origin
	# Loose: at the height it rests at (a crossing's end, a thrown landing), the one the rules use to pick it up.
	if spot.is_empty() and state.has("height"): at.y = float(state.height) / 100.0
	var lift := 0.0 if spot.is_empty() else SocketKit.rest_height(_piece_style("item_spot", spot))
	# Set down on a pad (a pan, a board, a floor button): on top of it, never in it.
	return at + Vector3(0, maxf(lift, _pad_top(at)), 0)

## A landed item where it will be drawn: the bucket seat a hoist carries it in, else its own place, a holder's lift and a
## pad's top counted (cooperative_world.gd throw_path_points).
func _landed_point(rest: Dictionary) -> Vector3:
	if _current_piece != null and _current_piece.has_method("spot_seat"):
		var seat: Variant = _current_piece.spot_seat(str(rest.get("spot", "")))
		if seat is Vector3: return seat
	return _item_point(rest)

## A thrown item's first ticks ease off the held item as its throw look eases it off the head (ThrowLook LAUNCH_EASE, none
## with reduced motion).
func _eased_launch(points: PackedVector3Array, item: String) -> PackedVector3Array:
	var held: RefCounted = _item_pieces.get(item)
	if reduced_motion or held == null or held.holder == null or not held.root.is_inside_tree() or points.size() < 2: return points
	var launch: Vector3 = held.root.global_transform * held.middle - points[0]
	var ease_ticks := ThrowLook.LAUNCH_EASE / ThrowLook.SNAPSHOT_INTERVAL
	for index in range(points.size() - 1):
		var blend := maxf(0.0, 1.0 - float(index) / ease_ticks)
		if blend <= 0.0: break
		points[index] += launch * blend
	return points

## A thrown item that will be lost is held where it meets the drawn water's face (water_face)
## until the throw ends with its splash there, never drawn on down through the water.
func _thrown_point(id: String, state: Dictionary) -> Vector3:
	var at := _item_point(state)
	if not _sinking.has(id):
		var face := water_face(at)
		if is_nan(face) or at.y >= face: return at
		_sinking[id] = Vector3(at.x, face, at.z)
	return _sinking[id]

## How high over its floor the pad under `at` (terrain m) stands now, its
## dish or board sunk while held; 0 off every pad.
func _pad_top(at: Vector3) -> float:
	var top := 0.0
	for piece: RefCounted in pad_pieces.values():
		var centre: Vector3 = piece.root.position
		if absf(centre.y - at.y) <= PAD_FLOOR_M and Vector2(centre.x - at.x, centre.z - at.z).length() <= float(piece.radius): top = maxf(top, piece.top())
	return top

## Rungs across a both-hands crossing every RUNG_CM along it, at its height
## there, with a post at each end: plain leaves the static fold batches.
const RUNG_CM := 14
## How far in from the crossing's long edge each end post stands (m).
const RUNG_POST_IN := 0.075
func _ladder_rungs(route: Dictionary) -> void:
	var rect: Array = route.rect_cm
	var ends := CarriedItems.route_ends(route)
	var axis := 0 if int(ends[0].x) != int(ends[1].x) else 1
	var low := int(rect[axis])
	var high := int(rect[axis + 2])
	var across := float(int(rect[3 - axis]) - int(rect[1 - axis])) / 100.0
	var middle := (float(rect[1 - axis]) + float(rect[3 - axis])) / 200.0
	var at := low + RUNG_CM / 2
	while at < high:
		var rise := float(ends[0].height) + float(int(ends[1].height) - int(ends[0].height)) * float(at - low) / float(maxi(1, high - low))
		var spot := Vector3(float(at) / 100.0, rise / 100.0 + 0.03, middle) if axis == 0 else Vector3(middle, rise / 100.0 + 0.03, float(at) / 100.0)
		var rung := ItemParts.rod(0.018, across - 0.08, ItemParts.TIMBER_LIGHT, spot, terrain)
		if axis == 0: rung.rotation = Vector3(PI / 2.0, 0, 0)
		at += RUNG_CM
	for end: Dictionary in ends:
		for side: float in [-1.0, 1.0]:
			# In from the crossing's edge, clear of the light strip along it.
			var post := Vector3(float(end.x) / 100.0, float(end.height) / 100.0 + 0.2, middle + side * (across / 2.0 - RUNG_POST_IN)) if axis == 0 else Vector3(middle + side * (across / 2.0 - RUNG_POST_IN), float(end.height) / 100.0 + 0.2, float(end.z) / 100.0)
			ItemParts.box(Vector3(0.04, 0.4, 0.04), ItemParts.TIMBER, post, terrain)

## Item `id`'s look: a pin by id, else the dressing's "carried_item" pick; a
## float nobody carries is a raft unless pinned.
func _item_style(id: String) -> String:
	var pin := PieceStyles.pinned_style("carried_item", id, _descriptor())
	if not pin.is_empty(): return pin
	return _piece_style("carried_item", id) if CarriedItems.carriable(CarriedItems.item(chapter_definition, id)) else "raft"

## Item spot id -> the dotted outline of the item it wants (socket.gd outline),
## shown only while nothing rests there.
## The stage's throws, each with where it lands (terrain space, m).
var _throw_targets: Dictionary = {}
var _spot_outlines: Dictionary = {}
## The spots with a solid holder (a winch, a nest), by id.
var _solid_spots: Dictionary = {}

## Each item where the snapshot has it: held over its holder's head the way a
## seed or a lens is, resting at its place, or bobbing on the water; the
## current's legs lit by their wheels. A pip that lets an item go throws it
## (into its arc) or settles its head, as it does for the seed and the lens.
func _present_items(state: Dictionary, immediate: bool = false) -> void:
	if _item_pieces.is_empty(): return
	var items: Dictionary = state.get("mechanisms", {}).get("items", {})
	# First the current, so an item resting in a hoist's bucket rides it.
	if _current_piece != null: _current_piece.present(state, immediate)
	for id: String in _item_pieces:
		var item_state: Dictionary = items.get(id, {})
		_item_decks.erase(id)
		if immediate or not str(item_state.get("holder", "")).is_empty(): _settling.erase(id)
		_lying.erase(id)
		_racked.erase(id)
		if item_state.is_empty(): continue
		var piece: RefCounted = _item_pieces[id]
		# Away (carried_items.gd): not in the level, so nothing shows.
		piece.root.visible = not CarriedItems.is_away(item_state) and not _in_wrap.has(id)
		if CarriedItems.is_away(item_state): continue
		var holder := str(item_state.holder)
		if not CarriedItems.in_flight(item_state): _sinking.erase(id)
		piece.reduced_motion = reduced_motion
		# In a hoist's bucket or on a current's raft: riding with it.
		if _current_piece != null: _current_piece.reduced_motion = reduced_motion
		var seat: Variant = _current_piece.carry(id, str(item_state.spot) if holder.is_empty() else "", immediate) if _current_piece != null else null
		if not holder.is_empty() and actors.has(holder): piece.carry(actors[holder], immediate)
		else:
			var flying := CarriedItems.in_flight(item_state)
			if not immediate and is_instance_valid(piece.holder):
				if flying: piece.holder.play_throw()
				else: piece.holder.play_carry_release()
			var drawn: Vector3 = piece._place
			piece.lies = 0.0 if str(item_state.spot).is_empty() else SocketKit.rest_turn(_piece_style("item_spot", str(item_state.spot)))
			piece.rest(_thrown_point(id, item_state) if flying else _item_point(item_state), terrain, str(item_state.surface_id).is_empty() and not flying and not seat is Vector3, flying, immediate)
			if new_pieces != null and not new_pieces.ride(str(item_state.surface_id)).is_empty():
				_item_decks[id] = [_item_point(item_state), str(item_state.surface_id)]
				if not immediate and _in_air.has(id): _settling[id] = [drawn, SETTLE]
		if CarriedItems.in_flight(item_state): _in_air[id] = true
		else: _in_air.erase(id)
		if seat is Vector3: piece.place(seat)
		_fade_item(id)
		# Resting in a solid spot (a winch, a nest) it sits fitted; anywhere else as it lies.
		var rack: Variant = _item_rack(str(item_state.spot)) if holder.is_empty() else null
		if rack is Transform3D:
			_racked[id] = str(item_state.spot)
			piece.stand(rack)
		piece.fit(holder.is_empty() and (_solid_spots.has(str(item_state.spot)) or _racked.has(id)))
		if holder.is_empty() and not _racked.has(id) and not _solid_spots.has(str(item_state.spot)) and not str(item_state.surface_id).is_empty() and not CarriedItems.in_flight(item_state) and not _item_decks.has(id) and not seat is Vector3 and piece.root.visible and _pad_top(_item_point(item_state)) <= 0.0: _lying[id] = true
	show_wrapped()
	for spot_id: String in _spot_outlines: _spot_outlines[spot_id].visible = not _filled(spot_id, items)
	_ride_items()

## An item that lies on a floor is gone round too, so nobody stands on it: not one in a solid spot, on a pad or on something that rides.
func _posts() -> Array:
	return super() + _lying.keys().map(func(id: String) -> Array: return [_item_pieces[id].root.position, _item_pieces[id].reach()])

func _reseat(state: Dictionary, immediate: bool = true) -> void:
	super._reseat(state, immediate)
	show_wrapped()

## The items inside something a character holds are not drawn by themselves; one that comes out is there again.
func show_wrapped() -> void:
	for id: String in _item_pieces:
		if _wrapped(id) == _in_wrap.has(id): continue
		if not _in_wrap.erase(id): _in_wrap[id] = true
		_item_pieces[id].root.visible = not _in_wrap.has(id)

func _wrapped(id: String) -> bool:
	return _lost_items.has(id) or _held_items.has(id) or super._wrapped(id)

## Item `id` is drawn by something else for a moment (kit/yoyo_pull.gd), or by the level again.
func hold_item(id: String, on: bool) -> void:
	if not _item_pieces.has(id): return
	if on: _held_items[id] = true
	else: _held_items.erase(id)
	show_wrapped()

## Item `id` went for good in a scene (ending_player.gd): it does not lie there again until a stage is played.
func lose_item(id: String) -> void:
	if not _item_pieces.has(id): return
	_lost_items[id] = true
	show_wrapped()

## Whether an item of `items` (the snapshot's) lies in spot `spot_id`.
func _filled(spot_id: String, items: Dictionary) -> bool:
	for id: String in items:
		if str(items[id].holder).is_empty() and str(items[id].spot) == spot_id: return true
	return false

## Item `id` fades into the fog as its raft carries it off for good (the
## current's leg that loses it), and shows whole otherwise.
func _fade_item(id: String) -> void:
	if _current_piece == null: return
	var fade: float = _current_piece.item_fade(id)
	var piece: RefCounted = _item_pieces[id]
	if fade <= 0.0 and not _fogged_items.has(id): return
	if not _fogged_items.has(id): _fogged_items[id] = Fade.new(piece.root)
	(_fogged_items[id] as RefCounted).set_alpha(1.0 - fade)
	if fade >= 1.0: piece.root.visible = false
	elif fade <= 0.0:
		(_fogged_items[id] as RefCounted).restore()
		_fogged_items.erase(id)

## A current set an item drifting this tick (the simulation's "item_drifted:<id>"
## event): the camera follows it (follow_drift). A snap (immediate present)
## follows nothing, and a tick shown again (the wake's re-present) follows once.
## The screen sets who may start it: every flip while a turn is watched (the
## friend's turn played back, a replay), but in a live turn only a tick the
## live spirit itself acted on (drift_own_only, drift_own_tick), so a friend's
## memory flipping beside it never moves the camera.
func _note_drifts(state: Dictionary, immediate: bool) -> void:
	var ids: Array = []
	for event: Variant in state.get("events", []):
		if str(event).begins_with(DRIFT_EVENT): ids.append(str(event).trim_prefix(DRIFT_EVENT))
		elif state.has("rolling") and str(event).begins_with(TURNED_EVENT) and not _pulled_by(str(event).trim_prefix(TURNED_EVENT)).is_empty(): ids.append(_pulled_by(str(event).trim_prefix(TURNED_EVENT)))
	if ids.is_empty():
		_drift_seen_tick = -1
		return
	var tick := int(state.get("tick", -1))
	if immediate or tick == _drift_seen_tick or str(state.get("stage_id", "")) != str(displayed_stage_id): return
	_drift_seen_tick = tick
	if drift_own_only and not drift_own_tick: return
	for id: String in ids:
		if follow_drift(id, DRIFT_FOLLOW if _item_pieces.has(id) else PULL_FOLLOW): return

## The cart's platform that control `id` pulls, or "".
func _pulled_by(id: String) -> String:
	return new_pieces.pulled_by(_hand_controls[id]) if new_pieces != null and _hand_controls.has(id) else ""

## The pulls worked this tick: the rope end goes with the pip, and one that moves nothing goes tight, jolting a cart that
## something holds.
func _tug_pulls(state: Dictionary, immediate: bool) -> void:
	var tick := int(state.get("tick", -1))
	if immediate or not state.has("rolling") or tick == _tugged_tick or state.get("events", []).is_empty(): return
	_tugged_tick = tick
	for event: Variant in state.events:
		var parts := str(event).split(":")
		if parts[0] == TURNED_EVENT.trim_suffix(":") and not _pulled_by(parts[1]).is_empty(): _lever_pieces[parts[1]].tug(false)
		elif parts[0] == "pull_refused" and _lever_pieces.has(parts[2]):
			_lever_pieces[parts[2]].tug(true)
			if parts[3] == "held": new_pieces.knock(_pulled_by(parts[2]), new_pieces.pull_way(_hand_controls[parts[2]]))

## A cart's deck answers too, by its platform's id, so an ending's points can be read from it.
func ending_anchor(anchor_name: String) -> Variant:
	var at: Variant = _deck_point(anchor_name)
	return at if at is Vector3 else super.ending_anchor(anchor_name)

## What a film puts away by name (services/ending_scene.gd "hides") besides the dressing's props: a part of a cart.
func ending_hides(names: Array) -> Array[Node3D]:
	var found: Array[Node3D] = []
	for entry: Dictionary in new_pieces.platforms() if new_pieces != null else []:
		if entry.piece.style == "cart": found.append_array(entry.piece.named_parts(names))
	return found

func _deck_point(platform: String) -> Variant:
	for entry: Dictionary in new_pieces.platforms() if new_pieces != null else []:
		if str(entry.id) == platform and entry.piece.style == "cart": return to_local(terrain.to_global(entry.piece.root.position))
	return null

func _drift_point(id: String) -> Variant:
	var deck: Variant = _deck_point(id)
	if deck is Vector3: return deck
	var piece: RefCounted = _item_pieces.get(id)
	if piece == null or not is_instance_valid(piece.root) or not piece.root.visible or not piece.root.is_inside_tree(): return null
	return to_local(piece.root.global_position)

## The platforms move first, then the items resting on their decks with them.
func _advance_carriers(delta: float) -> void:
	super._advance_carriers(delta)
	_ride_items(delta)
	_light_tillers()

## Each item resting on a platform's stop, as far from its place as the deck
## stands from that stop (the one rider rule, kit/new_pieces.gd ride).
func _ride_items(delta: float = 0.0) -> void:
	for id: String in _item_decks:
		var deck: Array = new_pieces.ride(str(_item_decks[id][1]), _item_decks[id][0] as Vector3)
		if deck.is_empty(): continue
		var at := (_item_decks[id][0] as Vector3) + (deck[1] as Vector3)
		at += new_pieces.tilt(str(_item_decks[id][1]), at)[0] as Vector3
		if _settling.has(id):
			_settling[id][1] = float(_settling[id][1]) - delta
			at = at.lerp(_settling[id][0], clampf(float(_settling[id][1]) / SETTLE, 0.0, 1.0))
			if float(_settling[id][1]) <= 0.0: _settling.erase(id)
		_item_pieces[id].place(at)
