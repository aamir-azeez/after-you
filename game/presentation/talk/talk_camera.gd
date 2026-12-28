extends Camera3D
## One perspective camera that can stand exactly where the level's orthographic camera does (a very long lens
## far away) and glide from there to a close low view and back, without a cut or a swap of projection.
## The lens of every close view: long, so a head standing out in front of its body never balloons.
## How much a view shows is its `tall`; the camera stands back as far as that takes.
const LENS := 14.0
## The level camera's, as good as orthographic: the longest there is, for a shorter one moves the edges of a wide view as it takes over.
const FAR_LENS := 1.0
## Set on the world by a scene as it hands the camera back ({"frame", "view"}): a talk opening right after it glides from
## where the scene ended, not from the level's own view (presentation/ending_player.gd).
const FROM_META := "talk_from"
## Everything a talk that holds the level draws over the screen, side by side below the overlay: a scene's bars go under it all.
const SCREEN := "talk_screen"
const BigChange = preload("res://presentation/kit/big_change.gd")
const KICK_SECONDS := 0.35
var now := {}
var _from := {}
var _to := {}
## _to as the move goes there (_level()).
var _end := {}
var _age := 0.0
var _dur := 0.0
## How strong the shake is, and since when.
var _kick := 0.0
var _kicked := KICK_SECONDS

## The level camera as a state: the point it looks at (at height h), its angles, the height of its view there.
static func of_ortho(ortho: Camera3D, h: float = 0.3) -> Dictionary:
	var back := ortho.global_basis.z
	var from := ortho.global_position + ortho.global_basis.x * ortho.h_offset + ortho.global_basis.y * ortho.v_offset
	var aim := from - back * ((from.y - h) / back.y)
	return {"aim": aim, "yaw": atan2(back.x, back.z), "pitch": asin(back.y), "tall": ortho.size, "fov": FAR_LENS}

static func view(aim: Vector3, yaw_deg: float, pitch_deg: float, tall: float, fov_deg: float = LENS) -> Dictionary:
	return {"aim": aim, "yaw": deg_to_rad(yaw_deg), "pitch": deg_to_rad(pitch_deg), "tall": tall, "fov": fov_deg}

func cut(state: Dictionary) -> void:
	now = state.duplicate()
	_to = now
	_end = now
	_dur = 0.0
	_apply()

func go(state: Dictionary, seconds: float) -> void:
	# Already there or on its way: the move goes on as it was, and the next line does not wait for it again.
	if state == _to: return
	_from = _level(now, state.aim.y)
	# From this frame on, for the first of the move comes only with the next.
	now = _from.duplicate()
	_apply()
	_to = state
	_end = _level(state, now.aim.y)
	_age = 0.0
	_dur = seconds

## The level camera's view with its aim at height `y`, along the way it looks: what is at that height is as big as the level's
## camera draws it. Its own aim lies on the lowest floor, and a move from there to a deck high over it would go by way of what is
## under the deck.
static func _level(state: Dictionary, y: float) -> Dictionary:
	if float(state.fov) > FAR_LENS: return state.duplicate()
	var back: Vector3 = (stands(state) - state.aim).normalized()
	return state.merged({"aim": state.aim + back * ((y - state.aim.y) / back.y)}, true) if back.y > 0.05 else state.duplicate()

## Whether the middle of `state` is out of the picture of both that view and the one now, on a screen `aspect` wide: a glide
## there would only show the empty level between.
func far_from(state: Dictionary, aspect: float) -> bool:
	var level := _level(now, state.aim.y)
	var away: Vector3 = state.aim - level.aim
	var across := Vector3(cos(state.yaw), 0, -sin(state.yaw))
	var up := (stands(state) - (state.aim as Vector3)).normalized().cross(across)
	var tall := maxf(state.tall, now.tall) * 0.5
	return absf(away.dot(across)) > tall * aspect or absf(away.dot(up)) > tall

## The last move is over.
func arrived() -> bool:
	return _dur <= 0.0 or _age >= _dur

func kick(gain: float) -> void:
	_kick = gain
	_kicked = 0.0

func _process(delta: float) -> void:
	var kicked := _kicked < KICK_SECONDS
	_kicked = minf(_kicked + delta, KICK_SECONDS)
	if _dur <= 0.0:
		if kicked: _apply()
		return
	_age = minf(_age + delta, _dur)
	var x := _age / _dur
	var k := x * x * x * (x * (x * 6.0 - 15.0) + 10.0)
	# The lens stays long until the view is nearly close, so the perspective never balloons on the way.
	var lens := k * k
	if float(_end.fov) < float(_from.fov): lens = 1.0 - (1.0 - k) * (1.0 - k)
	now.aim = (_from.aim as Vector3).lerp(_end.aim, k)
	now.yaw = lerp_angle(_from.yaw, _end.yaw, k)
	now.pitch = lerpf(_from.pitch, _end.pitch, k)
	now.tall = exp(lerpf(log(_from.tall), log(_end.tall), k))
	now.fov = lerpf(_from.fov, _end.fov, lens)
	if _age >= _dur: _dur = 0.0
	_apply()

static func _back_of(state: Dictionary) -> float:
	return float(state.tall) / (2.0 * tan(deg_to_rad(state.fov) * 0.5))

## Where the camera stands for `state`.
static func stands(state: Dictionary) -> Vector3:
	return state.aim + Vector3(sin(state.yaw) * cos(state.pitch), sin(state.pitch), cos(state.yaw) * cos(state.pitch)) * _back_of(state)

func _apply() -> void:
	fov = now.fov
	var dist := _back_of(now)
	look_at_from_position(stands(now), now.aim)
	var sway := BigChange.kick(_kicked, KICK_SECONDS, _kick, 0) * float(now.tall)
	if sway != Vector2.ZERO: position += basis.x * sway.x + basis.y * sway.y
	near = clampf(dist - 40.0, 0.05, 400.0)
	far = dist + 300.0
