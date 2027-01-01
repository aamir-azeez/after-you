extends "res://presentation/kit/pieces/piece.gd"
## World kit: a stage's goal, in one of its styles (content/dressing/
## prop_styles.gd "goal"; content/dressing/piece_styles.gd picks which). Each
## keeps the goal's exact centre and radius: a low disc under a ring the size
## of the goal, the split plate on it, and the ornament above it.
##
##   "bell": the kit bell (bell.gd) hung between two stone posts under a
##       beam; it rings once as the goal lights.
##   "harbour_lantern": a tall harbour lantern on a mole stone well north of
##       the standing point, so a spirit lighting it never hides its head
##       from the follow camera.
##   "crest": a low lit garden crest, a round lamp at the plate's back edge;
##       nothing tall stands where the completion garden grows round it.
##   "window": an openable window in a timber frame north of the ring
##       (presentation/house_window.gd); lit, its shutters swing open.
##   "walled_window": the window set in a short plaster wall, so it never
##       stands free inside a room.
##   a space set's kind (content/space/sets.gd "goal"): that model behind the plate, which gives a happy squash as the goal lights.
##   "planter": the garden planter a seed is planted in (kit/pieces/socket.gd
##       planter()), its soil wide enough for the plate; the soil glows as
##       the goal lights.
##
##   a noise (goal_styles.gd rows with "cue": bike_horn, trampoline,
##       boat_hooter, wheelbarrow, stack_of_pans, hand_pump, loo): its thing behind the plate, or turned round to a side of it
##       (a trampoline's is the plate itself). One pip stepping on gets a small move; one pip waiting
##       on its half, with nothing else missing, a ready pose; both, the big
##       move, as the pips come down on it: the goal lighting sends them (_send), drawn only, by an action they have
##       (services/talk_actions.gd). footing() stays the disc's.
##
## Every style stands one plate on its base: a squircle (kit/squircle.gd, a soft
## rounded square) split down its middle into two pads, the first pip's west
## half and the second's east, each its own board in its pip's colour whose
## outer edge follows the curve and whose inner edge meets the other at the
## centre line, with its own outline of the same shape: the goal needs both
## pips. The base is one slightly larger squircle slab under both (a planter
## keeps its round pot) and the ring that lights with the goal follows its
## edge. A half's hit test (PadKit.covers) is its drawn shape. A goal of
## GROWN_FROM or more has each half a regular pad board (kit/pieces/pad.gd
## board_half); smaller, older ones keep the square plate of 1.6 x the radius.
## A half presses down and glows while its own pip stands over it
## (present_pips), live or a memory, the board rule every pad keeps. The goal
## lights, and a
## bell rings, only once the stage is done with both there (lit()), never as
## one pip arrives. Anything else the goal waits for (an item carried, a
## lantern lit) shows as a big token on a sign over the goal's stand, facing
## the camera (kit/goal_needs.gd, add_needs; NEED_SIGNS says where). While a
## pip stands on the plate and the goal is not lit, whatever is still missing
## (the empty half, an unmet token) blinks red with the closing warning's beat
## (present_missing); an unmet token stays plain otherwise.
##
## The handles the world lights (light_world present): `bell` (the
## lantern, the lamp or the window pane), `ring`, and `light`, an omni light
## the world brightens, stood in the parent's space beside the goal. A window
## style also keeps `window` for house_window.gd present.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const WindowVisual = preload("res://presentation/house_window.gd")
const Look = preload("res://presentation/kit/look.gd")
const Bell = preload("res://presentation/kit/pieces/bell.gd")
const Models = preload("res://presentation/kit/models.gd")
const PadKit = preload("res://presentation/kit/pieces/pad.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Squircle = preload("res://presentation/kit/squircle.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const Sets = preload("res://content/space/sets.gd")
const GoalPlate = preload("res://core/goal_plate.gd")
const GoalNeeds = preload("res://presentation/kit/goal_needs.gd")
const SocketKit = preload("res://presentation/kit/pieces/socket.gd")
const Way = preload("res://services/ending_way.gd")
const GoalStyles = preload("res://content/dressing/goal_styles.gd")
const Styles = preload("res://content/dressing/prop_styles.gd")
const GoalStep = preload("res://services/goal_step.gd")
const TalkActions = preload("res://services/talk_actions.gd")
const ClosingWarning = preload("res://presentation/kit/closing_warning.gd")
## A goal whose radius is at least this (m) has the grown plate: two regular
## pad boards side by side, the whole squircle inside the goal's counted
## circle. Smaller goals (every level published before) keep the square plate
## of 1.6 x the radius, now a squircle too.
const GROWN_FROM := 0.6
## How far the base slab reaches past the plate's squircle (m), and its
## thickness's top rim colour.
const BASE_RIM := 0.04
## The ring's bar and its height over the base's top (m).
const RING_BAR := 0.025
const RING_HEIGHT := 0.012
## The plate's halves, west then east.
const PAD_SLOTS := ["p0", "p1"]
## Where a pip counts as on its half: this far past its edges, this far above
## or below the goal's floor (m).
const PAD_SLACK := 0.02
const PAD_HEIGHT := 0.3
## How far the disc (a planter's soil) reaches past the plate's corners (m).
const BASE_PAST := 0.005
## The crest's lamp at the plate's back edge: its radius and how far it stands
## over the plate (m).
const CREST_LAMP := 0.075
const CREST_OVER := 0.012
## The planter style's drum: lower than a socket planter's (socket.gd
## PLANTER), so its pads' rims, on the soil, stay low enough to stand in.
const PLANTER_DRUM := GoalStyles.PLANTER_DRUM
## The planter's drum rim round its soil (m).
const PLANTER_RIM := 0.04
## How far a pad stands into the top of its goal's disc (goal_styles.gd
## "disc"), so a pad's rim stays low enough to stand in (kit/prop_rules.gd
## STEP_ON) and a pressed board's top stays above the disc.
const PAD_SINK := 0.02
## The disc under a set's goal, and its model's squash as it lights: how long it lasts (s) and how deep it goes.
const SET_DISC := 0.05
## Where a noise's thing may stand other than behind its plate.
const SIDES := ["right", "left"]
const CHEER := 1.1
const CHEER_DEEP := 0.14
## The bell style's frame, modelled in Blender (tools/blender/models/bell_frame.py).
const FRAME := "res://assets/models/bell_frame.glb"
const BELL_HANGS := Vector3(0, 1.46, -0.12)
## Its pull ropes: how far out each hangs (past the posts) and how high its handle's middle is (over the pips' heads).
const BELL_PULL_REACH := 0.58
const BELL_PULL_LOW := 0.86
## Half the frame's width across its posts (its widest, x).
const BELL_FRAME_HALF := 0.55
## The harbour lantern style's post (tools/blender/models/harbour_more.py).
const HARBOUR := "res://assets/models/harbour_more.glb"
## Of those a post is no wider than this (m).
const POST_MOST := 0.4
## A lit goal's light, before the look's lamp scale (kit/look.gd lamp_energy).
const LIGHT_ENERGY := 1.2
const BELL_LIGHT := Color("ffd9a2")
const SLATE := Color("6b8984")
## The plaster wall's plane, just behind the window's frame.
const WALL_Z := -0.49

var bell: MeshInstance3D
var ring: MeshInstance3D
var light: OmniLight3D
var window: Dictionary = {}
## The bell style's bell (kit/pieces/bell.gd); null for the other styles.
var chime: RefCounted
## The plate's halves by slot (kit/pieces/pad.gd).
var pads: Dictionary = {}
## What else the goal waits for (kit/goal_needs.gd), a token each.
var needs := GoalNeeds.new()
var _radius := 0.0
## What footing() measures against, worked out once: a planter's soil, any other goal's base.
var _foot_radius := 0.0
var _foot_extent := Vector2.ZERO
## A set's model behind the plate.
var _model: Node3D
## What holds a noise's thing, turned to the side of the plate it stands on.
var _thing: Node3D
var _boxes: Array = []
## The style's row (goal_styles.gd), {} for a space set.
var _row: Dictionary = {}
## What moves (a row's "parts"): {part: [[node, its resting transform]]}, and
## each part's moves.
var _parts: Dictionary = {}
var _moves: Dictionary = {}
## The move playing ("big", "one" or "") and how long it has run (s).
var _playing := ""
var _at := 0.0
## The pips it sent and what each does: [[pip, action]].
var _sent: Array = []
## Whether one pip waits on the goal (the ready pose), and for how long (s).
var _ready_pose := false
var _waited := 0.0
var _still := false
## Whether the style has a ready pose, where its stage's goal is (goal_step.gd
## spot(), {} for a style without a move for one pip) and who stood on it.
var _has_ready := false
var _spot: Dictionary = {}
var _step: Dictionary = {}
## Whether the goal shows lit (set_lit).
var _lit := false
## Whether the plate shows something missing (present_missing).
var _missing := false
## The whole plate's half extents: nobody past them is on either half.
var _plate := Vector2.INF

## A goal in `style` at `at` (parent space, on its floor) under `parent`,
## `radius_m` across. `side`: where a noise's thing stands, "right" or "left" of the plate, else behind it.
static func build(goal_style: String, at: Vector3, radius_m: float, parent: Node3D, side: String = "") -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/goal.gd").new()
	piece._make(goal_style if GoalStyles.ROWS.has(goal_style) or Sets.fits("goal", goal_style) else Styles.DEFAULT_PICKS.goal, at, radius_m, parent, side)
	return piece

## The top of the disc under `goal_style`'s plate (m).
static func disc_top(goal_style: String) -> float:
	return float(GoalStyles.ROWS.get(goal_style, {}).get("disc", SET_DISC))

## How far a spirit whose feet are at `point` (global) is lifted to stand on
## the goal's disc, past its pads (which stand higher, pad.gd footing).
func footing(point: Vector3) -> float:
	if not root.is_visible_in_tree(): return 0.0
	var local := root.global_transform.affine_inverse() * point
	var height := disc_top(style)
	if local.y < height - PadKit.FOOTING_UNDER or local.y >= height: return 0.0
	var offset := Vector2(local.x, local.z)
	if style == "planter":
		if offset.length() > _foot_radius: return 0.0
	elif not Squircle.inside(offset, _foot_extent): return 0.0
	return maxf((root.global_transform * Vector3(local.x, height, local.z)).y - point.y, 0.0)

## Lights the goal once the stage's objective is done (the snapshot's
## objective_done), or puts it out: its ring and ornament glow and its light
## comes up; a window glows gold and swings its shutters open; a bell rings
## once as it lights, unless immediate (a seek, a retry, reduced motion); so
## does a noise, and `pips` ({slot: spirit_visual.gd}) set it off. Put out or
## placed mid-move, it stops, and so do they.
func set_lit(on: bool, immediate: bool = false, pips: Dictionary = {}) -> void:
	if on and not _lit and not immediate:
		_play("big")
		_send(pips)
	elif not _playing.is_empty() and (immediate or (not on and _playing == "big")): _stop()
	_lit = on
	Parts.glow(ring, Parts.LIGHT, 1.0 if on else 0.0)
	if window.is_empty(): Parts.glow(bell, Parts.LIGHT, 0.65 if on else 0.0)
	else: WindowVisual.present(window, on, Parts.GOLD)
	light.light_energy = Look.lamp_energy(LIGHT_ENERGY) if on else 0.0
	bell.set_meta("lit", on)
	if chime != null: chime.set_rung(on, immediate)

## The two pips go at the thing (a row's "pips"), each to its own spot.
func _send(pips: Dictionary) -> void:
	for slot: String in _row.get("pips", {}):
		var pip: Node3D = pips.get(slot)
		if pip == null: continue
		var does: Dictionary = _row.pips[slot]
		var act := TalkActions.row(TalkActions.PIP, does.do)
		_sent.append([pip, act])
		pip.do_action(act, _thing.global_transform * (does.at as Vector3) if does.has("at") else Vector3.INF, Callable(), false)
		pip.facing_target = _thing.rotation.y + (PI if does.get("faces", false) else 0.0)

## The move over at once, and what the pips were sent to do.
func _stop() -> void:
	for each: Array in _sent:
		if is_instance_valid(each[0]): each[0].stop_action(each[1])
	_sent.clear()
	_rest()
	if _ready_pose: _pose_ready()

## When the pips come down on it, seconds after it lights: what the big move waits for.
static func lands(row: Dictionary) -> float:
	for does: Dictionary in row.get("pips", {}).values(): return float(TalkActions.row(TalkActions.PIP, does.do).hit[0])
	return 0.0

## The rects of what stands up from its floor, in the parent's space.
func stands() -> Array:
	return _stands().map(func(rect: Rect2) -> Rect2: return Rect2(rect.position + Vector2(root.position.x, root.position.z), rect.size))

## The same in the goal's own space, turned with the thing.
func _stands() -> Array:
	return _row.get("stands", []) if _thing == null else _boxes

## Its posts, for whoever walks by (kit/goes_round.gd), in the parent's space: [[where, how far it reaches, the way to the half
## beside it]], never so far that a pip between two of them is moved; a noise's thing whole, as an oval, never so far that a pip on
## the plate is.
func posts() -> Array:
	var found: Array = []
	var plate := plate_extent(_radius, style)
	for rect: Rect2 in _stands():
		if _thing != null:
			var middle := rect.get_center()
			var room := rect.size * 0.5 + Vector2.ONE * Way.PIP
			if absf(middle.y) > plate.y: room.y = minf(room.y, absf(middle.y) - plate.y - 0.01)
			else: room.x = minf(room.x, absf(middle.x) - plate.x - 0.01)
			var least := minf(room.x, room.y)
			found.append([root.position + Vector3(middle.x, 0, middle.y), least - Way.PIP, Vector2.ZERO, Vector2.ZERO, room / least])
			continue
		if maxf(rect.size.x, rect.size.y) > POST_MOST: continue
		var post := rect.get_center()
		var reach := minf(rect.size.x, rect.size.y) * 0.5
		if absf(post.x) > 0.01: reach = minf(reach, absf(post.x) - Way.PIP - 0.01)
		var half: Vector3 = pads["p0" if post.x < 0.0 else "p1"].at
		found.append([root.position + Vector3(post.x, 0, post.y), reach, Vector2(half.x, half.z) - post])
	return found

## Whether a goal shows lit in `state`: its stage done (objective_done) and
## over (complete), so it lights and rings once, with both pips there.
static func lit(state: Dictionary) -> bool:
	return bool(state.get("objective_done", false)) and bool(state.get("complete", state.get("objective_done", false)))

## Half the plate's depth under a goal in `goal_style`, `radius_m` across (m):
## the legacy plate is square, 0.8 x the radius (a pad board the goal's size,
## kit/pieces/pad.gd board_half; a planter's stays on its soil, inside its
## drum); a grown plate (GROWN_FROM) is a regular pad board deep.
static func plate_half(radius_m: float, goal_style: String = "") -> float:
	return plate_extent(radius_m, goal_style).y

## The plate's whole squircle, half extents (x across both halves, z deep; m).
static func plate_extent(radius_m: float, goal_style: String = "") -> Vector2:
	if radius_m >= GROWN_FROM:
		# Two regular plates side by side, as big as the goal's circle allows: whole
		# centimetres from the radius alone (core/goal_plate.gd), the area a plate
		# goal counts a pip on, a planter's soil and drum growing round it.
		return Vector2(GoalPlate.half_cm(roundi(radius_m * 100.0))) / 100.0
	var room := radius_m - (PLANTER_RIM + BASE_PAST if goal_style == "planter" else 0.0)
	var half := PadKit.board_half(radius_m)
	if goal_style == "planter": half = minf(half, room / sqrt(2.0))
	return Vector2(half, half)

## How far from its centre a squircle of half extents `half` reaches (m).
static func _reach(half: Vector2) -> float:
	var reach := 0.0
	for point: Vector2 in Squircle.outline(half): reach = maxf(reach, point.length())
	return reach

## Half `slot`'s centre from the goal's centre (m, on the floor), for a goal
## `radius_m` across: the first pip's west, the second's east.
static func pad_offset(slot: String, radius_m: float, goal_style: String = "") -> Vector3:
	return Vector3((-1.0 if slot == "p0" else 1.0) * plate_extent(radius_m, goal_style).x * 0.5, 0, 0)

## Each half's bounding half extents (x, z; m).
static func pad_half(radius_m: float, goal_style: String = "") -> Vector2:
	var plate := plate_extent(radius_m, goal_style)
	return Vector2(plate.x * 0.5, plate.y)

## The base slab's squircle: past the plate by BASE_RIM (a planter has its
## round soil and drum instead).
static func base_extent(radius_m: float, goal_style: String = "") -> Vector2:
	return plate_extent(radius_m, goal_style) + Vector2.ONE * BASE_RIM

## The radius of the goal's base, a planter's soil: the base squircle's reach.
static func base_radius(radius_m: float, goal_style: String = "") -> float:
	if goal_style == "planter": return radius_m if radius_m >= GROWN_FROM else radius_m - PLANTER_RIM
	return maxf(radius_m, _reach(base_extent(radius_m, goal_style)))

## How far the goal's base reaches on its floor (m): its base, a planter's
## drum round its soil.
static func outer_radius(goal_style: String, radius_m: float) -> float:
	if goal_style == "planter": return radius_m + PLANTER_RIM if radius_m >= GROWN_FROM else radius_m
	return base_radius(radius_m)

## Whether a snapshot player (cm) stands over the half `pad` of this goal.
func _over(pad: RefCounted, player: Variant) -> bool:
	if not _near(player): return false
	var at := Vector3(float(player.get("x", 0)), float(player.get("height", 0)), float(player.get("z", 0))) / 100.0
	return PadKit.covers(root.position + Vector3(pad.at.x, 0, pad.at.z), pad.radius, pad.half_size, at, PAD_SLACK, PAD_HEIGHT, pad.shape)

## Whether a snapshot player stands over the plate's box at all: most ticks nobody does.
func _near(player: Variant) -> bool:
	if not player is Dictionary: return false
	if absf(float(player.get("x", 0)) / 100.0 - root.position.x) > _plate.x + PAD_SLACK * 2.0: return false
	return absf(float(player.get("z", 0)) / 100.0 - root.position.z) <= _plate.y + PAD_SLACK * 2.0

## Presses each half its own pip stands over in `players` (the snapshot's,
## cm, in the parent's space), and lights its outline.
func present_pips(players: Dictionary, immediate: bool = false) -> void:
	for slot: String in pads:
		var pad: RefCounted = pads[slot]
		var on := _over(pad, players.get(slot))
		if on == pad.held() and not immediate: continue
		pad.set_held(on, immediate)
		if not _missing: Parts.glow(pad.rim, Parts.LIGHT, 1.0 if on else 0.0)

## Each snapshot: the halves (present_pips), the need tokens, and what is
## still missing (present_missing). set_lit goes first.
func present(state: Dictionary, immediate: bool, reduced: bool) -> void:
	present_pips(state.get("players", {}), immediate)
	needs.present(state)
	present_missing(state, reduced, immediate)
	_present_step(state, immediate)
	if _has_ready: _present_ready(reduced)

## The small move as a pip steps onto its half. A placement (a seek, a retry)
## only remembers who stands there.
func _present_step(state: Dictionary, immediate: bool) -> void:
	if _spot.is_empty(): return
	if immediate: _step.clear()
	if not GoalStep.stepped(_spot, _step, state).is_empty() and not _lit: _play("one")

## How hard the missing red glows while lit, dim and steady (Reduce motion).
const MISSING_LIT := 1.6
const MISSING_DIM := 0.5
const MISSING_STEADY := 1.1

## While a pip stands on the plate and the goal is not lit, what is still
## missing blinks Parts.MISSING with the closing warning's beat on the
## snapshot's tick (kit/closing_warning.gd; steady under Reduce motion): a
## half its pip is not on, and each need's token not met. Off at once when
## that part is done or nobody is on the plate. From the snapshot alone, so
## live play, a memory and the friend's screen blink alike.
func present_missing(state: Dictionary, reduced: bool, immediate: bool = false) -> void:
	var players: Dictionary = state.get("players", {})
	var anyone := false
	for slot: String in players:
		if not _near(players[slot]): continue
		for pad: RefCounted in pads.values(): anyone = anyone or _over(pad, players[slot])
	var was := _missing
	_missing = anyone and not _lit
	# Nothing blinks or stops blinking: present_pips and the needs show the rest.
	if not _missing and not was and not immediate: return
	var beat := int(state.get("tick", 0)) % (ClosingWarning.BLINK * 2) < ClosingWarning.BLINK
	var energy := MISSING_STEADY if reduced else (MISSING_LIT if beat else MISSING_DIM)
	for pad: RefCounted in pads.values():
		if _missing and not pad.held(): Parts.glow(pad.rim, Parts.MISSING, energy)
		else: Parts.glow(pad.rim, Parts.LIGHT, 1.0 if pad.held() else 0.0)
	for need: Dictionary in needs.needs:
		if _missing and not bool(need.met): Parts.glow(need.disc, Parts.MISSING, energy)
		else: Parts.glow(need.disc, Parts.LIGHT, 1.0 if bool(need.met) else 0.0)

## Whether the plate shows something missing.
func missing() -> bool:
	return _missing

## Puts a token for each need of `stage`'s goal (kit/goal_needs.gd);
## `item_style` (Callable(id) -> String) names a carried item's style,
## `piece_style` (Callable(slot, id) -> String) the style of a lever, selector
## or pad a need waits on, which its token shows a copy of.
func add_needs(stage: Dictionary, item_style: Callable, piece_style: Callable = Callable()) -> void:
	var own: Dictionary = Sets.row(style).get("goal", {})
	var sign: Dictionary = {"at": _thing.transform * (_row.sign as Vector3) if _thing != null else _row.sign, "post": _row.post} if own.is_empty() else {"at": Vector3(0, float(own.sign), -float(own.get("sign_back", own.back))), "post": false}
	needs.build(stage, root, sign.at, sign.post, item_style, piece_style)
	if _moves.values().any(func(part: Dictionary) -> bool: return part.has("one")): _spot = GoalStep.spot(stage)

## The plate's top over the goal's floor while free (m).
func _plate_top() -> float:
	return disc_top(style) - PAD_SINK + PadKit.BOARD_TOP

## Each half as the world's pad_spots() lists it: {id ("goal:<slot>"), at
## (the parent's space), radius, half (its half extents), held}.
func pad_spots() -> Array:
	var spots: Array = []
	for slot: String in pads:
		var pad: RefCounted = pads[slot]
		spots.append({"id": "goal:" + slot, "at": root.position + Vector3(pad.at.x, 0, pad.at.z), "radius": pad.radius, "half": pad.half_size, "shape": pad.shape, "held": pad.held()})
	return spots

func moving() -> bool:
	if not _playing.is_empty() or (_ready_pose and not _still): return true
	if chime != null and chime.moving(): return true
	for pad: RefCounted in pads.values():
		if pad.moving(): return true
	return false

func advance(delta: float) -> void:
	if not _playing.is_empty():
		# On the pips' clock, which a fast-forward leaves alone (spirit_visual.gd pace).
		_at += delta / (float(_sent[0][0].pace) if _playing == "big" and not _sent.is_empty() and is_instance_valid(_sent[0][0]) else 1.0)
		_pose_move()
	elif _ready_pose and not _still:
		_waited += delta
		_pose_ready()
	if chime != null: chime.advance(delta)
	for pad: RefCounted in pads.values():
		if pad.moving(): pad.advance(delta)

func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = [bell, ring]
	for shutter: Node3D in window.get("shutters", []): parts.append(shutter)
	if chime != null: parts.append_array(chime.moving_parts())
	for found: Array in _parts.values():
		for each: Array in found: parts.append(each[0])
	for pad: RefCounted in pads.values(): parts.append_array(pad.moving_parts())
	parts.append_array(needs.moving_parts())
	return parts

## How far from its centre a goal in `goal_style`, `radius_m` across, is drawn
## on its floor (metres): its disc past the plate's corners, a planter's drum;
## the bell's frame is wider than most. The need sign hangs overhead, above
## walkable height, so it adds nothing.
static func drawn_radius(goal_style: String, radius_m: float) -> float:
	var drawn := outer_radius(goal_style, radius_m)
	return maxf(drawn, BELL_FRAME_HALF) if goal_style == "bell" else drawn

func _make(goal_style: String, at: Vector3, radius_m: float, parent: Node3D, side: String) -> void:
	style = goal_style
	_row = GoalStyles.ROWS.get(goal_style, {})
	_moves = _row.get("parts", {})
	_has_ready = _moves.values().any(func(part: Dictionary) -> bool: return part.has("ready"))
	_radius = radius_m
	_foot_radius = base_radius(radius_m, goal_style)
	_foot_extent = base_extent(radius_m, goal_style)
	_root(str(_row.get("name", "SetGoal")), at, parent)
	anchor = root
	root.add_to_group(PadKit.FOOTING_GROUP)
	root.set_meta(PadKit.FOOTING_META, self)
	match goal_style:
		"harbour_lantern": _make_lantern(radius_m)
		"crest": _make_crest(radius_m)
		"window", "walled_window": _make_window(radius_m)
		"planter": _make_planter(radius_m)
		"bell": _make_bell(radius_m)
		_:
			if _row.is_empty(): _make_set(radius_m)
			else: _make_noise(radius_m, side)
	parent.add_child(light)
	for slot: String in PAD_SLOTS:
		var whole := plate_extent(radius_m, goal_style)
		_plate = whole
		pads[slot] = PadKit.build(PadKit.DEFAULT_STYLE, pad_offset(slot, radius_m, goal_style) + Vector3(0, disc_top(goal_style) - PAD_SINK, 0), pad_half(radius_m, goal_style).x, root, {"owner": slot, "id": "goal-" + slot, "shadow": false, "squircle": {"half": whole, "side": -1 if slot == "p0" else 1, "color": _row.get("board", Parts.TIMBER_LIGHT)}})
	if _moves.has("plate"): _part("plate")

## The goal's light, off, at `offset` from the goal in the parent's space.
func _light(color: Color, reach: float, offset: Vector3) -> void:
	light = OmniLight3D.new()
	light.light_color = color
	light.light_energy = 0.0
	light.omni_range = reach
	light.position = root.position + offset

## The goal's one base: a squircle slab (kit/squircle.gd) a rim past the plate,
## `height` tall, so the plate, its base and the stand read as one piece.
func _base(radius_m: float, height: float, color: Color) -> void:
	var slab := Primitives.mesh_node(Squircle.slab(base_extent(radius_m, style), height), Primitives.shared_material(color), Vector3.ZERO, root)
	slab.name = "GoalBase"

## The goal's ring, lit with it: a squircle frame on the base's rim, `height`
## over the floor (a planter keeps its round ring on its drum).
func _ring(radius_m: float, color: Color, height: float) -> MeshInstance3D:
	var edge := base_extent(radius_m, style) - Vector2.ONE * (BASE_RIM * 0.25)
	var frame := Primitives.mesh_node(Squircle.frame(edge, RING_BAR, RING_HEIGHT), Primitives.shared_material(color), Vector3(0, height - RING_HEIGHT * 0.5, 0), root)
	frame.name = "GoalRing"
	return frame

## The step, beam and posts of a bell (assets/models/bell_frame.glb), the right post the left one turned round.
static func bell_frame(parent: Node3D) -> void:
	Models.still(FRAME, "bell_frame", {"step": Color("697b8e"), "beam": Color("8b6a4c"), "trim": Color("c96f55")}, parent)
	var post_colors := {"stone": Parts.STONE, "post": Color("a17d60"), "beam": Parts.ROPE_PALE}
	var left := Models.still(FRAME, "bell_post", post_colors, parent)
	Models.still(FRAME, "bell_post", post_colors, parent).transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-left.position.x, 0, left.position.z))

