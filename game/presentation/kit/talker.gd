extends Node3D
## World kit: a character who is not a pip and stands in a level (Elder Cane), where the dressing's "talkers" puts it. The
## model is the slot: assets/characters/<id>.glb (its clips, a Head for the pips' own face, EyeL and EyeR) with <id>.json
## (its clips' lengths and eyes, "head_color", "height_m", "eye_rise", "hidden": the parts only a scene shows; "marks", ink that
## is a part of its own, with "marks_shown", which of it is there; "prints", ink laid on
## one of its parts when it is asked for (_print()); "brow_room", how far up its brows can go before they are in
## what is over them; "arms", how far they go out to a side in metres; "open", how far (degrees) it turns from the camera at most
## as it talks and listens, for a wide face that is lost sooner than a pip's; "brows" {feeling: degrees}, how far it turns brows that are made cross, minus is up); a clip with "taps"
## [seconds] and a "tap" cue says so as each one lands (tapped). A new model is a new file there and nothing else. Its face suits
## the camera (face_to()): a "steep" blend shape brings it up for a camera looking down on it. It breathes, turns to the pip near
## it and shows a feeling as it speaks or listens (feel()); the words are presentation/level_talk.gd's.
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
## It gets up from sitting in so many seconds.
const RISES := 0.5
## Spoken to, it leaves its own work (rest()) and goes back to it this many seconds after the last word; and a clip that keeps
## time with a sound is set right when it is this far out.
const BACK_TO_WORK := 6.0
const OUT_OF_TIME := 0.06
## How much quicker or slower it goes meanwhile, and the seconds from which it goes there straight.
const HURRIES := 0.25
const LOST := 1.0
## From one clip to the next in this many seconds, each part straight from where it is.
const CHANGE := 0.2
## A sidelong walk changes sides when the other shows this much more of its face (cosines).
const OTHER_SIDE := 0.3
## It draws back for room (services/talk_actions.gd "reach") in this many seconds.
const DRAWS_BACK := 0.3

## The face for a camera looking down on it (the model's one blend shape, "steep"): none of it up to STEEP_FROM degrees (a
## close talk), all of it from STEEP_FULL (the usual level camera, kit/view_fit.gd), part way between.
const STEEP_FROM := 18.0
const STEEP_FULL := 51.0

## A tap of its clip lands: `cue` (services/sound_cues.gd) is its sound. Whoever shows the talk plays it.
signal tapped(cue: String)

var _meta: Dictionary = {}
## The waterline foam a scene left it floating with (keep_foam), the water's height under it and the foam's clock.
var _foam: RefCounted
var _foam_level := 0.0
var _foam_clock := 0.0
var _player: AnimationPlayer
var _body: Node3D
var _parts := {}
## How each of those parts stands before any pose: a clip may turn only some of them, and a pose must not pile up.
var _rest := {}
## What its clips move, which of it hangs on nothing else they move, where each of it was as the clip changed, and the seconds since. The animation player's own blend sums
## each part's turns from its rest: an arm turned far round in both clips swings the wrong way for a frame in between.
var _moved: Array[Node3D] = []
var _tops: Array[int] = []
var _was: Array[Transform3D] = []
var _turning: Array[Quaternion] = []
var _changed := INF
var _face: RefCounted
var _eyes: Array[Node3D] = []
var _clip := ""
## The model's animation for that clip: a sidelong walk has one for either side ("side" [its turn from the way it goes, the "other"'s],
## degrees), and the one that shows its face to the camera plays.
var _plays := ""
## Where the camera is from it, round the world's up (radians).
var _seen_from := NAN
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
## The action whose "rest" it is in (sat down), {} while it stands: it rests, talks and hears things out like that until it
## walks, a scene has it or it does something with a clip of its own; one a scene sat down stays so until the scene has it again,
## and of an action only the face shows (_kept).
var _seat := {}
var _kept := false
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
	_meta = _read(id)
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
	for clip: String in _player.get_animation_list():
		var animation := _player.get_animation(clip)
		for track in animation.get_track_count():
			var part := _player.get_node(_player.root_node).get_node_or_null(NodePath(animation.track_get_path(track).get_concatenated_names())) as Node3D
			if part != null and part not in _moved: _moved.append(part)
	for index in _moved.size():
		if not _moved.any(func(over: Node3D) -> bool: return over.is_ancestor_of(_moved[index])): _tops.append(index)
	_face = SpiritFace.new(Color(str(_meta.head_color)))
	_face.from_above()
	(body.find_child("Head", true, false) as MeshInstance3D).material_override = _face.material
	_eyes.assign([body.find_child("EyeL", true, false), body.find_child("EyeR", true, false)])
	_eye_rest = _eyes[0].position.y
	# What it only has at times is out of sight until a scene shows it.
	for part: String in _meta.get("hidden", []): show_parts({part: false})
	if bool(_meta.get("drips", false)): show_parts({WET: true})
	_play("idle")
	advance(0.0, PackedVector3Array(), true)
	# Its feet are measured as it stands, whatever it is doing when its shadows are first drawn.
	ContactShadows.mark(body, true, false, true)
	ContactShadows.feet(body)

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

