extends RefCounted
## World kit: a drowning or a fall on any chapter world (presentation/
## cooperative_world.gd hosts one for every world; never a copy). The snapshot's
## "drowned": {slot, route} (the journey rules: a crossing shut under a pip,
## or a sinking stone pushed under) sends that spirit under the water of the
## body its crossing stands in, with the knocked-out face; a ring spreads and
## bubbles rise where it went down, and the camera eases over to it (snapping
## under Reduce motion), so a drowning off screen is seen before the card. A
## fall (the same "drowned" with "fell": a spirit walked off a stepping stone
## its water left standing tall) shows the same way through the same path: the
## spirit wobbles at the stone's edge, drops in front of it to bob half in the
## water below with a small splash and a bump, dizzy. A snapshot without
## either (a retry, a replay seeking back) puts it all away again. A fall into
## the sky (the drowned record with "sky": a pip whose floor went from under it
## away from any water, core/physical/runtime.gd _keep_footing) is a fall away:
## the pip startles and wobbles where it stood, then tumbles down under the
## island with a little spin, shrinking and fading out of view, and a soft
## puff of the kit's cream blooms where it went. Reduce motion skips the
## wobble and the tumble: the pip fades out where it stood, the puff still.
## Where the world has soft ground under it (its soft_ground(): the mud of a cart's track, kit/cart_track.gd) a fall into the sky
## ends there instead, through the same path as a drowning: a splash in the mud's own colour, and the pip stuck in it up to its eyes.
## A pip knocked off (show()'s `shoved`, a point past its floor's edge, such
## as a swinging bucket's shove, kit/pieces/swing.gd) is first shoved over
## the edge, toppling that way (SHOVE), and falls away, drowns or lands from
## there, so it never drops through the floor it stood on. One its friend
## bonked off (the record's "bonked") hops up and over whatever stands along
## the side first, a crossing's ropes or a wall that holds the water (OVER),
## and comes down clear of what stands beyond it (landing).
## A dropped item (the drowned record with "dropped": a pip carrying something
## stepped onto a crossing needing both hands) keeps the pip where it stands,
## startled, with the camera on it; the item itself is let go and lands at
## the crossing's foot through the world's own set-down
## (journey_world _present_items, from the snapshot's items).
## A floated item (the record with "floated": a current carried it off for
## good) shows the pip the same way; the item drifts off through the world's
## own current raft (kit/pieces/current.gd).
## Live play,
## the memory and a replay show the same, because it reads only the snapshot.
## Presentation only.
const SpiritLook = preload("res://presentation/spirit_look.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const Fade = preload("res://presentation/kit/fade.gd")
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const WalkReach = preload("res://presentation/kit/walk_reach.gd")
const SplashBurst = preload("res://presentation/kit/splash_burst.gd")
## How far under the water a drowned spirit sinks (metres).
const DEPTH := 0.55
## Bubbles rising where a spirit went under: [x offset, z offset, start phase
## (0..1 of the rise), radius] in metres. Fixed, so live play and any replay
## of the same drowning show the same bubbles; Reduce motion holds them still.
const BUBBLES := [[0.10, 0.04, 0.0, 0.045], [-0.09, -0.03, 0.35, 0.035], [0.02, -0.08, 0.7, 0.03], [-0.13, 0.06, 0.15, 0.025]]
const BUBBLE_RISE := 0.55
const BUBBLE_SPEED := 0.45
## How fast the ring spreads (scale a second) and how far.
const RING_GROW := 1.6
const RING_MOST := 3.0
## A fall: how long the spirit wobbles at the edge first (s), how far it rolls
## and how fast; then where it lands, this far in front of where it stood
## (toward the camera) and this far under the water's face (m).
const WOBBLE := 0.4
const WOBBLE_TILT := 0.32
const WOBBLE_RATE := 26.0
const FALL_OUT := 0.34
const FALL_SINK := 0.14
## A fall away into the sky (s, m, radians): the startled wobble and its hop,
## then the tumble: how long, how far it drops (easing in, as a fall does),
## how far it drifts toward the camera, how far it rolls end over end and
## turns round, and the share of the tumble, at its end, it fades over.
## Reduce motion fades it in place over AWAY_FADE.
const AWAY_WOBBLE := 0.45
const AWAY_HOP := 0.07
const AWAY_TUMBLE := 1.15
const AWAY_DROP := 3.2
const AWAY_OUT := 0.45
const AWAY_ROLL := 3.4
const AWAY_TURN := 1.6
const AWAY_FADE_SHARE := 0.35
const AWAY_FADE := 0.3
## A shove off the edge (s, m, radians): how long it takes (an ease out), the
## hop over the edge and how far the pip tips over toward where it goes.
const SHOVE := 0.3
const SHOVE_HOP := 0.12
const SHOVE_TIP := 0.9
## A bonk off the side (s, m, share of it): how long the hop up and over takes, how far over the
## top of what stands there the pip goes, and when in it the pip starts across.
const OVER := 0.42
const OVER_CLEAR := 0.16
const OVER_FROM := 0.3
## Where it comes down it slides along the side, further out or, last, nearer in (m) to fall
## clear of every wall and floor beside it (landing); half as wide as DOWN_HALF, a little inside
## its body, so a tight pocket of water still takes it.
const SLIDES := [0.0, 0.12, -0.12, 0.24, -0.24, 0.36, -0.36, 0.48, -0.48, 0.6, -0.6]
const FURTHER := [0.0, 0.16, 0.32, 0.48, -0.13]
const DOWN_HALF := 0.21
const ENDS_WITHIN := 1.2
## The puff where it went: [x offset, y offset, z offset, radius] in metres,
## fixed so every replay blooms alike; it grows this much over its life (s).
const PUFF := [[0.0, 0.0, 0.0, 0.11], [0.12, 0.04, 0.03, 0.08], [-0.11, 0.05, -0.02, 0.085], [0.04, 0.11, -0.06, 0.07], [-0.05, -0.06, 0.07, 0.075]]
const PUFF_GROW := 1.8
const PUFF_LIFE := 0.6
## A knocked pip that drowns: after the shove it drops to the water under this pull (m/s squared),
## drifting on this far past the edge and tumbling this much, then sinks under the surface over SINK
## seconds; its splash is sized to a pip (m).
const FALL_PULL := 9.8
const FALL_DRIFT := 0.25
const FALL_ROLL := 2.2
const SINK := 0.3
const SPLASH_SIZE := 0.5

var _world: Node3D
## Built once on the first drowning of a stage and reused.
var ring: MeshInstance3D
var bubbles: Array[MeshInstance3D] = []
## The slot drowned now ("" none), the water surface it went under, and how
## long the bubbles have risen.
var slot := ""
var _surface := 0.0
## The soft ground it went into ({"y" (m), "color", "sinks" (m)}), {} for water or none, and the colour the ring and bubbles have.
var _soft: Dictionary = {}
var _tone := Parts.CREAM
var _age := 0.0
## A fall: whether the spirit shown fell rather than drowned, where it stood
## (over its snapshot place by the stone's lift), where it lands, and whether
## it has.
var _fell := false
var _top := Vector3.ZERO
var _landing := Vector3.ZERO
var _landed := false
## A fall away into the sky: whether the spirit shown falls away, the puff's
## balls (built once a stage), and each faded part's own see-through amount
## before it, to give back.
var _away := false
## Where a knocked pip is shoved to before it falls (its place when not shoved).
var _shoved := Vector3.ZERO
## How high over its floor a bonked off pip goes over the side (0 for any other shove).
var _lift := 0.0
## How far a knocked pip drifts on as it falls.
var _drift := FALL_DRIFT
## How far the pip was already rolled (radians) when it fell, a car's tip: the shove's topple starts from there.
var _rolled := 0.0
## A dropped item: whether the spirit shown is startled by its drop.
var _dropped := false
var puff: Array[MeshInstance3D] = []
## A knocked pip that drowns: whether the spirit shown is on its way (shoved, dropping, splashing,
## sinking), how long its drop takes, where it ends under the water, and its splash.
var _knocked := false
var _fall_time := 0.0
var _sunk := Vector3.ZERO
var _burst: RefCounted
## The falling spirit's fade (kit/fade.gd), and each puff ball's.
var _faded: RefCounted
var _puff_fades: Dictionary = {}

func _init(world: Node3D) -> void:
	_world = world

## A new stage: the face goes back (actors outlive a stage) and the ring and
## bubbles, built under the old terrain, are forgotten.
func forget() -> void:
	if not slot.is_empty(): clear()
	ring = null
	bubbles.clear()
	puff.clear()
	_puff_fades.clear()

## Each snapshot: its "drowned" ({} for none), and where the pip is shoved to
## first when it was knocked off (terrain space, null for none).
func show(drowned: Dictionary, shoved: Variant = null) -> void:
	var actors: Dictionary = _world.actors
	if drowned.is_empty() or not actors.has(str(drowned.get("slot", ""))):
		if not slot.is_empty(): clear()
		return
	var drowning := str(drowned.slot)
	_world.camera_focus = drowning
	if drowned.has("dropped") or drowned.has("floated") or drowned.has("thrown"):
		_show_dropped(drowning)
		return
	if slot != drowning:
		_lift = 0.0
		_drift = FALL_DRIFT
		_soft = _world.soft_ground(shoved if shoved is Vector3 else _world.actor_targets[drowning]) if drowned.has("sky") else {}
	# A world with no water to go into shows any loss as a fall away.
	if _soft.is_empty() and (drowned.has("sky") or not "waters" in _world):
		_show_fall_away(drowning, shoved, drowned.has("bonked"), str(drowned.get("route", "")))
		return
	var surface := _surface_of(str(drowned.get("route", "")), drowning) if _soft.is_empty() else float(_soft.y)
	if drowned.has("fell") and _soft.is_empty():
		_show_fall(drowning, surface)
		return
	if not _world.reduced_motion and (shoved is Vector3 or not _soft.is_empty()):
		_show_knocked(drowning, surface, shoved if shoved is Vector3 else _world.actor_targets[drowning], drowned.has("bonked"), str(drowned.get("route", "")))
		return
	var target: Vector3 = _world.actor_targets[drowning]
	if shoved is Vector3: target = Vector3(shoved.x, target.y, shoved.z)
	target.y = minf(target.y, surface) - _sinks()
	_world.actor_targets[drowning] = target
	if slot == drowning: return
	slot = drowning
	_surface = surface
	_age = 0.0
	# A held face, so a replay seek keeps it; a doze would outrank it, so none.
	var spirit: Node3D = actors[drowning]
	if spirit.pose() == &"doze": spirit.set_pose(&"rest", {}, true)
	spirit.set_expression(SpiritLook.KNOCKED_OUT, _world.reduced_motion)
	_build()
	_splash(target)
	for index in range(bubbles.size()):
		var spec: Array = BUBBLES[index]
		bubbles[index].position = Vector3(target.x + float(spec[0]), 0.0, target.z + float(spec[1]))
		bubbles[index].visible = true
	_rise()

## A knocked pip that drowns: shoved over the edge toppling, it drops to the water
## below (the height it falls from sets how long), splashes in and sinks, the ring
## and bubbles then as for any drowning. advance plays it from its age, so a
## replay and the live turn show the same.
func _show_knocked(falling: String, surface: float, shoved: Vector3, bonked: bool, route: String) -> void:
	if slot == falling and _knocked:
		_place_knocked()
		return
	if not slot.is_empty(): clear()
	slot = falling
	_knocked = true
	_surface = surface
	_age = 0.0
	_top = _world.actor_targets[falling]
	_shoved = Vector3(shoved.x, _top.y, shoved.z)
	if bonked: _go_over(route)
	_fall_time = sqrt(2.0 * maxf(_shoved.y + _lift - surface, 0.1) / FALL_PULL)
	_sunk = Vector3(_shoved.x, minf(_shoved.y, surface) - _sinks(), _shoved.z)
	var spirit: Node3D = _world.actors[falling]
	if spirit.pose() == &"doze": spirit.set_pose(&"rest", {}, true)
	spirit.set_expression(SpiritLook.SURPRISED, false)
	_build()
	ring.visible = false
	for bubble: MeshInstance3D in bubbles: bubble.visible = false
	_place_knocked()

## The knocked pip at `_age`: the shove, the drop, the splash the moment it
## reaches the water, the sink. The pip is drawn where its target is.
func _place_knocked() -> void:
	var spirit: Node3D = _world.actors[slot]
	var push := _shoved - _top
	var way := push.normalized() if push.length() > 0.01 else Vector3.ZERO
	var at := _top
	if _age < _shove_time():
		var across := _shove_across()
		at = _shove_at(push, across)
		spirit.rotation = _tip(push, SHOVE_TIP * across) if way != Vector3.ZERO else Vector3.ZERO
	else:
		var drop := _age - _shove_time()
		var share := clampf(drop / _fall_time, 0.0, 1.0)
		at = _shoved + way * _drift * share
		at.y = lerpf(_shoved.y + _lift, _surface, share * share)
		spirit.rotation = (_tip(push, SHOVE_TIP + FALL_ROLL * share * share) if way != Vector3.ZERO else Vector3.ZERO) + Vector3(0.0, AWAY_TURN * share, 0.0)
		if drop >= _fall_time:
			at.y = lerpf(_surface, _sunk.y, clampf((drop - _fall_time) / SINK, 0.0, 1.0))
			if not ring.visible: _land_knocked(at)
	spirit.position = at
	_world.actor_targets[slot] = at

func _shove_time() -> float:
	return OVER if _lift > 0.0 else SHOVE

## How much of the way over the edge the shove has gone at `_age`.
func _shove_across() -> float:
	var share := _age / _shove_time()
	return smoothstep(OVER_FROM, 1.0, share) if _lift > 0.0 else 1.0 - (1.0 - share) * (1.0 - share)

## Where the pip is then: over what stands along the side it is up before it is across.
func _shove_at(push: Vector3, across: float) -> Vector3:
	var share := _age / _shove_time()
	var left := maxf(1.0 - 2.0 * share, 0.0)
	return _top + push * across + Vector3(0.0, _lift * (1.0 - left * left) if _lift > 0.0 else SHOVE_HOP * sin(PI * share), 0.0)

## A bonked off pip's way over the side of the floor `route`, from `_top`: where it comes down,
## and how high it goes. Where walls stand all over that side it takes the other, or an end of
## the floor no further than ENDS_WITHIN, if that is clear.
func _go_over(route: String) -> void:
	var walls := _walls()
	var solid: Array[Rect2] = []
	for wall: AABB in walls: solid.append(Rect2(wall.position.x, wall.position.z, wall.size.x, wall.size.z))
	var level: Dictionary = _world.chapter_definition
	var ways: Array[Vector3] = [_shoved]
	for floor: Dictionary in level.get("islands", []) + level.get("bridges", []) + level.get("stairs", []):
		var rect: Array = floor.rect_cm
		var box := Rect2(float(rect[0]) / 100.0, float(rect[1]) / 100.0, float(rect[2] - rect[0]) / 100.0, float(rect[3] - rect[1]) / 100.0)
		solid.append(box.grow(WalkReach.REACH_CM / 100.0))
		if str(floor.id) != route: continue
		var past := box.grow(PipContact.OVER_CM / 100.0)
		var sides: Array[Vector3] = [Vector3(past.position.x, _top.y, _top.z), Vector3(past.end.x, _top.y, _top.z), Vector3(_top.x, _top.y, past.position.y), Vector3(_top.x, _top.y, past.end.y)]
		if absf(_shoved.x - _top.x) < absf(_shoved.z - _top.z): sides = [sides[2], sides[3], sides[0], sides[1]]
		ways.append_array(sides.slice(0, 2))
		ways.append_array(sides.slice(2).filter(func(end: Vector3) -> bool: return end.distance_to(_top) <= ENDS_WITHIN))
	var down: Array = []
	for to: Vector3 in ways:
		if down.is_empty(): down = landing(_top, to, solid)
	if not down.is_empty():
		_shoved = down[0]
		_drift = down[1]
	_lift = lift_over(_top, _shoved, walls)

## [where a pip going over from `from` toward `to` comes down, how far it drifts on]: the nearest
## spot to `to` where its body falls past none of `solid` (m, from above); [] where there is none.
static func landing(from: Vector3, to: Vector3, solid: Array[Rect2]) -> Array:
	var way := (to - from).normalized()
	var along := Vector3(-way.z, 0.0, way.x)
	var most := Rect2(to.x, to.z, 0.0, 0.0).grow(DOWN_HALF + 1.0)
	var near := solid.filter(func(box: Rect2) -> bool: return box.intersects(most))
	for drift: float in [FALL_DRIFT, 0.0]:
		for further: float in FURTHER:
			for slide: float in SLIDES:
				var at := to + along * slide + way * further
				var end := at + (at - from).normalized() * drift
				var body := Rect2(minf(at.x, end.x), minf(at.z, end.z), absf(end.x - at.x), absf(end.z - at.z)).grow(DOWN_HALF)
				if not near.any(func(box: Rect2) -> bool: return box.intersects(body)): return [at, drift]
	return []

## How high over its floor a pip bonked from `from` past the side to `to` goes: over a crossing's
## hand ropes, and over the top of every one of `walls` (terrain space) in its way.
static func lift_over(from: Vector3, to: Vector3, walls: Array[AABB]) -> float:
	var half := PipContact.BODY_HALF_CM / 100.0
	var way := Rect2(minf(from.x, to.x), minf(from.z, to.z), absf(to.x - from.x), absf(to.z - from.z)).grow(half)
	var top := Deck.RAIL_HEIGHT
	for wall: AABB in walls:
		if way.intersects(Rect2(wall.position.x, wall.position.z, wall.size.x, wall.size.z)): top = maxf(top, wall.end.y - from.y)
	return top + OVER_CLEAR

## The walls that hold the world's water (kit/water_bodies.gd).
func _walls() -> Array[AABB]:
	var none: Array[AABB] = []
	return _world.waters.standing_walls() if "waters" in _world and _world.waters != null else none

## It reaches the water: the burst, the knocked-out face, the ring and bubbles.
func _land_knocked(at: Vector3) -> void:
	var spirit: Node3D = _world.actors[slot]
	_burst = SplashBurst.start(_world.terrain, Vector3(at.x, _surface + 0.02, at.z), SPLASH_SIZE, false, _soft.get("color", Color.WHITE))
	spirit.set_expression(SpiritLook.KNOCKED_OUT, false)
	spirit.rotation = Vector3.ZERO
	_splash(at)
	for index in range(bubbles.size()):
		var spec: Array = BUBBLES[index]
		bubbles[index].position = Vector3(at.x + float(spec[0]), 0.0, at.z + float(spec[1]))
		bubbles[index].visible = true
	_rise()

## A dropped item: the pip stays put, startled (a held face, so a replay
## seek keeps it).
func _show_dropped(dropping: String) -> void:
	if slot == dropping and _dropped: return
	if not slot.is_empty(): clear()
	slot = dropping
	_dropped = true
	var spirit: Node3D = _world.actors[dropping]
	if spirit.pose() == &"doze": spirit.set_pose(&"rest", {}, true)
	spirit.set_expression(SpiritLook.SURPRISED, _world.reduced_motion)

## A fall: on top of its stone while it wobbles, then landed in the water in
## front of it (at once under Reduce motion, which never wobbles).
func _show_fall(falling: String, surface: float) -> void:
	var at: Vector3 = _world.actor_targets[falling]
	if slot != falling:
		slot = falling
		_fell = true
		_landed = false
		_surface = surface
		_age = 0.0
		_top = at + Vector3(0.0, _world.stone_lift(falling), 0.0)
		_landing = Vector3(at.x, surface - FALL_SINK, at.z + FALL_OUT)
		var spirit: Node3D = _world.actors[falling]
		if spirit.pose() == &"doze": spirit.set_pose(&"rest", {}, true)
		spirit.set_expression(SpiritLook.DIZZY, _world.reduced_motion)
		_build()
		ring.visible = false
		for bubble: MeshInstance3D in bubbles: bubble.visible = false
	if _world.reduced_motion and not _landed: _land()
	_world.actor_targets[falling] = _landing if _landed else _top

## A fall away: it starts where its snapshot has it, startled (shoved over
## the edge to `shoved` first when knocked off); advance plays the rest (a
## fade in place under Reduce motion).
func _show_fall_away(falling: String, shoved: Variant = null, bonked: bool = false, route: String = "") -> void:
	if slot == falling and _away:
		_place_away()
		return
	if not slot.is_empty(): clear()
	slot = falling
	_away = true
	_age = 0.0
	_top = _world.actor_targets[falling]
	_shoved = Vector3(shoved.x, _top.y, shoved.z) if shoved is Vector3 else _top
	if bonked and shoved is Vector3: _go_over(route)
	var spirit: Node3D = _world.actors[falling]
	_rolled = absf(spirit.rotation.z)
	if spirit.pose() == &"doze": spirit.set_pose(&"rest", {}, true)
	spirit.set_expression(SpiritLook.SURPRISED, _world.reduced_motion)
	if _faded != null: _faded.restore()
	_faded = Fade.new(spirit)
	if puff.is_empty() or not is_instance_valid(puff[0]):
		puff.clear()
		_puff_fades.clear()
		for spec: Array in PUFF:
			var ball: MeshInstance3D = _world.sphere(float(spec[3]), Color(Parts.CREAM, 0.8), Vector3.ZERO, _world.terrain)
			ball.name = "FallPuff"
			ball.visible = false
			puff.append(ball)
	_place_away()

## The falling spirit and its puff at `_age` into the fall: the wobble (or
## the shove over the edge), then the tumble (or the fade in place under
## Reduce motion). The spirit is drawn where its target is, so the world's
## easing adds nothing.
func _place_away() -> void:
	var spirit: Node3D = _world.actors[slot]
	var at := _top
	var fade := 0.0
	var size := 1.0
	var reduced: bool = _world.reduced_motion
	var push := _shoved - _top
	var shoved := push.length() > 0.01
	if reduced:
		fade = clampf(_age / AWAY_FADE, 0.0, 1.0)
		spirit.rotation = Vector3.ZERO
	elif shoved and _age < _shove_time():
		# Shoved over the edge, toppling that way as it goes.
		var across := _shove_across()
		at = _shove_at(push, across)
		spirit.rotation = _tip(push, lerpf(_rolled, SHOVE_TIP, across))
	elif shoved:
		at = _shoved + Vector3(0.0, _lift, 0.0)
		var share := clampf((_age - _shove_time()) / AWAY_TUMBLE, 0.0, 1.0)
		at += push.normalized() * AWAY_OUT * share + Vector3(0.0, -AWAY_DROP * share * share, 0.0)
		spirit.rotation = _tip(push, SHOVE_TIP + AWAY_ROLL * share * share) + Vector3(0.0, AWAY_TURN * share, 0.0)
		size = 1.0 - 0.85 * share * share
		fade = clampf((share - (1.0 - AWAY_FADE_SHARE)) / AWAY_FADE_SHARE, 0.0, 1.0)
	elif _age < AWAY_WOBBLE:
		var share := _age / AWAY_WOBBLE
		at.y += AWAY_HOP * sin(PI * share)
		spirit.rotation = Vector3(0.0, 0.0, sin(_age * WOBBLE_RATE) * WOBBLE_TILT * (1.0 - share))
	else:
		var share := clampf((_age - AWAY_WOBBLE) / AWAY_TUMBLE, 0.0, 1.0)
		at += Vector3(0.0, -AWAY_DROP * share * share, AWAY_OUT * share)
		spirit.rotation = Vector3(AWAY_ROLL * share * share, AWAY_TURN * share, 0.0)
		size = 1.0 - 0.85 * share * share
		fade = clampf((share - (1.0 - AWAY_FADE_SHARE)) / AWAY_FADE_SHARE, 0.0, 1.0)
	spirit.scale = Vector3.ONE * maxf(size, 0.01)
	spirit.position = at
	_world.actor_targets[slot] = at
	_faded.set_alpha(1.0 - fade)
	# The puff blooms as the pip fades out, where it is then.
	var bloomed: bool = not puff.is_empty() and puff[0].visible
	var since := _age - (AWAY_FADE if reduced else (_shove_time() if shoved else AWAY_WOBBLE) + AWAY_TUMBLE * (1.0 - AWAY_FADE_SHARE * 0.5))
	for index in range(puff.size()):
		var ball := puff[index]
		var spec: Array = PUFF[index]
		ball.visible = since >= 0.0 and (reduced or since < PUFF_LIFE)
		if not ball.visible: continue
		var bloom := 1.0 if reduced else clampf(since / PUFF_LIFE, 0.0, 1.0)
		ball.position = at + Vector3(float(spec[0]), float(spec[1]) + 0.15, float(spec[2])) * (1.0 + bloom)
		ball.scale = Vector3.ONE * (1.0 + PUFF_GROW * bloom)
		_puff_fade(ball).set_alpha(0.6 if reduced else 1.0 - bloom)
	if since >= 0.0 and since < PUFF_LIFE and not bloomed: _impact(&"thud", at)

## The kit/fade.gd fade of puff ball `ball`, made when it first blooms.
func _puff_fade(ball: MeshInstance3D) -> RefCounted:
	if not _puff_fades.has(ball): _puff_fades[ball] = Fade.new(ball)
	return _puff_fades[ball]

## A spirit tipped over by `angle` (radians) toward `push` (its rotation).
static func _tip(push: Vector3, angle: float) -> Vector3:
	var way := Vector2(push.x, push.z).normalized()
	return Vector3(way.y * angle, 0.0, -way.x * angle)

## Whether spirit `role` is falling away or knocked off now: the kit draws it,
## nothing carries or tilts it.
func falling_away(role: String) -> bool:
	return (_away or _knocked) and slot == role

func _land() -> void:
	_landed = true
	var spirit: Node3D = _world.actors[slot]
	spirit.rotation.z = 0.0
	spirit.play_bump(_world.reduced_motion)
	_world.actor_targets[slot] = _landing
	_splash(_landing)

## The ring and bubbles, built once on the first drowning or fall of a stage.
func _build() -> void:
	var tone: Color = _soft.get("color", Parts.CREAM)
	if is_instance_valid(ring) and _tone == tone: return
	if is_instance_valid(ring):
		for old: MeshInstance3D in [ring] + bubbles: old.queue_free()
		bubbles.clear()
	_tone = tone
	ring = _world.cylinder(0.32, 0.01, Color(tone, 0.7), Vector3.ZERO, _world.terrain)
	ring.name = "DrownRing"
	for spec: Array in BUBBLES:
		var bubble: MeshInstance3D = _world.sphere(float(spec[3]), Color(tone, 0.85), Vector3.ZERO, _world.terrain)
		bubble.name = "DrownBubble"
		bubbles.append(bubble)

func _sinks() -> float:
	return float(_soft.get("sinks", DEPTH))

## The ring starts to spread on the water's face over `at`.
func _splash(at: Vector3) -> void:
	ring.position = Vector3(at.x, _surface + 0.02, at.z)
	ring.scale = Vector3.ONE
	ring.visible = true
	_impact(&"slam", ring.position)

## The pip meets the water or the sky (kit/impacts.gd): nothing gives and no dust flies.
func _impact(feel: StringName, at: Vector3) -> void:
	if _world.terrain.is_inside_tree(): _world.impacts.play(feel, _world.terrain.to_global(at), 0.8, {"slot": slot, "dust": false})

## Each frame: the ring spreads and the bubbles climb; a falling spirit
## wobbles, then lands; a spirit falling away wobbles, tumbles and is gone in a
## puff. Under Reduce motion only a fall away moves on (its fade).
func advance(delta: float) -> void:
	if slot.is_empty() or _dropped: return
	if _away:
		_age += maxf(delta, 0.0)
		_place_away()
		return
	if _burst != null and not _burst.advance(delta): _burst = null
	if _world.reduced_motion or not is_instance_valid(ring): return
	_age += maxf(delta, 0.0)
	if _knocked: _place_knocked()
	if _fell and not _landed:
		var spirit: Node3D = _world.actors[slot]
		if _age < WOBBLE: spirit.rotation.z = sin(_age * WOBBLE_RATE) * WOBBLE_TILT * (1.0 - _age / WOBBLE)
		else: _land()
		return
	var grown := minf(ring.scale.x + delta * RING_GROW, RING_MOST)
	ring.scale = Vector3(grown, 1.0, grown)
	if not _fell: _rise()

func clear() -> void:
	var actors: Dictionary = _world.actors
	if actors.has(slot):
		actors[slot].set_expression(SpiritLook.NORMAL, true)
		(actors[slot] as Node3D).rotation.z = 0.0
		# A tumble turned the whole spirit (tip and yaw, not only the roll): level and upright again.
		if _away or _knocked:
			(actors[slot] as Node3D).rotation = Vector3.ZERO
		if _away: (actors[slot] as Node3D).scale = Vector3.ONE
	if _faded != null: _faded.restore()
	_faded = null
	for ball: MeshInstance3D in puff:
		if is_instance_valid(ball): ball.visible = false
	if _world.camera_focus == slot: _world.camera_focus = ""
	slot = ""
	_away = false
	_dropped = false
	_fell = false
	_knocked = false
	if _burst != null and is_instance_valid(_burst.root): _burst.root.queue_free()
	_burst = null
	_landed = false
	if is_instance_valid(ring): ring.visible = false
	for bubble: MeshInstance3D in bubbles: bubble.visible = false

## The ring and bubbles move and hide, so the static fold keeps them whole.
func moving_nodes() -> Array:
	var nodes: Array = []
	if is_instance_valid(ring): nodes.append(ring)
	nodes.append_array(bubbles)
	nodes.append_array(puff)
	return nodes

## Each bubble climbs BUBBLE_RISE above the water and starts again, from its
## own phase; still at that phase under Reduce motion.
func _rise() -> void:
	for index in range(bubbles.size()):
		var phase := fmod(float(BUBBLES[index][2]) + _age * BUBBLE_SPEED / BUBBLE_RISE, 1.0)
		bubbles[index].position.y = _surface + 0.03 + phase * BUBBLE_RISE

## The shown level of the water over the crossing it drowned on (the body its
## rectangle stands in, else the first body), else the spirit's own height.
func _surface_of(route_id: String, drowning: String) -> float:
	var waters: RefCounted = _world.waters
	var rect: Array = [0, 0, 0, 0]
	for route: Dictionary in _world.chapter_definition.get("bridges", []) + _world.chapter_definition.get("stairs", []) + _world.chapter_definition.get("islands", []):
		if str(route.id) == route_id: rect = route.rect_cm
	var body: Node3D = waters.bodies.get(waters.body_of(rect))
	if not is_instance_valid(body): body = waters.bodies.get(waters.first_body())
	return float(body.get_meta("shown")) if is_instance_valid(body) and body.has_meta("shown") else float(_world.actor_targets[drowning].y)
