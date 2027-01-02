extends Node3D
## Nothing to see: a place a film moves as it moves any "placed" node (services/ending_scene.gd), and a piece goes by where it is. So
## a piece of many parts takes one step of the film, and is back as it was when the film puts this back.
signal moved

func _init() -> void:
	set_notify_local_transform(true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED: moved.emit()
