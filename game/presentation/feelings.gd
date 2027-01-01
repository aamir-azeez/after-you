extends RefCounted
## Every feeling a character can show, one entry each. The talk sticker (talk/talk_sticker.gd), a pip standing in a level
## (spirit_visual.gd feel()) and a character standing in one (kit/talker.gd feel()) all read it here, so a new feeling is a
## new entry and a new character needs nothing. A picker can list it too: "name", and "face" with "yaw" for a still picture
## of a pip (kit/pip_snapshots.gd). An entry has:
##   name   what a player would call it
##   face   the eyes (spirit_look.gd)
##   held   its drawings in a loop, each a pose (POSE): two for a quick feeling, three for a slow one
##   hold   seconds each drawing stays (HOLD when not given)
##   act    how it begins, once, over the held ones: [[second, pose]], from rest and back to it
##   clip   a character model's own clip for it, used where the model has one; "still": the second of it a sticker shows
##   marks  the little drawings round the head for each held one: [kind, across, down, size, turn]; across in half widths from
##          the middle, down from the top of the head (0) to the feet (1), size as a share of the height, turn in degrees
##   pips   true: only pips have it, so no character has drawings of it
##   yaw    how far a still pip is turned (YAW when not given)
## TEMPERS are the pips' four personalities, the same kind of entry: how a pip stands with nothing else on its mind.
const Look = preload("res://presentation/spirit_look.gd")
const Personality = preload("res://services/personality.gd")
const HOLD := 8.0 / 30.0
const YAW := -12.0
const NORMAL := "normal"
## A feeling stays this long after the words, and never less than LEAST.
const LINGER := 0.8
const LEAST := 1.5
## Who listens starts this much after who speaks.
const REACT := 0.14
## Whoever talks stretches a little with each word, for this many seconds (word()): by this much on the sticker, and by BOB in
## the level, where they are smaller.
const WORD := 0.16
const STRETCH := 0.03
const BOB := 0.05

## A pose at rest. sq: height (the width makes up for it); roll: leaning to the viewer's left, tilt: only the head; nod:
## the head forward; arm and arm_r: the viewer's left and right arm, minus is up; brow: cross, inner ends down (all degrees);
## lean: the body forward, spin: round to its own left (degrees too); leaf: a pip's leaf rolling on its own, flip: head over heels (degrees); brow_lift, hop and back (a step away): metres; go: how much of the way (0 to 1) to the spot an action is done at, a pip only.
const POSE := {"sq": 1.0, "roll": 0.0, "hop": 0.0, "nod": 0.0, "tilt": 0.0, "arm": 0.0, "arm_r": 0.0, "brow": 0.0, "brow_lift": 0.0, "lean": 0.0, "back": 0.0, "spin": 0.0, "leaf": 0.0, "flip": 0.0, "go": 0.0}

