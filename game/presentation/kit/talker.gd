extends Node3D
## World kit: a character who is not a pip and stands in a level (Elder Cane), where the dressing's "talkers" puts it. The
## model is the slot: assets/characters/<id>.glb (its clips, a Head for the pips' own face, EyeL and EyeR) with <id>.json
## (its clips' lengths and eyes, "head_color", "height_m", "eye_rise"; "marks", ink that is a part of its own, with
## "marks_shown", which of it is there); a clip with "taps" [seconds] and a "tap" cue says so as each one lands (tapped). A
## new model is a new file there and nothing else. Its
## face suits the camera (face_to()): a "steep" blend shape brings it up for a camera looking down on it. It breathes, turns
## to the pip near it and shows a feeling as it speaks or listens (feel()); the words are presentation/level_talk.gd's.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SpiritFace = preload("res://presentation/spirit_face.gd")
const Look = preload("res://presentation/spirit_look.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Feelings = preload("res://presentation/feelings.gd")
const FOLDER := "res://assets/characters/"
## The model's eye names the pips' face has no shape for.
const EYES := {"thinking": Look.HUH, "thinkingside": Look.HUH}
## It turns to a pip this near (m), at most this far round from the way it faces (radians).
const NOTICE := 4.5
const TURN := 0.9
## Its walk, metres a second. A walk clip with a "speed" of its own (a short-legged walker's) covers that
## instead, so its planted feet don't slide.
const WALK := 1.1

## The face for a camera looking down on it (the model's one blend shape, "steep"): none of it up to STEEP_FROM degrees (a
## close talk), all of it from STEEP_FULL (the usual level camera, kit/view_fit.gd), part way between.
const STEEP_FROM := 18.0
const STEEP_FULL := 51.0

## A tap of its clip lands: `cue` (services/sound_cues.gd) is its sound. Whoever shows the talk plays it.
signal tapped(cue: String)

var _meta: Dictionary = {}
var _player: AnimationPlayer
var _body: Node3D
var _parts := {}
var _face: RefCounted
var _eyes: Array[Node3D] = []
var _clip := ""
var _age := 0.0
## Seconds it still talks for.
var _talking := 0.0
## Whether that is a scene's act, and how fast it plays (act).
var _scene := false
var _pace := 1.0
## What it feels (presentation/feelings.gd), for how long yet and since when; before 0 it has not noticed yet.
var _feeling := {}
var _felt := 0.0
var _stays := 0.0
var _yaw := 0.0
var _posed := false
var _steep := 0.0
## A spot it looks at while a talk goes on (presentation/talk/talk_shot.gd), Vector3.INF for none.
var attend := Vector3.INF
var _to := Vector3.INF
var _speed := 0.0
## The eyes' height with none of the steep face.
var _eye_rest := 0.0

static func path(id: String) -> String:
	return (FOLDER + id + ".glb").simplify_path()

func setup(id: String, yaw: float) -> void:
	name = "Talker_" + id
	_yaw = yaw
	rotation.y = yaw
	_meta = JSON.parse_string(FileAccess.get_file_as_string(path(id).get_basename() + ".json"))
	set_meta("talk_color", str(_meta.head_color))
	var body: Node3D = (LazyScripts.fetch(path(id)) as PackedScene).instantiate()
	add_child(body)
	_body = body
	_parts = Feelings.parts(body)
	var marks: Dictionary = _meta.get("marks", {})
	for key: String in marks: (body.find_child(marks[key], true, false) as Node3D).visible = key in _meta.get("marks_shown", [])
	_player = body.find_children("*", "AnimationPlayer", true, false)[0]
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_face = SpiritFace.new(Color(str(_meta.head_color)))
	_face.from_above()
	(body.find_child("Head", true, false) as MeshInstance3D).material_override = _face.material
	_eyes.assign([body.find_child("EyeL", true, false), body.find_child("EyeR", true, false)])
	_eye_rest = _eyes[0].position.y
	ContactShadows.mark(body, true)
	_play("idle")
	advance(0.0, PackedVector3Array(), true)

## Shows `feeling` (presentation/feelings.gd) with a line it says for `seconds`, or with one it only hears (`aloud` false):
## the model's own clip for it when it has one, else its face and a move of the body.
func feel(feeling: String, seconds: float, aloud: bool, _reduced: bool = false) -> void:
	_scene = false
	_pace = 1.0
	_talking = seconds if aloud else 0.0
	var asked := Feelings.entry(feeling)
	var clip := str(asked.get("clip", ""))
	var own: bool = _meta.clips.has(clip) and (aloud or clip != "talk")
	if own or aloud:
		if not own: clip = "talk"
		# A short line still gets its taps.
		var taps: Array = _meta.clips[clip].get("taps", [])
		if aloud and not taps.is_empty(): _talking = maxf(seconds, float(taps.back()) * _stretch(clip) + 0.1)
		_play(clip)
	# A looping clip of its own runs its time for one who only listens, too.
	if own and not aloud and bool(_meta.clips[clip].loop): _talking = seconds
	if own: _calm()
	elif asked == _feeling and _felt >= 0.0: _stays = _felt + Feelings.stay(seconds)
	else:
		_feeling = asked
		_felt = 0.0 if aloud else -Feelings.REACT
		_stays = Feelings.stay(seconds)

func _calm() -> void:
	if _feeling.is_empty(): return
	_feeling = {}
	_body.transform = Transform3D.IDENTITY

## A scene's moment (presentation/ending_player.gd): the first of `clips` (a mood's or its own) it has, for `seconds`, played
## `pace` times as fast; then, or with none, it only stands there. `since` 0 or more puts it that far into it at once (a skip).
func act(clips: Array, seconds: float, pace: float = 1.0, since: float = -1.0) -> void:
	_talking = seconds
	_scene = true
	_calm()
	# A walk a talk began is the scene's now.
	_to = Vector3.INF
	_pace = pace
	var known: Array = clips.map(func(clip: Variant) -> String: return str(Feelings.LIST.get(str(clip), {}).get("clip", clip))).filter(func(clip: String) -> bool: return _meta.clips.has(clip))
	if not known.is_empty(): _play(known[0])
	elif _clip != "idle": _play("idle")
	if since < 0.0: return
	var length := _player.get_animation(_clip).length
	_age = fmod(since * pace, length) if bool(_meta.clips[_clip].loop) else minf(since * pace, length)
	_player.play(_clip, 0.0)
	_player.seek(_age, true)

## Shows or hides parts of its model by name ({"Parcel": false}: what it held is given away).
func show_parts(parts: Dictionary) -> void:
	for part: String in parts:
		var node := find_child(part, true, false) as Node3D
		if node != null: node.visible = bool(parts[part])

## The way it stands (radians), whoever it is looking round at.
func stands_facing() -> float:
	return _yaw

## Walks (or hurries, when `speed` asks and it has a clip for that: "hurry" in its file, "run" without one) from where it stands
## to `point`, then stands there.
func walk_to(point: Vector3, speed: float = WALK) -> void:
	var hurry := str(_meta.get("hurry", "run"))
	var clip := hurry if speed > WALK * 1.5 and _meta.clips.has(hurry) else "walk"
	var own := float((_meta.clips.get(clip, {}) as Dictionary).get("speed", 0.0))
	# `speed` asks for a hurry against WALK; a walker with its own speed hurries its feet by as much.
	_to = point
	_speed = own * speed / WALK if own > 0.0 else speed
	_talking = 0.0
	_scene = false
	_pace = speed / WALK if own > 0.0 else 1.0
	_calm()
	_play(clip)

func walking() -> bool:
	return _to != Vector3.INF

func height() -> float:
	return float(_meta.height_m)

func _step(delta: float) -> void:
	var away := _to - global_position
	if away.length_squared() > 0.0001: _yaw = atan2(away.x, away.z)
	global_position = global_position.move_toward(_to, _speed * delta)
	if global_position.distance_to(_to) > 0.01: return
	_to = Vector3.INF
	_pace = 1.0
	_play("idle")

## From now on it stands as it is turned (a scene has walked it somewhere).
func stand() -> void:
	_yaw = rotation.y

## Its next moment. Standing still (Reduce motion, a held world) it keeps its first pose and only its face moves.
func advance(delta: float, pips: PackedVector3Array, reduced: bool) -> void:
	if walking(): _step(delta)
	_talking = maxf(0.0, _talking - delta)
	_age += delta * _pace
	_felt += delta
	if _felt >= _stays: _calm()
	var info: Dictionary = _meta.clips[_clip]
	var length := float(info.length)
	# The file's times in the clip's own, then as the model plays it.
	var stretch := _stretch(_clip)
	var at_listed := _age / stretch
	for tap: float in ([] if reduced else info.get("taps", [])):
		if floorf((at_listed - tap) / length) > floorf((at_listed - delta * _pace / stretch - tap) / length): tapped.emit(str(info.tap))
	if at_listed >= length and not bool(info.loop): _play("talk" if _talking > 0.0 and not _scene else "idle")
	elif _talking <= 0.0 and _clip != "idle" and bool(info.loop) and not walking(): _play("idle")
	info = _meta.clips[_clip]
	if not reduced or not _posed: _player.advance(0.0 if reduced else delta * _pace)
	_posed = true
	if not reduced and not _feeling.is_empty(): Feelings.lay(_body, _parts, Feelings.body(_feeling, _felt, _stays))
	var at := fmod(_age / _stretch(_clip), float(info.length))
	var eyes := "normal"
	for change: Array in info.eyes:
		if float(change[0]) <= at + 0.001: eyes = str(change[1])
	var face: StringName = EYES.get(eyes, StringName(eyes))
	if _felt > 0.0 and not _feeling.is_empty() and _feeling.face != Look.NORMAL: face = _feeling.face
	_face.request(face, reduced)
	_face.advance(delta, reduced)
	var lid := 1.0
	for blink: float in info.blinks:
		if not reduced and at >= blink and at < blink + 0.13 and Look.is_open(_face.shown): lid = 0.06 if absf(at - blink - 0.065) < 0.033 else 0.5
	for eye: Node3D in _eyes: eye.scale.y = lid * _face.openness()
	_face.place_eyes(_eyes, Vector2.ZERO)
	var turn := _yaw
	var nearest := NOTICE
	if attend != Vector3.INF: turn = _yaw + clampf(wrapf(atan2(attend.x - global_position.x, attend.z - global_position.z) - _yaw, -PI, PI), -TURN, TURN)
	for pip: Vector3 in ([] if attend != Vector3.INF or walking() else Array(pips)):
		var away := pip - global_position
		var far := Vector2(away.x, away.z).length()
		if far >= nearest or far < 0.05: continue
		nearest = far
		turn = _yaw + clampf(wrapf(atan2(away.x, away.z) - _yaw, -PI, PI), -TURN, TURN)
	rotation.y = turn if reduced else lerp_angle(rotation.y, turn, 1.0 - exp(-delta * 4.0))

## Suits its face to `camera`: called each frame, it writes only when the angle has changed (a turn or a nod never does it).
func face_to(camera: Camera3D) -> void:
	if camera == null: return
	var toward := camera.global_basis.z
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE: toward = camera.global_position - (global_position + global_basis.y * float(_meta.height_m) * 0.7)
	toward = global_basis.orthonormalized().inverse() * toward.normalized()
	var weight := smoothstep(STEEP_FROM, STEEP_FULL, rad_to_deg(asin(clampf(toward.y, -1.0, 1.0))))
	if is_equal_approx(weight, _steep): return
	_steep = weight
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mesh.get_blend_shape_count() > 0: mesh.set_blend_shape_value(0, weight)
	for eye: Node3D in _eyes: eye.position.y = _eye_rest + weight * float(_meta.get("eye_rise", 0.0))
	_face.place_eyes(_eyes, Vector2.ZERO)

## How much longer the model's clip runs than its file lists it (a model exported at another frame rate): the file's times
## are stretched by it, so no clip is cut short and its eyes and taps keep their moments.
func _stretch(clip: String) -> float:
	return _player.get_animation(clip).length / float(_meta.clips[clip].length)

func _play(clip: String) -> void:
	if clip == _clip and bool(_meta.clips[clip].loop): return
	var first := _clip.is_empty()
	_clip = clip
	_age = 0.0
	_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if bool(_meta.clips[clip].loop) else Animation.LOOP_NONE
	_player.play(clip, 0.0 if first else 0.2)
