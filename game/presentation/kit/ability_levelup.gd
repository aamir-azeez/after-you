extends RefCounted
## World kit: the level-up moment of an ability worn on a pip's back (about 1.5 s), played once per level reached
## (services/ability_state.gd levelup_due and take_levelup say when; Home plays it, home_stage.gd). The old level's
## pack squashes, stretches and pops, swaps for the new level's at the peak, a ring of sparkles flies off, and a
## "Level N: <what it gives>" badge (presentation/ability_lines.gd level_text) rises over the pip and fades.
## Every value is a closed-form function of the moment's age (kit/motion.gd), so it looks the same at any frame
## rate. Presentation only: it moves the pack's holder (pip_wear/ability_back.gd NODE_NAME) and adds nodes under
## the pip, all let go at the end; skip() ends it at once with the new pack showing. Reduce motion swaps at once
## and shows the badge alone. A level whose model file is not there yet pops the new pack alone.
const Motion = preload("res://presentation/kit/motion.gd")
const SparkleStar = preload("res://presentation/kit/sparkle_star.gd")
const AbilityBack = preload("res://presentation/pip_wear/ability_back.gd")
const AbilityLines = preload("res://presentation/ability_lines.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Badges = preload("res://presentation/kit/badges.gd")

## The whole moment, and when the packs swap (the peak of the pop), in seconds.
const DURATION := 1.5
const PEAK := 0.45
## The crouch before the pop, how far it squashes (Motion.squash) and how far the pop stretches, and how much bigger
## the pack is at the peak (a share of its size, settling back with a wobble).
const CROUCH := 0.3
const SQUASH := 0.22
const STRETCH := 0.3
const GROW := 0.45
## Sparkles: this many fly off at the peak, living SPARKLE_LIFE seconds, out to REACH (the upper body's metres).
const SPARKLES := 9
const SPARKLE_LIFE := 0.75
const REACH := 0.34
const SPARKLE_SIZE := 0.075
## The badge: the height over the pip's feet, how long it takes to pop in, and how long it fades at the end.
const BADGE_Y := 1.3
const BADGE_IN := 0.25
const BADGE_OUT := 0.3
const GOLDEN := 2.39996323

var age := 0.0
var _reduced := false
var _real: Node3D
var _old: Node3D
var _front: Node3D
var _base := Vector3.ONE
var _body: Node3D
var _stars: Array[MeshInstance3D] = []
var _badge: Label3D
var _swapped := false
var _done := false

## Starts the moment on `actor` (a pip's Node3D with `upper_body`), for `id` going from level `from` to `level`.
## Null when the pip wears no pack.
static func start(actor: Node3D, id: String, from: int, level: int, reduced: bool) -> RefCounted:
	var body: Variant = actor.get("upper_body")
	if not body is Node3D: return null
	var real := (body as Node3D).get_node_or_null(NodePath(AbilityBack.NODE_NAME)) as Node3D
	if real == null: return null
	var moment := new()
	moment._build(actor, body as Node3D, real, id, from, level, reduced)
	return moment

func _build(actor: Node3D, body: Node3D, real: Node3D, id: String, from: int, level: int, reduced: bool) -> void:
	_reduced = reduced
	_body = body
	_real = real
	_base = real.scale
	_front = real
	if not reduced:
		var made := AbilityBack.make(id, from)
		if not made.is_empty():
			_old = made.holder
			_old.position = real.position
			_old.rotation = real.rotation
			body.add_child(_old)
			_front = _old
			real.visible = false
		for index in SPARKLES:
			var star := MeshInstance3D.new()
			star.mesh = SparkleStar.star()
			star.material_override = SparkleStar.look(SparkleStar.GOLD if index % 2 == 0 else SparkleStar.CORE)
			star.visible = false
			body.add_child(star)
			_stars.append(star)
	var line := AbilityLines.level_text(id, level)
	_badge = Badges.make(actor)
	_badge.name = "AbilityLevelBadge"
	_badge.text = line if not line.is_empty() else PlayerCopy.ABILITY_LEVEL % level
	_badge.position.y = BADGE_Y
	_badge.visible = false
	if reduced: _swap()
	advance(0.0)

## One frame of `delta` seconds. True while the moment lasts.
func advance(delta: float) -> bool:
	if _done: return false
	age += maxf(delta, 0.0)
	if age >= DURATION or not is_instance_valid(_real):
		finish()
		return false
	if not _reduced:
		if not _swapped and age >= PEAK: _swap()
		_pop()
		_sparkle()
	_show_badge()
	return true

## Ends it now: the new pack at rest, everything of the moment let go.
func finish() -> void:
	if _done: return
	_done = true
	if is_instance_valid(_old): _old.queue_free()
	for star in _stars:
		if is_instance_valid(star): star.queue_free()
	if is_instance_valid(_badge): _badge.queue_free()
	if is_instance_valid(_real):
		_real.visible = true
		_real.scale = _base

func is_done() -> bool:
	return _done

func _swap() -> void:
	_swapped = true
	if is_instance_valid(_old): _old.queue_free()
	_old = null
	_front = _real
	if is_instance_valid(_real): _real.visible = true

## The pack's scale at `age`: a crouch (squashed), the stretch up into the pop, the swap at PEAK, then it settles.
func _pop() -> void:
	if not is_instance_valid(_front): return
	var grow := 1.0
	var squash := 0.0
	if age < CROUCH:
		squash = SQUASH * Motion.ease("inout", age / CROUCH)
	elif age < PEAK:
		var u := Motion.ease("out", (age - CROUCH) / (PEAK - CROUCH))
		squash = lerpf(SQUASH, -STRETCH, u)
		grow = 1.0 + GROW * u
	else:
		var since := age - PEAK
		squash = Motion.settle(since, -STRETCH, 2.5, 6.0)
		grow = 1.0 + Motion.settle(since, GROW, 2.5, 6.0)
	_front.scale = _base * Motion.squash(squash) * grow

## The ring of sparkles from the peak: out and up, shrinking away. They sit in the upper body's space around the pack.
func _sparkle() -> void:
	var since := age - PEAK
	for index in _stars.size():
		var star := _stars[index]
		if since < 0.0 or since >= SPARKLE_LIFE:
			star.visible = false
			continue
		var u := since / SPARKLE_LIFE
		var angle := index * GOLDEN
		var out := REACH * (0.45 + 0.55 * float(index % 3) / 2.0) * Motion.ease("out", u)
		star.visible = true
		star.position = _real.position + Vector3(cos(angle) * out, 0.05 + 0.18 * u + 0.05 * float(index % 2), sin(angle) * out * 0.5 - 0.08)
		star.scale = Vector3.ONE * SPARKLE_SIZE * (1.0 - u) * (1.0 + 0.4 * float(index % 2))

## The badge pops in at the peak (at once under Reduce motion) and fades at the end.
func _show_badge() -> void:
	var start := 0.0 if _reduced else PEAK
	if age < start:
		_badge.visible = false
		return
	var u := clampf((age - start) / BADGE_IN, 0.0, 1.0)
	_badge.visible = true
	_badge.scale = Vector3.ONE * (1.0 if _reduced else maxf(Motion.ease("back", u), 0.001))
	var fade := 1.0 - clampf((age - (DURATION - BADGE_OUT)) / BADGE_OUT, 0.0, 1.0)
	_badge.modulate.a = fade
	_badge.outline_modulate.a = fade