const LIST := {
	"normal": {"name": "Normal", "face": Look.NORMAL, "clip": "talk", "still_clip": "idle",
		"held": [{"roll": 0.7}, {"sq": 1.007, "nod": -0.6}, {"sq": 0.996, "roll": -0.7}]},
	"joy": {"name": "Happy", "face": Look.JOY, "clip": "happy", "still": 0.62,
		"held": [{"sq": 1.015, "roll": 2.0, "tilt": 2.0, "arm": -6.0}, {"sq": 0.972, "roll": -2.5, "tilt": -3.0, "arm": 6.0}],
		"marks": [[["star", -1.18, 0.10, 0.15, 12], ["star", 1.10, -0.04, 0.11, -10], ["spark", 1.22, 0.50, 0.08, 0]],
			[["star", -1.10, -0.05, 0.10, -8], ["star", 1.20, 0.16, 0.15, 14], ["spark", -1.22, 0.46, 0.08, 0]]]},
	"sad": {"name": "Sad", "face": Look.SAD, "clip": "sad", "still": 2.3,
		"held": [{}, {"sq": 0.985, "roll": -1.2, "nod": 2.0}, {"sq": 0.974, "roll": -1.8, "nod": 3.5}],
		"marks": [[["drop", -1.14, 0.22, 0.12, 0], ["drop", 1.16, 0.44, 0.08, 0]],
			[["drop", -1.15, 0.34, 0.12, 0], ["drop", 1.13, 0.10, 0.10, 0]],
			[["drop", -1.16, 0.46, 0.12, 0], ["drop", 1.15, 0.27, 0.09, 0]]]},
	"surprised": {"name": "Surprised", "face": Look.SURPRISED, "clip": "surprised", "still": 0.9,
		"held": [{"sq": 1.022, "roll": 1.0, "nod": -1.0}, {"sq": 0.982, "roll": -1.4, "nod": 1.0, "arm": 3.0}],
		"marks": [[["dash", -1.05, 0.02, 0.14, 52], ["dash", -0.62, -0.12, 0.11, 24], ["dash", 1.05, 0.02, 0.14, -52], ["dash", 0.62, -0.12, 0.11, -24]],
			[["dash", -1.20, 0.14, 0.11, 70], ["dash", -0.86, -0.08, 0.15, 38], ["dash", 1.20, 0.14, 0.11, -70], ["dash", 0.86, -0.08, 0.15, -38]]]},
	"thinking": {"name": "Thinking", "face": Look.HUH, "clip": "thinking",
		"held": [{"roll": 2.0, "tilt": 2.0}, {"sq": 0.985, "roll": -2.0, "tilt": -2.0}],
		"marks": [[["ask", 1.12, 0.06, 0.20, -12], ["ask", -1.05, -0.04, 0.12, 14]],
			[["ask", 1.16, -0.04, 0.13, 8], ["ask", -1.12, 0.08, 0.19, -6]]]},
	# Told no: puffed up, cheeks red, fists down, one stamp of the feet.
	"mad": {"name": "Mad", "face": Look.MAD, "hold": 0.2, "sound": "feel_mad",
		"held": [{"sq": 0.93, "roll": 3.0, "nod": 3.0, "arm": 16.0, "arm_r": 5.0, "brow": 13.0}, {"sq": 0.95, "roll": -3.0, "nod": 3.0, "arm": 9.0, "arm_r": 2.0, "brow": 13.0}],
		"act": [[0.0, {}], [0.10, {"sq": 1.10, "hop": 0.07}], [0.19, {"sq": 0.88}], [0.30, {"sq": 1.05, "hop": 0.03}], [0.38, {"sq": 0.93}], [0.52, {}]],
		"marks": [[["puff", -1.10, 0.02, 0.19, -14], ["puff", 1.12, 0.10, 0.13, 16]],
			[["puff", -1.18, 0.10, 0.13, -16], ["puff", 1.10, 0.0, 0.19, 12]]]},
	# Off the ground, arms up, and still shaking after it has landed.
	"startled": {"name": "Startled", "face": Look.STARTLED, "hold": 0.12, "sound": "feel_startled",
		"held": [{"sq": 1.09, "roll": 2.2, "nod": -9.0, "arm": -62.0, "arm_r": -34.0, "brow_lift": 0.05}, {"sq": 1.12, "roll": -2.2, "nod": -7.0, "arm": -74.0, "arm_r": -42.0, "brow_lift": 0.06}],
		"act": [[0.0, {}], [0.05, {"sq": 0.90}], [0.17, {"sq": 1.12, "hop": 0.18}], [0.25, {"sq": 1.06, "hop": 0.2}], [0.40, {"sq": 0.84}], [0.52, {"sq": 1.05, "hop": 0.04}], [0.62, {}]],
		"marks": [[["bang", 1.14, -0.02, 0.27, 16], ["bang", -1.12, 0.02, 0.21, -18]],
			[["bang", 1.20, 0.03, 0.22, 24], ["bang", -1.18, -0.03, 0.27, -12]]]},
	# A tummy that is still going round: a slow sway, sunk a little.
	"queasy": {"name": "Queasy", "face": Look.QUEASY, "hold": 0.5, "pips": true,
		"held": [{"sq": 0.95, "roll": 5.0, "nod": 3.0, "tilt": 3.0}, {"sq": 0.98, "roll": -5.0, "nod": 1.0, "tilt": -3.0}]}}

