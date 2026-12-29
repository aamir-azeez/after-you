extends CanvasLayer
## A pip blows its wooden whistle and Elder Cane, who is slow, answers: his sticker heaves up from the bottom
## edge still chewing his biscuit, swallows, notices, and settles where the talk panel draws the speaker
## (presentation/level_talk.gd visit() plays it and says his line).
## Picture only: the host holds the turn clock and the world still, nothing here reads or writes the sim or the
## recording, and only the calling pip's drawn pose is touched (put back when it is done).
##
## Keep one per level and call play(): the first call is the full version, later ones the short one.
## `elder_coming` asks for the panel to rise, `ready_to_talk` says Elder is there; then call close() as the
## panel's own speaker takes over. It takes no taps: the host calls skip() for one, and hold() for a pause.
##
## call_out() is the same whistle in a talk (a story file's "calls", content/story/layer.gd): nobody comes, whoever is called shows
## in a round window (`tooted` opens it), `answered` lets the talk begin, and the whistle stays out by the pip's side until close().
const Models = preload("res://presentation/kit/models.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const Look = preload("res://presentation/spirit_look.gd")
const Meshes = preload("res://presentation/spirit_meshes.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const STICKERS := {
	"chew_a": preload("res://assets/ui/elder/elder_chew_a.png"),
	"chew_b": preload("res://assets/ui/elder/elder_chew_b.png"),
	"normal": preload("res://assets/talk/elder/normal_0.webp"),
}
const MODEL := "res://assets/models/whistle.glb"
const COLORS := {"wood": Color("b87a44"), "wood_dark": Color("6e4327"), "slot_dark": Color("3d2817"),
	"wood_light": Color("e9c28c"), "cord": Color("e58f86")}
## The talk panel's sticker: its side, and its left and bottom gaps in the 720 tall layout.
const SIDE := 264.0
const LEFT := 112.0
const BELOW := 32.0
## Where the chewing drawings lie on the talk's own sticker, in shares of its side: the same Elder at the same size.
const CHEW := Rect2(21.0 / SIDE, 37.0 / SIDE, 219.0 / SIDE, 219.0 / SIDE)
const WHISTLE_SIZE := 1.62
const WHISTLE_TURN := -0.62
const WHISTLE_DROOP := -0.2

## Seconds into each version. pull: the whistle is out; blow: the toot; look: the pip looks round;
## peek: Elder starts up; settle: he heads for the panel; ready: he is there.
const FULL := {"pull": 0.34, "blow": 0.64, "look": 0.95, "peek": 1.05, "notice": 1.7, "settle": 1.85, "ready": 2.3,
	"notes": [0.66, 0.81, 0.96]}
const SHORT := {"pull": 0.14, "blow": 0.16, "look": 0.45, "peek": 0.32, "notice": 0.32, "settle": 0.62, "ready": 0.92,
	"notes": [0.18, 0.33]}
const STILL := {"pull": 0.0, "blow": 0.05, "look": 0.6, "peek": 0.45, "notice": 0.45, "settle": 0.45, "ready": 0.6,
	"notes": [0.05]}
const NOTE_LIFE := 0.8
## His cane taps as he heaves himself up, seconds after he starts (the first, long version only).
const CANE := [0.05, 0.39]
## The ways a whistle is out in a talk: "blown" by a pip, first the long way, then the short one; "hangs" by the side of a pip that is
## busy, and toots there; "off" is held up for all to see until pop(). `ready` is the soonest the talk begins.
const BLOWN := {"pull": 0.34, "blow": 0.64, "ready": 1.05, "notes": [0.66, 0.81, 0.96]}
const BLOWN_SHORT := {"pull": 0.14, "blow": 0.16, "ready": 0.5, "notes": [0.18, 0.33]}
const HANGS := {"pull": 0.16, "blow": 0.1, "ready": 0.2, "notes": [0.12, 0.27]}
const OFF := {"pull": 0.34, "blow": INF, "ready": 0.5, "notes": []}
## Where it hangs (upper body space, on the camera's side) and how big, and where one held up is: clear over the head, by way of
## the side.
const HANG_AT := Vector3(0.52, 0.5, 0.2)
const HANG_SIZE := 1.35
const HELD_UP := Vector3(0.0, 1.22, 0.22)
const HELD_BY := Vector3(0.85, 0.9, 0.2)
## The part of the screen's width past which there is no room for one that is blown.
const EDGE := 0.76
## Seconds it takes to come to rest there, and to pop away.
const HANG_TIME := 0.24
const POP_TIME := 0.2
## Seconds the chewing drawing takes to become his own face as he notices.
const WAKE := 0.14

signal elder_coming
signal ready_to_talk
## In a talk: it sounds now, and what the call has to show has been seen.
signal tooted
signal answered

var uses := 0
var time := 0.0
var cue: Dictionary = FULL
var reduced := false
## Where the sticker ends, in the canvas (the talk panel's speaker spot unless play() is given one).
var spot := Rect2()
## () -> whether a call in a talk may begin to sound: it waits for the talk's camera.
var there: Callable

var _pip: Node3D
var _whistle: MeshInstance3D
var _soundscape: Node
var _yaw_from := 0.0
var _yaw_to := 0.0
var _running := false
var _short := false
var _tooted := false
var _coming := false
var _taps := 0
## How this one is out in a talk (BLOWN ..), "" for the hint's own call, and the second at which the talk begins.
var _way := ""
var _ready_at := 0.0
var _side := 1.0
## -1 for a pip near the right edge of the screen: the whistle sticks out to the other side of it, as in a mirror.
var _across := 1.0
## Where its notes come out (world space), as it was when it sounded.
var _sounds_at := Vector3.ZERO
## When one held up pops, and whether it was heard.
var _popped := INF
var _gone := false
## Whether one that is blown has left the mouth.
var _down := false
var _art := Control.new()

func _init() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_art)
	add_child(_art)
	set_process(false)

