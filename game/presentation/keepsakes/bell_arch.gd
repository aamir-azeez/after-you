extends "res://presentation/keepsakes/keepsake_builder.gd"
## The First Steps keepsake: the Bell Arch over the right end of the Home
## bridge, a clean round arch on stone feet with the kit bell (kit/pieces/bell.gd)
## hung from its crown. A tap (or walking through) sets off the springboard
## bowl on the left post: the game's own seed, the one every level draws
## (seed_visual.gd), sits in a springy bowl; the bowl is pressed down and let
## go, flicks the seed up to tap the bell, and the seed drops back into the
## bowl with a plop and rolls to rest while the bowl gives under it.
## Together: a mint bowl and seed on the right post flick up to a mint twin
## bell a beat after the first, so the two ring as a pair. Each bowl sits
## straight under the lip of its own bell, so a seed goes straight up and
## comes straight back. Hard: both posts stand on slate plinths and a top
## tier of two small bells with their timber hammers hangs over the crown;
## they ring as the big bells' knock runs up the wood to them.
## Together Hard: gold vines up the posts and a gold sprout at the crown that
## sends out a ring of light.
## The arch, its bowl bracket and its bowl are the Blender model
## keepsake_bell_arch (tools/blender/models/keepsake_bell_arch.py).
## Its own frame: the posts stand on x, the walk goes through along z.
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Bell = preload("res://presentation/kit/pieces/bell.gd")
const Models = preload("res://presentation/kit/models.gd")
const SeedVisual = preload("res://presentation/seed_visual.gd")
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")
const MODEL := "res://assets/models/keepsake_bell_arch.glb"
## The arch is drawn this much larger than its pieces.
const SIZE := 1.25
const HALF := 1.2
## The posts' tops and the arch's centre line over them (the model's own).
const TOP := 2.25
const RISE := 0.8
const ARCH_HALF := 0.085
## How far everything stands higher on Hard's plinths.
const HARD_LIFT := 0.34
## The big bell and the twin hang from the arch's underside, each over the
## lip of its own bowl (the bowls stand at +-0.64).
const BELL_X := -0.4
const TWIN_X := 0.52
const BELL_SPACE := Vector2(1.2, 0.72)
const TWIN_SPACE := Vector2(0.56, 0.7)
## The seed stops this far under a bell's lip (its centre, so its leaf just clears).
const STRIKE_GAP := 0.16
## The twin's seed flicks this long after the first.
const PAIR_GAP := 0.35
## The bowl's hinge on the left post, where its rim stands from the hinge (the
## seed rests in it), and the seed's size (its half height).
const HINGE := Vector2(-1.08, 1.4)
const BOWL_AT := Vector2(0.44, 0.15)
const SEED_RADIUS := 0.12
## The tap: the bowl is pressed down, springs, the seed flies to the bell, and
## drops back (seconds from the tap).
const PRESS := 0.22
const FLICK := 0.34
const FLY := 0.8
const FALL := 0.58
## The top tier's small bells, and how far apart they ring.
const SMALL_BELLS := 2
const RING_GAP := 0.16
const MINT_LOOK := {"wood": P.MINT_DEEP, "wood_light": P.MINT, "trim": P.CREAM}
const LOOK := {"wood": P.WOOD, "wood_light": P.WOOD_LIGHT, "stone": P.STONE, "trim": P.CREAM, "iron": Color("4f5458")}

static func _lift(state: Dictionary) -> float:
	return HARD_LIFT if state.get("hard", false) else 0.0

## The arch's centre line over `x`.
static func _arch_at(x: float) -> float:
	return TOP + 0.05 + RISE * sqrt(1.0 - clampf(x * x / (HALF * HALF), 0.0, 1.0))

## Where the seed rests in the bowl of `side` (1 on the left post, -1 its mirror on the right) with its arm turned `angle`: a mirrored arm turns the other way, so both flick towards the middle.
static func _rim(side: int, angle: float) -> Vector3:
	var arm := Vector2(BOWL_AT.x * side, BOWL_AT.y).rotated(angle * side)
	return Vector3(HINGE.x * side + arm.x, HINGE.y + arm.y, 0.0)

