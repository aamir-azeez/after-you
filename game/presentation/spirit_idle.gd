extends RefCounted
## A resting spirit's motion (spirit_visual.gd), as closed-form functions of
## the spirit's own clock and role phase: the same pose at the same second at
## any frame rate, and in every replay of a turn. No randomness, no wall
## clock, no signals, no nodes.
##
## Each pose fills one Frame of offsets from the spirit's built pose, which
## SpiritVisual._apply_pose adds on top of its gait and expression. A new pose
## (say a doze) is a sampler next to _rest() plus a name in sample().
##
## Rest never moves upper_body: carried seeds, lenses and the photo strip hang
## from it (carry_anchor_position, photo_anchor_height).

const Look = preload("res://presentation/spirit_look.gd")

const REST := &"rest"
## Done with its part and waiting for its friend's memory: eyes shut, head
## low, slow deep breaths, leaning on its goal when one is near.
const DOZE := &"doze"
## Holding a step by sitting on its seat (a bollard on the step's pad): the
## body perches on the seat's top over its middle, the feet hang in front of
## it, and the resting breath, leaf sway and glance go on.
const SIT := &"sit"
## Getting ready to jump (an ending's one tap): crouched low with the weight
## forward, eyes wide, a small springy bob.
const READY := &"ready"
## Sorry to see something go: the head low, the leaf drooping, the body sagging
## forward, a slow sigh of a breath, eyes open (the Sad face goes with it).
const SLUMP := &"slump"

## Breath: torso swells a little, head rides it.
const BREATH_RATE := 1.75
const BREATH_TORSO := Vector3(0.012,0.018,0.012)
const BREATH_HEAD_LIFT := 0.004
## Leaf sway on the sprout (radians of roll). Within the doze droop and the
## wake jolt, so the leaf sinks no deeper into the head than they take it.
const LEAF_RATE := 1.3
const LEAF_SWAY := 0.15
## Glance: a short look to one side, sides alternating, once per period. None
## starts before GLANCE_FIRST seconds. With a partner in view it comes on top
## of the eyes' attention (SpiritVisual), so with the partner off to one side
## one glance turns away and comes back, the next turns toward the partner.
const GLANCE_PERIOD := 7.0
const GLANCE_AT := 5.5
const GLANCE_FIRST := 5.0
const GLANCE_YAW := 0.22
const GLANCE_TURN := 0.35
const GLANCE_HOLD := 0.8
## The eyes lead the head into a glance by this much.
const GLANCE_EYE_LEAD := 0.08
const GLANCE_LOOK := 0.6
## Doze: slower, deeper breaths; the head sinks, the leaf droops, the body
## settles and leans on the goal ("toward") or nods forward without one.
const DOZE_BREATH_RATE := 1.05
const DOZE_BREATH_TORSO := Vector3(0.02,0.032,0.02)
const DOZE_HEAD_SINK := 0.035
const DOZE_HEAD_BREATH := 0.007
const DOZE_LEAF_DROOP := 0.32
const DOZE_SETTLE := 0.045
const DOZE_LEAN := 0.17
const DOZE_NOD := 0.07
const DOZE_NOD_SWAY := 0.025
## The startled wake (SpiritVisual.play_wake): a hop with wide eyes and a
## jolt of the leaf, over WAKE_DURATION seconds; the hop peaks early.
const WAKE_DURATION := 0.75
const WAKE_HOP := 0.17
const WAKE_HOP_END := 0.5
const WAKE_EYES := 0.38
const WAKE_LEAF := 0.45
## Sit: how far the body settles into the seat's top, and how far in front of
## the seat's edge the feet hang (metres).
const SIT_SINK := 0.12
const SIT_FEET := 0.06
## How far below the seat's top the feet hang when the seat is higher than the legs reach the
## floor (metres): on a tall seat the feet dangle from it, on a low one they stay on the floor.
const SIT_LEG := 0.28
## On one so tall that nothing is near them (from the first height to the second) they hang this close under it instead.
const SIT_TALL := [0.38, 0.52]
const SIT_DANGLE := 0.17
## With no seat it sits on the ground: how far the body comes down, and the feet's reach in front of its middle (metres).
const SIT_DOWN := 0.09
const SIT_REACH := 0.08
## On a seat the feet hang side by side, each this far from the middle (metres).
const SIT_KNEES := 0.092
## Getting up off a seat: the hop off it takes this long (seconds) and goes this high, and the body comes down only where it is this far
## past the seat's edge (metres); one that stays nearer than that comes down in this many times as long.
const RISE_TIME := 0.55
const RISE_HOP := 0.16
const RISE_CLEAR := 0.3
const RISE_LONGEST := 1.4
## What a part a pip can sit on carries: its kit/story_bits.gd SEATS row.
const SEAT := &"seat"
## Ready: the squash and lean of the crouch, the bob's rate (rad/s) and size.
const READY_SQUASH := Vector3(1.12,0.72,1.12)
const READY_DROP := 0.06
const READY_LEAN := 0.4
const READY_BOB_RATE := 7.0
const READY_BOB := 0.045
const READY_EYES := 0.3
## Slump: how low the head sinks, the leaf's droop (within DOZE_LEAF_DROOP, so
## hats fit), the sag and forward lean, the sigh's rate.
const SLUMP_HEAD := 0.05
const SLUMP_LEAF := 0.3
const SLUMP_DROP := 0.04
const SLUMP_LEAN := 0.2
const SLUMP_RATE := 0.9