## The bell in it, hung at `at`: BELL_HANGS in the frame's own space is between the posts, under the beam, clear of a pip
## standing on the ring.
static func hang_bell(parent: Node3D, at: Vector3) -> RefCounted:
	return Bell.build(parent, at, Vector2(0.62, 0.42))

func _make_bell(radius_m: float) -> void:
	bell_frame(root)
	# The ring stays a kit ring, lit with the goal.
	ring = _ring(radius_m, Color("a2b3c0"), 0.07)
	chime = hang_bell(root, BELL_HANGS)
	chime.add_pulls(root, BELL_HANGS, BELL_PULL_REACH, BELL_PULL_LOW)
	bell = chime.body
	_light(BELL_LIGHT, 4.0, Vector3(0, 1.6, 0))

## The harbour lantern on its post, standing at `base`: returns its lamp.
static func harbour_post(parent: Node3D, base: Vector3) -> MeshInstance3D:
	# The plinth, pole, frame and roof (assets/models/harbour_more.glb); the panes
	# and the lit lantern stay kit parts.
	Models.still(HARBOUR, "harbour_lantern", {"stone": Parts.STONE, "pole": Parts.TIMBER.darkened(0.2), "frame": Parts.TIMBER.darkened(0.25), "brass": Parts.BRASS}, parent).position = base
	var head := base + Vector3(0, 1.78, 0)
	for side: Vector3 in [Vector3(0, 0, 0.16), Vector3(0, 0, -0.16), Vector3(0.16, 0, 0), Vector3(-0.16, 0, 0)]:
		var pane := Parts.box(Vector3(0.012 if side.x != 0.0 else 0.30, 0.40, 0.012 if side.z != 0.0 else 0.30), Color(1.0, 0.92, 0.72, 0.42), head + side, parent)
		pane.name = "LanternPane"
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp := Parts.sphere(0.10, Color("e6c98a"), head, parent)
	lamp.name = "HarbourLantern"
	return lamp

