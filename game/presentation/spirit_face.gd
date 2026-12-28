extends RefCounted
## A spirit's face: the head's material, which paints the eyes
## (spirit_face.gdshader), and the expression it shows. A change of expression
## closes the eyes, swaps the shape while they are shut and opens them again;
## a placement or Reduce motion swaps at once. A face drawn as strokes
## (spirit_look.gd STROKED) has its eyes shut already and is never squashed,
## which would break its strokes into dashes: it swaps straight to the next
## face, and one swapping in shows at once. The face keeps its own small
## clock, advanced only by the spirit, so a replay shows the same face at the
## same moment.
##
## A moving face (spirit_look.gd ANIMATED) runs on face_time, which starts at 0
## each time the face is put on and moves only with the spirit's own steps, so
## live play, the memory and a replay show the same frame at the same moment.
## Under Reduce motion it holds its first frame. While it moves, a step writes
## only the uniforms that face changes (spirit_look.gd MOTION_KEYS) and only
## when they changed; a still face writes nothing per step.
##
## A resting face (spirit_look.gd REST_FACES, worn in the "rest_face" slot)
## stands in for NORMAL: `shown` and `target` stay NORMAL, so every caller
## that asks for the everyday face gets it, and drawn() names what is painted.

const Look = preload("res://presentation/spirit_look.gd")
const SHADER = preload("res://presentation/spirit_face.gdshader")
const SWAP_CLOSE := 0.07
const SWAP_OPEN := 0.11
const SWAP_DONE := SWAP_CLOSE + SWAP_OPEN
## How far shut open eyes get before a stroked face takes over: flatter than
## this they read as dashes.
const STROKES_FROM := 0.4
## The shader parameters each expression sets (spirit_look.gd eye()).
const SHAPE_KEYS: Array[String] = ["outer", "outer_wave", "outer_phase", "pupil", "pupil_wave", "pupil_phase", "cut", "tear", "tear_pupil", "stroke", "stroke_end", "blush", "eye_shape", "tear_stream", "tear_stream_end", "shine", "shine_size", "mark", "mark_spin"]

## Shader parameters per expression, both eyes, built on first use.
static var _shapes: Dictionary = {}

## from_above(): the openness under which the eyes are lids, and how high over its middle an eye may reach (the everyday
## eye's own top, which every character's face is built to hold: tools' face_window.py).
const LID_UNDER := 0.45
const EYE_TOP := 0.098

var material := ShaderMaterial.new()
var _from_above := false
var _lid := false
## How far the eyes shown now stand lower, and how much of their height they keep, to stay under EYE_TOP.
var _fit := Vector2(0, 1)
## The expression drawn now, and the one asked for.
var shown: StringName = Look.NORMAL
var target: StringName = Look.NORMAL
var _swap_age := SWAP_DONE
var _eye_xy := Vector4.ZERO
var _eye_squash := Vector2.ONE
var _look_shift := Vector2.ZERO
## The resting face painted for NORMAL (NORMAL itself is Classic).
var rest: StringName = Look.NORMAL
## Seconds the moving face has shown, on the spirit's clock (0 for a still face).
var face_time := 0.0
## Whether the face painted now moves, and the motion uniforms last written.
var _moving := false
var _written: Dictionary = {}
## How many motion uniforms the moving faces have written (tests read it).
var motion_writes := 0

## The colour its cheeks have now.
var _cheeks := Look.BLUSH
## The body colour the face is drawn in.
var body: Color

func _init(body_color: Color) -> void:
	body = body_color
	material.shader = SHADER
	_upload_all()

## Draws the face with `shader` (SHADER, or a body cosmetic's variant of it,
## which takes the same parameters) and sends every parameter again, so the
## eyes stand exactly as they did. extra: the variant's own parameters.
func set_shader(shader: Shader, extra: Dictionary = {}) -> void:
	material.shader = shader
	_upload_all()
	for key: String in extra: material.set_shader_parameter(key, extra[key])