## Offsets from the built pose. Every field at its cleared value means the
## pose adds nothing.
class Frame:
	## Multiplies the torso's built scale.
	var torso_scale := Vector3.ONE
	## Lifts head, face and sprout (metres).
	var head_lift := 0.0
	## Turns head, face and sprout about the head's centre (radians).
	var head_yaw := 0.0
	## Added to the eyes' look (-1..1 each way).
	var look := Vector2.ZERO
	## Added to the sprout's roll (radians).
	var sprout_roll := 0.0
	## 0 open, 1 shut.
	var eyes_closed := 0.0
	## Added to upper_body.rotation. Never set by rest.
	var body_lean := Vector3.ZERO
	## Lowers upper_body (metres); negative lifts it. Never set by rest.
	var body_drop := 0.0
	## Widens the open eyes (0 none, 1 double height). Never set by rest.
	var eyes_wide := 0.0
	## Moves upper_body and the feet across the ground, in the facing pivot's
	## space (metres). Never set by rest.
	var body_shift := Vector3.ZERO
	## Moves the feet forward (+Z in the facing pivot, metres). Never set by rest.
	var feet_forward := 0.0
	## Lifts the feet (metres), as a sitter's dangle from a tall seat. Never set by rest.
	var feet_lift := 0.0
	## Brings the feet together (metres each). Never set by rest.
	var feet_in := 0.0

	func clear() -> void:
		torso_scale = Vector3.ONE
		head_lift = 0.0
		head_yaw = 0.0
		look = Vector2.ZERO
		sprout_roll = 0.0
		eyes_closed = 0.0
		body_lean = Vector3.ZERO
		body_drop = 0.0
		eyes_wide = 0.0
		body_shift = Vector3.ZERO
		feet_forward = 0.0
		feet_lift = 0.0
		feet_in = 0.0

	## Scales every offset by weight (0 = nothing, 1 = full).
	func scale_by(weight: float) -> void:
		torso_scale = Vector3.ONE + (torso_scale - Vector3.ONE) * weight
		head_lift *= weight
		head_yaw *= weight
		look *= weight
		sprout_roll *= weight
		eyes_closed *= weight
		body_lean *= weight
		body_drop *= weight
		eyes_wide *= weight
		body_shift *= weight
		feet_forward *= weight
		feet_lift *= weight
		feet_in *= weight

	## This frame becomes a + (b - a) * weight.
	func blend(a: Frame, b: Frame, weight: float) -> void:
		torso_scale = a.torso_scale.lerp(b.torso_scale, weight)
		head_lift = lerpf(a.head_lift, b.head_lift, weight)
		head_yaw = lerpf(a.head_yaw, b.head_yaw, weight)
		look = a.look.lerp(b.look, weight)
		sprout_roll = lerpf(a.sprout_roll, b.sprout_roll, weight)
		eyes_closed = lerpf(a.eyes_closed, b.eyes_closed, weight)
		body_lean = a.body_lean.lerp(b.body_lean, weight)
		body_drop = lerpf(a.body_drop, b.body_drop, weight)
		eyes_wide = lerpf(a.eyes_wide, b.eyes_wide, weight)
		body_shift = a.body_shift.lerp(b.body_shift, weight)
		feet_forward = lerpf(a.feet_forward, b.feet_forward, weight)
		feet_lift = lerpf(a.feet_lift, b.feet_lift, weight)
		feet_in = lerpf(a.feet_in, b.feet_in, weight)

	## Adds another frame's offsets to this one.
	func add(other: Frame) -> void:
		torso_scale += other.torso_scale - Vector3.ONE
		head_lift += other.head_lift
		head_yaw += other.head_yaw
		look += other.look
		sprout_roll += other.sprout_roll
		eyes_closed = clampf(eyes_closed + other.eyes_closed, 0.0, 1.0)
		body_lean += other.body_lean
		body_drop += other.body_drop
		eyes_wide += other.eyes_wide
		body_shift += other.body_shift
		feet_forward += other.feet_forward
		feet_lift += other.feet_lift
		feet_in += other.feet_in

