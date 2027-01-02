extends RefCounted
## Where a line goes in from where a pip stands (the Fishing rod): past the drawn edge of the land it stands on, into the
## level's water, or into the open where a level draws none, with nothing between the rod and the float. Read from the
## level's data alone (island_world.gd line_blocks), so a new level needs nothing of its own.
const AbilityBack = preload("res://presentation/pip_wear/ability_back.gd")

## The eight ways round, and how far out (m) the float may sit: the nearest clear place first.
const WAYS := 8
const NEAR := 1.1
const FAR := 2.3
const STEP := 0.1
## How far (m) the float stays from land and from what stands there, and how tall what it pulls up is.
const CLEAR := 0.18
const ROOM := 0.6
## How far (m) the line itself keeps off them.
const BRUSH := 0.06
## How far (m) under the pip's feet the float sits where the level draws no water.
const LOW := 0.2

## The float's place for a pip whose feet are at `feet` (terrain m), the way nearest to where it looks (`yaw`, from +z) first;
## Vector3.INF where no line goes in. Away from the camera stands a level's wall, hedge or backdrop, so a line goes in there
## only where water is drawn.
static func line(world: Node, feet: Vector3, yaw: float) -> Vector3:
	var blocks: Dictionary = world.line_blocks()
	var about := Rect2(feet.x, feet.z, 0.0, 0.0).grow(FAR + CLEAR)
	for list: String in ["grounds", "solids"]: blocks[list] = blocks[list].filter(func(block: Dictionary) -> bool: return (block.rect as Rect2).intersects(about))
	var ways: Array = range(WAYS).map(func(index: int) -> float: return TAU * index / WAYS)
	ways.sort_custom(func(one: float, two: float) -> bool: return absf(angle_difference(yaw, one)) < absf(angle_difference(yaw, two)) - 0.001)
	for way: float in ways:
		var out := Vector3(sin(way), 0.0, cos(way))
		var tip := feet + out * AbilityBack.BARE_OUT + Vector3.UP * AbilityBack.BARE_HIGH
		for step in range(roundi((FAR - NEAR) / STEP) + 1):
			var spot := feet + out * (NEAR + STEP * step)
			var face: float = world.water_face(spot)
			if is_nan(face) and (blocks.water or out.z < -0.01): continue
			spot.y = feet.y - LOW if is_nan(face) else face
			if spot.y < tip.y and _free(blocks, spot, -INF if is_nan(face) else face) and _reaches(blocks, tip, spot): return spot
	return Vector3.INF

## No land over the water's `face` there (none at all in the open, however far down), and nothing standing in the way.
static func _free(blocks: Dictionary, spot: Vector3, face: float) -> bool:
	var at := Vector2(spot.x, spot.z)
	if blocks.grounds.any(func(ground: Dictionary) -> bool: return float(ground.top) > face and (ground.rect as Rect2).grow(CLEAR).has_point(at)): return false
	return not blocks.solids.any(func(solid: Dictionary) -> bool: return float(solid.high) > spot.y and float(solid.low) < spot.y + ROOM and (solid.rect as Rect2).grow(CLEAR).has_point(at))

static func _reaches(blocks: Dictionary, tip: Vector3, spot: Vector3) -> bool:
	for step in range(1, 24):
		var on := tip.lerp(spot, step / 24.0)
		var at := Vector2(on.x, on.z)
		if blocks.grounds.any(func(ground: Dictionary) -> bool: return float(ground.top) + BRUSH > on.y and (ground.rect as Rect2).grow(BRUSH).has_point(at)): return false
		if blocks.solids.any(func(solid: Dictionary) -> bool: return float(solid.high) + BRUSH > on.y and float(solid.low) < on.y and (solid.rect as Rect2).grow(BRUSH).has_point(at)): return false
	return true