## `pip` is the calling spirit_visual; `soundscape` sounds the toot; `at` moves where the sticker ends.
func play(pip: Node3D, reduced_motion: bool, soundscape: Node = null, at := Rect2()) -> void:
	if _running: return
	close()
	_begin(pip, reduced_motion, soundscape, STILL if reduced_motion else (SHORT if uses > 0 else FULL))
	spot = at
	if not spot.has_area():
		var safe := SafeArea.rect(get_viewport())
		spot = Rect2(safe.position.x + LEFT, safe.end.y - BELOW - SIDE, SIDE, SIDE)
	advance(0.0)

## A call in a talk (BLOWN ..). `seen`: seconds from the toot until the talk may begin.
func call_out(pip: Node3D, way: String, seen: float, reduced_motion: bool, soundscape: Node = null) -> void:
	close()
	_way = way
	var ways := {"blown": BLOWN_SHORT if uses > 0 else BLOWN, "hangs": HANGS, "off": OFF}
	_begin(pip, reduced_motion, soundscape, STILL if reduced_motion and way != "off" else ways[way])
	_ready_at = maxf(float(cue.ready) + (HANG_TIME if way == "blown" else 0.0), float(cue.blow) + seen) if way != "off" else float(cue.ready)
	_take_side()
	advance(0.0)

## The side of the pip the camera sees, as the two stand now.
func _take_side() -> void:
	if is_instance_valid(_pip): _side = -1.0 if (_pip.facing.global_basis.inverse() * _toward()).x < 0.0 else 1.0

func _room_across() -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(_pip): return 1.0
	return -1.0 if camera.unproject_position(_pip.global_position).x > get_viewport().get_visible_rect().size.x * EDGE else 1.0

## Puts the whistle there, upper body space, or at its mirror image.
func _put(at: Transform3D) -> void:
	var mirror := Vector3(_across, 1, 1)
	_whistle.transform = Transform3D(Basis.from_scale(mirror) * at.basis, at.origin * mirror)

## Toward the camera, flat on the ground.
func _toward() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return Vector3(camera.global_basis.z.x, 0, camera.global_basis.z.z) if camera != null else Vector3.BACK

func _begin(pip: Node3D, reduced_motion: bool, soundscape: Node, cues: Dictionary) -> void:
	_pip = pip
	_soundscape = soundscape
	reduced = reduced_motion
	cue = cues
	if _way in ["", "blown"]:
		_short = uses > 0
		uses += 1
	_ready_at = float(cue.ready)
	time = 0.0
	_tooted = false
	_coming = false
	_taps = 0
	_popped = INF
	_gone = false
	_down = false
	_running = true
	_yaw_from = pip.facing.rotation.y
	_yaw_to = _yaw_from
	var camera := get_viewport().get_camera_3d()
	if camera != null and not reduced:
		var toward: Vector3 = (pip.get_parent() as Node3D).global_basis.inverse() * camera.global_basis.z
		_yaw_to = atan2(toward.x, toward.z)
	_whistle = Models.moving(MODEL, "whistle", COLORS, pip.upper_body)
	_whistle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Hung on the pip for the call: no part of its own shape (ending_player.gd _shadow_prop).
	_whistle.set_meta("hung", true)
	visible = true
	set_process(true)