## Whether `pose` has a sampler here.
static func has_pose(pose: StringName) -> bool:
	return pose == REST or pose == DOZE or pose == SIT or pose == READY or pose == SLUMP

## Fills `out` for `pose` at spirit time t. `still` (Reduce motion): the
## pose's still frame, which for rest is nothing. `context` carries pose
## parameters the spirit worked out this frame.
static func sample(pose: StringName, t: float, phase: float, still: bool, context: Dictionary, out: Frame) -> void:
	out.clear()
	match pose:
		REST: _rest(t, phase, still, out)
		DOZE: _doze(t, phase, still, context, out)
		SIT: _sit(t, phase, still, context, out)
		READY: _ready(t, phase, still, out)
		SLUMP: _slump(t, phase, still, out)

static func _rest(t: float, phase: float, still: bool, out: Frame) -> void:
	if still: return
	var b := breath(t, phase)
	out.torso_scale = Vector3.ONE + BREATH_TORSO * b
	out.head_lift = BREATH_HEAD_LIFT * b
	out.sprout_roll = leaf(t, phase)
	out.head_yaw = glance(t, phase) * GLANCE_YAW
	out.look = Vector2(glance(t + GLANCE_EYE_LEAD, phase) * GLANCE_LOOK, 0.0)

## -1..1, about a 3.6 s period, a little out of step between the two roles.
static func breath(t: float, phase: float) -> float:
	return sin(t * BREATH_RATE + phase * 1.3)

## Sprout roll in radians.
static func leaf(t: float, phase: float) -> float:
	return sin(t * LEAF_RATE + phase * 2.1) * LEAF_SWAY

## -1..1: how far into a glance (sign = side). Zero outside a glance window
## and for any window that starts before GLANCE_FIRST.
static func glance(t: float, phase: float) -> float:
	var shifted := t + phase * 2.3
	var into := fposmod(shifted, GLANCE_PERIOD) - GLANCE_AT
	if into < 0.0: return 0.0
	if t - into < GLANCE_FIRST: return 0.0
	var amount := smoothstep(0.0, GLANCE_TURN, into) * (1.0 - smoothstep(GLANCE_TURN + GLANCE_HOLD, GLANCE_TURN * 2.0 + GLANCE_HOLD, into))
	var side := 1.0 if posmod(floori(shifted / GLANCE_PERIOD), 2) == 0 else -1.0
	return amount * side

## Eyes shut and the body settled. Reduce motion keeps the posture still, at
## the middle of a breath.
static func _doze(t: float, phase: float, still: bool, context: Dictionary, out: Frame) -> void:
	var b := 0.0 if still else sin(t * DOZE_BREATH_RATE + phase * 1.3)
	out.eyes_closed = 1.0
	out.torso_scale = Vector3.ONE + DOZE_BREATH_TORSO * b
	out.head_lift = -DOZE_HEAD_SINK + DOZE_HEAD_BREATH * b
	out.sprout_roll = DOZE_LEAF_DROOP
	out.body_drop = DOZE_SETTLE
	# "toward" is the goal in the facing pivot's space: positive X pitch
	# leans +Z, negative Z roll leans +X.
	var toward: Variant = context.get("toward")
	var across := Vector2(toward.x, toward.z) if toward is Vector3 else Vector2.ZERO
	if across.length_squared() > 0.0001:
		var lean := across.normalized() * DOZE_LEAN
		out.body_lean = Vector3(lean.y, 0.0, -lean.x)
	else:
		out.body_lean = Vector3(DOZE_NOD + DOZE_NOD_SWAY * b, 0.0, 0.0)