func build(root: Node3D, state: Dictionary) -> Dictionary:
	var arch := P.grown(root, SIZE)
	var hard: bool = state.get("hard", false)
	var lift := _lift(state)
	if hard:
		for side: int in [-1, 1]: P.plinth(arch, 0.62, 0.62, Vector3(side * HALF, 0, 0))
	var frame := P.pivot(arch, Vector3(0, lift, 0), "Frame")
	Models.still(MODEL, "arch_frame", LOOK, frame)
	var parts := {}
	_hang(frame, parts, "bell", "Bell", BELL_X, 1, P.PEACH, BELL_SPACE)
	_bowl(frame, parts, "", 1, LOOK, CarriedItem.SEED_GOLD)
	if state.get("together", false):
		_hang(frame, parts, "twin", "TwinBell", TWIN_X, -1, P.MINT, TWIN_SPACE)
		_bowl(frame, parts, "twin_", -1, LOOK.merged(MINT_LOOK, true), P.MINT)
	if hard:
		# A top tier over the crown, two small bells hung under it.
		var tier := TOP + RISE + 0.7
		var shake := P.pivot(frame, Vector3.ZERO, "TopTier")
		P.box(shake, Vector3(1.6, 0.1, 0.18), P.WOOD_LIGHT, Vector3(0, tier, 0))
		for x: float in [-0.7, 0.7]: P.bar(shake, Vector3(x * 1.35, _arch_at(x * 1.35) + 0.05, 0), Vector3(x, tier, 0), 0.08, P.WOOD_LIGHT)
		for index in range(SMALL_BELLS):
			var small := P.pivot(shake, Vector3(-0.25 + index * 0.5, tier - 0.05, 0), "SmallBell")
			Bell.hold(parts, "small%d" % index, Bell.build(small, Vector3.ZERO, Vector2(0.44, 0.5), "loop", P.PEACH if index == 0 else P.CORAL, null, false, true))
		parts.tier = shake
	if state.get("top", false):
		var gold := P.pivot(frame, Vector3.ZERO, "Gold")
		for side: int in [-1, 1]: P.gold_vine(gold, Vector3(side * (HALF + 0.1), 0.2, 0.1), Vector3(side * (HALF + 0.02), TOP + 0.05, 0.1), 5)
		var crown := _crown(state)
		P.cyl(gold, 0.02, 0.2, P.LEAF, Vector3(0, crown, 0))
		for side: int in [-1, 1]: P.node(gold, P.low_sphere(0.104, 0.117), P.gold(), Vector3(side * 0.12, crown + 0.14, 0), Vector3(0, 0, side * 0.5))
		parts.gold = gold
	return parts

## A kit bell on the arch's underside at `x`, held in `parts` as `key`; where
## its seed strikes is parts[key + "_hit"]: straight over the bowl's rim, just
## under the lip.
func _hang(frame: Node3D, parts: Dictionary, key: String, label: String, x: float, side: int, tint: Color, space: Vector2) -> void:
	var under := _arch_at(x) - ARCH_HALF
	var pivot := P.pivot(frame, Vector3(x, under, 0), label)
	var kit_bell: RefCounted = Bell.build(pivot, Vector3.ZERO, space, "loop", tint, null, true, false)
	Bell.hold(parts, key, kit_bell)
	parts[key + "_hit"] = Vector2(_rim(side, 0.0).x, under - kit_bell.height - STRIKE_GAP)

## One bowl on a post (`side` 1: left; -1: its mirror on the right) with the
## seed in it, into `parts` as `<key>bowl` and `<key>seed`. The mirror is a
## pivot turned inside out, so the bowl, its bracket and the model's own colours
## all come out reversed with no second model.
func _bowl(frame: Node3D, parts: Dictionary, key: String, side: int, look: Dictionary, seed: Color) -> void:
	var mirror := P.pivot(frame, Vector3.ZERO, "Mirror")
	mirror.scale.x = side
	Models.still(MODEL, "bowl_bracket", LOOK, mirror)
	var bowl := P.pivot(mirror, Vector3(HINGE.x, HINGE.y, 0), "SpringBowl")
	Models.moving(MODEL, "spring_bowl", look, bowl, false)
	var fruit := P.pivot(frame, _rim(side, 0.0), "Seed")
	SeedVisual.create(SEED_RADIUS, seed, Vector3.ZERO, fruit, true)
	parts[key + "bowl"] = bowl
	parts[key + "seed"] = fruit