func _upload_all() -> void:
	_cheeks = Look.BLUSH
	material.set_shader_parameter("body_color", body)
	material.set_shader_parameter("cream_color", Look.CREAM)
	material.set_shader_parameter("pupil_color", Look.PUPIL)
	material.set_shader_parameter(&"blush_color", Look.BLUSH)
	material.set_shader_parameter(&"blush_strength", Look.BLUSH_STRENGTH)
	material.set_shader_parameter(&"blush_soft", Look.BLUSH_SOFT)
	material.set_shader_parameter(&"heart_color", Look.HEART_RED)
	material.set_shader_parameter(&"heart_middle", Look.HEART_MIDDLE)
	material.set_shader_parameter(&"star_round", Look.STAR_ROUND)
	material.set_shader_parameter(&"eye_xy", _eye_xy)
	material.set_shader_parameter(&"eye_squash", _eye_squash)
	material.set_shader_parameter(&"look_shift", _look_shift)
	material.set_shader_parameter(&"pupil_rim", Look.RIM)
	material.set_shader_parameter(&"tear_neck_root", Look.TEAR_NECK_ROOT)
	material.set_shader_parameter(&"leaf_color", Look.LEAF)
	material.set_shader_parameter(&"spark_color", Look.SPARK)
	# A new shader keeps the moving face where its clock is.
	_upload(shown, false)

## For a character seen from high above (kit/talker.gd). Nearly shut, its eyes are short plain lids (Look.LID): squashed flat,
## a wide eye is a long thin streak round the head from there. And its biggest eyes sit a little lower and flatter, or their
## tops would run on up the low dome behind its face as white streaks.
func from_above() -> void:
	_from_above = true
	_upload(shown, false)

## Wears `expression` as the resting face (spirit_look.gd REST_FACES); any
## other value, "" among them, is Classic (NORMAL). Shown at once if the pip
## rests now.
func set_rest(expression: StringName) -> void:
	var face := expression if Look.is_rest_face(expression) else Look.NORMAL
	if face == rest: return
	rest = face
	if shown == Look.NORMAL: _upload(shown)

## The expression painted now: `shown`, with the resting face for NORMAL.
func drawn() -> StringName:
	return rest if shown == Look.NORMAL else shown

## Whether the face painted now moves on its own clock.
func moving() -> bool:
	return _moving

## Asks for `expression`. With `immediate` it is drawn at once; otherwise the
## eyes close, swap and reopen. Asking again for the target does nothing.
func request(expression: StringName, immediate: bool) -> void:
	if immediate or (shown in Look.STROKED and expression != shown):
		target = expression
		_swap_age = SWAP_DONE
		if shown != target:
			shown = target
			_upload(shown)
		return
	if expression == target: return
	target = expression
	if _swap_age >= SWAP_DONE:
		if shown != target: _swap_age = 0.0
	elif _swap_age >= SWAP_CLOSE:
		# Reopening: close again from as far open as the eyes are now.
		_swap_age = SWAP_CLOSE * (1.0 - openness())

## One step of the spirit's clock: the swap, then a moving face's frame.
## `reduced` (Reduce motion) holds a moving face on its first frame.
func advance(delta: float, reduced: bool = false) -> void:
	if _swap_age < SWAP_DONE:
		_swap_age = minf(SWAP_DONE, _swap_age + maxf(delta, 0.0))
		# Shut (or past it) with the wrong shape: swap now.
		if shown != target and (_swap_age >= SWAP_CLOSE or (target in Look.STROKED and openness() < STROKES_FROM)):
			shown = target
			_upload(shown)
			if shown in Look.STROKED: _swap_age = SWAP_DONE
	if not _moving: return
	if reduced:
		if face_time == 0.0: return
		face_time = 0.0
	else: face_time += maxf(delta, 0.0)
	_animate()

func swapping() -> bool:
	return _swap_age < SWAP_DONE

## 1 open, 0 shut, through a swap.
func openness() -> float:
	if _swap_age >= SWAP_DONE: return 1.0
	# Closing is linear, so an interrupted reopen closes from where it is.
	if _swap_age < SWAP_CLOSE: return 1.0 - _swap_age / SWAP_CLOSE
	return smoothstep(SWAP_CLOSE, SWAP_DONE, _swap_age)