## Whether that work is sleeping: its eyes stay shut.
func asleep() -> bool:
	return at_work() and str(_meta.clips[_own].eyes[0][1]) == "lid"

## The entry of `feeling` with this character's own brows in it.
func _browed(feeling: String) -> Dictionary:
	var asked := Feelings.entry(feeling)
	var brows: Dictionary = _meta.get("brows", {})
	if not brows.has(feeling): return asked
	return asked.merged({"held": asked.held.map(func(pose: Dictionary) -> Dictionary: return pose.merged({"brow": float(brows[feeling])}, true))}, true)

## Shows `feeling` (presentation/feelings.gd) with a line it says for `seconds`, or with one it only hears (`aloud` false):
## the model's own clip for it when it has one, else its face and a move of the body. One who only hears it while doing an
## action goes on with that, and shows it in the face and body; so does one on its way somewhere, whose legs go on walking.
func feel(feeling: String, seconds: float, aloud: bool, _reduced: bool = false) -> void:
	var afoot := walking()
	var busy := afoot or (acting() and not aloud)
	if not busy: end_action()
	_scene = false
	if not afoot: _pace = 1.0
	_quiet = -seconds
	_talking = seconds if aloud else 0.0
	var asked := _browed(feeling)
	var clip := str(asked.get("clip", ""))
	var own: bool = not busy and _seat.is_empty() and _meta.clips.has(clip) and (aloud or clip != "talk")
	if own or (aloud and not afoot):
		if not own: clip = str(_seat.get("talks", "talk"))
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
	if _kept and not row.has("rest"):
		row = {} if not row.has("mood") else {"mood": row.mood}
		aim = Vector3.INF
	_aim = aim
	_landed = landed
	_doing = ({"hold": true, "face": row.face} if row.has("face") else {"hold": true}) if reduced else row
	_did = 0.0 if aim == Vector3.INF or over or reduced else -float(_doing.get("ponder", TURN_FIRST))
	if row.has("rest"):
		if reduced: settle(row)
		_seat = row
	elif row.has("clip") and not reduced: _stand_up()
	if not reduced and (over or _did == 0.0): _begin()
	if not over: return
	_did = _long()
	_age = _did
	_changed = INF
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

## It is in the "rest" of `row` at once, as if it had done it a while ago.
func settle(row: Dictionary) -> void:
	if _seat == row and not acting(): return
	end_action()
	_seat = row
	_play(_rests())
	_player.play(_plays, 0.0)
	_posed = false

func _stand_up() -> void:
	if _seat.is_empty(): return
	_seat = {}
	_kept = false
	_player.play(_rests(), RISES)
	_clip = _rests()
	_plays = _clip
	_age = 0.0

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
	if _talking > 0.0 and not _scene: return str(_seat.get("talks", "talk"))
	if not _seat.is_empty(): return str(_seat.rest)
	return _own if _own != "idle" and _quiet >= BACK_TO_WORK and position.distance_squared_to(_home) < 0.001 else "idle"

func _begin() -> void:
	_did = 0.0
	_pace = 1.0
	# It has done its looking: it is turned as it stands again.
	if _doing.has("ponder"): _aim = Vector3.INF
	if not _doing.has("clip"): return
	# The same clip again starts over, one that loops goes on.
	_play(_doing.clip)

