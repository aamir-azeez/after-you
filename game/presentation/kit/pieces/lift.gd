extends "res://presentation/kit/pieces/piece.gd"
## World kit: a lift, in one of its styles (content/dressing/prop_styles.gd
## "lift"; content/dressing/piece_styles.gd picks which).
##
##   "plain": First Steps' first lift: a pale plate between four guide poles.
##   "rope_tower": a cosy timber lift. A plank cage hangs from a hook block on
##       four corner ropes; one rope runs up to a pulley wheel atop a four-post
##       timber tower, over a second wheel at the tower's back corner and down
##       in one taut line to a hand winch beside the power spot. While
##       the cage rises the wheels and the winch drum turn and the hook rope
##       shortens, so the ride is visibly pulled from the winch. A power spot
##       in the "crank" pad style (kit/pieces/pad.gd) is its own winch: the
##       tower's corner wheel on that spot's side takes a second rope from it.
##   "wheel": a big timber mill wheel standing in the gap between the two
##       floors, facing the camera, with a bucket hung on one of its paddle
##       fins by an arm (assets/models/ride_wheel.glb). The bucket is the deck
##       a pip steps onto at the lower floor; it rises past the wheel's side
##       and the wheel turns with it, the fin lifting the bucket, so the whole
##       circle shows and turns while the pip rides (the wheel's angle is the
##       shown height alone). The wheel's axle is held by a post on the lower
##       floor and the higher floor's wall. The bucket hangs a little tippy
##       from its strap plate (it sways a degree or two, set_sway), and a pip
##       left on it at the top is carried on over: the wheel turns past the top
##       and the bucket tips its east end down (set_tip, PiecesRules
##       WHEEL_TIP_DEGREES, core/journey/simulation.gd _advance_tips). While its
##       drive line still hauls a load the wheel turns on past the top under the
##       waiting bucket, to stand with its next fin at the bucket's arm (turn_on).
##
##   "rock": a small floating rock with a plank deck strapped on, for low gravity: light enough that one rope at its
##       back corner lifts it. The rope hangs from a short post on the higher floor's edge and runs on, over its
##       wheel, to the drum of the "crank" pad that powers it. Nothing stands over the deck or under it, so a pip can jump on and off.
##   "canvas": a bay of a tent (kit/pieces/canvas_bay.gd), up on the tent poles and guy ropes of the pads that lift it.
##   "pop_chair" and the other "pop_" styles: paper that pops up out of a book's page and folds flat again (kit/pieces/pop_up.gd).
##
## The deck (`root`) is the simulation's walking surface; every part of the
## structure stays outside the walkable rectangle, under the deck or high over
## the floor (the winch's line), and the
## cage's rails are low (RAIL) so a rider's face stays in view. Every moving
## part follows the shown height alone (set_height), plus the small bob past
## its stop (OVER, Motion.arrival) its host starts with arrive() as a ride ends.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PopUp = preload("res://presentation/kit/pieces/pop_up.gd")
const STYLES := ["plain", "rope_tower", "wheel", "rock", "canvas"]
## The styles whose own rope runs to the spots that power the lift: a control
## link drawn as a pipe would only repeat it (kit/control_links.gd leaves those
## links out, asked through shows_link).
const SHOWS_LINK := ["rope_tower", "rock", "canvas"]
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const LiftWorks = preload("res://presentation/kit/pieces/lift_works.gd")
const Sets = preload("res://content/space/sets.gd")
const Models = preload("res://presentation/kit/models.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const RIDE := "res://assets/models/ride_wheel.glb"
const RAIL := 0.32
## The rock's model, its share of the deck's width and how deep it hangs, its post's height over the higher floor.
const ROCK_MODEL := "res://assets/models/home_remodel.glb"
const ROCK_COLORS := {"rock": Color("8d86a3"), "rock_dark": Color("6d6787"), "moss": Color("7fa564")}
const ROCK_ACROSS := 2.35
const ROCK_DEEP := 1.5
const ROCK_POST := 1.05
## The deck ring the rope is tied to, over the deck.
const ROCK_RING := 0.16
## The wheel ride's model (assets/models/ride_wheel.glb, metres): the paddle fin's
## middle radius, the bucket's floor size, where its arm's strap plate and the
## post's axle stand, and how far the arm reaches at its shortest (a fin turning past the bucket clears it).
const WHEEL_FIN := float(PiecesRules.WHEEL_RIM_CM) / 100.0
const WHEEL_CABIN := Vector2(1.34, 1.40)
const WHEEL_PLATE := 0.685
## The turn from one of the wheel's eight fins to the next.
const FIN_TURN := TAU / 8.0
const WHEEL_PIN := 0.2
const WHEEL_ARM := 0.2
const WHEEL_ARM_MIN := 0.14
const WHEEL_AXLE := 0.865
## The axle's post: the far wall to it is WHEEL_AXLE, so it stands on the lower floor's lip beyond where pips walk
## (its slim leg to the side of the axle, model ride_wheel.py).
## The axle stands this high over the lower floor (the post's bearing).
const WHEEL_AXLE_UP := 0.8
## The top of the axle post's leg, from the floor point under its bearing (model ride_wheel.py ride_post).
const WHEEL_POST_TOP := Vector3(-0.16, 1.05, 0.0)
## Its letters' plate (kit/pair_tags.gd) hangs on that leg this high over the floor, out past the hub's gear (m).
const WHEEL_LETTER_UP := 0.5
const WHEEL_LETTER_ARM := Vector2(-0.62, 0.0)
## The bucket's sway on its plate: how far it rocks (rad) and how fast (rad/s).
const SWAY := 0.035
const SWAY_RATE := 2.3
## How fast the car shows its tip move (of the whole tip a second), about the
## pace the simulation's ticks give it.
const TIP_RATE := 1.0
## The car stands this far (m) inside its rectangle all round, so its side rails
## and posts never share a plane with the floors' notch edges (they z-fight).
const CAR_INSET := 0.025
## The hook block over the deck, and the tower top over the upper floor (m).
const HOOK_OVER := 1.15
const TOWER_OVER := 1.55
const WHEEL := 0.32
## The tower's top beams (m across), thicker than its posts.
const BEAM := 0.07
const DRUM := 0.13
const ROPE := Parts.ROPE_TAN
## Rope thickness (m): thick enough to read at phone size.
const ROPE_WIDTH := 0.04
## The winch's line up to the tower, the one the eye follows.
const DRIVE_ROPE := 0.06
## The winch's size, and how far from the power spot's centre it stands,
## towards the tower: beside the pip on the spot, on the camera's side of its
## rope, never behind the pip.
## How far past its stop the deck bobs as a ride ends (m): a centimetre, so
## a rider's feet stay on it.
const OVER := 0.012

var _bottom := 0.0
var _top := 1.0
var _rope: Node3D
var _paper: RefCounted
## The canvas style's bay (canvas_bay.gd).
var _bay: RefCounted
## The rope tower's still timber and ropes, under one node (they cast together).
var _tower: Node3D
var _wheels: Array[Node3D] = []
var _drums: Array[Node3D] = []
## The "crank" pads whose drums turn with the ride.
var _cranks: Array[RefCounted] = []
var _parts: Array[Node3D] = []
var _height := 0.0
var _over := 0.0
## The wheel ride's turning wheel and arm, and where they stand (parent space).
var _rim: Node3D
var _arm: Node3D
var _hub := Vector3.ZERO
## How far the wheel has turned on by itself, past the bucket, and is to (radians).
var _on := 0.0
var _on_to := 0.0
## The way the wheel's axle points out of its post's bearing (away from the higher floor's wall).
var _axle_out := Vector3.BACK
var _post_top := Vector3.ZERO
var _plate_x := 0.0
## The bucket hung on its plate (it sways and tips about the pin), how far over
## the top the car has gone (0 to 1, shown and wanted), whether it sways and the
## sway's clock.
var _hang: Node3D
var _tip := 0.0
var _tip_to := 0.0
var _sways := false
var _clock := 0.0
## What a space set's lift is worked by (kit/pieces/lift_works.gd), null without any.
var _works: RefCounted

## A lift in `style` over `rect` (metres, x and z in parent space), riding
## from `bottom` to `top`. `options`: "drive" (Vector3, the power spot a
## rope_tower's winch stands beside), "also" (more such spots, each with its own
## winch: the pan at the top that sends the cage down), "cranks" (the "crank" pads, kit/pieces/
## pad.gd, that power it with their own stand and rope).
static func build(lift_style: String, rect: Rect2, bottom: float, top: float, parent: Node3D, options: Dictionary = {}) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/lift.gd").new()
	piece._make(lift_style if lift_style in STYLES or PopUp.LOOKS.has(lift_style) or Sets.fits("lift", lift_style) else "plain", rect, bottom, top, parent, options)
	return piece

## Whether a lift in `lift_style` draws its own rope to the spots that power it.
static func shows_link(lift_style: String) -> bool:
	return lift_style in SHOWS_LINK or Sets.row(lift_style).get("works", {}).has("line") or Sets.row(lift_style).has("hung")

## Shows the deck at `height` (m, parent space).
func set_height(height: float) -> void:
	if height != _height:
		_stop_arrival()
		_over = 0.0
	_height = height
	_place(height + _over)
	if _works != null: _works.show(height)

## The ride has ended going `direction` (up positive): the deck bobs past its
## stop and settles. 0 ends any bob at once.
func arrive(direction: float) -> void:
	_stop_arrival()
	_over = 0.0
	_arrive(OVER * signf(direction))
	_place(_height)

## The wheel ride's car goes over the top by `progress` (0 to 1 of
## WHEEL_TIP_DEGREES), at once when `immediate`, else eased.
func set_tip(progress: float, immediate: bool) -> void:
	_tip_to = clampf(progress, 0.0, 1.0)
	if immediate or style != "wheel":
		_tip = _tip_to
		_place(_height + _over)

## Whether the wheel ride's bucket rocks on its plate.
func set_sway(on: bool) -> void:
	if on == _sways: return
	_sways = on and style == "wheel"
	if not _sways: _place(_height + _over)

func moving() -> bool:
	return _arriving() or _sways or not is_equal_approx(_tip, _tip_to) or (_works != null and _works.moving())

## A frame of what works it, whether the deck rides or stands.
func work(delta: float) -> void:
	if _works != null: _works.advance(delta)

func advance(delta: float) -> void:
	work(delta)
	_over = _arrival_step(delta)
	if style == "wheel":
		_clock += maxf(delta, 0.0)
		_tip = move_toward(_tip, _tip_to, maxf(delta, 0.0) * TIP_RATE)
	_place(_height + _over)

func _place(height: float) -> void:
	root.position.y = height
	if _paper != null: _paper.stand(height)
	if style == "canvas":
		_bay.place(height)
		return
	if style == "wheel":
		_turn_wheel(height)
		return
	if style == "rock":
		var foot := height + ROCK_RING
		var long := maxf(_rope.position.y - foot, 0.05)
		_rope.scale = Vector3(1, long, 1)
		for wheel: Node3D in _wheels: wheel.rotation.z = -(height - _bottom) / WHEEL
		for crank: RefCounted in _cranks: crank.spin((height - _bottom) / DRUM)
		return
	if style != "rope_tower":
		if _rope != null: _hoist(height)
		return
	var hook := height + HOOK_OVER
	var wheel_y := _top + TOWER_OVER - WHEEL
	var length := maxf(wheel_y - hook, 0.05)
	_rope.position.y = hook + length / 2.0
	_rope.scale = Vector3(1, length, 1)
	var turn := (height - _bottom) / WHEEL
	for wheel: Node3D in _wheels: wheel.rotation.z = -turn
	for drum: Node3D in _drums: drum.rotation.x = (height - _bottom) / DRUM
	for crank: RefCounted in _cranks: crank.spin((height - _bottom) / DRUM)

func moving_parts() -> Array[Node3D]:
	return _parts

## The wheel ride's car hangs from its plate and sways and tips about that pin.
func deck_tilt() -> Array:
	if style != "wheel" or _hang == null or is_zero_approx(_hang.rotation.z): return []
	return [_hang.position, _hang.rotation.z]

func _make(lift_style: String, rect: Rect2, bottom: float, top: float, parent: Node3D, options: Dictionary) -> void:
	style = lift_style
	_bottom = bottom
	_top = top
	var center := Vector3(rect.get_center().x, bottom, rect.get_center().y)
	_root("Lift_" + lift_style, center, parent, false)
	anchor = root
	_parts.append(root)
	if lift_style == "rope_tower": _rope_tower(rect, parent, options)
	elif lift_style == "canvas":
		_bay = LazyScripts.fetch("res://presentation/kit/pieces/canvas_bay.gd").build(rect, bottom, top, root, parent, options.get("pulls", []), int(options.get("tint", 0)))
		_parts.append_array(_bay.moving)
	elif lift_style == "wheel": _wheel_ride(rect, parent, options)
	elif lift_style == "rock": _rock(rect, parent, options)
	elif PopUp.LOOKS.has(lift_style): _paper = PopUp.build(lift_style, rect.size, bottom, top - bottom, root)
	elif Sets.fits("lift", lift_style):
		# A space set's model, its top the deck, stretched over the rect.
		var deck: Array = Sets.row(lift_style).lift
		SpaceSet.build(root, {"kind": lift_style, "whole": true}, 1.0, true)
		root.scale = Vector3((rect.size.x - CAR_INSET * 2.0) / float(deck[0]), 1.0, (rect.size.y - CAR_INSET * 2.0) / float(deck[1]))
		if Sets.row(lift_style).has("works"):
			_works = LiftWorks.new(Sets.row(lift_style).works, Sets.of(lift_style).MODEL, SpaceSet.COLORS.merged(Sets.of(lift_style).COLORS, true), center, top, options.get("lines", []), parent)
			_parts.append_array(_works.moving_parts())
		if Sets.row(lift_style).has("hung"): _hang_set(center, Sets.row(lift_style).hung, parent)
	else: _plain(rect, parent)

## The wheel ride (`options` "toward": the z side, -1 or 1, the higher floor
## lies on). The wheel stands beside the bucket on its west side, in the gap's
## middle; the bucket's arm hooks on a fin at the height the bucket stands.
func _wheel_ride(rect: Rect2, parent: Node3D, options: Dictionary) -> void:
	var toward: float = -1.0 if float(options.get("toward", -1.0)) < 0.0 else 1.0
	var colors := {"wood": Parts.TIMBER_LIGHT, "wood_dark": Parts.TIMBER_DARK, "metal": Parts.IRON}
	var scale := Vector3((rect.size.x - CAR_INSET * 2.0) / WHEEL_CABIN.x, 1.0, (rect.size.y - CAR_INSET * 2.0) / WHEEL_CABIN.y)
	# The bucket hangs on its strap plate: the pivot stands there, the bucket
	# back where it was inside it, so it sways and tips about the pin.
	var pin := Vector3(-WHEEL_PLATE * scale.x, WHEEL_PIN, 0.0)
	_hang = Node3D.new()
	_hang.name = "RideHang"
	_hang.position = pin
	root.add_child(_hang)
	var cabin := Models.moving(RIDE, "ride_cabin", colors, _hang)
	cabin.scale = scale
	cabin.position = -pin
	_plate_x = rect.get_center().x - WHEEL_PLATE * scale.x
	_hub = Vector3(_plate_x - WHEEL_ARM_MIN - WHEEL_FIN, _bottom + WHEEL_AXLE_UP, rect.get_center().y)
	_rim = Models.moving(RIDE, "ride_rim", colors, parent)
	_rim.position = _hub
	_arm = Models.moving(RIDE, "ride_arm", colors, parent)
	ContactShadows.raised(_rim, true)
	ContactShadows.raised(_arm)
	ContactShadows.raised(_hang)
	_parts.append(_rim)
	_parts.append(_arm)
	# The post on the lower floor, the axle running to the higher floor's wall.
	var wall := rect.get_center().y + toward * rect.size.y / 2.0
	var post := Models.still(RIDE, "ride_post", colors, parent, false)
	post.position = Vector3(_hub.x, _bottom, wall - toward * (WHEEL_AXLE - 0.01))
	post.rotation.y = 0.0 if toward < 0.0 else PI
	ContactShadows.raised(post)
	_axle_out = Vector3(0, 0, -toward)
	_post_top = post.transform * WHEEL_POST_TOP
	_turn_wheel(_bottom)

## The wheel ride's hub, for a drive line (kit/drive_line.gd) to bolt its gear on: {"at": the
## wheel's middle on its axle (parent space), "out": the way the axle's free end points, away from
## the far wall, "rest": the wheel's turn at its low stop, "post": the top of its axle post}. Empty for any other style.
func axle_mount() -> Dictionary:
	if style != "wheel" or _rim == null: return {}
	return {"at": _hub, "out": _axle_out, "rest": _turn_at(_bottom), "post": _post_top}

## The post a wheel ride's letters hang on, for kit/pair_tags.gd post() ({} for any other style).
func letter_post(ids: Array, parent: Node3D) -> Dictionary:
	if axle_mount().is_empty(): return {}
	return {"ids": ids, "node": parent, "at": Vector3(_post_top.x, _bottom, _post_top.z), "post": {"top": _post_top.y, "radius": 0.04, "up": WHEEL_LETTER_UP, "arm": WHEEL_LETTER_ARM}}

## The wheel's turn (radians) with the bucket at `height`.
func _turn_at(height: float) -> float:
	return asin(clampf((height + WHEEL_PIN - _hub.y) / WHEEL_FIN, -1.0, 1.0))

## Turns the wheel on by itself for the `left` seconds its load still needs, by as many whole fins as come nearest the pace
## a ride turns it: the bucket waits at its stop, and as the load lands the next fin stands at its arm (every fin is alike).
## With nothing `left` it settles on its nearest fin.
func turn_on(delta: float, left: float) -> void:
	if _rim == null: return
	var pace := (_turn_at(_top) - _turn_at(_bottom)) * float(PiecesRules.LIFT_CM_A_SECOND) / 100.0 / (_top - _bottom)
	if left <= 0.0: _on_to = snappedf(_on, FIN_TURN)
	elif _on == _on_to: _on_to += roundf(pace * left / FIN_TURN) * FIN_TURN
	if _on == _on_to: return
	_on = move_toward(_on, _on_to, delta * pace if left <= 0.0 else (_on_to - _on) * minf(delta / left, 1.0))
	_place(_height + _over)

## How far the wheel has turned (radians): what a drive line's shafts and gears follow.
func rim_turn() -> float:
	return _rim.rotation.z if _rim != null else 0.0

## The wheel at the bucket's `height`: its pin fin at the bucket's arm, the arm
## stretched from the bucket's plate to the fin. Past the top (_tip) the wheel
## turns on, the arm swings up with its fin, and the bucket tips its east end
## down, away from the wheel; held at a stop it rocks a little.
func _turn_wheel(height: float) -> void:
	var pin := height + WHEEL_PIN
	var over := deg_to_rad(float(PiecesRules.WHEEL_TIP_DEGREES)) * _tip
	var turn := _turn_at(height) + over
	_rim.rotation.z = turn + _on
	var plate := Vector3(_plate_x, pin, _hub.z)
	var reach := _hub + Vector3(WHEEL_FIN * cos(turn), WHEEL_FIN * sin(turn), 0.0) - plate
	_arm.position = plate
	_arm.rotation.z = atan2(-reach.y, -reach.x)
	_arm.scale = Vector3(reach.length() / WHEEL_ARM, 1.0, 1.0)
	_hang.rotation.z = (SWAY * sin(_clock * SWAY_RATE) if _sways else 0.0) - over

func _rock(rect: Rect2, parent: Node3D, options: Dictionary) -> void:
	var toward: float = -1.0 if float(options.get("toward", -1.0)) < 0.0 else 1.0
	var width := rect.size.x
	var depth := rect.size.y
	var stone := Models.moving(ROCK_MODEL, "crag_mid", ROCK_COLORS, root, false)
	stone.scale = Vector3(width * ROCK_ACROSS, ROCK_DEEP, depth * ROCK_ACROSS)
	stone.position.y = -0.13
	for beam: float in [-0.32, 0.32]: Parts.box(Vector3(width - 0.1, 0.07, 0.12), Parts.TIMBER_DARK, Vector3(0, -0.075, beam * depth), root)
	var planks := [Color("a98763"), Color("b5936e"), Color("ad8b67"), Color("a17f5c")]
	for i in range(8): Parts.box(Vector3(width / 8.0 - 0.02, 0.045, depth - 0.04), planks[i % planks.size()], Vector3((float(i) + 0.5) * width / 8.0 - width / 2.0, -0.0225, 0), root)
	var side := -1.0
	var powered: Array = options.get("cranks", [])
	if not powered.is_empty() and powered[0].at.x > rect.get_center().x: side = 1.0
	var tie := Vector3(side * (width / 2.0 - 0.09), ROCK_RING, toward * (depth / 2.0 - 0.09))
	Parts.box(Vector3(0.09, ROCK_RING, 0.09), Parts.TIMBER_DARK, Vector3(tie.x, ROCK_RING * 0.5 - 0.02, tie.z), root)
	Parts.ball(0.05, Parts.BRASS, tie, root)
	# The post on the higher floor, its arm out over the ring, the wheel on the arm's end.
	var ring := Vector3(rect.get_center().x + tie.x, _top + ROCK_POST, rect.get_center().y + tie.z)
	var post := Vector3(ring.x + side * 0.30, _top, rect.get_center().y + toward * (depth / 2.0 + 0.16))
	_bar(post - Vector3(0, 0.1, 0), post + Vector3(0, ROCK_POST + 0.16, 0), 0.055, Parts.TIMBER_DARK, parent)
	_bar(post + Vector3(0, ROCK_POST + 0.1, 0), ring + Vector3(0, 0.1, 0), 0.045, Parts.TIMBER, parent)
	_bar(post + Vector3(0, ROCK_POST - 0.28, 0), ring.lerp(post + Vector3(0, ROCK_POST, 0), 0.45) + Vector3(0, 0.08, 0), 0.03, Parts.TIMBER, parent)
	var wheel := _wheel(ring + Vector3(side * WHEEL * 0.5, 0, 0), parent)
	wheel.scale = Vector3.ONE * 0.5
	_wheels.append(wheel)
	_rope = Node3D.new()
	_rope.name = "RockRope"
	parent.add_child(_rope)
	_rope.position = ring
	Parts.cylinder(ROPE_WIDTH * 0.6, 1.0, ROPE, Vector3(0, -0.5, 0), _rope)
	_parts.append(_rope)
	for crank: RefCounted in powered: _crank(crank, wheel.position + Vector3(0, WHEEL * 0.5, 0), parent)
	_parts.append(wheel)

func _plain(rect: Rect2, parent: Node3D) -> void:
	var width := rect.size.x
	var depth := rect.size.y
	Parts.box(Vector3(width, 0.18, depth), Color("b8aa8c"), Vector3(0, -0.09, 0), root)
	Parts.box(Vector3(width - 0.06, 0.018, depth - 0.06), Color("e0d4ac"), Vector3(0, 0.009, 0), root)
	Parts.ring(0.40, Parts.GOLD, Vector3(0, 0.035, 0), root)
	var height := _top - _bottom
	var center := Vector3(rect.get_center().x, _bottom, rect.get_center().y)
	var poles := Node3D.new()
	poles.name = "LiftPoles"
	parent.add_child(poles)
	for side in [-1, 1]:
		for edge in [-1, 1]:
			Parts.cylinder(0.045, height + 0.40, Color("809d91"), center + Vector3(edge * (width / 2.0 - 0.16), height / 2.0, side * (depth / 2.0 + 0.10)), poles)
		# Its faces half a centimetre off the whole centimetres the floors beside the shaft end on.
		Parts.box(Vector3(width, 0.05, 0.05), Parts.CREAM, Vector3(0, 0.33, side * (depth / 2.0 + 0.04)), root)
	ContactShadows.raised(poles)
	ContactShadows.raised(root)

func _rope_tower(rect: Rect2, parent: Node3D, options: Dictionary) -> void:
	var width := rect.size.x
	var depth := rect.size.y
	# The tower's own heights are the parent's (`top_y`, `_bottom`), so its middle is at 0.
	var center := Vector3(rect.get_center().x, 0, rect.get_center().y)
	# The cage: a plank deck on edge beams, low rails on its two closed sides,
	# corner posts, and four ropes up to the hook block.
	Parts.box(Vector3(width, 0.12, depth), Parts.TIMBER_DARK, Vector3(0, -0.07, 0), root)
	var planks := [Color("96795a"), Color("a2866a"), Color("9a7e60"), Color("8f7253")]
	for i in range(7):
		var z := -depth / 2.0 + (float(i) + 0.5) * depth / 7.0
		Parts.box(Vector3(width - 0.08, 0.02, depth / 7.0 - 0.02), planks[i % planks.size()], Vector3(0, 0.0, z), root)
	var hook := Vector3(0, HOOK_OVER, 0)
	for side in [-1, 1]:
		for edge in [-1, 1]:
			var corner := Vector3(edge * (width / 2.0 - 0.06), 0, side * (depth / 2.0 - 0.04))
			Parts.box(Vector3(0.07, RAIL + 0.06, 0.07), Parts.TIMBER, corner + Vector3(0, (RAIL + 0.06) / 2.0, 0), root)
			_bar(corner + Vector3(0, RAIL + 0.06, 0), hook, ROPE_WIDTH * 0.5, ROPE, root)
		Parts.box(Vector3(width - 0.08, 0.05, 0.05), Parts.TIMBER_LIGHT, Vector3(0, RAIL, side * (depth / 2.0 - 0.04)), root)
		Parts.box(Vector3(width - 0.08, 0.04, 0.04), Parts.TIMBER, Vector3(0, RAIL * 0.5, side * (depth / 2.0 - 0.04)), root)
	Parts.box(Vector3(0.16, 0.12, 0.12), Parts.IRON, hook, root)
	Parts.ball(0.035, Parts.BRASS, hook + Vector3(0, 0.08, 0), root)
	ContactShadows.raised(root)
	_tower = Node3D.new()
	_tower.name = "LiftTower"
	parent.add_child(_tower)
	# The tower: four posts outside the deck's closed sides, from below the
	# lower floor to over the upper one, braced, with a top frame.
	var top_y := _top + TOWER_OVER
	var post_z := depth / 2.0 + 0.12
	var post_x := width / 2.0 - 0.10
	for side in [-1, 1]:
		for edge in [-1, 1]:
			var foot := center + Vector3(edge * post_x, _bottom - 1.2, side * post_z)
			_bar(foot, Vector3(foot.x, top_y + 0.06, foot.z), 0.05, Parts.TIMBER, _tower)
		# Top beams are thicker than the posts and sit at different heights
		# from the end beams, so no two faces lie together (they would flicker).
		_bar(center + Vector3(-post_x, top_y, side * post_z), center + Vector3(post_x, top_y, side * post_z), BEAM, Parts.TIMBER_DARK, _tower)
		# A cross brace on each closed side, low enough to stay under the upper floor's edge.
		_bar(center + Vector3(-post_x, _bottom - 1.0, side * post_z), center + Vector3(post_x, _bottom - 0.15, side * post_z), 0.03, Parts.TIMBER_DARK, _tower)
	for edge in [-1, 1]:
		_bar(center + Vector3(edge * post_x, top_y - 0.10, -post_z), center + Vector3(edge * post_x, top_y - 0.10, post_z), BEAM, Parts.TIMBER_DARK, _tower)
	# A small ridge roof high over the head beam, short enough that the wheel
	# under it stays in view from the play camera.
	for side in [-1, 1]:
		var slope := Parts.box(Vector3(0.62, 0.04, 0.42), Color("b5643f"), center + Vector3(0, top_y + 0.62, side * 0.17), _tower)
		slope.rotation.x = side * 0.5
	for side in [-1, 1]:
		Parts.box(Vector3(0.05, 0.62, 0.05), Parts.TIMBER_DARK, center + Vector3(side * 0.26, top_y + 0.3, 0), _tower)
	# The head beam across the middle carries the main wheel; the hook rope hangs from it.
	_bar(center + Vector3(0, top_y + 0.065, -post_z), center + Vector3(0, top_y + 0.065, post_z), 0.06, Parts.TIMBER, _tower)
	var wheel_y := top_y - WHEEL
	_wheels.append(_wheel(center + Vector3(0, wheel_y, 0), _tower))
	_rope = Node3D.new()
	_rope.name = "HookRope"
	parent.add_child(_rope)
	_rope.position = center + Vector3(0, wheel_y, 0)
	Parts.cylinder(ROPE_WIDTH * 0.6, 1.0, ROPE, Vector3.ZERO, _rope)
	ContactShadows.raised(_rope)
	_parts.append(_rope)
	# Over the top to a second wheel at a back corner on the side of each spot
	# that powers the lift, down that post and along the floor to the winch.
	var cranks: Array = options.get("cranks", [])
	var corners: Dictionary = {}
	var drives: Array = []
	if options.has("drive") or cranks.is_empty(): drives.append(options.get("drive", center + Vector3(-width, _bottom, -depth)))
	drives.append_array(options.get("also", []))
	for drive: Vector3 in drives:
		var corner := _corner(-post_x if drive.x < center.x else post_x, center, top_y, wheel_y, post_z, corners, parent)
		_winch(drive, corner + Vector3(signf(corner.x - center.x) * WHEEL, 0, 0), parent)
	for crank: RefCounted in cranks:
		var corner := _corner(-post_x if crank.at.x < center.x else post_x, center, top_y, wheel_y, post_z, corners, parent)
		_crank(crank, corner + Vector3(signf(corner.x - center.x) * WHEEL, 0, 0), parent)
	ContactShadows.raised(_tower)
	for part: Node3D in _wheels: _parts.append(part)

## The tower's back corner wheel on side `x` (from the centre), the hook rope
## going over the top to it; made once per side (`corners`).
func _corner(x: float, center: Vector3, top_y: float, wheel_y: float, post_z: float, corners: Dictionary, parent: Node3D) -> Vector3:
	if corners.has(x): return corners[x]
	var corner := center + Vector3(x, wheel_y, -post_z)
	_wheels.append(_wheel(corner, parent))
	_bar(center + Vector3(0, top_y + 0.12, 0), corner + Vector3(0, WHEEL + 0.02, 0), ROPE_WIDTH, ROPE, _tower)
	corners[x] = corner
	return corner

## A hand winch on a timber frame just behind `spot` (towards the tower's
## back), its rope laid along the floor to `to`.
func _winch(spot: Vector3, to: Vector3, parent: Node3D) -> void:
	var toward := Vector3(to.x - spot.x, 0, to.z - spot.z).normalized()
	var at := spot + toward * Parts.WINCH_OFFSET
	# The drum lies across the rope, which leaves it towards the tower.
	var winch := Parts.hand_winch(at, toward, parent)
	ContactShadows.mark(winch.frame)
	_drums.append(winch.drum)
	_parts.append(winch.drum)
	# Off the top of the drum, one taut line up over the tower's corner wheel,
	# high over the floor: the pull reads from the winch to the wheels.
	_bar(at + Vector3(0, Parts.WINCH_TOP, 0), to, DRIVE_ROPE, ROPE, _tower)

## A space set's deck on a rope (its row's "hung": [the ring over the deck, the wheel's axle over the top stop], m): the rope from
## its ring up to a small wheel that turns with the ride. What holds the wheel up, and the rope on from it, is the level's own prop.
func _hang_set(center: Vector3, hung: Array, parent: Node3D) -> void:
	var wheel := _wheel(Vector3(center.x, _top + float(hung[1]), center.z), parent)
	wheel.scale = Vector3.ONE * 0.5
	_wheels.append(wheel)
	_parts.append(wheel)
	_rope = Node3D.new()
	_rope.name = "SetRope"
	_rope.position = wheel.position
	_rope.set_meta("ring", float(hung[0]))
	parent.add_child(_rope)
	Parts.cylinder(ROPE_WIDTH * 0.6, 1.0, ROPE, Vector3(0, -0.5, 0), _rope)
	_parts.append(_rope)
	_hoist(_bottom)

func _hoist(height: float) -> void:
	_rope.scale = Vector3(1, maxf(_rope.position.y - height - float(_rope.get_meta("ring")), 0.05), 1)
	for wheel: Node3D in _wheels: wheel.rotation.z = -(height - _bottom) / WHEEL

## A "crank" pad's own stand: turned to face the tower's corner wheel `to`,
## then its rope runs from the pad's drum up to that wheel.
func _crank(pad: RefCounted, to: Vector3, parent: Node3D) -> void:
	pad.drive()
	pad.tie_rope(to, parent, DRIVE_ROPE)
	_cranks.append(pad)

func _wheel(at: Vector3, parent: Node3D) -> Node3D:
	var wheel := Node3D.new()
	wheel.name = "LiftWheel"
	wheel.position = at
	parent.add_child(wheel)
	var rim := Parts.cylinder(WHEEL, 0.06, Parts.BRASS, Vector3.ZERO, wheel)
	rim.rotation.x = PI / 2.0
	var hub := Parts.cylinder(WHEEL * 0.72, 0.075, Parts.TIMBER_LIGHT, Vector3.ZERO, wheel)
	hub.rotation.x = PI / 2.0
	for spoke in range(3):
		var bar := Parts.box(Vector3(WHEEL * 1.7, 0.035, 0.085), Parts.TIMBER_DARK, Vector3.ZERO, wheel)
		bar.rotation.z = float(spoke) * PI / 3.0
	Parts.ball(0.04, Parts.BRASS, Vector3(0, 0, 0.05), wheel)
	# The rim is round, so the wheel's shadow holds still as it turns.
	ContactShadows.raised(rim)
	return wheel

## A round bar from `a` to `b` (parent space).
func _bar(a: Vector3, b: Vector3, radius: float, color: Color, parent: Node3D) -> MeshInstance3D:
	# Basis.looking_at cannot face straight up: a vertical bar is a standing box.
	if absf((b - a).normalized().y) > 0.99:
		return Parts.box(Vector3(radius, a.distance_to(b), radius), color, (a + b) / 2.0, parent)
	return Parts.Primitives.bar_between(a, b, radius, Parts.Primitives.shared_material(color), parent)
