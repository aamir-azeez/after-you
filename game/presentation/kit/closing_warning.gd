extends RefCounted
## World kit: the one closing warning (presentation/cooperative_world.gd hosts
## one for every chapter world; never a copy). While a crossing closes (the
## snapshot's route_progress.closing: route id -> ticks left before it shuts,
## core/physical/runtime.gd CLOSING_GRACE_TICKS), the whole crossing (its deck,
## rails, ropes and everything else that is about to go: the world's
## closing_parts) fades out and back in with the ticks left, so live play, the
## friend's replay, a memory and a replay all blink alike; Reduce motion holds
## it at a steady half fade instead. Held, crank and rope bridges and stones
## all close this way, so every one warns the same.
## It fades through kit/fade.gd (a copy of each mesh's look for the warning,
## never the shared one) so a deck's batches fade like any mesh; every mesh goes
## back to the look it had once the crossing is held again or has shut.
## Presentation only.
const Fade = preload("res://presentation/kit/fade.gd")

## Ticks a blink takes to fade out, then as many to come back: three blinks a
## second at 30 ticks. Other warnings blink on this timing too.
const BLINK := 5
## How faded (0 solid) the crossing is at the bottom of a blink, and held under Reduce motion.
const FADED := 0.7
const STEADY := 0.5

var _world: Node3D
## Route id -> its parts' kit/fade.gd Fade, for every crossing warning now.
var _fading: Dictionary = {}
## Route id -> the most ticks left seen in this warning: a blink starts from
## solid, wherever the warning is first seen.
var _first: Dictionary = {}

func _init(world: Node3D) -> void:
	_world = world

## A new stage: its terrain is built again, so the fading meshes are forgotten.
func forget() -> void:
	_fading.clear()
	_first.clear()

## Each snapshot: its closing crossings (route id -> ticks left; {} for none).
func show(closing: Dictionary) -> void:
	for id: String in _fading.keys():
		if not closing.has(id): _restore(id)
	for key: Variant in closing:
		var id := str(key)
		var ticks := int(closing[key])
		_first[id] = maxi(int(_first.get(id, ticks)), ticks)
		var amount := STEADY if _world.reduced_motion else fade(ticks, int(_first[id]))
		_fade_of(id).set_alpha(1.0 - amount)

## How faded (0 solid, FADED most) a crossing `ticks` from shutting is, its
## warning first seen `first` ticks from shutting: a smooth blink every
## BLINK * 2 ticks, solid as it shuts, eased in from solid at the start.
## A crossing with less than two blinks of floor left (a short grace) plays one
## whole blink across what it has, so it still reads as a flash.
static func fade(ticks: int, first: int) -> float:
	var beat := float(mini(BLINK, maxi(first / 2, 1)))
	var blink := (1.0 - cos(PI * float(ticks) / beat)) * 0.5
	return FADED * blink * clampf(float(first - ticks) / beat, 0.0, 1.0)

## Route `id`'s fade, made on its first warning (and again should a fold have swapped its meshes).
func _fade_of(id: String) -> RefCounted:
	var had: RefCounted = _fading.get(id)
	if had != null and had.intact(): return had
	if had != null: had.restore()
	var made: RefCounted = Fade.new(_world.closing_parts(id).filter(func(part: Variant) -> bool: return is_instance_valid(part)))
	_fading[id] = made
	return made

func _restore(id: String) -> void:
	if _fading.has(id): (_fading[id] as RefCounted).restore()
	_fading.erase(id)
	_first.erase(id)