func _make_lantern(radius_m: float) -> void:
	_base(radius_m, 0.05, SLATE)
	ring = _ring(radius_m, Parts.CREAM, 0.06)
	var base := Vector3(0, 0, -0.85)
	bell = harbour_post(root, base)
	var head := bell.position
	_light(Parts.LIGHT, 4.5, head + Vector3(0, 0, 0.2))

## Low enough to stay clear of the completion bed's discs around it; a round
## lamp, since a gold diamond would read as the first spirit's mark, standing
## on the disc through the plate's seam at its back edge, just over the plate.
func _make_crest(radius_m: float) -> void:
	_base(radius_m, 0.044, SLATE)
	ring = _ring(radius_m, Parts.CREAM, 0.06)
	var lamp := PadKit.BOARD_TOP + CREST_OVER - PAD_SINK
	bell = Parts.cylinder(CREST_LAMP, lamp, Parts.LIGHT, Vector3(0, disc_top("crest") + lamp * 0.5, -plate_half(radius_m)), root)
	_light(Parts.GOLD, 4.0, Vector3(0, 0.8, 0))

## A space set's model behind the plate; what lights is the ring, so the model needs no lamp in it.
func _make_set(radius_m: float) -> void:
	_base(radius_m, SET_DISC, SLATE)
	ring = _ring(radius_m, Parts.CREAM, 0.06)
	bell = ring
	var back := float(Sets.row(style).goal.back)
	_model = Node3D.new()
	_model.name = "SetGoalModel"
	_model.position = Vector3(0, 0, -back)
	root.add_child(_model)
	SpaceSet.build(_model, {"kind": style}, 1.0, true)
	_parts = {"set": [[_model, _model.transform]]}
	_moves = {"set": {"big": ["squash", CHEER_DEEP, CHEER]}}
	_light(Parts.GOLD, 4.0, Vector3(0, 1.0, -back * 0.5))