func _long() -> float:
	if not _doing.has("clip"): return TalkActions.length(_doing.get("act", []))
	var info: Dictionary = _meta.clips[_doing.clip]
	return LOOPED if bool(info.loop) else float(info.length) * _stretch(_doing.clip)

func _go_on(delta: float, reduced: bool) -> void:
	if reduced: return
	if _did < 0.0:
		_did += delta
		if _did >= 0.0 or (not _doing.has("ponder") and absf(wrapf(_toward(_aim) - rotation.y, -PI, PI)) < FACES): _begin()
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
## An action with a "rest" of its own (elder.json "sit") it stays in after it.
func act(clips: Array, seconds: float, pace: float = 1.0, since: float = -1.0, speed: float = 0.0) -> void:
	_talking = seconds
	end_action()
	_stand_up()
	_scene = true
	_calm()
	# A walk a talk began is the scene's now.
	_to = Vector3.INF
	_pace = pace
	var known: Array = clips.map(func(clip: Variant) -> String: return str(Feelings.LIST.get(str(clip), {}).get("clip", clip))).filter(func(clip: String) -> bool: return _meta.clips.has(clip))
	if not known.is_empty():
		_play(known[0])
		_seat = _meta.get("actions", {}).get(known[0], {})
		if not _seat.has("rest"): _seat = {}
		_kept = not _seat.is_empty()
		if _kept: _talking = 0.0
	elif _clip != _rests(): _play(_rests())
	var own := float(_meta.clips[_clip].get("speed", 0.0))
	if speed > 0.0 and own > 0.0:
		_pace = speed / own
		pace = _pace
	if since < 0.0 or (_in_time and _clip == _own): return
	var length := _player.get_animation(_clip).length
	_age = fmod(since * _pace, length) if bool(_meta.clips[_clip].loop) else minf(since * _pace, length)
	_changed = INF
	_player.play(_plays, 0.0)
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
		if node == null and bool(parts[part]) and _meta.get("prints", {}).has(part):
			_print(part, _meta.prints[part])
			continue
		if node == null: continue
		gone = gone or (node.visible and not bool(parts[part]))
		node.visible = bool(parts[part])
	return gone

## Ink that is no part of its model: `spec` is an ink_circle row, "at" on its part "on", laid along that part's own shape.
func _print(part: String, spec: Dictionary) -> void:
	var ink: GDScript = LazyScripts.fetch(INK)
	var onto := find_child(str(spec.on), true, false) as MeshInstance3D
	var mark := Node3D.new()
	mark.name = part
	onto.add_child(mark)
	mark.position = Vector3(spec.at[0], spec.at[1], spec.at[2])
	ink.build(mark, spec)
	ink.stamp(mark, onto, true)

## Whether part `part` of its model is there and shows.
func shows(part: String) -> bool:
	var node := find_child(part, true, false) as Node3D
	return node != null and node.visible

## The way it stands (radians), whoever it is looking round at.
func stands_facing() -> float:
	return _yaw

## Walks (or hurries, when `speed` asks and it has a clip for that: "hurry" in its file, "run" without one) from where it stands
## to `point`, then stands there. With `back` it goes on from there to `back` and marches to and fro until it is sent elsewhere.
func walk_to(point: Vector3, speed: float = WALK, back: Vector3 = Vector3.INF) -> void:
	_back = back
	_march_end = back
	_asked = speed
	if back != Vector3.INF: add_to_group(MARCHING)
	elif is_in_group(MARCHING): remove_from_group(MARCHING)
	end_action()
	_stand_up()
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
	var away := point - global_position
	if _meta.clips.get(clip, {}).has("side") and clip != _clip and away.length_squared() > 0.0001: _go_over(clip, atan2(away.x, away.z))
	else: _play(clip)

## Into a sidelong walk or out of it: its clip has the body turned off the way it goes, so the whole of it faces `yaw` at once and
## its parts go over to the clip from where they are seen. The two turns made apart would show it spin away and back.
func _go_over(clip: String, yaw: float) -> void:
	var back := Basis(Vector3.UP, wrapf(rotation.y - yaw, -PI, PI))
	rotation.y = yaw
	_play(clip)
	for index in _tops: _was[index] = Transform3D(back) * _was[index]
	_turning.fill(Quaternion.IDENTITY)
	_part_way(0.0)