func playing() -> bool:
	return _running

## Seconds until Elder is there.
func time_left() -> float:
	return maxf(_ready_at - time, 0.0) if _running else 0.0

## A card is up over the level: it stands still behind it, unseen.
func hold(on: bool) -> void:
	visible = not on
	set_process(not on)

## Jumps to the end.
func skip() -> void:
	if not _running: return
	time = maxf(time, _ready_at)
	advance(0.0)

## Takes everything away: the panel's own speaker has taken over, or the level is leaving.
func close() -> void:
	_restore_pip()
	_running = false
	time = 0.0
	_way = ""
	_across = 1.0
	_art.visible = false
	set_process(false)

func _exit_tree() -> void:
	_restore_pip()

func _process(delta: float) -> void:
	if _running and not _tooted and not _way.is_empty() and there.is_valid() and not there.call(): return
	advance(delta)

## Where on screen what it calls up springs from, and goes back into.
func mouthpiece() -> Vector2:
	var camera := get_viewport().get_camera_3d()
	return camera.unproject_position(_whistle.global_position) if camera != null and is_instance_valid(_whistle) and _whistle.is_inside_tree() else Vector2.INF

## It is out by a pip's side, or being blown there.
func out() -> bool:
	return is_instance_valid(_whistle)

## One held up goes away with a pop, so many seconds from now, or sooner when it is asked again.
func pop(after := 0.0) -> void:
	if _way == "off": _popped = minf(_popped, time + after)

func advance(delta: float) -> void:
	if not _way.is_empty() and is_instance_valid(_whistle):
		_whistle.visible = time + delta > 0.0
		# It waited for the talk's camera.
		if time == 0.0:
			_take_side()
			if _way == "blown": _across = _room_across()
	if _running:
		time += delta
		if not _tooted and time >= float(cue.blow):
			_tooted = true
			if is_instance_valid(_pip): _sounds_at = _pip.upper_body.to_global(_chamber())
			if is_instance_valid(_soundscape): _soundscape.play_fixed_cue("whistle_toot")
			tooted.emit()
			# Whoever heard it may have put everything away.
			if not _running: return
		if _way.is_empty() and not _short and not reduced and _taps < CANE.size() and time >= float(cue.peek) + CANE[_taps]:
			_taps += 1
			if is_instance_valid(_soundscape): _soundscape.play_fixed_cue("cane_tap")
		if _way.is_empty() and not _coming and time >= float(cue.settle):
			_coming = true
			elder_coming.emit()
		if time >= _ready_at:
			_running = false
			if _way.is_empty():
				_restore_pip()
				ready_to_talk.emit()
			else:
				_let_down()
				_hang(delta)
				answered.emit()
		elif _way.is_empty() or _way == "blown" and time < float(cue.ready): _pose(delta)
		else:
			_let_down()
			_hang(delta)
	else:
		time += delta
		if not _gone and time >= _popped:
			_gone = true
			if is_instance_valid(_soundscape): _soundscape.play_fixed_cue("lifesaver_pop")
		if not _way.is_empty(): _hang(delta)
	_art.visible = true
	_art.queue_redraw()

func _restore_pip() -> void:
	if is_instance_valid(_whistle):
		_whistle.get_parent().remove_child(_whistle)
		_whistle.queue_free()
	_whistle = null
	if _way in ["", "blown"] and (_running or _way.is_empty()): _rest_pip()
	_pip = null

func _rest_pip() -> void:
	if not is_instance_valid(_pip): return
	_pip.pose_whistle(_yaw_from, 0.0, 0.0, 0.0)
	_pip.set_expression(Look.NORMAL, true)

## Blown in a talk: the pip turns back as the whistle goes to the side that is seen then.
func _let_down() -> void:
	if _way != "blown" or _down: return
	_down = true
	_rest_pip()
	_take_side()

