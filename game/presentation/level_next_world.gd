extends "res://presentation/journey_world.gd"
## Level Next's world: the journey family's, with the camera free to go the whole length of it. Everything else is the dressing's
## (content/dressing/level_next.gd) and the track's own (kit/cart_track.gd).

## The camera scrolls over all of the level's floors, which run about 112 m along x.
func _follow_limits() -> Array[Vector2]:
	return _floors_follow_limits()

## The high banks are solid, so nobody is ever under one: none turns see-through for a pip on lower ground beside it.
func _uses_lower_cutaway() -> bool: return false