func _make_window(radius_m: float) -> void:
	_base(radius_m, 0.045, Color("748e87"))
	ring = _ring(radius_m, Parts.CREAM, 0.06)
	window = WindowVisual.build(root, Vector3(0, 0, -0.44), 0.80, Parts.HOME_FRAME, Parts.GLASS, Parts.CREAM)
	bell = window.pane
	bell.name = "SecondWindow"
	for side: int in [-1, 1]: Parts.box(Vector3(0.08, 0.42, 0.08), Parts.HOME_FRAME, Vector3(float(side) * 0.42, 0.21, -0.44), root)
	if style == "walled_window":
		for side: int in [-1, 1]: Parts.box(Vector3(0.46, 1.36, 0.07), Parts.HOME_PLASTER, Vector3(float(side) * 0.68, 0.68, WALL_Z), root)
		# Just under the sill and the posts, never level with either.
		Parts.box(Vector3(0.90, 0.415, 0.07), Parts.HOME_PLASTER, Vector3(0, 0.2075, WALL_Z), root)
		Parts.box(Vector3(0.90, 0.18, 0.07), Parts.HOME_PLASTER, Vector3(0, 1.27, WALL_Z), root)
		Parts.box(Vector3(1.86, 0.07, 0.12), Parts.HOME_FRAME, Vector3(0, 1.39, WALL_Z), root)
	_light(Parts.GOLD, 4.0, Vector3(0, 1.0, -0.20))