## In a talk: down by the pip's side on its cord, swinging a little as it gets there, or held up until it pops.
func _hang(delta: float) -> void:
	if not is_instance_valid(_whistle): return
	var side := _side * _across
	var out_at := Vector3(HANG_AT.x * side, HANG_AT.y, HANG_AT.z)
	var since := time - (float(cue.ready) if _way == "blown" else 0.0)
	var k := 1.0 if reduced else Motion.ease("inout", _span(since, 0.0, HANG_TIME))
	if _way == "off":
		var gone := _span(time, _popped, _popped + POP_TIME) if _gone else 0.0
		if gone >= 1.0:
			_whistle.visible = false
			return
		var rise := 1.0 if reduced else Motion.ease("back", _span(time, 0.0, float(cue.pull)))
		var by := Vector3(HELD_BY.x * side, HELD_BY.y, HELD_BY.z)
		var up := out_at.lerp(by, rise).lerp(by.lerp(HELD_UP, rise), rise)
		var size := lerpf(0.5, 1.0, k) * (1.0 + 0.45 * sin(gone * PI * 0.5)) * (1.0 - Motion.ease("in", gone))
		_put(Transform3D((Basis(Vector3.UP, WHISTLE_TURN) * Basis(Vector3.BACK, WHISTLE_DROOP)).scaled_local(Vector3.ONE * WHISTLE_SIZE * maxf(size, 0.01)), up))
		return
	if _way == "blown" and _running and not reduced and is_instance_valid(_pip): _pip.pose_whistle(lerp_angle(_yaw_to, _yaw_from, k), 0.0, 0.0, delta)
	var from := _mouth() if _way == "blown" else out_at
	var swing := 0.0 if reduced else Motion.settle(since, 0.34, 1.9, 2.6)
	var toot := 0.0 if reduced or _way == "blown" else maxf(Motion.settle(time - float(cue.blow), 0.3, 9.0, 4.5), 0.0) if _tooted else 0.0
	var upright := Basis(Vector3.UP, WHISTLE_TURN).slerp(Basis(Vector3.UP, 0.5 * side), k) * Basis(Vector3.BACK, lerpf(WHISTLE_DROOP, PI * 0.5, k) + swing)
	var scale_ := lerpf(WHISTLE_SIZE if _way == "blown" else HANG_SIZE * 0.5, HANG_SIZE, k) * (1.0 + toot)
	_put(Transform3D(upright.orthonormalized().scaled_local(Vector3.ONE * scale_), from.lerp(out_at, k)))

static func _span(t: float, from: float, to: float) -> float:
	return clampf((t - from) / maxf(to - from, 0.001), 0.0, 1.0)

