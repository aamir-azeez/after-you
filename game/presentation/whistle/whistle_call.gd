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
	"notes": [0.66, 0.8, 0.95]}
const SHORT := {"pull": 0.14, "blow": 0.16, "look": 0.45, "peek": 0.32, "notice": 0.32, "settle": 0.62, "ready": 0.92,
	"notes": [0.18, 0.3]}
const STILL := {"pull": 0.0, "blow": 0.05, "look": 0.6, "peek": 0.45, "notice": 0.45, "settle": 0.45, "ready": 0.6,
	"notes": [0.05]}
const NOTE_LIFE := 0.8
## His cane taps as he heaves himself up, seconds after he starts (the first, long version only).
const CANE := [0.05, 0.39]
## Seconds the chewing drawing takes to become his own face as he notices.
const WAKE := 0.14

signal elder_coming
signal ready_to_talk

var uses := 0
var time := 0.0
var cue: Dictionary = FULL
var reduced := false
## Where the sticker ends, in the canvas (the talk panel's speaker spot unless play() is given one).
var spot := Rect2()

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
	_pip = pip
	_soundscape = soundscape
	reduced = reduced_motion
	_short = uses > 0
	uses += 1
	cue = STILL if reduced else (SHORT if _short else FULL)
	spot = at
	if not spot.has_area():
		var safe := SafeArea.rect(get_viewport())
		spot = Rect2(safe.position.x + LEFT, safe.end.y - BELOW - SIDE, SIDE, SIDE)
	time = 0.0
	_tooted = false
	_coming = false
	_taps = 0
	_running = true
	_yaw_from = pip.facing.rotation.y
	_yaw_to = _yaw_from
	var camera := get_viewport().get_camera_3d()
	if camera != null and not reduced:
		var toward: Vector3 = (pip.get_parent() as Node3D).global_basis.inverse() * camera.global_basis.z
		_yaw_to = atan2(toward.x, toward.z)
	_whistle = Models.moving(MODEL, "whistle", COLORS, pip.upper_body)
	_whistle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = true
	set_process(true)
	advance(0.0)

func playing() -> bool:
	return _running

## Seconds until Elder is there.
func time_left() -> float:
	return maxf(float(cue.ready) - time, 0.0) if _running else 0.0

## A card is up over the level: it stands still behind it, unseen.
func hold(on: bool) -> void:
	visible = not on
	set_process(not on)

## Jumps to the end.
func skip() -> void:
	if not _running: return
	time = float(cue.ready)
	advance(0.0)

## Takes everything away: the panel's own speaker has taken over, or the level is leaving.
func close() -> void:
	_running = false
	time = 0.0
	_restore_pip()
	_art.visible = false
	set_process(false)

func _exit_tree() -> void:
	_restore_pip()

func _process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	if _running:
		time += delta
		if not _tooted and time >= float(cue.blow):
			_tooted = true
			if is_instance_valid(_soundscape): _soundscape.play_fixed_cue("whistle_toot")
		if not _short and not reduced and _taps < CANE.size() and time >= float(cue.peek) + CANE[_taps]:
			_taps += 1
			if is_instance_valid(_soundscape): _soundscape.play_fixed_cue("cane_tap")
		if not _coming and time >= float(cue.settle):
			_coming = true
			elder_coming.emit()
		if time >= float(cue.ready):
			_running = false
			_restore_pip()
			ready_to_talk.emit()
		else:
			_pose(delta)
	else:
		time += delta
	_art.visible = true
	_art.queue_redraw()

func _restore_pip() -> void:
	if is_instance_valid(_whistle):
		_whistle.get_parent().remove_child(_whistle)
		_whistle.queue_free()
	_whistle = null
	if is_instance_valid(_pip):
		_pip.pose_whistle(_yaw_from, 0.0, 0.0, 0.0)
		_pip.set_expression(Look.NORMAL, true)
	_pip = null

static func _span(t: float, from: float, to: float) -> float:
	return clampf((t - from) / maxf(to - from, 0.001), 0.0, 1.0)

# ---------------------------------------------------------------- the pip
func _pose(delta: float) -> void:
	if not is_instance_valid(_pip): return
	var pull := float(cue.pull)
	var blow := float(cue.blow)
	var look := float(cue.look)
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
			squash = Motion.settle(since, 0.19, 3.2, 6.0)
			var jiggle := Motion.settle(since, 1.0, 9.0, 4.5)
			roll += jiggle * 0.28
			size = 1.0 + maxf(jiggle, 0.0) * 0.2
			at += Vector3(0, jiggle * 0.025, absf(jiggle) * 0.03)
			face = Look.HAPPY
		if time < blow and time > pull: face = Look.SQUEEZE
		if not _short and time >= look:
			# Looks round for him, left then right, the whistle let down a little.
			var v := _span(time, look, float(cue.settle))
			yaw = _yaw_to + sin(v * TAU) * 0.75 * (1.0 - _span(v, 0.85, 1.0))
			at += Vector3(0.04, -0.07, 0) * Motion.ease("out", _span(time, look, look + 0.2))
			face = Look.CURIOUS
		if not _short and time >= float(cue.notice):
			face = Look.SURPRISED
		# Back behind its back before the talk.
		var away := Motion.ease("in", _span(time, float(cue.ready) - 0.26, float(cue.ready)))
		at = at.lerp(behind, away)
		size *= 1.0 - away * 0.7
	_pip.set_expression(face, reduced or _short)
	_pip.pose_whistle(yaw, squash, swell, delta)
	if is_instance_valid(_whistle):
		var turn := Basis(Vector3.UP, WHISTLE_TURN) * Basis(Vector3.BACK, WHISTLE_DROOP + roll)
		_whistle.transform = Transform3D(turn.scaled_local(Vector3.ONE * WHISTLE_SIZE * size), at)

## Where the mouthpiece meets the face (upper body space): low on the head's front, under the eyes.
func _mouth() -> Vector3:
	return Look.HEAD_CENTER + Meshes.head_surface(Vector3(0.02, -0.17, 0.31))[0]

# ---------------------------------------------------------------- notes and sticker
func _draw_art() -> void:
	_draw_notes()
	_draw_elder()

func _draw_notes() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(_pip): return
	var feet := camera.unproject_position(_pip.global_position)
	var tall := feet.distance_to(camera.unproject_position(_pip.global_position + Vector3.UP * 0.9))
	var side := clampf(tall * 0.4, 24.0, 46.0)
	# Out of the chamber end, up and away from the face.
	var chamber := _mouth() + Basis(Vector3.UP, WHISTLE_TURN) * Vector3(0.3 * WHISTLE_SIZE, -0.02, 0.0)
	var from := camera.unproject_position(_pip.upper_body.to_global(chamber))
	var safe := SafeArea.rect(get_viewport()).grow(-side)
	var times: Array = cue.notes
	for i in times.size():
		var age := time - float(times[i])
		if age < 0.0 or age > NOTE_LIFE: continue
		var u := age / NOTE_LIFE
		var way := Vector2([1.15, 0.7, 1.75][i], [-0.75, -1.65, -0.15][i])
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