## The gold sprout's height over the crown block (over the top tier on Hard).
func _crown(state: Dictionary) -> float:
	return TOP + RISE + (0.95 if state.get("hard", false) else 0.2)

## The base tap is the first seed's flick; with Together the mint seed's
## follows PAIR_GAP behind it, so the base beat runs that much longer.
func base_time() -> float:
	return 2.0

func beats(state: Dictionary) -> Array:
	var result := super.beats(state)
	if state.get("together", false): result[0].time = base_time() + PAIR_GAP
	return result

## Together's own beat is only its cue; its bowl and bell move in the base beat.
func upgrade_time(beat: String) -> float:
	return 0.3 if beat == "together" else 0.6

func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	match beat:
		"base":
			_flick(anim, parts, "", 1, "bell", 0.0, str(sounds.get("base", "")))
			anim.burst(anim.fx, Vector3(BELL_X * SIZE, (TOP + _lift(state) + 0.6) * SIZE, 0.3), 7, 0.5 * SIZE, FLY, 0.7)
			if state.get("together", false):
				_flick(anim, parts, "twin_", -1, "twin", PAIR_GAP, str(sounds.get("base", "")), 1)
		"together":
			anim.sound(str(sounds.get("together", "")), 0.0)
		"hard":
			# The knock runs up the posts and the arch to the top tier: its
			# bar shudders and each small bell rings in turn, as it is shaken.
			var tier: Node3D = parts.tier
			anim.move(tier, "rotation:z", 0.012, 0.0, 0.1)
			anim.move(tier, "rotation:z", -0.01, 0.1, 0.14)
			anim.move(tier, "rotation:z", 0.0, 0.24, 0.2)
			for index in range(SMALL_BELLS):
				anim.sound(str(sounds.get("hard", "")), Bell.ring(anim, parts["small%d" % index], 0.0 + index * RING_GAP), index)
		"top":
			var gold: Node3D = parts.gold
			brighten(anim, gold, 0.0)
			var crown := Vector3(0, (_crown(state) + _lift(state) + 0.1) * SIZE, 0)
			var light: MeshInstance3D = anim.spawn(anim.fx, P.torus(0.7, 0.04), P.glow(P.GOLD, 1.6), crown, Vector3(PI / 2, 0, 0), Vector3.ONE * 0.5)
			anim.set_at(light, "visible", true, 0.0)
			anim.move(light, "scale", Vector3.ONE * 1.6, 0.0, 0.6, Tween.TRANS_QUAD, Tween.EASE_OUT)
			anim.set_at(light, "visible", false, 0.62)
			anim.sound(str(sounds.get("top", "")), 0.0)