## Crouched to spring. Reduce motion keeps the crouch and drops the bob.
static func _ready(t: float, phase: float, still: bool, out: Frame) -> void:
	var bob := 0.0 if still else sin(t * READY_BOB_RATE + phase)
	out.torso_scale = READY_SQUASH + Vector3(-0.3, 1.0, -0.3) * READY_BOB * bob
	out.body_drop = READY_DROP - READY_BOB * 0.5 * bob
	out.body_lean = Vector3(READY_LEAN, 0.0, 0.0)
	out.eyes_wide = READY_EYES
	out.head_lift = -0.01
	out.sprout_roll = 0.0 if still else -0.12 * bob

## Drooped and sorry. Reduce motion keeps the posture and drops the sigh.
static func _slump(t: float, phase: float, still: bool, out: Frame) -> void:
	var b := 0.0 if still else sin(t * SLUMP_RATE + phase * 1.3)
	out.torso_scale = Vector3(1.03, 0.96, 1.03) + Vector3(0.012, 0.025, 0.012) * b
	out.head_lift = -SLUMP_HEAD + 0.008 * b
	out.sprout_roll = SLUMP_LEAF
	out.body_drop = SLUMP_DROP
	out.body_lean = Vector3(SLUMP_LEAN, 0.0, 0.0)
	out.look = Vector2(0.0, -0.25)

## Perched on a seat, or on the ground without one. context "seat": the seat's top centre in the facing
## pivot's space; "seat_radius": its radius (metres). Reduce motion keeps the
## perch and drops the breath and glance, as rest does.
static func _sit(t: float, phase: float, still: bool, context: Dictionary, out: Frame) -> void:
	_rest(t, phase, still, out)
	var seat: Vector3 = context.get("seat", Vector3(0.0, SIT_SINK - SIT_DOWN, 0.0))
	out.body_drop = -(seat.y - SIT_SINK)
	out.body_shift = Vector3(seat.x, 0.0, seat.z)
	out.feet_forward = float(context.get("seat_radius", SIT_REACH)) + SIT_FEET
	out.feet_lift = maxf(0.0, seat.y - lerpf(SIT_LEG, SIT_DANGLE, smoothstep(SIT_TALL[0], SIT_TALL[1], seat.y)))
	if context.has("seat"): out.feet_in = Look.FOOT_SPREAD - SIT_KNEES

## Getting up off a seat, `age` seconds in (context as for the sit): a hop off its front to wherever the pip stands or walks by then,
## and down only once it is clear of it. Returns how much of it is still up there (0 once it is down).
static func rise(age: float, context: Dictionary, out: Frame) -> float:
	out.clear()
	_sit(0.0, 0.0, true, context, out)
	var share := age / RISE_TIME
	var gone := smoothstep(0.08, 0.85, share)
	var clear := float(context.get("seat_radius", SIT_REACH)) + RISE_CLEAR
	var down := minf(smoothstep(0.25, 1.0, share), smoothstep(clear * 0.6, clear, Vector2(out.body_shift.x, out.body_shift.z).length() * gone))
	down = maxf(down, smoothstep(1.0, RISE_LONGEST, share))
	var hop := RISE_HOP * sin(clampf(share, 0.0, 1.0) * PI)
	out.body_shift *= 1.0 - gone
	out.feet_forward *= 1.0 - gone
	out.feet_in *= 1.0 - gone
	out.body_drop = out.body_drop * (1.0 - down) - hop
	# its feet tucked up at once, so they are over the seat as it turns to go
	out.feet_lift = lerpf(out.feet_lift, maxf(out.feet_lift, (context.get("seat", Vector3.ZERO) as Vector3).y), smoothstep(0.0, 0.14, share)) * (1.0 - down) + hop
	return 1.0 - down

## The startled wake at `age` seconds: a quick hop, eyes wide, the leaf
## jolting. Nothing under Reduce motion, where the eyes simply open.
static func wake(age: float, still: bool, out: Frame) -> void:
	out.clear()
	if still or age < 0.0 or age >= WAKE_DURATION: return
	var p := age / WAKE_DURATION
	out.body_drop = -WAKE_HOP * sin(clampf(p / WAKE_HOP_END, 0.0, 1.0) * PI)
	out.eyes_wide = WAKE_EYES * sin(p * PI)
	out.sprout_roll = WAKE_LEAF * sin(p * TAU * 1.5) * (1.0 - p)