const TEMPERS := {
	Personality.CHEERY: {"name": "Cheery", "face": Look.YAY, "yaw": -12.0, "held": [{"sq": 1.06, "roll": -9.0}, {"sq": 1.067, "roll": -11.4}, {"sq": 1.056, "roll": -7.2}]},
	Personality.CURIOUS: {"name": "Curious", "face": Look.CURIOUS, "yaw": -30.0, "held": [{"roll": 13.0}, {"sq": 1.007, "roll": 10.6}, {"sq": 0.996, "roll": 14.8}]},
	Personality.CALM: {"name": "Calm", "face": Look.PROUD, "yaw": -14.0, "held": [{"sq": 0.96}, {"sq": 0.967, "roll": -2.4}, {"sq": 0.956, "roll": 1.8}]},
	Personality.GRUMBLY: {"name": "Grumbly", "face": Look.ANNOYED, "yaw": 26.0, "held": [{"sq": 0.92, "roll": 3.0}, {"sq": 0.927, "roll": 0.6}, {"sq": 0.916, "roll": 4.8}]}}

## The parts of a character's model a pose turns, each group about its first part there: what a hand holds goes with it.
## "both": two hands on one thing go up and down together in front of the body, by BOTH of what the arms are asked.
const BOTH := 0.3
const PARTS := {"head": ["Neck"], "bare_head": ["Head", "Cap"], "both": ["ArmL", "HandL", "ArmR", "HandR", "Stamp"], "arm": ["ArmL", "HandL", "ClawL"], "arm_r": ["ArmR", "HandR", "ClawR", "Cane"], "brow_l": ["BrowL"], "brow_r": ["BrowR"]}

## A feeling's entry; `temper`: a pip's personality, for how it stands when it feels nothing in particular.
## A personality's face, turn and pose, at rest: {"face", "yaw" (degrees), "sq", "roll"}.
static func temper(mood: String) -> Dictionary:
	var made: Dictionary = TEMPERS.get(mood, TEMPERS[Personality.DEFAULT])
	return {"face": made.face, "yaw": float(made.yaw), "sq": float(made.held[0].get("sq", 1.0)), "roll": float(made.held[0].get("roll", 0.0))}

## Stands a pip's picture as `pose` (temper()) has it, on its feet.
static func stand(picture: Control, pose: Dictionary) -> void:
	var tall := float(pose.get("sq", 1.0))
	picture.pivot_offset = Vector2(picture.size.x * 0.5, picture.size.y * 0.9)
	picture.scale = Vector2(1.0 / sqrt(tall), tall)
	picture.rotation_degrees = -float(pose.get("roll", 0.0))

static func entry(id: String, temper: String = "") -> Dictionary:
	if id == NORMAL or not LIST.has(id): return TEMPERS.get(temper, LIST[NORMAL])
	return LIST[id]

static func frames(entry_: Dictionary) -> int:
	return entry_.held.size()

## Which held drawing shows `age` seconds in.
static func frame(entry_: Dictionary, age: float) -> int:
	return int(maxf(age, 0.0) / float(entry_.get("hold", HOLD))) % frames(entry_)

## One held drawing's pose.
static func held(entry_: Dictionary, index: int) -> Dictionary:
	return POSE.merged(entry_.held[index], true)

## How it begins, `age` seconds in; POSE before and after.
static func act(entry_: Dictionary, age: float) -> Dictionary:
	var keys: Array = entry_.get("act", [])
	for index in range(1, keys.size()):
		if age < 0.0 or age >= float(keys[index][0]): continue
		return blend(POSE.merged(keys[index - 1][1], true), POSE.merged(keys[index][1], true), smoothstep(float(keys[index - 1][0]), float(keys[index][0]), age))
	return POSE

static func blend(from: Dictionary, to: Dictionary, weight: float) -> Dictionary:
	var pose := {}
	for key: String in POSE: pose[key] = lerpf(from[key], to[key], weight)
	return pose

static func add(pose: Dictionary, more: Dictionary) -> Dictionary:
	var sum := {}
	for key: String in POSE: sum[key] = float(pose[key]) + float(more[key]) - float(POSE[key])
	return sum