## One springboard shot from `at`: the bowl is pressed under the seed, springs
## and flings it straight up to just under the lip of bell `bell`, which rings
## as it is struck; the seed drops straight back and rolls into the bowl with a
## plop, which gives under it and settles. `side` is the bowl's (1 left, -1
## right): the seed's turns and rolls are mirrored with it, and the bowl's own
## turn is too, as its pivot is. Reduce motion shows the sprung bowl and the
## seed up at the bell, and plays the first cue alone.
func _flick(anim: RefCounted, parts: Dictionary, key: String, side: int, bell: String, at: float, cue: String, variant: int = 0) -> void:
	var bowl: Node3D = parts[key + "bowl"]
	var seed: Node3D = parts[key + "seed"]
	var s := float(side)
	var hit: Vector2 = parts[bell + "_hit"]
	var top := Vector3(hit.x, hit.y, 0.0)
	var land := at + FLY + FALL
	# The lit pose Reduce motion jumps to is the first value each part is given:
	# the bowl sprung and the seed up at the bell.
	var from := _rim(side, 0.25)
	anim.move(bowl, "rotation:z", 0.25, at + PRESS, FLICK - PRESS, Tween.TRANS_QUAD, Tween.EASE_OUT)
	anim.path(seed, func(t: float) -> Vector3: return Vector3(lerpf(from.x, top.x, t), from.y + (top.y - from.y) * (1.0 - (1.0 - t) * (1.0 - t)), 0), at + FLICK, FLY - FLICK)
	# Pressed down with the seed in it, then sprung; up to the bell, slowing to the strike, turning as it goes.
	anim.move(bowl, "rotation:z", -0.35, at, PRESS)
	anim.path(seed, func(t: float) -> Vector3: return _rim(side, -0.35 * sin(t * PI / 2.0)), at, PRESS, 0.0)
	anim.path(seed, func(t: float) -> Vector3: return _rim(side, lerpf(-0.35, 0.25, t)), at + PRESS, FLICK - PRESS, 0.0)
	anim.move(seed, "rotation:z", 3.0 * s, at + FLICK, FLY - FLICK, Tween.TRANS_LINEAR)
	anim.move(bowl, "rotation:z", 0.0, at + FLICK, 0.5)
	anim.sound(cue, Bell.ring(anim, parts[bell], at + FLY), variant)
	# Straight back down and into the bowl, which gives under it and settles.
	var rest := _rim(side, 0.0)
	var catch := rest + Vector3(side * -0.08, 0.0, 0.0)
	anim.path(seed, func(t: float) -> Vector3: return Vector3(lerpf(top.x, catch.x, t * t), top.y + (catch.y - top.y) * t * t, 0), at + FLY, FALL)
	anim.move(seed, "rotation:z", 7.0 * s, at + FLY, FALL, Tween.TRANS_LINEAR)
	anim.sound("bowl_plop", land - 0.02, variant)
	anim.move(bowl, "rotation:z", -0.16, land, 0.1, Tween.TRANS_QUAD, Tween.EASE_OUT)
	anim.move(bowl, "rotation:z", 0.06, land + 0.1, 0.16)
	anim.move(bowl, "rotation:z", -0.03, land + 0.26, 0.16)
	anim.move(bowl, "rotation:z", 0.0, land + 0.42, 0.16)
	anim.path(seed, func(t: float) -> Vector3: return _rim(side, -0.16 * sin(t * PI / 2.0)) + Vector3(side * -0.08 * (1.0 - t), 0, 0), land, 0.1, 0.0)
	anim.path(seed, func(t: float) -> Vector3: return _rim(side, lerpf(-0.16, 0.06, t)), land + 0.1, 0.16, 0.0)
	anim.path(seed, func(t: float) -> Vector3: return _rim(side, lerpf(0.06, -0.03, t)), land + 0.26, 0.16, 0.0)
	anim.path(seed, func(t: float) -> Vector3: return _rim(side, lerpf(-0.03, 0.0, t)), land + 0.42, 0.16, 0.0)
	anim.move(seed, "rotation:z", 7.4 * s, land, 0.58, Tween.TRANS_QUAD, Tween.EASE_OUT)

## Walking through between the posts sets it off.
func trigger() -> Dictionary:
	return {"line": [Vector2(-(HALF - 0.1) * SIZE, 0), Vector2((HALF - 0.1) * SIZE, 0)]}

## Each post's round stone foot, or Hard's square plinth under it.
func solids(state: Dictionary) -> Array[Rect2]:
	var hard: bool = state.get("hard", false)
	var half := 0.31 * SIZE
	var result: Array[Rect2] = []
	for side: int in [-1, 1]:
		var x := side * HALF * SIZE
		if hard: result.append(Rect2(x - half, -half, half * 2.0, half * 2.0))
		else: result.append_array(round_solid(Vector2(x, 0), 0.26 * SIZE))
	return result

func footprint() -> Rect2:
	var reach := (HALF + 0.31) * SIZE
	return Rect2(-reach, -0.4, reach * 2.0, 0.8)