## The other end of the leg of a march to and fro, INF for a walk that ends, and the speed it was asked for.
var _back := Vector3.INF
var _asked := WALK
## The `back` a march was sent with, whichever leg it is on: where it ends. INF for none.
var _march_end := Vector3.INF
## Who is marching or still walking to its end, for a talk to end the march as it closes (ending_player.gd restore_talk_left).
const MARCHING := "talker_marching"

## Ends a march at its "back", walking on there, or there `at_once`. Nothing for one not marching.
func end_march(at_once: bool) -> void:
	var ends := _march_end
	if ends == Vector3.INF: return
	walk_to(ends, _asked)
	if not at_once:
		# Still to be found until it is there.
		_march_end = ends
		add_to_group(MARCHING)
		return
	_land()

func _land() -> void:
	global_position = _to
	_step(0.0)

## Who runs off somewhere once the last line of the talk is over (a film's "runs_off", presentation/ending_player.gd).
const RUNS_OFF := "talker_runs_off"
## Where to, and how fast.
var _off: Array = []

func will_run_off(point: Vector3, speed: float) -> void:
	_off = [point, speed]
	add_to_group(RUNS_OFF)

func run_off() -> void:
	walk_to(_off[0], _off[1])

## The talk is over. `at_once`: it was skipped or left, so it is there already.
func ran_off(at_once: bool) -> void:
	remove_from_group(RUNS_OFF)
	if not at_once: return
	run_off()
	_land()

## Where it goes once the talk looks at it, and how fast; [] for nowhere (a film's "walks", presentation/ending_player.gd).
var sets_off: Array = []

func looked_at() -> void:
	if sets_off.is_empty(): return
	var way := sets_off
	sets_off = []
	walk_to(way[0], way[1])

func walking() -> bool:
	return _to != Vector3.INF

## Whether it is still where its level hides it (content/story/seats.gd "hides").
func hiding() -> bool:
	var spot: Dictionary = get_meta(&"spot", {})
	return bool(spot.get("hides", false)) and Vector2(position.x, position.z).distance_to(Vector2(spot.at[0], spot.at[1]) / 100.0) < 0.05

func height() -> float:
	return float(_meta.height_m)

## How far its arms go out to a side as it talks (m, "arms" in its file), 0 for one whose arms stay by it.
func arms() -> float:
	return float(_meta.get("arms", 0.0))

## How far it turns from the camera at most in a talk (radians), INF for one who turns as anybody does.
func open_to() -> float:
	return deg_to_rad(float(_meta.get("open", INF)))

func _step(delta: float) -> void:
	var away := _to - global_position
	if away.length_squared() > 0.0001: _yaw = atan2(away.x, away.z)
	global_position = global_position.move_toward(_to, _speed * delta)
	if global_position.distance_to(_to) > 0.01: return
	_to = Vector3.INF
	_pace = 1.0
	var info: Dictionary = _meta.clips[_clip]
	if info.has("side"):
		# It went sidelong: it stands as its face looked.
		_yaw = rotation.y + deg_to_rad(float(info.side[int(_plays == info.get("other"))]))
		_go_over(_rests(), _yaw)
	else: _play(_rests())
	if _back != Vector3.INF:
		var ends := _march_end
		walk_to(_back, _asked, global_position)
		_march_end = ends
	else:
		_march_end = Vector3.INF
		if is_in_group(MARCHING): remove_from_group(MARCHING)

## From now on it stands as it is turned (a scene has walked it somewhere).
func keep_foam(foam: RefCounted, level: float, clock: float) -> void:
	_foam = foam
	_foam_level = level
	_foam_clock = clock

func stand() -> void:
	_yaw = rotation.y

## How far its body reaches from where it stands (m), 0 for one nobody goes round: pips do (kit/goes_round.gd).
func body() -> float:
	return 0.0 if walking() or not visible else float(_meta.get("body", 0.0))

## The same of character `id`, with nobody there yet.
static func reach(id: String) -> float:
	return float(_read(id).get("body", 0.0))

static func _read(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path(id).get_basename() + ".json"))

