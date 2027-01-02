extends "res://presentation/journey_world.gd"
## The Wishing Well on the journey world: the cliff, well, rope bucket,
## folding stairs, rope bridge out of the well, rope-walks and winch house
## (presentation/wishing_well_scenery.gd), fitted to
## the level's short walks, with the journey world's own items, throws, swings and
## gate links. Everything here is presentation; movement and gates come from
## the snapshot.
const Scenery = preload("res://presentation/wishing_well_scenery.gd")
var well := Scenery.new(self)
## What the well's rig moves, named here so the scenery fold keeps it
## (kit/static_batch.gd reads a world's script variables).
var _well_held: Array:
	get: return well.held()

## A folding stair's mark sits before its foot; the way out's past its foot.
func _mark_stair(stair: Dictionary) -> Dictionary:
	return well.stair_mark(stair, super._mark_stair(stair))

## Marks keep clear of the notch rim and its hatch, which lie at their height.
func _init() -> void:
	well.keep_clear()

func _ready() -> void:
	super._ready()
	# Dusk instead of the Lighthouse night: warmer sky, ambient and sun.
	relight("dusk")

## Low keeps the lanterns glowing but leaves out the light they cast.
func apply_graphics_quality(quality: String) -> void:
	super.apply_graphics_quality(quality)
	well.apply_graphics_quality(quality)

func show_stage(stage: Dictionary) -> void:
	if str(stage.get("id", "")) == displayed_stage_id: return
	well.reset(stage)
	await super.show_stage(stage)
	await well.build(stage)

func line_blocks() -> Dictionary:
	var blocks := super.line_blocks()
	blocks.solids.append_array(well.stands())
	return blocks

func _has_completion_garden(stage_id: String) -> bool:
	return well.has_completion_garden(stage_id)

func _completion_garden_position(goal: Dictionary) -> Vector3:
	return well.completion_garden_position(goal)

func _completion_garden_scale() -> float:
	return 0.5

## The well is an open notch in the cliff, so nothing ever covers the pit and the
## waiting friend stays in view. The garden is never beneath the cliff either.
func _uses_lower_cutaway() -> bool: return false

func _camera_center() -> Vector3:
	return well.camera_center(super._camera_center())

func _shore(island: Dictionary, color: Color) -> void:
	if not well.shore(island): super._shore(island, well.shore_color(island, color))

func _build_physical_pad(pad: Dictionary, heavy: bool) -> void:
	if Scenery.is_bucket_pad(pad): well.build_bucket(pad)
	else: super._build_physical_pad(pad, heavy)

## Where this world draws a spirit standing that the chapter does not list:
## a rider stands on the bucket's boards (wishing_well_scenery.gd).
func spirit_supports() -> Array:
	return well.spirit_supports()

## The round well shows its own mouth and the bucket under it: no rails, ring or dots mark the drop.
func _marks_drops() -> bool:
	return false

func _dots_drops() -> bool:
	return false

func _item_rack(spot: String) -> Variant:
	return well.item_rack(spot)

func _build_obstacle(obstacle: Dictionary) -> void:
	if not well.build_obstacle(obstacle): super._build_obstacle(obstacle)

## A crossing at the cliff height is lifted whole, with its posts and ropes (the rope-walk's
## "plank_walk" look is the shared deck.gd one); the garden plank keeps the world's own deck.
func _build_bridge(definition: Dictionary) -> void:
	var before := terrain.get_child_count()
	super._build_bridge(definition)
	var lift := float(definition.get("height_cm", 0)) / 100.0
	if lift <= 0.0: return
	for index in range(before, terrain.get_child_count()): (terrain.get_child(index) as Node3D).position.y += lift

func _build_stair(stair: Dictionary) -> void:
	well.build_stair(stair)

## A crank's own rope to the stair it lowers is that pair's link (kit/control_links.gd).
func shown_links() -> Array:
	return well.shown_links()

## The rope-walks and the way out of the well draw their own rungs and hand ropes
## (wishing_well_scenery.gd), so no journey rungs lie across them.
func _ladder_rungs(_route: Dictionary) -> void:
	pass

func present(state: Dictionary, immediate: bool = false) -> void:
	super.present(state, immediate)
	well.present(state, immediate)

func _advance_carriers(delta: float) -> void:
	well.advance_bucket(delta)
	super._advance_carriers(delta)

func _carry(role: String, actor: Node3D) -> Vector3:
	return super._carry(role, actor) + well.carry(role, actor)

func _advance_camera(delta: float) -> void:
	well.advance(delta)
	super._advance_camera(delta)