## A noise: its thing behind the plate (or at its `side`), the ring what lights.
func _make_noise(radius_m: float, side: String) -> void:
	var top := disc_top(style)
	if not _row.get("bare", false): _base(radius_m, top, SLATE)
	ring = _ring(radius_m, Parts.CREAM, top + 0.01)
	bell = ring
	_thing = Node3D.new()
	_thing.name = "GoalThing"
	_thing.transform = side_of(side, radius_m, style)
	root.add_child(_thing)
	_boxes = _row.get("stands", []).map(func(rect: Rect2) -> Rect2:
		var box := _thing.transform * AABB(Vector3(rect.position.x, 0, rect.position.y), Vector3(rect.size.x, 0, rect.size.y))
		return Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	var model := str(_row.model)
	var made := {}
	# What carries another part comes first.
	var names := Models.parts(model)
	names.sort_custom(func(one: String, two: String) -> bool: return not _moves.get(one, {}).has("on") and _moves.get(two, {}).has("on"))
	for part: String in names:
		if not _moves.has(part):
			Models.still(model, part, _row.colors, _thing)
			continue
		var on: Node3D = made.get(_moves[part].get("on", ""), _thing)
		var node := Models.moving(model, part, _row.colors, on)
		if on != _thing: node.transform = on.transform.affine_inverse() * node.transform
		node.visible = not _moves[part].get("hidden", false)
		made[part] = node
		_parts[part] = [[node, node.transform]]
	# Over the heads of pips that jump up on it.
	_light(Parts.GOLD, 5.0, _thing.transform * Vector3(0, 2.8, -0.3))

## How a noise's thing stands `side` of the plate: turned round it, and out by as much as the plate is wider than deep.
static func side_of(side: String, radius_m: float, goal_style: String) -> Transform3D:
	if side not in SIDES: return Transform3D.IDENTITY
	var plate := plate_extent(radius_m, goal_style)
	var way := -1.0 if side == "left" else 1.0
	return Transform3D(Basis(Vector3.UP, -PI * 0.5 * way), Vector3(way * (plate.x - plate.y), 0, 0))

## Starts the big move or one pip's, where the style has one. The big one waits until the pips come down on it.
func _play(move: String) -> void:
	if not _moves.values().any(func(part: Dictionary) -> bool: return part.has(move)): return
	if _playing == "big" and move != "big": return
	_rest()
	_playing = move
	_at = -lands(_row) if move == "big" else 0.0

## Whether it shows lit (set_lit).
func is_lit() -> bool:
	return _lit

## Every part back where it was built.
func _rest() -> void:
	_playing = ""
	for name: String in _moves: _settle(name)

func _settle(name: String) -> void:
	for each: Array in _part(name):
		(each[0] as Node3D).transform = each[1]
		if _moves[name].get("hidden", false): (each[0] as Node3D).visible = false

## What part `name` moves: the plate is the two pads (their own press moves a
## child of theirs).
func _part(name: String) -> Array:
	if name == "plate" and not _parts.has(name) and not pads.is_empty():
		_parts[name] = pads.values().map(func(pad: RefCounted) -> Array: return [pad.root, pad.root.transform])
	return _parts.get(name, [])

## The ready pose shows while a pip stands on its half, the goal is not lit and
## nothing else is missing.
func _present_ready(reduced: bool) -> void:
	var waiting := false
	if not _lit:
		for slot: String in pads:
			if pads[slot].held(): waiting = true
		if waiting:
			for need: Dictionary in needs.needs:
				if not need.met: waiting = false
	if waiting == _ready_pose and reduced == _still: return
	_ready_pose = waiting
	_still = reduced
	_waited = 0.0
	if not _playing.is_empty(): return
	_rest()
	if _ready_pose: _pose_ready()

func _pose_move() -> void:
	if _at < 0.0:
		if _ready_pose: _pose_ready()
		return
	var over := true
	for name: String in _moves:
		var move: Array = _moves[name].get(_playing, [])
		if move.is_empty(): continue
		# A part whose move is shorter than the longest ends where it started.
		if _at >= _seconds(move):
			_settle(name)
			continue
		over = false
		for each: Array in _part(name):
			(each[0] as Node3D).transform = _moved(each[1], move, _at, _moves[name].get("axis", Vector3.UP))
			(each[0] as Node3D).visible = true
	if not over: return
	_playing = ""
	_sent.clear()
	if _ready_pose: _pose_ready()

static func _seconds(move: Array) -> float:
	return float(move[1].back()[0]) if str(move[0]) == "keys" else float(move[2])

## A part resting at `rest`, `at` seconds into `move` (goal_styles.gd "parts").
static func _moved(rest: Transform3D, move: Array, at: float, axis: Vector3) -> Transform3D:
	if str(move[0]) == "keys": return _keyed(rest, move[1], at, axis)
	var amount := float(move[1])
	var fade := 1.0 - at / float(move[2])
	match str(move[0]):
		"squash":
			var give := sin(at * 15.0) * exp(-at * 4.5) * amount
			return rest.scaled_local(Vector3(1.0 + give * 0.5, 1.0 - give, 1.0 + give * 0.5))
		"bounce": return rest.translated(Vector3.UP * sin(at * 12.0) * exp(-at * 3.0) * fade * amount)
		"tip": return Transform3D(Basis(move[3], sin(at * 14.0) * fade * amount) * rest.basis, rest.origin)
	return rest

## Between two of `keys`, [[second, {"at", "turn", "roll", "scale"}], ...].
static func _keyed(rest: Transform3D, keys: Array, at: float, axis: Vector3) -> Transform3D:
	for index in range(1, keys.size()):
		if at >= float(keys[index][0]) or at < float(keys[index - 1][0]): continue
		var from: Dictionary = keys[index - 1][1]
		var to: Dictionary = keys[index][1]
		var share := smoothstep(float(keys[index - 1][0]), float(keys[index][0]), at)
		var turn: Vector3 = (from.get("turn", Vector3.ZERO) as Vector3).lerp(to.get("turn", Vector3.ZERO), share) * (PI / 180.0)
		var basis := Basis.from_euler(turn) * Basis(axis, deg_to_rad(lerpf(float(from.get("roll", 0.0)), float(to.get("roll", 0.0)), share)))
		var size: Vector3 = (from.get("scale", Vector3.ONE) as Vector3).lerp(to.get("scale", Vector3.ONE), share)
		return Transform3D(basis * Basis.from_scale(size) * rest.basis, rest.origin + (from.get("at", Vector3.ZERO) as Vector3).lerp(to.get("at", Vector3.ZERO), share))
	return rest

## "lean" tips a part and trembles it; "quiver" trembles it up and down. Still
## (Reduce motion) keeps the lean alone.
func _pose_ready() -> void:
	var tremble := 0.0 if _still else sin(_waited * 21.0)
	for name: String in _moves:
		var pose: Array = _moves[name].get("ready", [])
		if pose.is_empty(): continue
		var amount := float(pose[1])
		for each: Array in _part(name):
			var rest: Transform3D = each[1]
			(each[0] as Node3D).transform = rest.translated(Vector3.UP * amount * (1.0 + tremble)) if str(pose[0]) == "quiver" \
				else Transform3D(Basis(pose[2], amount * (1.0 + tremble * 0.25)) * rest.basis, rest.origin)

## The planter's soil, inside its drum, reaches past the plate's corners
## (plate_half); its ring lies over the drum's rim, where a garden's does.
func _make_planter(radius_m: float) -> void:
	var drum := outer_radius("planter", radius_m)
	bell = SocketKit.planter(root, drum, base_radius(radius_m, "planter"), PLANTER_DRUM)
	ring = Parts.ring(drum, Parts.CREAM, Vector3(0, PLANTER_DRUM + 0.03, 0), root)
	_light(Parts.GOLD, 4.0, Vector3(0, 0.8, 0))