## Its next moment. Standing still (Reduce motion, a held world) it keeps its first pose and only its face moves.
func advance(delta: float, pips: PackedVector3Array, reduced: bool) -> void:
	if walking(): _step(delta)
	if _foam != null:
		_foam_clock += delta
		_foam.set_clock(NAN if reduced else _foam_clock)
		# Walking off, it leaves the water, and its foam with it.
		_foam.ride(_foam_level, 0.0 if walking() else 1.0)
		if walking(): _foam = null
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
	# A scene's act that outlasts its clip stays in the clip's last pose.
	elif at_listed >= length and not bool(info.loop) and not (_scene and _talking > 0.0): _play(_rests())
	elif _talking <= 0.0 and _clip != _rests() and bool(info.loop) and not walking(): _play(_rests())
	var catches_up := 0.0
	if _in_time and _clip == _own and not reduced: catches_up = _keep_time(delta)
	_age += catches_up
	info = _meta.clips[_clip]
	if not reduced or not _posed: _pose_clip(0.0 if reduced else delta * _pace + catches_up, delta)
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
	if _did >= 0.0 and not own and _doing.has("face"): face = StringName(_doing.face)
	if _did < 0.0 and _doing.has("ponder"): face = Look.HUH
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
	# On its way it looks where it goes, and hiding it stays as it lies.
	var set_on := walking() or hiding()
	if attend != Vector3.INF and not set_on: turn = _yaw + clampf(wrapf(atan2(attend.x - global_position.x, attend.z - global_position.z) - _yaw, -PI, PI), -TURN, TURN)
	for pip: Vector3 in ([] if attend != Vector3.INF or set_on else Array(pips)):
		var away := pip - global_position
		var far := Vector2(away.x, away.z).length()
		if far >= nearest or far < 0.05: continue
		nearest = far
		turn = _yaw + clampf(wrapf(atan2(away.x, away.z) - _yaw, -PI, PI), -TURN, TURN)
	# Sat down, it stays as it sat.
	if not _seat.is_empty(): turn = rotation.y
	if _aim != Vector3.INF: turn = lerp_angle(_toward(_aim), _toward(_doing.get("next", _aim)), _sweep())
	# Looking about: one, then from halfway the other.
	if _did < 0.0 and _doing.has("next") and _doing.has("ponder") and _did > -float(_doing.ponder) * 0.5: turn = _toward(_doing.next)
	rotation.y = turn if reduced else lerp_angle(rotation.y, turn, 1.0 - exp(-delta * (4.0 if _aim == Vector3.INF else float(_doing.get("turn_rate", QUICK)))))

## The pose laid over its clip now. An action's own clip moves the body by itself: of what it feels only the brows stay.
func _pose() -> Dictionary:
	var pose := Feelings.POSE if _feeling.is_empty() else Feelings.body(_feeling, _felt, _stays)
	if _given > 0.0: pose = Feelings.blend(pose, Feelings.POSE.merged({"brow": pose.brow, "brow_lift": pose.brow_lift}, true), _given)
	# Somebody is too close ahead for it: it draws back by as much, and comes home as it ends.
	if _doing.has("room"): pose = pose.merged({"back": float(pose.back) + float(_doing.room) * smoothstep(0.0, DRAWS_BACK, _did) * smoothstep(0.0, DRAWS_BACK, _long() - _did)}, true)
	pose = pose.merged({"sq": float(pose.sq) * Feelings.word(_word, Feelings.BOB)}, true)
	return fitted(pose if _doing.has("clip") else Feelings.add(pose, Feelings.act(_doing, _did)))

## `pose` with what this character has no room for held back (its brows, under a shell; "arm_room": {a feeling's name: how far it
## may lift the near arm, degrees}).
func fitted(pose: Dictionary) -> Dictionary:
	var room := float(_meta.get("brow_room", INF))
	var lift := float(_meta.get("arm_room", {}).get(_feeling.get("name", ""), INF))
	var found := pose if float(pose.brow_lift) <= room else pose.merged({"brow_lift": room}, true)
	return found if float(found.arm) >= -lift else found.merged({"arm": -lift}, true)