## How tall a word makes whoever says it, `age` seconds after it began: 1 at rest.
static func word(age: float, by: float) -> float:
	return 1.0 + by * sin(clampf(age / WORD, 0.0, 1.0) * PI)

## How long a feeling shows for a line said in `seconds`.
static func stay(seconds: float) -> float:
	return maxf(seconds + LINGER, LEAST)

## The body `age` seconds into a feeling that lasts `stays`: the held poses run into each other, with how it begins over them.
static func body(entry_: Dictionary, age: float, stays: float) -> Dictionary:
	if age <= 0.0 or age >= stays: return POSE
	var beat := age / float(entry_.get("hold", HOLD))
	var count := frames(entry_)
	var loop := blend(held(entry_, int(beat) % count), held(entry_, (int(beat) + 1) % count), smoothstep(0.0, 1.0, fposmod(beat, 1.0)))
	return add(blend(POSE, loop, smoothstep(0.0, 0.16, age) * (1.0 - smoothstep(stays - 0.3, stays, age))), act(entry_, age))

## A model's parts a pose can turn: {group: [nodes]}.
static func parts(model: Node) -> Dictionary:
	var found := {}
	for group: String in PARTS:
		var nodes: Array[Node3D] = []
		for part: String in PARTS[group]:
			var node := model.find_child(part, true, false) as Node3D
			if node != null: nodes.append(node)
		if not nodes.is_empty(): found[group] = nodes
	if found.has("head"): found.erase("bare_head")
	for group: String in (["both"] if model.find_child("Stamp", true, false) == null else ["arm", "arm_r"]): found.erase(group)
	return found

## Lays `pose` over a character's model as its clip has just left it (`parts_`: parts()).
static func lay(model: Node3D, parts_: Dictionary, pose: Dictionary) -> void:
	var sq := float(pose.sq)
	model.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(float(pose.lean)), deg_to_rad(float(pose.spin)), 0.0)) * Basis(Vector3.BACK, deg_to_rad(float(pose.roll))) * Basis.from_scale(Vector3(1.0 / sqrt(sq), sq, 1.0 / sqrt(sq))), Vector3(0, float(pose.hop), -float(pose.back)))
	var head := Basis(Vector3.RIGHT, deg_to_rad(float(pose.nod))) * Basis(Vector3.BACK, deg_to_rad(float(pose.tilt)))
	for group: String in ["head", "bare_head"]: _turn(model, parts_.get(group, []), head, 0.0)
	_turn(model, parts_.get("both", []), Basis(Vector3.RIGHT, deg_to_rad((float(pose.arm) + float(pose.arm_r)) * 0.5 * BOTH)), 0.0)
	_turn(model, parts_.get("arm", []), Basis(Vector3.BACK, deg_to_rad(float(pose.arm))), 0.0)
	_turn(model, parts_.get("arm_r", []), Basis(Vector3.BACK, deg_to_rad(-float(pose.arm_r))), 0.0)
	_turn(model, parts_.get("brow_l", []), Basis(Vector3.BACK, deg_to_rad(-float(pose.brow))), float(pose.brow_lift))
	_turn(model, parts_.get("brow_r", []), Basis(Vector3.BACK, deg_to_rad(float(pose.brow))), float(pose.brow_lift))

## Turns `nodes` together about the first one's own origin, in the model's space.
static func _turn(model: Node3D, nodes: Array, by: Basis, lift: float) -> void:
	if nodes.is_empty() or (by.is_equal_approx(Basis.IDENTITY) and lift == 0.0): return
	var pivot := _within(model, nodes[0]).origin
	for node: Node3D in nodes:
		var from := _within(model, node)
		var above := from * node.transform.affine_inverse()
		node.transform = above.affine_inverse() * Transform3D(by * from.basis, pivot + by * (from.origin - pivot) + Vector3(0, lift, 0))

static func _within(model: Node3D, node: Node3D) -> Transform3D:
	var from := node.transform
	var up := node.get_parent() as Node3D
	while up != null and up != model:
		from = up.transform * from
		up = up.get_parent() as Node3D
	return from