# ---------------------------------------------------------------- the pip
func _pose(delta: float) -> void:
	if not is_instance_valid(_pip): return
	var pull := float(cue.pull)
	var blow := float(cue.blow)
	var look := float(cue.get("look", INF))
	var yaw := _yaw_from
	var squash := 0.0
	var swell := 0.0
	var mouth := _mouth()
	var at := mouth
	var size := 1.0
	var roll := 0.0
	var face := Look.NORMAL
	if reduced:
		face = Look.HAPPY if time >= blow else Look.NORMAL
	else:
		yaw = lerp_angle(_yaw_from, _yaw_to, Motion.ease("inout", _span(time, 0.0, pull * 0.8)))
		# The whistle comes round from behind: out past the side, up, and into place with a little overshoot.
		var u := _span(time, 0.0, pull)
		var k := Motion.ease("inout", u)
		var behind := Vector3(0.12, 0.3, -0.3)
		var side := Vector3(0.62, 0.56, 0.12)
		at = behind.lerp(side, k).lerp(side.lerp(mouth, k), k)
		size = lerpf(0.5, 1.0, Motion.ease("back", u))
		roll = (1.0 - k) * -2.4
		if not _short:
			# Breathe in: a stretch up and a swell, held for a blink.
			var breath := Motion.ease("out", _span(time, pull, blow - 0.04))
			if time < blow:
				swell = 0.11 * breath
				squash = -0.09 * breath
		var since := time - blow
		if since >= 0.0:
			# Blow: all the air out at once, then a wobble back to rest.
			swell = 0.11 * (1.0 - Motion.ease("out", _span(since, 0.0, 0.16)))
			# In a talk it is at rest by the time it is let down, so it goes from the mouth to the side in one move, at one size.
			var rings := 1.0 if _way.is_empty() else 1.0 - Motion.ease("inout", _span(time, float(cue.ready) - 0.2, float(cue.ready)))
			squash = Motion.settle(since, 0.19, 3.2, 6.0) * rings
			var jiggle := Motion.settle(since, 1.0, 9.0, 4.5) * rings * _span(since, 0.0, 0.08)
			roll += jiggle * 0.28
			size = 1.0 + maxf(jiggle, 0.0) * 0.2
			at += Vector3(0, jiggle * 0.025, absf(jiggle) * 0.03)
			face = Look.HAPPY
		if time < blow and time > pull: face = Look.SQUEEZE
		if _way.is_empty() and not _short and time >= look:
			# Looks round for him, left then right, the whistle let down a little.
			var v := _span(time, look, float(cue.settle))
			yaw = _yaw_to + sin(v * TAU) * 0.75 * (1.0 - _span(v, 0.85, 1.0))
			at += Vector3(0.04, -0.07, 0) * Motion.ease("out", _span(time, look, look + 0.2))
			face = Look.CURIOUS
		if _way.is_empty() and not _short and time >= float(cue.notice):
			face = Look.SURPRISED
		if _way.is_empty():
			# The hint's own: back behind its back before the talk.
			var away := Motion.ease("in", _span(time, float(cue.ready) - 0.26, float(cue.ready)))
			at = at.lerp(behind, away)
			size *= 1.0 - away * 0.7
	_pip.set_expression(face, reduced or _short)
	_pip.pose_whistle(yaw, squash, swell, delta)
	if is_instance_valid(_whistle):
		var turn := Basis(Vector3.UP, WHISTLE_TURN) * Basis(Vector3.BACK, WHISTLE_DROOP + roll)
		_put(Transform3D(turn.scaled_local(Vector3.ONE * WHISTLE_SIZE * size), at))

## Where the mouthpiece meets the face (upper body space): low on the head's front, under the eyes.
func _mouth() -> Vector3:
	return Look.HEAD_CENTER + Meshes.head_surface(Vector3(0.02, -0.17, 0.31))[0]

## Where the notes come out (upper body space): the chamber's end, up and away from the face.
func _chamber() -> Vector3:
	if _way == "hangs": return Vector3(HANG_AT.x * _side, HANG_AT.y, HANG_AT.z)
	return (_mouth() + Basis(Vector3.UP, WHISTLE_TURN) * Vector3(0.3 * WHISTLE_SIZE, -0.02, 0.0)) * Vector3(_across, 1, 1)

# ---------------------------------------------------------------- notes and sticker
func _draw_art() -> void:
	_draw_notes()
	_draw_elder()

func _draw_notes() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(_pip) or not _tooted: return
	var feet := camera.unproject_position(_pip.global_position)
	var tall := feet.distance_to(camera.unproject_position(_pip.global_position + Vector3.UP * 0.9))
	var side := clampf(tall * 0.4, 24.0, 46.0)
	var from := camera.unproject_position(_sounds_at)
	var safe := SafeArea.rect(get_viewport()).grow(-side)
	var times: Array = cue.notes
	for i in times.size():
		var age := time - float(times[i])
		if age < 0.0 or age > NOTE_LIFE: continue
		var u := age / NOTE_LIFE
		var way := Vector2([1.15, 0.7, 1.75][i], [-0.75, -1.65, -0.15][i]) * Vector2(_across, 1)
		var at := from + way * side * (0.5 + 1.0 * Motion.ease("out", u))
		var sway := 0.0
		var grow := Motion.ease("back", _span(age, 0.0, 0.18))
		var fade := 1.0 - _span(u, 0.7, 1.0)
		if reduced:
			at = from + way * side
			grow = 1.0
		else:
			sway = sin(age * 9.0 + i * 2.1) * 0.22
		_note(at.clamp(safe.position, safe.end), side * grow, sway, fade, i == 1)

