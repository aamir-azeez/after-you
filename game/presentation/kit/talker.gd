extends Node3D
## World kit: a character who is not a pip and stands in a level (Elder Cane), where the dressing's "talkers" puts it. The
## model is the slot: assets/characters/<id>.glb (its clips, a Head for the pips' own face, EyeL and EyeR) with <id>.json
## (its clips' lengths and eyes, "head_color", "height_m", "eye_rise"; "marks", ink that is a part of its own, with
## "marks_shown", which of it is there; "brow_room", how far up its brows can go before they are in what is over them; "brows"
## {feeling: degrees}, how far it turns brows that are made cross, minus is up); a clip with "taps" [seconds] and a "tap" cue says so as each one lands (tapped). A
## new model is a new file there and nothing else. Its
## face suits the camera (face_to()): a "steep" blend shape brings it up for a camera looking down on it. It breathes, turns
## to the pip near it and shows a feeling as it speaks or listens (feel()); the words are presentation/level_talk.gd's.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SpiritFace = preload("res://presentation/spirit_face.gd")
const Look = preload("res://presentation/spirit_look.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Feelings = preload("res://presentation/feelings.gd")
const TalkActions = preload("res://services/talk_actions.gd")
const FOLDER := "res://assets/characters/"
const INK := "res://presentation/kit/ink_circle.gd"
## The model's eye names the pips' face has no shape for.
const EYES := {"thinking": Look.HUH, "thinkingside": Look.HUH}
## It turns to a pip this near (m), at most this far round from the way it faces (radians).
const NOTICE := 4.5
const TURN := 0.9
## A pip who comes nearer than its file's "gives_way" (m) has it make way, at once, and back again once there is room: this quick.
const COMES_BACK := 5.0
## Its walk, metres a second. A walk clip with a "speed" of its own (a short-legged walker's) covers that
## instead, so its planted feet don't slide.
const WALK := 1.1
## For an action it turns this much quicker, all the way round if need be, and starts once it nearly faces its target or after
## TURN_FIRST seconds; a clip that loops is an action for this long; and a feeling's pose makes way for a clip in GIVE seconds.
const QUICK := 11.0
const FACES := 0.3
const TURN_FIRST := 0.45
const LOOPED := 1.6
const GIVE := 0.2
## Spoken to, it leaves its own work (rest()) and goes back to it this many seconds after the last word; and a clip that keeps
## time with a sound is set right when it is this far out.
const BACK_TO_WORK := 6.0
const OUT_OF_TIME := 0.06
## It draws back for room (services/talk_actions.gd "reach") in this many seconds.
const DRAWS_BACK := 0.3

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
## How each of those parts stands before any pose: a clip may turn only some of them, and a pose must not pile up.
var _rest := {}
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
## The action it plays (services/talk_actions.gd row()), {} for none; what it is turned to; who is told as it lands; since when
## it goes on, below 0 while it turns first; and how much of a feeling's pose has made way.
var _doing := {}
var _aim := Vector3.INF
var _landed: Callable
var _did := 0.0
var _given := 0.0
var _to := Vector3.INF
var _speed := 0.0
## Since when its last word is out (feelings.gd word()).
var _word := INF
## The eyes' height with none of the steep face.
var _eye_rest := 0.0
## What it does when nobody asks for anything, and where; whether that keeps time with a place sound, whose clock is `beat` when
## something sets it; and how long nobody has spoken.
var _own := "idle"
var _home := Vector3.INF
var _in_time := false
var beat := NAN
var _quiet := INF
## How far it has stepped aside for a pip (give_way).
var _aside := Vector3.ZERO
## A part no model has, made when it is first asked for (kit/wet.gd).
const Wet = preload("res://presentation/kit/wet.gd")
const WET := "Wet"
var _wet: Node3D
## The rings its clip throws up (kit/ink_circle.gd), while it does.
var _pops: Array[MeshInstance3D] = []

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
	for group: String in _parts:
		for part: Node3D in _parts[group]: _rest[part] = part.transform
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

## What it does here by itself instead of standing: its clip `clip`, goes on while it is left alone where it stands now. `in_time`: with
## a place sound's loop (services/soundscape.gd loop_position), so what is heard is what is seen.
func rest(clip: String, in_time: bool) -> void:
	if not _meta.clips.has(clip): return
	_own = clip
	_home = position
	_in_time = in_time
	_talking = 0.0
	_posed = false
	_play(_rests())

## Whether it is at that work, to be heard.
func at_work() -> bool:
	return _own != "idle" and _clip == _own and is_visible_in_tree()

## The entry of `feeling` with this character's own brows in it.
func _browed(feeling: String) -> Dictionary:
	var asked := Feelings.entry(feeling)
	var brows: Dictionary = _meta.get("brows", {})
	if not brows.has(feeling): return asked
	return asked.merged({"held": asked.held.map(func(pose: Dictionary) -> Dictionary: return pose.merged({"brow": float(brows[feeling])}, true))}, true)

## Shows `feeling` (presentation/feelings.gd) with a line it says for `seconds`, or with one it only hears (`aloud` false):
## the model's own clip for it when it has one, else its face and a move of the body. One who only hears it while doing an
## action goes on with that, and shows it in the face and body.
func feel(feeling: String, seconds: float, aloud: bool, _reduced: bool = false) -> void:
	var busy := acting() and not aloud
	if not busy: end_action()
	_scene = false
	_pace = 1.0
	_quiet = -seconds
	_talking = seconds if aloud else 0.0
	var asked := _browed(feeling)
	var clip := str(asked.get("clip", ""))
	var own: bool = not busy and _meta.clips.has(clip) and (aloud or clip != "talk")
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

## Plays the action `row` once, turned to `aim` first (Vector3.INF: as it stands), then goes on talking or standing. `landed` is
## called at each of its hits. `over`: its line was tapped through, so only the pose it ends in counts. Reduce motion only turns.
func do_action(row: Dictionary, aim: Vector3, landed: Callable, reduced: bool, over := false) -> void:
	if walking(): return
	end_action()
	_scene = false
	_aim = aim
	_landed = landed
	_doing = {"hold": true} if reduced else row
	_did = 0.0 if aim == Vector3.INF or over else -TURN_FIRST
	if not reduced and (over or _did == 0.0): _begin()
	if not over: return
	_did = _long()
	_age = _did
	if _doing.has("clip"): _player.seek(_did, true)

## It says a word of its line: a small bob, with Reduce motion none.
func say_word() -> void:
	_word = 0.0

## Lets go of the action, a held pose too: the body goes back to talking or standing.
func end_action() -> void:
	if _doing.is_empty(): return
	var clip := str(_doing.get("clip", ""))
	_doing = {}
	_aim = Vector3.INF
	if _feeling.is_empty(): _body.transform = Transform3D.IDENTITY
	if _clip == clip: _play(_rests())

## The line is over: a held pose goes, one that is still going finishes.
func let_go() -> void:
	if bool(_doing.get("hold", false)): end_action()

func acting() -> bool:
	return not _doing.is_empty()

## Its action still has its hit, or its first moment, to come.
func landing() -> bool:
	return TalkActions.busy(_doing, _did / (_stretch(_doing.clip) if _doing.has("clip") else 1.0))

## The seconds from do_action(row, aim) to its first hit, its turn there included; 0 for an action that never lands.
func lead(row: Dictionary, aim: Vector3) -> float:
	if not row.has("hit"): return 0.0
	var turn := 0.0
	if aim != Vector3.INF: turn = clampf(log(absf(wrapf(_toward(aim) - rotation.y, -PI, PI)) / FACES) / QUICK, 0.0, TURN_FIRST)
	return turn + float(row.hit[0]) * (_stretch(row.clip) if row.has("clip") else 1.0)

## It has gone from the first it was aimed at to the "next" (services/talk_actions.gd "sweep").
func swept() -> bool:
	return _sweep() > 0.5

func _sweep() -> float:
	if not _doing.has("next") or _did < 0.0: return 0.0
	return smoothstep(float(_doing.sweep[0]), float(_doing.sweep[1]), _did / (_stretch(_doing.clip) if _doing.has("clip") else 1.0))

func _toward(point: Vector3) -> float:
	return atan2(point.x - global_position.x, point.z - global_position.z)

func _rests() -> String:
	if _talking > 0.0 and not _scene: return "talk"
	return _own if _own != "idle" and _quiet >= BACK_TO_WORK and (position - _aside).distance_squared_to(_home) < 0.001 else "idle"

func _begin() -> void:
	_did = 0.0
	_pace = 1.0
	if not _doing.has("clip"): return
	# The same clip again starts over, one that loops goes on.
	if _clip == _doing.clip and not bool(_meta.clips[_clip].loop): _player.seek(0.0, true)
	_play(_doing.clip)

func _long() -> float:
	if not _doing.has("clip"): return TalkActions.length(_doing.get("act", []))
	var info: Dictionary = _meta.clips[_doing.clip]
	return LOOPED if bool(info.loop) else float(info.length) * _stretch(_doing.clip)

func _go_on(delta: float, reduced: bool) -> void:
	if reduced: return
	if _did < 0.0:
		_did += delta
		if _did >= 0.0 or absf(wrapf(_toward(_aim) - rotation.y, -PI, PI)) < FACES: _begin()
		return
	var was := _did
	_did += delta
	var stretch := _stretch(_doing.clip) if _doing.has("clip") else 1.0
	for _hit in TalkActions.hits(_doing, was / stretch, _did / stretch):
		if _landed.is_valid(): _landed.call()
	if _did >= _long() and not bool(_doing.get("hold", false)): end_action()

func _calm() -> void:
	if _feeling.is_empty(): return
	_feeling = {}
	_body.transform = Transform3D.IDENTITY

## A scene's moment (presentation/ending_player.gd): the first of `clips` (a mood's or its own) it has, for `seconds`, played
## `pace` times as fast; then, or with none, it only stands there. `since` 0 or more puts it that far into it at once (a skip).
## `speed` (m/s, 0: none) is what it covers meanwhile: a walk with a "speed" of its own keeps its feet to that, whatever the pace.
func act(clips: Array, seconds: float, pace: float = 1.0, since: float = -1.0, speed: float = 0.0) -> void:
	_talking = seconds
	end_action()
	_scene = true
	_calm()
	# A walk a talk began is the scene's now.
	_to = Vector3.INF
	_pace = pace
	var known: Array = clips.map(func(clip: Variant) -> String: return str(Feelings.LIST.get(str(clip), {}).get("clip", clip))).filter(func(clip: String) -> bool: return _meta.clips.has(clip))
	if not known.is_empty(): _play(known[0])
	elif _clip != _rests(): _play(_rests())
	var own := float(_meta.clips[_clip].get("speed", 0.0))
	if speed > 0.0 and own > 0.0:
		_pace = speed / own
		pace = _pace
	if since < 0.0 or (_in_time and _clip == _own): return
	var length := _player.get_animation(_clip).length
	_age = fmod(since * _pace, length) if bool(_meta.clips[_clip].loop) else minf(since * _pace, length)
	_player.play(_clip, 0.0)
	_player.seek(_age, true)

## Shows or hides parts of its model by name ({"Parcel": false}: what it held is given away; {"Wet": true}: it drips); whether one that showed is gone.
func show_parts(parts: Dictionary) -> bool:
	var gone := false
	for part: String in parts:
		var node := find_child(part, true, false) as Node3D
		if node == null and part == WET and bool(parts[part]):
			_wet = Wet.new()
			add_child(_wet)
			continue
		if node == null: continue
		gone = gone or (node.visible and not bool(parts[part]))
		node.visible = bool(parts[part])
	return gone

## Whether part `part` of its model is there and shows.
func shows(part: String) -> bool:
	var node := find_child(part, true, false) as Node3D
	return node != null and node.visible

## The way it stands (radians), whoever it is looking round at.
func stands_facing() -> float:
	return _yaw

## Walks (or hurries, when `speed` asks and it has a clip for that: "hurry" in its file, "run" without one) from where it stands
## to `point`, then stands there.
func walk_to(point: Vector3, speed: float = WALK) -> void:
	end_action()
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

## Nobody stands in it: it steps out of the way of a pip who walks where it stands ("gives_way" in its file), a turn played back too,
## and round that pip back to its spot. Only a level's own characters do; a scene places its own.
func give_way(delta: float, pips: PackedVector3Array) -> void:
	var room := float(_meta.get("gives_way", 0.0))
	if room <= 0.0: return
	if walking():
		_aside = Vector3.ZERO
		return
	var spot := position - _aside
	var under := get_parent_node_3d()
	var next := _aside.lerp(Vector3.ZERO, 1.0 - exp(-delta * COMES_BACK))
	for pip: Vector3 in pips:
		var at: Vector3 = (pip if under == null else under.to_local(pip)) - spot
		if absf(at.y) > 1.0: continue
		at.y = 0.0
		var off := next - at
		if off.length() < room: next = at + (off.normalized() if off.length() > 0.001 else Vector3.RIGHT) * room
	if next.length() < 0.001: next = Vector3.ZERO
	if next == _aside: return
	_aside = next
	position = spot + _aside

## Its next moment. Standing still (Reduce motion, a held world) it keeps its first pose and only its face moves.
func advance(delta: float, pips: PackedVector3Array, reduced: bool) -> void:
	if walking(): _step(delta)
	if _wet != null and _wet.visible: _wet.advance(delta, reduced)
	_talking = maxf(0.0, _talking - delta)
	_age += delta * _pace
	_felt += delta
	_quiet += delta
	if _felt >= _stays: _calm()
	if acting(): _go_on(delta, reduced)
	var info: Dictionary = _meta.clips[_clip]
	var length := float(info.length)
	# The file's times in the clip's own, then as the model plays it.
	var stretch := _stretch(_clip)
	var at_listed := _age / stretch
	for tap: float in ([] if reduced else info.get("taps", [])):
		if floorf((at_listed - tap) / length) > floorf((at_listed - delta * _pace / stretch - tap) / length): tapped.emit(str(info.tap))
	if acting() and _doing.get("clip", "") == _clip: pass
	elif at_listed >= length and not bool(info.loop): _play(_rests())
	elif _talking <= 0.0 and _clip != _rests() and bool(info.loop) and not walking(): _play(_rests())
	if _in_time and _clip == _own and not reduced: _keep_time()
	info = _meta.clips[_clip]
	if not reduced or not _posed:
		_rest_parts()
		_player.advance(0.0 if reduced else delta * _pace)
	_posed = true
	_given = move_toward(_given, 1.0 if acting() and _did >= 0.0 and _doing.has("clip") else 0.0, delta / GIVE)
	var said := _word < Feelings.WORD
	_word += delta
	if not reduced and (said or not _feeling.is_empty() or acting()): Feelings.lay(_body, _parts, _pose())
	var at := _age / _stretch(_clip)
	at = fmod(at, float(info.length)) if bool(info.loop) else minf(at, float(info.length))
	var eyes := "normal"
	for change: Array in info.eyes:
		if float(change[0]) <= at + 0.001: eyes = str(change[1])
	var face: StringName = EYES.get(eyes, StringName(eyes))
	# An action's own clip has its own eyes; where it leaves them as they are, and else, what it feels shows.
	var own: bool = acting() and _doing.get("clip", "") == _clip and eyes != "normal"
	if not own and _felt > 0.0 and not _feeling.is_empty() and _feeling.face != Look.NORMAL: face = _feeling.face
	if _did >= 0.0 and _doing.has("mood") and not _doing.has("clip"): face = Feelings.entry(_doing.mood).face
	# A model may draw its own look for one of these ("faces" in its json).
	_face.request(StringName(_meta.get("faces", {}).get(String(face), face)), reduced)
	_face.advance(delta, reduced)
	if not reduced: _throw_ink(info, at)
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
	if _aim != Vector3.INF: turn = lerp_angle(_toward(_aim), _toward(_doing.get("next", _aim)), _sweep())
	rotation.y = turn if reduced else lerp_angle(rotation.y, turn, 1.0 - exp(-delta * (4.0 if _aim == Vector3.INF else QUICK)))

## The pose laid over its clip now. An action's own clip moves the body by itself: of what it feels only the brows stay.
func _pose() -> Dictionary:
	var pose := Feelings.POSE if _feeling.is_empty() else Feelings.body(_feeling, _felt, _stays)
	if _given > 0.0: pose = Feelings.blend(pose, Feelings.POSE.merged({"brow": pose.brow, "brow_lift": pose.brow_lift}, true), _given)
	# Somebody is too close ahead for it: it draws back by as much, and comes home as it ends.
	if _doing.has("room"): pose = pose.merged({"back": float(pose.back) + float(_doing.room) * smoothstep(0.0, DRAWS_BACK, _did) * smoothstep(0.0, DRAWS_BACK, _long() - _did)}, true)
	pose = pose.merged({"sq": float(pose.sq) * Feelings.word(_word, Feelings.BOB)}, true)
	return fitted(pose if _doing.has("clip") else Feelings.add(pose, Feelings.act(_doing, _did)))

## `pose` with what this character has no room for held back (its brows, under a shell).
func fitted(pose: Dictionary) -> Dictionary:
	var room := float(_meta.get("brow_room", INF))
	return pose if float(pose.brow_lift) <= room else pose.merged({"brow_lift": room}, true)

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

## Its clip stands where the sound's loop does.
func _keep_time() -> void:
	var length := _player.get_animation(_clip).length
	var want := fposmod(float(Time.get_ticks_msec()) / 1000.0 if is_nan(beat) else beat, float(_meta.clips[_clip].length)) * _stretch(_clip)
	if absf(wrapf(want - _age, -length * 0.5, length * 0.5)) < OUT_OF_TIME: return
	_age = want
	_player.seek(want, true)

## Rings fly up where a clip with "ink" ({"at" in the model's own units, "size" m}) lands its first hit.
func _throw_ink(info: Dictionary, at: float) -> void:
	if not info.has("ink"):
		for pop: MeshInstance3D in _pops: pop.queue_free()
		_pops.clear()
		return
	var ink: GDScript = LazyScripts.fetch(INK)
	if _pops.is_empty(): _pops = ink.pops(self, float(info.ink.size))
	ink.pose_pops(_pops, Vector3(info.ink.at[0], info.ink.at[1], info.ink.at[2]) * float(_meta.scale), at - float(info.hits[0]))

func _rest_parts() -> void:
	for part: Node3D in _rest: part.transform = _rest[part]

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