## Suits its face to `camera`: called each frame, it writes only when the angle has changed (a turn or a nod never does it).
func face_to(camera: Camera3D) -> void:
	if camera == null: return
	var toward := camera.global_basis.z
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE: toward = camera.global_position - (global_position + global_basis.y * float(_meta.height_m) * 0.7)
	_seen_from = atan2(toward.x, toward.z)
	if _shown_side(_clip) != _plays: _change_side()
	toward = global_basis.orthonormalized().inverse() * toward.normalized()
	var weight := smoothstep(STEEP_FROM, STEEP_FULL, rad_to_deg(asin(clampf(toward.y, -1.0, 1.0))))
	if is_equal_approx(weight, _steep): return
	_steep = weight
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mesh.get_blend_shape_count() > 0: mesh.set_blend_shape_value(0, weight)
	for eye: Node3D in _eyes: eye.position.y = _eye_rest + weight * float(_meta.get("eye_rise", 0.0))
	_face.place_eyes(_eyes, Vector2.ZERO)

## Its clip goes to where the sound's loop stands: how much further it goes in this moment for it, never in a jump that is seen.
func _keep_time(delta: float) -> float:
	var length := _player.get_animation(_clip).length
	var want := fposmod(float(Time.get_ticks_msec()) / 1000.0 if is_nan(beat) else beat, float(_meta.clips[_clip].length)) * _stretch(_clip)
	var off := wrapf(want - _age, -length * 0.5, length * 0.5)
	if absf(off) < OUT_OF_TIME: return 0.0
	if absf(off) < LOST: return clampf(off, -delta * HURRIES, delta * HURRIES)
	_leave_pose()
	_age = want
	_player.seek(want, true)
	_part_way(0.0)
	return 0.0

## The clip's pose `step` seconds on, on its way there from the last clip's.
func _pose_clip(step: float, delta: float) -> void:
	_rest_parts()
	_player.advance(step)
	_changed += delta
	if _changed < CHANGE: _part_way(smoothstep(0.0, CHANGE, _changed))

## Each part's turn goes on round the way it began, also where half a turn is as far either way.
func _part_way(share: float) -> void:
	for index in _moved.size():
		var part := _moved[index]
		var mixed := _was[index].interpolate_with(part.transform, share)
		var from := _was[index].basis.get_rotation_quaternion()
		var turn := from.inverse() * part.transform.basis.get_rotation_quaternion()
		if turn.dot(_turning[index]) < 0.0: turn = -turn
		_turning[index] = turn
		var far := 2.0 * acos(clampf(turn.w, -1.0, 1.0))
		if far > PI * 0.5: mixed.basis = Basis(from * Quaternion(Vector3(turn.x, turn.y, turn.z).normalized(), far * share)) * Basis.from_scale(mixed.basis.get_scale())
		part.transform = mixed

## From how it stands now it goes over to another clip, or another place in this one.
func _leave_pose() -> void:
	_pose_clip(0.0, 0.0)
	_was.assign(_moved.map(func(part: Node3D) -> Transform3D: return part.transform))
	_turning.assign(_moved.map(func(_part: Node3D) -> Quaternion: return Quaternion.IDENTITY))
	_changed = 0.0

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

## Which of a clip's animations shows more of its face; the one it plays stays when there is little in it.
func _shown_side(clip: String) -> String:
	var info: Dictionary = _meta.clips[clip]
	if not info.has("other") or is_nan(_seen_from): return _plays if clip == _clip and not _plays.is_empty() else clip
	var better := cos(rotation.y + deg_to_rad(float(info.side[1])) - _seen_from) - cos(rotation.y + deg_to_rad(float(info.side[0])) - _seen_from)
	if absf(better) < OTHER_SIDE and clip == _clip and _plays in [clip, info.other]: return _plays
	return info.other if better > 0.0 else clip

## Its feet go on in step while it turns its other side.
func _change_side() -> void:
	var at := _player.current_animation_position
	_leave_pose()
	_plays = _shown_side(_clip)
	_player.get_animation(_plays).loop_mode = _player.get_animation(_clip).loop_mode
	_player.play(_plays, 0.0)
	_player.seek(at)
	_part_way(0.0)

func _play(clip: String) -> void:
	if clip == _clip and bool(_meta.clips[clip].loop): return
	var first := _clip.is_empty()
	if not first: _leave_pose()
	_plays = _shown_side(clip)
	_clip = clip
	_age = 0.0
	_player.get_animation(_plays).loop_mode = Animation.LOOP_LINEAR if bool(_meta.clips[clip].loop) else Animation.LOOP_NONE
	_player.play(_plays, 0.0)
	_player.seek(0.0)
	if not first: _part_way(0.0)
