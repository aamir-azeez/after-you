extends Button
## A plain Button with the shared tap reach (kit/tap_reach.gd).
const TapReach = preload("res://presentation/kit/tap_reach.gd")

func _has_point(point: Vector2) -> bool:
	return TapReach.covers(self, point)
