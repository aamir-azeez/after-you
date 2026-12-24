extends Button
## A Button with the shared tap reach (kit/tap_reach.gd): plain ones get this
## script, and a button's own script extends it.
const TapReach = preload("res://presentation/kit/tap_reach.gd")

func _has_point(point: Vector2) -> bool:
	return TapReach.covers(self, point)