## Writes where the eyes are (each marker's x, y and its vertical scale, the
## blink) and the gaze, only when they changed. Plain values: nothing is
## allocated per frame.
func place_eyes(eyes: Array[Node3D], look: Vector2) -> void:
	var squash := Vector2(eyes[0].scale.y, eyes[1].scale.y)
	if _from_above:
		var nearly_shut := squash.x < LID_UNDER
		if nearly_shut != _lid:
			_lid = nearly_shut
			_upload(shown, false)
		squash = Vector2.ONE if _lid else squash * _fit.y
	var xy := Vector4(eyes[0].position.x, eyes[0].position.y - _fit.x, eyes[1].position.x, eyes[1].position.y - _fit.x)
	if xy != _eye_xy:
		_eye_xy = xy
		material.set_shader_parameter(&"eye_xy", _eye_xy)
	if squash != _eye_squash:
		_eye_squash = squash
		material.set_shader_parameter(&"eye_squash", _eye_squash)
	var shift := look * Look.PUPIL_LOOK
	if shift != _look_shift:
		_look_shift = shift
		material.set_shader_parameter(&"look_shift", _look_shift)

## How high over its middle one eye of an uploaded shape reaches: its cream, or the upper ends of its straight strokes. Those
## count by how far off the middle they are, as the dome is lower out at the sides (arcs and spirals all stay well inside).
func _top(shape: Dictionary, eye: int) -> float:
	var top: float = shape.outer[eye].y + shape.outer[eye].w
	var line: Vector4 = shape.stroke[eye]
	var end: Vector4 = shape.stroke_end[eye]
	if end.w > 0.5 and end.w < 2.5:
		for tip: Vector2 in [Vector2(line.x, line.y), Vector2(line.z, line.w), Vector2(end.x, end.y)]:
			if tip.y > 0.0: top = maxf(top, tip.length() + end.z)
	return top

## Paints `expression` (the resting face for NORMAL). `restart` starts a
## moving face's clock again; a shader change keeps it.
func _upload(expression: StringName, restart: bool = true) -> void:
	var face := Look.LID if _lid else rest if expression == Look.NORMAL else expression
	var shape: Dictionary = _shape(face)
	for key: String in SHAPE_KEYS: material.set_shader_parameter(key, shape[key])
	var cheeks := Look.BLUSH_QUEASY if face == Look.QUEASY else Look.BLUSH
	if cheeks != _cheeks:
		_cheeks = cheeks
		material.set_shader_parameter(&"blush_color", cheeks)
	if _from_above:
		var top := maxf(_top(shape, 0), _top(shape, 1))
		var drop := maxf(0.0, top - EYE_TOP) * 0.4
		_fit = Vector2(drop, 1.0 if drop == 0.0 else (EYE_TOP + drop) / top)
	_moving = Look.is_animated(face)
	_written.clear()
	if restart or not _moving: face_time = 0.0
	if not _moving: return
	for key: String in Look.MOTION_KEYS[face]: _written[key] = shape[key]
	if face_time > 0.0: _animate()

## Writes the moving face's frame at face_time: only its motion uniforms, and
## only those that changed.
func _animate() -> void:
	var face := drawn()
	var left := Look.eye_at(face, 0, face_time)
	var right := Look.eye_at(face, 1, face_time)
	for key: String in Look.MOTION_KEYS[face]:
		var value := PackedVector4Array([left[key], right[key]])
		if value == _written.get(key): continue
		_written[key] = value
		material.set_shader_parameter(key, value)
		motion_writes += 1

## Both eyes' uniforms for an expression at rest (a moving face's first
## frame), worked out once.
static func _shape(expression: StringName) -> Dictionary:
	if not _shapes.has(expression):
		var left := Look.on_head(expression, 0)
		var right := Look.on_head(expression, 1)
		var shape := {}
		for key: String in SHAPE_KEYS: shape[key] = PackedVector4Array([left[key], right[key]])
		_shapes[expression] = shape
	return _shapes[expression]