## An eighth note (or a beamed pair), cream with an ink rim.
func _note(at: Vector2, side: float, turn: float, alpha: float, pair: bool) -> void:
	if side < 1.0: return
	_art.draw_set_transform(at, turn, Vector2.ONE * side / 40.0)
	var heads := [Vector2(-13, 13), Vector2(11, 8)] if pair else [Vector2(-5, 13)]
	for rim: float in [4.0, 0.0]:
		var color := Color(UiTokens.INK if rim > 0.0 else UiTokens.CREAM, alpha)
		for h: Vector2 in heads:
			_art.draw_circle(h, 8.0 + rim, color, true, -1.0, true)
			_art.draw_line(h + Vector2(6, 0), h + Vector2(6, -28), color, 4.5 + rim * 2.0, true)
		if pair: _art.draw_line(heads[0] + Vector2(4, -28), heads[1] + Vector2(8, -28), color, 8.0 + rim * 2.0, true)
		else: _art.draw_polyline(PackedVector2Array([heads[0] + Vector2(6, -28), heads[0] + Vector2(17, -19), heads[0] + Vector2(15, -9)]), color, 5.0 + rim * 2.0, true)
	_art.draw_set_transform(Vector2.ZERO)

## Where the sticker is now: {top left, squash, roll, look}.
func _elder() -> Dictionary:
	var peek := float(cue.peek)
	var settle := float(cue.settle)
	var ready := float(cue.ready)
	var t := minf(time, ready + 2.0)
	var done := {"at": spot.position, "squash": Motion.settle(t - ready, 0.07, 2.4, 7.0) + (0.0 if reduced else sin((time - ready) * 2.6) * 0.012), "roll": 0.0, "look": "normal"}
	if t >= ready or reduced: return done if t >= peek else {}
	if t < peek: return {}
	var bottom := get_viewport().get_visible_rect().end.y
	var hidden := Vector2(spot.position.x, bottom + 8.0)
	# High enough that the biscuit and the chewing show.
	var half := Vector2(spot.position.x, bottom - spot.size.y * 0.8)
	if _short:
		var k := Motion.ease("back", _span(t, peek, ready))
		return {"at": hidden.lerp(spot.position, k), "squash": 0.0, "roll": 0.0, "look": "normal"}
	if t < settle:
		# Two heaves up, the way an old tortoise gets anywhere, then chewing, a swallow, and he notices.
		var first := Motion.ease("inout", _span(t, peek, peek + 0.24))
		var second := Motion.ease("inout", _span(t, peek + 0.34, peek + 0.6))
		var at := hidden.lerp(half, first * 0.85 + second * 0.15)
		var noticed := t >= float(cue.notice)
		var chew := -1.0 if noticed else fmod(maxf(t - peek, 0.0) / 0.34, 1.0)
		var squash := 0.0 if noticed else maxf(sin(chew * TAU), 0.0) * 0.05
		var roll := 0.0 if noticed else sin(chew * TAU) * 0.035 - 0.03
		if noticed:
			squash = Motion.settle(t - float(cue.notice), -0.09, 3.0, 8.0)
			at.y -= Motion.kick(t - float(cue.notice), 0.18) * 12.0
		return {"at": at, "squash": squash, "roll": roll, "look": "normal" if noticed else ("chew_a" if chew < 0.5 else "chew_b"),
			"wake": _span(t, float(cue.notice), float(cue.notice) + WAKE) if noticed else 1.0}
	var u := _span(t, settle, ready)
	var up := half.lerp(spot.position, Motion.ease("back", u))
	return {"at": up, "squash": -sin(u * PI) * 0.06, "roll": 0.0, "look": "normal"}

func _draw_elder() -> void:
	if not _way.is_empty(): return
	var now := _elder()
	if now.is_empty(): return
	var scale_ := Motion.squash(float(now.squash))
	var foot := (now.at as Vector2) + Vector2(spot.size.x * 0.5, spot.size.y)
	_art.draw_set_transform(foot, float(now.roll), Vector2(scale_.x, scale_.y))
	var rect := Rect2(-spot.size.x * 0.5, -spot.size.y, spot.size.x, spot.size.y)
	var chewing := Rect2(rect.position + CHEW.position * spot.size, CHEW.size * spot.size)
	var wake := float(now.get("wake", 1.0))
	if now.look != "normal": _art.draw_texture_rect(STICKERS[now.look], chewing, false)
	else:
		if wake < 1.0: _art.draw_texture_rect(STICKERS.chew_b, chewing, false, Color(1, 1, 1, 1.0 - wake))
		_art.draw_texture_rect(STICKERS.normal, rect, false, Color(1, 1, 1, wake))
	_art.draw_set_transform(Vector2.ZERO)
